package com.movera.rider

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Fable review 2026-12-02 (A1): the sealed file's layout and the BiometricPrompt error mapping. */
class VaultBlobTest {
    @Test
    fun packThenUnpackGivesTheSameIvAndCiphertext() {
        val iv = ByteArray(12) { it.toByte() }
        val sealed = ByteArray(40) { (it * 3).toByte() }
        val (gotIv, gotSealed) = VaultBlob.unpack(VaultBlob.pack(iv, sealed))!!
        assertArrayEquals(iv, gotIv)
        assertArrayEquals(sealed, gotSealed)
    }

    @Test
    fun aDamagedOrForeignFileIsRefused() {
        assertNull(VaultBlob.unpack(ByteArray(0)))
        assertNull(VaultBlob.unpack(byteArrayOf(2, 12, 1, 2, 3)))
        assertNull(VaultBlob.unpack(byteArrayOf(1, 12, 1, 2, 3)))
        assertNull(VaultBlob.unpack(byteArrayOf(1, 0, 5)))
    }

    @Test
    fun promptErrors() {
        assertEquals("lockout", VaultBlob.promptError(7))
        assertEquals("lockout", VaultBlob.promptError(9))
        assertEquals("changed", VaultBlob.promptError(11))
        assertEquals("cancelled", VaultBlob.promptError(10))
        assertEquals("cancelled", VaultBlob.promptError(13))
        assertEquals("cancelled", VaultBlob.promptError(5))
    }
}
