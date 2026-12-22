package com.sebappz.dsnes

/**
 * The versions of Rudra no Hihou this app knows. The Japanese ROM is the base;
 * the translations are the player's own patch files, applied on the device.
 */
object RudraRom {
    enum class Language(val code: String, val label: String, /** Where its authors give the patch. */ val page: String?) {
        ES("es", "Español", "https://www.romhacking.net/translations/2207/"),
        EN("en", "English", "https://aeongenesis.net/projects/rnh"),
        JA("ja", "日本語", null),
    }

    /** Unheadered Japanese dump. */
    const val CRC_JA = 0x5D8CB7ACL

    /** The Spanish translation 1.02 on [CRC_JA]. */
    const val CRC_ES = 0xA097D8B5L

    private const val HEADER = 0xFFC0
    private const val CLASSES = 0x32EE0
    private const val LETTER_C = 0xE8.toByte()
    private const val TITLE_LENGTH = 21
    private const val TITLE_JA = "RUDORA NO HIHOU"

    /** Title of Aeon Genesis's English translation (then "V2.0" or "V2.1"), kept by the Spanish one made from it. */
    private const val TITLE_AGTP = "RUDRA AGTP"
    private const val COPIER_HEADER = 512

    fun withoutCopierHeader(rom: ByteArray): ByteArray =
        if (rom.size % 1024 == COPIER_HEADER) rom.copyOfRange(COPIER_HEADER, rom.size) else rom

    private fun title(rom: ByteArray): String =
        if (rom.size < HEADER + TITLE_LENGTH) "" else String(rom, HEADER, TITLE_LENGTH, Charsets.ISO_8859_1)

    fun isRudra(rom: ByteArray): Boolean = hasTitle(withoutCopierHeader(rom))

    private fun hasTitle(rom: ByteArray) = title(rom).let { it.startsWith(TITLE_JA) || it.startsWith(TITLE_AGTP) }

    /** How much of a file [isRudraStart] needs. */
    const val LOOK_BYTES = HEADER + TITLE_LENGTH + COPIER_HEADER

    /** Like [isRudra], from the first [LOOK_BYTES]: there the file's size does not tell of a copier header. */
    fun isRudraStart(start: ByteArray): Boolean =
        hasTitle(start) || start.size > COPIER_HEADER && hasTitle(start.copyOfRange(COPIER_HEADER, start.size))

    /** A file the player named after the game, for versions with another title inside. */
    fun isRudraName(name: String): Boolean = name.lowercase().let { "rudra" in it || "rudora" in it }

    fun isJapanese(rom: ByteArray): Boolean = RomPatch.crc32(withoutCopierHeader(rom)) == CRC_JA

    /** Language of a patched ROM, or null when it is not a translation known here. */
    fun languageOf(rom: ByteArray): Language? = when {
        RomPatch.crc32(rom) == CRC_ES -> Language.ES
        RomPatch.crc32(rom) == CRC_JA -> Language.JA
        !title(rom).startsWith(TITLE_AGTP) || rom.size < CLASSES + 1 -> null
        // The first class: Cazador or Hunter.
        else -> if (rom[CLASSES] == LETTER_C) Language.ES else Language.EN
    }

    /** What [patch] makes of [base]. Some were made for a ROM with a copier header. */
    private fun translated(base: ByteArray, patch: ByteArray): Pair<Language, ByteArray>? {
        for (header in intArrayOf(0, COPIER_HEADER)) {
            val out = try {
                RomPatch.apply(ByteArray(header) + base, patch)
            } catch (_: IllegalArgumentException) {
                continue
            }
            if (out.size <= header) continue
            val rom = out.copyOfRange(header, out.size)
            languageOf(rom)?.takeIf { it != Language.JA }?.let { return it to rom }
        }
        return null
    }

    /** Every version that [patches] give on the Japanese [rom], itself included. */
    fun versions(rom: ByteArray, patches: List<ByteArray>): Map<Language, ByteArray> {
        val base = withoutCopierHeader(rom)
        val found = sortedMapOf(Language.JA to base)
        for (patch in patches) {
            val (language, out) = translated(base, patch) ?: continue
            val other = found[language]
            if (other == null || RomPatch.crc32(out) == CRC_ES || language == Language.EN && title(out) > title(other)) found[language] = out
        }
        return found
    }

    /** The one to start: the last choice, else the language of the [device], else a translation. */
    fun choose(available: Set<Language>, saved: String?, device: String? = null): Language =
        sequenceOf(saved, device, Language.ES.code, Language.EN.code)
            .mapNotNull { code -> available.firstOrNull { it.code == code } }
            .firstOrNull() ?: Language.JA

    fun fileName(language: Language) = "Rudra no Hihou [${language.code}].sfc"
}
