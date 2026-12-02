package com.movera.rider

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Fable review 2026-12-02 (A1, A3; contract.json#biometricSignIn.apps.storage): the Face ID / fingerprint token on
 * Android. An AES-256-GCM Keystore key that needs strong biometrics for EVERY use (timeout 0), is invalidated by a new
 * enrolment and lives in StrongBox when the phone has it. Every read and write goes through a BiometricPrompt with a
 * CryptoObject, so a scan happens each time; nothing is cached. The sealed token is a file in noBackupFilesDir.
 * Deleting (sign-out, switch off) is a plain Keystore deleteEntry and a file delete, with no prompt.
 */
class BiometricVault(private val activity: FragmentActivity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "movera/biometric_vault"
        const val ALIAS = "movera_bio_key_v2"
        const val FILE = "movera_bio_token.bin"

        /** The flutter_secure_storage namespace of the old token (dropped once; no live users yet). */
        const val LEGACY_PREFS = "movera_bio"

        fun register(engine: FlutterEngine, activity: FragmentActivity) {
            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(BiometricVault(activity))
        }
    }

    private val file: File get() = File(activity.noBackupFilesDir, FILE)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val title = call.argument<String>("title") ?: ""
        val cancel = call.argument<String>("cancel") ?: "Cancel"
        when (call.method) {
            "write" -> write(call.argument<String>("token") ?: "", title, cancel, Once(result))
            "read" -> read(title, cancel, Once(result))
            "delete" -> {
                delete()
                result.success(null)
            }
            "dropLegacy" -> {
                dropLegacy()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun newKey(strongBox: Boolean): SecretKey {
        val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // Timeout 0: every use needs its own strong biometric scan.
            spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        } else {
            @Suppress("DEPRECATION")
            spec.setUserAuthenticationValidityDurationSeconds(-1)
        }
        if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) spec.setIsStrongBoxBacked(true)
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(spec.build())
        return generator.generateKey()
    }

    private fun createKey(): SecretKey {
        delete()
        val strongBox = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            activity.packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE)
        if (!strongBox) return newKey(false)
        return try {
            newKey(true)
        } catch (e: Exception) {
            // StrongBoxUnavailableException or a StrongBox that refuses this key: the TEE instead.
            newKey(false)
        }
    }

    private fun cipher(): Cipher = Cipher.getInstance("AES/GCM/NoPadding")

    private fun write(token: String, title: String, cancel: String, result: Once) {
        if (token.isEmpty()) return result.error("failed", "empty token")
        val cipher = try {
            cipher().apply { init(Cipher.ENCRYPT_MODE, createKey()) }
        } catch (e: Exception) {
            delete()
            return result.error("failed", e.javaClass.simpleName)
        }
        prompt(cipher, title, cancel, result) { ready ->
            val sealed = ready.doFinal(token.toByteArray(Charsets.UTF_8))
            val tmp = File(activity.noBackupFilesDir, "$FILE.tmp")
            tmp.writeBytes(VaultBlob.pack(ready.iv, sealed))
            if (!tmp.renameTo(file)) {
                tmp.delete()
                throw IllegalStateException("not saved")
            }
            result.success(null)
        }
    }

    private fun read(title: String, cancel: String, result: Once) {
        val blob = if (file.exists()) VaultBlob.unpack(file.readBytes()) else null
        val key = try {
            keyStore().getKey(ALIAS, null) as? SecretKey
        } catch (e: Exception) {
            null
        }
        if (blob == null || key == null) {
            delete()
            return result.error("changed", "no key")
        }
        val cipher = try {
            cipher().apply { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(VaultBlob.TAG_BITS, blob.first)) }
        } catch (e: KeyPermanentlyInvalidatedException) {
            delete()
            return result.error("changed", "invalidated")
        } catch (e: Exception) {
            return result.error("failed", e.javaClass.simpleName)
        }
        prompt(cipher, title, cancel, result) { ready ->
            result.success(String(ready.doFinal(blob.second), Charsets.UTF_8))
        }
    }

    private fun prompt(cipher: Cipher, title: String, cancel: String, result: Once, done: (Cipher) -> Unit) {
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(answer: BiometricPrompt.AuthenticationResult) {
                val ready = answer.cryptoObject?.cipher ?: return result.error("failed", "no cipher")
                try {
                    done(ready)
                } catch (e: AEADBadTagException) {
                    delete()
                    result.error("changed", "sealed token unreadable")
                } catch (e: KeyPermanentlyInvalidatedException) {
                    delete()
                    result.error("changed", "invalidated")
                } catch (e: Exception) {
                    result.error("failed", e.javaClass.simpleName)
                }
            }

            override fun onAuthenticationError(code: Int, message: CharSequence) {
                val kind = VaultBlob.promptError(code)
                if (kind == "changed") delete()
                result.error(kind, message.toString())
            }

            // A face or finger not recognised: the system prompt stays and says so itself.
            override fun onAuthenticationFailed() = Unit
        }
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setNegativeButtonText(cancel)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .setConfirmationRequired(false)
            .build()
        activity.runOnUiThread {
            try {
                BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), callback)
                    .authenticate(info, BiometricPrompt.CryptoObject(cipher))
            } catch (e: Exception) {
                result.error("failed", e.javaClass.simpleName)
            }
        }
    }

    /** No prompt: the Keystore entry and the sealed file go. */
    fun delete() {
        try {
            keyStore().deleteEntry(ALIAS)
        } catch (_: Exception) {
        }
        file.delete()
    }

    private fun dropLegacy() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                activity.deleteSharedPreferences(LEGACY_PREFS)
            } else {
                activity.getSharedPreferences(LEGACY_PREFS, Context.MODE_PRIVATE).edit().clear().commit()
            }
        } catch (_: Exception) {
        }
    }

    /** Answers Dart once, whatever the prompt does after. */
    private class Once(private val result: MethodChannel.Result) {
        private var answered = false

        fun success(value: Any?) {
            if (answered) return
            answered = true
            result.success(value)
        }

        fun error(code: String, message: String) {
            if (answered) return
            answered = true
            result.error(code, message, null)
        }
    }
}

/** The pure parts (JVM unit tested): the sealed file's layout and the prompt's error codes. */
object VaultBlob {
    const val VERSION: Byte = 1
    const val TAG_BITS = 128

    /** [version][iv length][iv][ciphertext + tag]. */
    fun pack(iv: ByteArray, sealed: ByteArray): ByteArray {
        require(iv.isNotEmpty() && iv.size <= 255) { "iv" }
        require(sealed.isNotEmpty()) { "sealed" }
        return byteArrayOf(VERSION, iv.size.toByte()) + iv + sealed
    }

    fun unpack(blob: ByteArray): Pair<ByteArray, ByteArray>? {
        if (blob.size < 3 || blob[0] != VERSION) return null
        val n = blob[1].toInt() and 0xff
        if (n == 0 || blob.size <= 2 + n) return null
        return blob.copyOfRange(2, 2 + n) to blob.copyOfRange(2 + n, blob.size)
    }

    /**
     * BiometricPrompt error -> what the app does. lockout: stay on the screen (the token stays, as iOS -25293);
     * changed: the phone has no strong biometrics any more (the key is gone, SMS); anything else (cancel, the
     * negative button, a timeout, no hardware right now): cancelled, stay.
     */
    fun promptError(code: Int): String = when (code) {
        7, 9 -> "lockout" // ERROR_LOCKOUT, ERROR_LOCKOUT_PERMANENT
        11 -> "changed" // ERROR_NO_BIOMETRICS
        else -> "cancelled"
    }
}
