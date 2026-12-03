package com.movera.rider

import java.security.KeyPairGenerator
import javax.crypto.Cipher
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Fable review 2026-12-02 (A1, B2): the sealed file's layout, the OAEP parameters and the prompt error mapping. */
class VaultBlobTest {
    @Test
    fun packThenUnpackGivesTheSameAliasAndSealedToken() {
        val sealed = ByteArray(256) { (it * 3).toByte() }
        val (alias, got) = VaultBlob.unpack(VaultBlob.pack("movera_bio_rsa_1", sealed))!!
        assertEquals("movera_bio_rsa_1", alias)
        assertArrayEquals(sealed, got)
    }

    @Test
    fun aDamagedOrOlderFileIsRefused() {
        assertNull(VaultBlob.unpack(ByteArray(0)))
        assertNull(VaultBlob.unpack(byteArrayOf(1, 3, 97, 98, 99, 1)))
        assertNull(VaultBlob.unpack(byteArrayOf(2, 12, 1, 2, 3)))
        assertNull(VaultBlob.unpack(byteArrayOf(2, 0, 5)))
    }

    @Test
    fun aTokenFitsOneRsaBlock() {
        assertTrue(VaultBlob.tokenOk("bt_" + "a".repeat(43)))
        assertFalse(VaultBlob.tokenOk(""))
        assertFalse(VaultBlob.tokenOk("x".repeat(191)))
    }

    @Test
    fun theSameOaepParametersOpenWhatThePublicKeySealed() {
        val pair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
        val seal = Cipher.getInstance(VaultBlob.TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, pair.public, VaultBlob.OAEP) }
        val open = Cipher.getInstance(VaultBlob.TRANSFORMATION).apply { init(Cipher.DECRYPT_MODE, pair.private, VaultBlob.OAEP) }
        assertEquals("bt_next", String(open.doFinal(seal.doFinal("bt_next".toByteArray())), Charsets.UTF_8))
    }

    @Test
    fun aStrongBoxAliasIsMarked() {
        assertTrue(VaultBlob.isStrongBox(VaultBlob.alias(strongBox = true, at = 1L)))
        assertFalse(VaultBlob.isStrongBox(VaultBlob.alias(strongBox = false, at = 1L)))
    }

    @Test
    fun promptErrors() {
        assertEquals("lockout", VaultBlob.promptError(7))
        assertEquals("lockout", VaultBlob.promptError(9))
        assertEquals("changed", VaultBlob.promptError(11))
        assertEquals("cancelled", VaultBlob.promptError(10))
        assertEquals("cancelled", VaultBlob.promptError(13))
        assertEquals("unavailable", VaultBlob.promptError(1))
        assertEquals("unavailable", VaultBlob.promptError(8))
        assertEquals("unavailable", VaultBlob.promptError(12))
    }

    @Test
    fun aLostKeyIsChangedOtherErrorsAreNot() {
        assertTrue(VaultBlob.keyGone(java.security.UnrecoverableKeyException("x")))
        // Fable round 4: a plain InvalidKeyException (e.g. a StrongBox that cannot run the cipher) is not "gone".
        assertFalse(VaultBlob.keyGone(java.security.InvalidKeyException("x")))
        assertTrue(VaultBlob.keyGone(VaultBlob.NoKeyException()))
        assertFalse(VaultBlob.keyGone(IllegalStateException("x")))
    }
}
