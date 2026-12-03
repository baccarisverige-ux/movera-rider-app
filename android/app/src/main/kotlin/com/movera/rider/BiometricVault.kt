package com.movera.rider

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.AtomicFile
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.PublicKey
import java.security.UnrecoverableKeyException
import java.security.spec.MGF1ParameterSpec
import java.security.spec.X509EncodedKeySpec
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.BadPaddingException
import javax.crypto.Cipher
import javax.crypto.spec.OAEPParameterSpec
import javax.crypto.spec.PSource

/**
 * Fable review 2026-12-02 (A1, A3), round 2 (B2) and round 3 (contract.json#biometricSignIn.apps.storage): the Face ID /
 * fingerprint token on Android, behind the app's own Keystore RSA key pair.
 *
 * - The PRIVATE key decrypts only (no encrypt purpose), needs strong biometrics for EVERY use (timeout 0), is
 *   invalidated by a new enrolment and sits in StrongBox when the phone has it (else the TEE). Opening the token
 *   decrypts with it through a BiometricPrompt with a CryptoObject: exactly one scan per sign-in, nothing cached.
 * - Sealing uses the PUBLIC key outside the Keystore and never asks ('write' after a sign-in). At enrol ('enrol') a NEW
 *   key pair is made, the token sealed and the file replaced atomically (AtomicFile, fsync), and only THEN do the other
 *   keys go.
 * - 'confirm': the system prompt with strong biometrics only (no crypto), the scan at enrol time.
 * - Deleting (sign-out, switch off, a refusal) is a Keystore deleteEntry and a file delete, with no prompt.
 * - Keystore work runs off the main thread; Dart is answered on the main thread, exactly once. A prompt is refused at
 *   once when the activity is not resumed or another prompt is showing, and gives up after PROMPT_TIMEOUT_MS.
 */
