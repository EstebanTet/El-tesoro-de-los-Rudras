package com.sebappz.dsnes

/** The RetroAchievements user and token kept in the [SecretStore]; the password is never stored. */
class RaAccount(private val secrets: SecretStore) {
    companion object {
        private const val TOKEN = "raToken"
        private const val USER = "raLoginUser"
    }

    val user: String? get() = secrets.get(USER)
    val token: String? get() = secrets.get(TOKEN)

    val isLoggedIn: Boolean get() = !user.isNullOrEmpty() && !token.isNullOrEmpty()

    fun save(user: String, token: String): Boolean = secrets.set(USER, user) && secrets.set(TOKEN, token)

    fun clear() {
        secrets.set(TOKEN, null)
        secrets.set(USER, null)
    }
}
