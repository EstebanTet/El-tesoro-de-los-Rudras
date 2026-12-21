package com.sebappz.dsnes

/**
 * The versions of Rudra no Hihou this app knows. The Japanese ROM is the base;
 * the translations are the player's own patch files, applied on the device.
 */
object RudraRom {
    enum class Language(val code: String, val label: String) {
        ES("es", "Español"), EN("en", "English"), JA("ja", "日本語"),
    }

    /** Unheadered Japanese dump. */
    const val CRC_JA = 0x5D8CB7ACL

    /** The Spanish translation 1.02 on [CRC_JA]. */
    const val CRC_ES = 0xA097D8B5L

    private const val HEADER = 0xFFC0
    private const val TITLE_LENGTH = 21
    private const val TITLE_JA = "RUDORA NO HIHOU"

    /** Title of Aeon Genesis's English translation, kept by the Spanish one made from it. */
    private const val TITLE_AGTP = "RUDRA AGTP"
    private const val COPIER_HEADER = 512

    fun withoutCopierHeader(rom: ByteArray): ByteArray =
        if (rom.size % 1024 == COPIER_HEADER) rom.copyOfRange(COPIER_HEADER, rom.size) else rom

    private fun title(rom: ByteArray): String =
        if (rom.size < HEADER + TITLE_LENGTH) "" else String(rom, HEADER, TITLE_LENGTH, Charsets.ISO_8859_1)

    fun isRudra(rom: ByteArray): Boolean = title(withoutCopierHeader(rom)).let {
        it.startsWith(TITLE_JA) || it.startsWith(TITLE_AGTP)
    }

    fun isJapanese(rom: ByteArray): Boolean = RomPatch.crc32(withoutCopierHeader(rom)) == CRC_JA

    /** Language of a patched ROM, or null when it is not a translation known here. */
    fun languageOf(rom: ByteArray): Language? = when {
        RomPatch.crc32(rom) == CRC_ES -> Language.ES
        RomPatch.crc32(rom) == CRC_JA -> Language.JA
        title(rom).startsWith(TITLE_AGTP) -> Language.EN
        else -> null
    }

    /** Every version that [patches] give on the Japanese [rom], itself included. */
    fun versions(rom: ByteArray, patches: List<ByteArray>): Map<Language, ByteArray> {
        val base = withoutCopierHeader(rom)
        val found = sortedMapOf(Language.JA to base)
        for (patch in patches) {
            val out = try {
                RomPatch.apply(base, patch)
            } catch (_: IllegalArgumentException) {
                continue
            }
            languageOf(out)?.let { found.putIfAbsent(it, out) }
        }
        return found
    }

    /** The one to start: the last choice, else the device's language, else English. */
    fun choose(available: Set<Language>, saved: String?, device: String): Language =
        sequenceOf(saved, device, Language.EN.code)
            .mapNotNull { code -> available.firstOrNull { it.code == code } }
            .firstOrNull() ?: Language.JA

    fun fileName(language: Language) = "Rudra no Hihou [${language.code}].sfc"
}
