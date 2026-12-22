package com.sebappz.dsnes

/**
 * The versions of Rudra no Hihou this app knows. The Japanese ROM is the base;
 * the translations are the player's own patch files, applied on the device.
 */
object RudraRom {
    enum class Language(val code: String, val label: String) {
        ES("es", "Español"), JA("ja", "日本語"),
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
        title(rom).startsWith(TITLE_AGTP) -> Language.ES  // another version of the translation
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
            val language = languageOf(out) ?: continue
            if (language !in found || RomPatch.crc32(out) == CRC_ES) found[language] = out
        }
        return found
    }

    /** The one to start: the last choice, else Spanish. */
    fun choose(available: Set<Language>, saved: String?): Language =
        sequenceOf(saved, Language.ES.code)
            .mapNotNull { code -> available.firstOrNull { it.code == code } }
            .firstOrNull() ?: Language.JA

    fun fileName(language: Language) = "Rudra no Hihou [${language.code}].sfc"
}
