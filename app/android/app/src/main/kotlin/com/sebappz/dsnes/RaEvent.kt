package com.sebappz.dsnes

/** An event from the native achievements module; [type] is one of the constants below. */
data class RaEvent(
    val type: Int,
    val title: String,
    val description: String,
    val points: Int,
    val badgeUrl: String,
) {
    companion object {
        const val UNLOCK = 1
        const val GAME_IDENTIFIED = 2
        const val WARNING = 3
        const val TOKEN_INVALID = 4

        /* Warning codes (the description of a WARNING): also translation keys. */
        const val WARN_OFFLINE = "ra_warn_offline"
        const val WARN_ROM = "ra_warn_rom"
        const val WARN_SERVER = "ra_warn_server"
    }
}
