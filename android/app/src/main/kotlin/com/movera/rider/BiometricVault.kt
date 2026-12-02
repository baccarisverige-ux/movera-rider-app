package com.movera.rider

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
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
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.PublicKey
import java.security.spec.MGF1ParameterSpec
import java.security.spec.X509EncodedKeySpec
import javax.crypto.BadPaddingException
import javax.crypto.Cipher
import javax.crypto.spec.OAEPParameterSpec
import javax.crypto.spec.PSource

/**
 * Fable review 2026-12-02 (A1, A3) and round 2 (B2; contract.json#biometricSignIn.apps.storage): the Face ID /
 * fingerprint token on Android, behind the app's own Keystore RSA key pair.
 *
 * - The PRIVATE key needs strong biometrics for EVERY use (timeout 0), is invalidated by a new enrolment and sits in
 *   StrongBox when the phone has it (else the TEE). Opening the token decrypts with it through a BiometricPrompt with a
 *   CryptoObject: exactly one scan per sign-in, nothing cached.
 * - Sealing uses the PUBLIC key and never asks: the next token after a sign-in is sealed with no prompt ('write');
 *   at enrol a NEW key pair is made, the token is sealed with it and written atomically, and only THEN is the old key
 *   deleted ('enrol').
 * - Deleting (sign-out, switch off, a refusal) is a Keystore deleteEntry and a file delete, with no prompt.
 * - A prompt that never answers (an activity restored from saved state) gives up after PROMPT_TIMEOUT_MS.
 */
class BiometricVault(private val activity: FragmentActivity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "movera/biometric_vault"
        const val FILE = "movera_bio_token.bin"
        const val PROMPT_TIMEOUT_MS = 60_000L

        /** The flutter_secure_storage namespace of the old token (dropped once; no live users yet). */
        const val LEGACY_PREFS = "movera_bio"

        fun register(engine: FlutterEngine, activity: FragmentActivity) {
            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(BiometricVault(activity))
        }
    }

    private val file: File get() = File(activity.noBackupFilesDir, FILE)
    private val main = Handler(Looper.getMainLooper())

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val once = Once(result)
        when (call.method) {
            "enrol" -> enrol(call.argument<String>("token") ?: "", once)
            "write" -> write(call.argument<String>("token") ?: "", once)
            "read" -> read(call.argument<String>("title") ?: "", call.argument<String>("cancel") ?: "Cancel", once)
            "delete" -> {
                deleteAll()
                once.success(null)
            }
            "dropLegacy" -> {
                dropLegacy()
                once.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun newKeyPair(alias: String, strongBox: Boolean) {
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(2048)
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_RSA_OAEP)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // Timeout 0: every use of the private key needs its own strong biometric scan.
            spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        } else {
            @Suppress("DEPRECATION")
            spec.setUserAuthenticationValidityDurationSeconds(-1)
        }
        if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) spec.setIsStrongBoxBacked(true)
        val generator = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_RSA, "AndroidKeyStore")
        generator.initialize(spec.build())
        generator.generateKeyPair()
    }

    /** A new key pair under a fresh alias; StrongBox first, the TEE when StrongBox refuses the key or its cipher. */
    private fun createKeyPair(): String {
        val alias = "movera_bio_rsa_" + System.currentTimeMillis()
        val strongBox = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            activity.packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE)
        if (strongBox) {
            try {
                newKeyPair(alias, true)
                decryptCipher(alias) // a StrongBox that cannot run this cipher fails here
                return alias
            } catch (e: Exception) {
                deleteKey(alias)
            }
        }
        newKeyPair(alias, false)
        return alias
    }

    private fun publicKey(alias: String): PublicKey? {
        val cert = keyStore().getCertificate(alias) ?: return null
        // Outside the Keystore provider: the public key needs no authentication.
        return KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(cert.publicKey.encoded))
    }

    private fun seal(alias: String, token: String): ByteArray {
        val key = publicKey(alias) ?: throw KeyPermanentlyInvalidatedException("no key")
        val cipher = Cipher.getInstance(VaultBlob.TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key, VaultBlob.OAEP)
        return VaultBlob.pack(alias, cipher.doFinal(token.toByteArray(Charsets.UTF_8)))
    }

    private fun decryptCipher(alias: String): Cipher {
        val key = keyStore().getKey(alias, null) as? PrivateKey ?: throw KeyPermanentlyInvalidatedException("no key")
        return Cipher.getInstance(VaultBlob.TRANSFORMATION).apply { init(Cipher.DECRYPT_MODE, key, VaultBlob.OAEP) }
    }

    /** The sealed file goes in place atomically; nothing is deleted before it is. */
    private fun replaceFile(blob: ByteArray) {
        val tmp = File(activity.noBackupFilesDir, "$FILE.tmp")
        tmp.writeBytes(blob)
        if (!tmp.renameTo(file)) {
            tmp.delete()
            throw IllegalStateException("not saved")
        }
    }

    private fun currentAlias(): String? = if (file.exists()) VaultBlob.unpack(file.readBytes())?.first else null

    /** At enrol: a new key pair, the token sealed with it, then the old key goes. No prompt (the app asked before). */
    private fun enrol(token: String, result: Once) {
        if (!VaultBlob.tokenOk(token)) {
            result.error("failed", "bad token")
            return
        }
        val old = currentAlias()
        var alias: String? = null
        try {
            alias = createKeyPair()
            replaceFile(seal(alias, token))
        } catch (e: Exception) {
            if (alias != null) deleteKey(alias)
            result.error("failed", e.javaClass.simpleName)
            return
        }
        if (old != null && old != alias) deleteKey(old)
        result.success(null)
    }

    /** The next token after a sign-in: sealed with the current public key, no prompt. */
    private fun write(token: String, result: Once) {
        if (!VaultBlob.tokenOk(token)) {
            result.error("failed", "bad token")
            return
        }
        val alias = currentAlias() ?: run {
            result.error("changed", "no key")
            return
        }
        try {
            replaceFile(seal(alias, token))
            result.success(null)
        } catch (e: KeyPermanentlyInvalidatedException) {
            result.error("changed", "invalidated")
        } catch (e: Exception) {
            result.error("failed", e.javaClass.simpleName)
        }
    }

    /** One scan: the private key opens the sealed token through the prompt's CryptoObject. */
    private fun read(title: String, cancel: String, result: Once) {
        val blob = if (file.exists()) VaultBlob.unpack(file.readBytes()) else null
        if (blob == null) {
            deleteAll()
            result.error("changed", "no sealed token")
            return
        }
        val cipher = try {
            decryptCipher(blob.first)
        } catch (e: KeyPermanentlyInvalidatedException) {
            deleteAll()
            result.error("changed", "invalidated")
            return
        } catch (e: Exception) {
            result.error("failed", e.javaClass.simpleName)
            return
        }
        prompt(cipher, title, cancel, result) { ready ->
            result.success(String(ready.doFinal(blob.second), Charsets.UTF_8))
        }
    }

    private fun prompt(cipher: Cipher, title: String, cancel: String, result: Once, done: (Cipher) -> Unit) {
        var biometricPrompt: BiometricPrompt? = null
        // A prompt that never calls back (an activity restored from saved state) must not leave Dart waiting.
        val timeout = Runnable {
            if (result.error("cancelled", "timeout")) {
                try {
                    biometricPrompt?.cancelAuthentication()
                } catch (_: Exception) {
                }
            }
        }
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(answer: BiometricPrompt.AuthenticationResult) {
                main.removeCallbacks(timeout)
                val ready = answer.cryptoObject?.cipher ?: run {
                    result.error("failed", "no cipher")
                    return
                }
                try {
                    done(ready)
                } catch (e: BadPaddingException) {
                    deleteAll()
                    result.error("changed", "sealed token unreadable")
                } catch (e: KeyPermanentlyInvalidatedException) {
                    deleteAll()
                    result.error("changed", "invalidated")
                } catch (e: Exception) {
                    result.error("failed", e.javaClass.simpleName)
                }
            }

            override fun onAuthenticationError(code: Int, message: CharSequence) {
                main.removeCallbacks(timeout)
                val kind = VaultBlob.promptError(code)
                if (kind == "changed") deleteAll()
                result.error(kind, message.toString())
            }

            // A face or finger not recognised: the system prompt stays and says so itself.
            override fun onAuthenticationFailed() = Unit
        }
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title.ifEmpty { " " })
            .setNegativeButtonText(cancel)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .setConfirmationRequired(false)
            .build()
        main.post {
            try {
                biometricPrompt = BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), callback)
                main.postDelayed(timeout, PROMPT_TIMEOUT_MS)
                biometricPrompt?.authenticate(info, BiometricPrompt.CryptoObject(cipher))
            } catch (e: Exception) {
                main.removeCallbacks(timeout)
                result.error("failed", e.javaClass.simpleName)
            }
        }
    }

    private fun deleteKey(alias: String) {
        try {
            keyStore().deleteEntry(alias)
        } catch (_: Exception) {
        }
    }

    /** No prompt: every key of ours and the sealed file go. */
    fun deleteAll() {
        try {
            val store = keyStore()
            for (alias in store.aliases().toList()) if (alias.startsWith("movera_bio_")) store.deleteEntry(alias)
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
        deleteKey("movera_bio_key_v2") // the round-1 AES key, if a test build made one
    }

    /** Answers Dart once, whatever the prompt or the timeout do after. */
    private class Once(private val result: MethodChannel.Result) {
        private var answered = false

        @Synchronized
        fun success(value: Any?): Boolean {
            if (answered) return false
            answered = true
            result.success(value)
            return true
        }

        @Synchronized
        fun error(code: String, message: String): Boolean {
            if (answered) return false
            answered = true
            result.error(code, message, null)
            return true
        }
    }
}

