package com.sebappz.dsnes

/** Outcome of a RetroAchievements login; [error] is a translation key when [ok] is false. */
data class RaLoginResult(
    val ok: Boolean,
    val user: String?,
    val token: String?,
    val error: String?,
)