class BiometricVault(private val activity: FragmentActivity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "movera/biometric_vault"
        const val FILE = "movera_bio_token.bin"
        const val PREFIX = "movera_bio_"
        const val PROMPT_TIMEOUT_MS = 60_000L

        /** The flutter_secure_storage namespace of the old token (dropped once; no live users yet). */
        const val LEGACY_PREFS = "movera_bio"

        /** This app's own small prefs: whether StrongBox failed here (then the TEE). */
        const val VAULT_PREFS = "movera_bio_vault"
        const val NO_STRONGBOX = "noStrongBox"

        fun register(engine: FlutterEngine, activity: FragmentActivity) {
            MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler(BiometricVault(activity))
        }
    }

    private val file: AtomicFile get() = AtomicFile(File(activity.noBackupFilesDir, FILE))
    private val main = Handler(Looper.getMainLooper())
    private val work: ExecutorService = Executors.newSingleThreadExecutor()
    private val promptShowing = AtomicBoolean(false)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val once = Once(result, main)
        val title = call.argument<String>("title") ?: ""
        val cancel = call.argument<String>("cancel") ?: "Cancel"
        val token = call.argument<String>("token") ?: ""
        when (call.method) {
            "enrol" -> work.execute { enrol(token, once) }
            "write" -> work.execute { write(token, once) }
            "read" -> work.execute { read(title, cancel, once) }
            "confirm" -> confirm(title, cancel, once)
            "delete" -> work.execute {
                deleteAll()
                once.success(null)
            }
            "dropLegacy" -> work.execute {
                dropLegacy()
                once.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun newKeyPair(alias: String, strongBox: Boolean) {
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_DECRYPT)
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

    /**
     * A new key pair under a fresh alias; StrongBox first (unless this phone's StrongBox already failed a sign-in), the
     * TEE when StrongBox refuses the key. No probe cipher is made (Fable round 4: a Keystore operation cannot be closed;
     * a StrongBox key whose cipher will not start is found at sign-in, see [read]).
     */
    private fun createKeyPair(): String {
        val strongBox = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            activity.packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE) &&
            !prefs().getBoolean(NO_STRONGBOX, false)
        if (strongBox) {
            val alias = VaultBlob.alias(strongBox = true, at = System.currentTimeMillis())
            try {
                newKeyPair(alias, true)
                return alias
            } catch (e: Exception) {
                deleteKey(alias)
            }
        }
        val alias = VaultBlob.alias(strongBox = false, at = System.currentTimeMillis())
        newKeyPair(alias, false)
        return alias
    }

    private fun prefs() = activity.getSharedPreferences(VAULT_PREFS, Context.MODE_PRIVATE)

    private fun publicKey(alias: String): PublicKey? {
        val cert = keyStore().getCertificate(alias) ?: return null
        // Outside the Keystore provider: the public key needs no authentication.
        return KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(cert.publicKey.encoded))
    }

    private fun seal(alias: String, token: String): ByteArray {
        val key = publicKey(alias) ?: throw VaultBlob.NoKeyException()
        val cipher = Cipher.getInstance(VaultBlob.TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key, VaultBlob.OAEP)
        return VaultBlob.pack(alias, cipher.doFinal(token.toByteArray(Charsets.UTF_8)))
    }

    private fun decryptCipher(alias: String): Cipher {
        val key = keyStore().getKey(alias, null) as? PrivateKey ?: throw VaultBlob.NoKeyException()
        return Cipher.getInstance(VaultBlob.TRANSFORMATION).apply { init(Cipher.DECRYPT_MODE, key, VaultBlob.OAEP) }
    }

    /** The sealed file goes in place atomically, synced to disk; nothing is deleted before it is. */
    private fun replaceFile(blob: ByteArray) {
        val target = file
        val out = target.startWrite()
        try {
            out.write(blob)
            target.finishWrite(out)
        } catch (e: Exception) {
            target.failWrite(out)
            throw e
        }
    }

    private fun readBlob(): Pair<String, ByteArray>? = try {
        VaultBlob.unpack(file.readFully())
    } catch (e: Exception) {
        null
    }

    /** At enrol: a new key pair, the token sealed with it, then every other key of ours goes. No prompt here. */
    private fun enrol(token: String, result: Once) {
        if (!VaultBlob.tokenOk(token)) {
            result.error("failed", "bad token")
            return
        }
        var alias: String? = null
        try {
            alias = createKeyPair()
            replaceFile(seal(alias, token))
        } catch (e: Exception) {
            if (alias != null) deleteKey(alias)
            result.error("failed", e.javaClass.simpleName)
            return
        }
        deleteOtherKeys(alias)
        result.success(null)
    }

    /** The next token after a sign-in: sealed with the current public key, no prompt. */
    private fun write(token: String, result: Once) {
        if (!VaultBlob.tokenOk(token)) {
            result.error("failed", "bad token")
            return
        }
        val alias = readBlob()?.first
        if (alias == null) {
            deleteAll()
            result.error("changed", "no key")
            return
        }
        try {
            replaceFile(seal(alias, token))
            result.success(null)
        } catch (e: Exception) {
            if (VaultBlob.keyGone(e)) {
                deleteAll()
                result.error("changed", e.javaClass.simpleName)
            } else {
                result.error("failed", e.javaClass.simpleName)
            }
        }
    }

    /**
     * One scan: the private key opens the sealed token through the prompt's CryptoObject. The cipher is made only after
     * the activity is known to be resumed and no other prompt shows (Fable round 4).
     */
    private fun read(title: String, cancel: String, result: Once) {
        val blob = readBlob()
        if (blob == null) {
            deleteAll()
            result.error("changed", "no sealed token")
            return
        }
        prompt(title, cancel, result, makeCrypto = {
            try {
                BiometricPrompt.CryptoObject(decryptCipher(blob.first))
            } catch (e: Exception) {
                when {
                    VaultBlob.keyGone(e) -> {
                        deleteAll()
                        result.error("changed", e.javaClass.simpleName)
                    }
                    VaultBlob.isStrongBox(blob.first) -> {
                        // This phone's StrongBox cannot run the cipher: the key goes, the next enrol uses the TEE.
                        prefs().edit().putBoolean(NO_STRONGBOX, true).apply()
                        deleteAll()
                        result.error("changed", "strongbox " + e.javaClass.simpleName)
                    }
                    else -> result.error("failed", e.javaClass.simpleName)
                }
                null
            }
        }) { answer ->
            val ready = answer.cryptoObject?.cipher ?: throw IllegalStateException("no cipher")
            // The decrypt itself runs off the main thread.
            work.execute {
                try {
                    result.success(String(ready.doFinal(blob.second), Charsets.UTF_8))
                } catch (e: Exception) {
                    if (e is BadPaddingException || VaultBlob.keyGone(e)) {
                        deleteAll()
                        result.error("changed", e.javaClass.simpleName)
                    } else {
                        result.error("failed", e.javaClass.simpleName)
                    }
                }
            }
        }
    }

    /** The scan at enrol time: strong biometrics only, no crypto. */
    private fun confirm(title: String, cancel: String, result: Once) {
        prompt(title, cancel, result, makeCrypto = null) { result.success(true) }
    }

    /**
     * [makeCrypto] runs on the worker AFTER the resumed / one-prompt check; null from it means it already answered.
     * Without [makeCrypto] the prompt has no CryptoObject (the enrol scan).
     */
    private fun prompt(title: String, cancel: String, result: Once, makeCrypto: (() -> BiometricPrompt.CryptoObject?)?, done: (BiometricPrompt.AuthenticationResult) -> Unit) {
        main.post {
            // Fail fast: a prompt needs a resumed activity, and only one shows at a time.
            if (!activity.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) {
                result.error("cancelled", "not resumed")
                return@post
            }
            if (!promptShowing.compareAndSet(false, true)) {
                result.error("cancelled", "a prompt is already showing")
                return@post
            }
            if (makeCrypto == null) {
                show(null, title, cancel, result, done)
                return@post
            }
            work.execute {
                val crypto = makeCrypto()
                if (crypto == null) {
                    promptShowing.set(false)
                    return@execute
                }
                main.post { show(crypto, title, cancel, result, done) }
            }
        }
    }

    private fun show(crypto: BiometricPrompt.CryptoObject?, title: String, cancel: String, result: Once, done: (BiometricPrompt.AuthenticationResult) -> Unit) {
        run {
            var biometricPrompt: BiometricPrompt? = null
            val timeout = Runnable {
                // A prompt that never calls back (an activity restored from saved state) must not leave Dart waiting.
                promptShowing.set(false)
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
                    promptShowing.set(false)
                    try {
                        done(answer)
                    } catch (e: Exception) {
                        result.error("failed", e.javaClass.simpleName)
                    }
                }

                override fun onAuthenticationError(code: Int, message: CharSequence) {
                    main.removeCallbacks(timeout)
                    promptShowing.set(false)
                    val kind = VaultBlob.promptError(code)
                    if (kind == "changed") work.execute { deleteAll() }
                    result.error(kind, message.toString())
                }

                // A face or finger not recognised: the system prompt stays and says so itself.
                override fun onAuthenticationFailed() = Unit
            }
            try {
                val info = BiometricPrompt.PromptInfo.Builder()
                    .setTitle(title.ifEmpty { " " })
                    .setNegativeButtonText(cancel.ifEmpty { "Cancel" })
                    .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                    .setConfirmationRequired(false)
                    .build()
                val shown = BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), callback)
                biometricPrompt = shown
                main.postDelayed(timeout, PROMPT_TIMEOUT_MS)
                if (crypto == null) shown.authenticate(info) else shown.authenticate(info, crypto)
            } catch (e: Exception) {
                main.removeCallbacks(timeout)
                promptShowing.set(false)
                result.error("unavailable", e.javaClass.simpleName)
            }
        }
    }

    private fun deleteKey(alias: String) {
        try {
            keyStore().deleteEntry(alias)
        } catch (_: Exception) {
        }
    }

    /** Orphans (a crashed enrol, an older key): every key of ours but [keep]. */
    private fun deleteOtherKeys(keep: String) {
        try {
            val store = keyStore()
            for (alias in store.aliases().toList()) if (alias.startsWith(PREFIX) && alias != keep) store.deleteEntry(alias)
        } catch (_: Exception) {
        }
    }

    /** No prompt: every key of ours and the sealed file go. */
    fun deleteAll() {
        try {
            val store = keyStore()
            for (alias in store.aliases().toList()) if (alias.startsWith(PREFIX)) store.deleteEntry(alias)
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

    /** Answers Dart once, on the main thread, whatever the prompt, the worker or the timeout do after. */
    private class Once(private val result: MethodChannel.Result, private val main: Handler) {
        private val answered = AtomicBoolean(false)

        fun success(value: Any?): Boolean {
            if (!answered.compareAndSet(false, true)) return false
            main.post { result.success(value) }
            return true
        }

        fun error(code: String, message: String): Boolean {
            if (!answered.compareAndSet(false, true)) return false
            main.post { result.error(code, message, null) }
            return true
        }
    }
}

/** The pure parts (JVM unit tested): the sealed file's layout, the token check and the error mapping. */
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

    /** Our key is not in the Keystore (deleted, or never made on this install). */
    class NoKeyException : Exception("no key")

    /**
     * The key is gone or unusable for good: the token goes and the person signs in by SMS. Fable round 4: only these;
     * any other InvalidKeyException (e.g. a StrongBox that will not run the cipher) is not "gone".
     */
    fun keyGone(e: Exception): Boolean =
        e is KeyPermanentlyInvalidatedException || e is UnrecoverableKeyException || e is NoKeyException

    /** "movera_bio_sb_<time>" in StrongBox, "movera_bio_tee_<time>" in the TEE. */
    fun alias(strongBox: Boolean, at: Long): String = "movera_bio_" + (if (strongBox) "sb_" else "tee_") + at

    fun isStrongBox(alias: String): Boolean = alias.startsWith("movera_bio_sb_")

    /**
     * BiometricPrompt error -> what the app does. lockout: stay, the app says it is locked; unavailable (hardware not
     * there or busy, a vendor error): stay, the app says it does not work right now; changed: no strong biometrics any
     * more (the key is gone, SMS); anything else (cancel, the negative button, a timeout): cancelled, stay.
     */
    fun promptError(code: Int): String = when (code) {
        7, 9 -> "lockout" // ERROR_LOCKOUT, ERROR_LOCKOUT_PERMANENT
        11 -> "changed" // ERROR_NO_BIOMETRICS
        1, 8, 12, 15 -> "unavailable" // HW_UNAVAILABLE, VENDOR, HW_NOT_PRESENT, SECURITY_UPDATE_REQUIRED
        else -> "cancelled"
    }
}