/** The pure parts (JVM unit tested): the sealed file's layout, the token check and the prompt's error codes. */
object VaultBlob {
    const val VERSION: Byte = 2
    const val TRANSFORMATION = "RSA/ECB/OAEPWithSHA-256AndMGF1Padding"

    /** The Keystore runs OAEP with SHA-256 and MGF1-SHA-1: the public side must say so too. */
    val OAEP = OAEPParameterSpec("SHA-256", "MGF1", MGF1ParameterSpec.SHA1, PSource.PSpecified.DEFAULT)

    /** RSA-2048 with OAEP SHA-256 seals at most 190 bytes; a token is about 46. */
    fun tokenOk(token: String): Boolean = token.isNotEmpty() && token.toByteArray(Charsets.UTF_8).size <= 190

    /** [version][alias length][alias][sealed]. */
    fun pack(alias: String, sealed: ByteArray): ByteArray {
        val name = alias.toByteArray(Charsets.UTF_8)
        require(name.isNotEmpty() && name.size <= 255) { "alias" }
        require(sealed.isNotEmpty()) { "sealed" }
        return byteArrayOf(VERSION, name.size.toByte()) + name + sealed
    }

    fun unpack(blob: ByteArray): Pair<String, ByteArray>? {
        if (blob.size < 3 || blob[0] != VERSION) return null
        val n = blob[1].toInt() and 0xff
        if (n == 0 || blob.size <= 2 + n) return null
        return String(blob.copyOfRange(2, 2 + n), Charsets.UTF_8) to blob.copyOfRange(2 + n, blob.size)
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
