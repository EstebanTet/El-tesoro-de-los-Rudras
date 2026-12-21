package com.sebappz.dsnes

import java.util.zip.CRC32

/** Applies IPS and BPS patches in memory. A patch that does not fit throws [IllegalArgumentException]. */
object RomPatch {
    /** Largest ROM a patch may ask for: twice the biggest SNES cartridge. */
    private const val MAX_SIZE = 16 * 1024 * 1024

    fun crc32(data: ByteArray, length: Int = data.size): Long = CRC32().apply { update(data, 0, length) }.value

    fun apply(rom: ByteArray, patch: ByteArray): ByteArray = try {
        when {
            startsWith(patch, "PATCH") -> ips(rom, patch)
            startsWith(patch, "BPS1") -> bps(rom, patch)
            else -> throw IllegalArgumentException("unknown patch format")
        }
    } catch (e: IndexOutOfBoundsException) {
        throw IllegalArgumentException("damaged patch", e)
    }

    private fun startsWith(data: ByteArray, magic: String) =
        data.size >= magic.length && magic.indices.all { data[it].toInt() == magic[it].code }

    private fun ByteArray.u8(i: Int) = this[i].toInt() and 0xFF

    private fun ips(rom: ByteArray, p: ByteArray): ByteArray {
        var out = rom.copyOf()
        var i = 5
        fun u16(at: Int) = (p.u8(at) shl 8) or p.u8(at + 1)
        while (true) {
            if (p.u8(i) == 'E'.code && p.u8(i + 1) == 'O'.code && p.u8(i + 2) == 'F'.code) return out
            val at = (p.u8(i) shl 16) or u16(i + 1)
            val size = u16(i + 3)
            i += 5
            val end = at + if (size > 0) size else u16(i)
            if (end > out.size) out = out.copyOf(end)
            if (size > 0) {
                p.copyInto(out, at, i, i + size)
                i += size
            } else {
                out.fill(p[i + 2], at, end)
                i += 3
            }
        }
    }

    private fun bps(rom: ByteArray, p: ByteArray): ByteArray {
        var i = 4
        fun number(): Int {
            var value = 0L
            var shift = 1L
            while (true) {
                val x = p.u8(i++)
                value += (x and 0x7F) * shift
                if (x and 0x80 != 0) break
                shift = shift shl 7
                value += shift
                require(value <= Int.MAX_VALUE) { "damaged patch" }
            }
            return value.toInt()
        }
        fun signed(): Int = number().let { if (it and 1 != 0) -(it shr 1) else it shr 1 }
        fun stored(at: Int) = (0..3).fold(0L) { v, k -> v or (p.u8(at + k).toLong() shl (8 * k)) }

        val end = p.size - 12
        require(end > 4 && crc32(p, p.size - 4) == stored(p.size - 4)) { "damaged patch" }
        require(number() == rom.size && crc32(rom) == stored(end)) { "patch made for another ROM" }
        val size = number()
        require(size in 1..MAX_SIZE) { "damaged patch" }
        val metadata = number()  // moves i: read it before adding
        i += metadata
        val out = ByteArray(size)
        var o = 0
        var from = 0
        var back = 0
        while (i < end) {
            val n = number()
            val length = (n shr 2) + 1
            when (n and 3) {
                0 -> rom.copyInto(out, o, o, o + length)
                1 -> { p.copyInto(out, o, i, i + length); i += length }
                2 -> { from += signed(); rom.copyInto(out, o, from, from + length); from += length }
                // Byte by byte: the source may overlap what is being written.
                else -> { back += signed(); for (k in 0 until length) out[o + k] = out[back++] }
            }
            o += length
        }
        require(o == size && crc32(out) == stored(end + 4)) { "damaged patch" }
        return out
    }
}
