package com.sebappz.dsnes

import android.content.Context
import android.util.Log

/**
 * Bridge to the native achievements module (cpp/achievements/ra_jni.cpp).
 * The native side calls the @JvmStatic methods from any thread.
 */
object RaNative {
    private const val TAG = "DSnesRa"

    init {
        System.loadLibrary("dsnes_emu")
    }

    @Volatile private var account: RaAccount? = null

    /** Set by the screen that cares (the login channel, the emulator); called on the thread the native side used. */
    @Volatile var loginListener: ((RaLoginResult) -> Unit)? = null
    @Volatile var eventListener: ((RaEvent) -> Unit)? = null

    /* The token must be dropped even when no screen listens, so the store is bound once from the application. */
    fun attach(context: Context): RaAccount =
        account ?: synchronized(this) {
            account ?: RaAccount(SecretStore(context.applicationContext)).also {
                account = it
                RaUserAgent.init(context.applicationContext)
            }
        }

    @JvmStatic external fun nativeLogin(user: String, password: String)
    @JvmStatic external fun nativeLoginWithToken(user: String, token: String)
    @JvmStatic external fun nativeLogout()
    @JvmStatic external fun nativeHttpResponse(requestId: Long, status: Int, body: ByteArray)
    @JvmStatic external fun nativeSetEnabled(enabled: Boolean)
    @JvmStatic external fun nativeUserAgentClause(): String

    @JvmStatic
    fun httpRequest(requestId: Long, url: String, postData: String?, contentType: String?) {
        RaHttpClient.async {
            /* The core waits for every request: whatever goes wrong, it must get an answer. */
            val response = try {
                RaHttpClient.fetch(url, postData, contentType)
            } catch (_: Throwable) {
                RaHttpResponse(0, ByteArray(0))
            }
            nativeHttpResponse(requestId, response.status, response.body)
        }
    }

    @JvmStatic
    fun onLoginResult(ok: Boolean, user: String?, token: String?, error: String?) {
        loginListener?.invoke(RaLoginResult(ok, user, token, error))
    }

    @JvmStatic
    fun onEvent(type: Int, title: String, description: String, points: Int, badgeUrl: String) {
        when (type) {
            RaEvent.TOKEN_INVALID -> {
                account?.clear()
                Log.i(TAG, "Token refused by the server; login forgotten")
            }
            RaEvent.UNLOCK -> BottomScreenController.achievementUnlocked()
            RaEvent.GAME_IDENTIFIED -> Log.i(TAG, "Game identified")
            RaEvent.WARNING -> Log.i(TAG, "Achievements warning")
        }
        eventListener?.invoke(RaEvent(type, title, description, points, badgeUrl))
    }
}
