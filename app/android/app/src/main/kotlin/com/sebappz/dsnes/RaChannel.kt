package com.sebappz.dsnes

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Channel `com.sebappz.dsnes/ra`: status, login{user, password}, logout.
 * The password goes straight to the native module and is never stored or logged.
 */
class RaChannel private constructor(context: Context) {
    companion object {
        const val NAME = "com.sebappz.dsnes/ra"

        @Volatile private var instance: RaChannel? = null

        /** One handler for the top and the bottom engine, so a login answers whoever asked. */
        fun of(context: Context): RaChannel =
            instance ?: synchronized(this) {
                instance ?: RaChannel(context.applicationContext).also { instance = it }
            }
        private const val LOGIN_TIMEOUT_MS = 30_000L
        private const val ERROR_NETWORK = "ra_error_network"
        private const val ERROR_SERVER = "ra_error_server"
        private const val ERROR_BAD_CREDENTIALS = "ra_login_bad_credentials"
        private val KNOWN_ERRORS = setOf(ERROR_NETWORK, ERROR_SERVER, ERROR_BAD_CREDENTIALS)
    }

    private val account = RaNative.attach(context)
    private val main = Handler(Looper.getMainLooper())
    private val lock = Any()
    private var pending: PendingLogin? = null

    /** One login call: answers its [MethodChannel.Result] exactly once, by result or timeout. */
    private inner class PendingLogin(val user: String, private val result: MethodChannel.Result) {
        private val done = AtomicBoolean(false)
        val timeout = Runnable { finish(false, ERROR_NETWORK) }

        fun finish(ok: Boolean, error: String?) {
            if (!done.compareAndSet(false, true)) return
            main.removeCallbacks(timeout)
            synchronized(lock) { if (pending === this) pending = null }
            result.success(mapOf("ok" to ok, "error" to error))
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> {
                val user = if (account.isLoggedIn) account.user else null
                result.success(mapOf("loggedIn" to (user != null), "user" to user))
            }
            "login" -> {
                val user = call.argument<String>("user")?.trim()
                val password = call.argument<String>("password")
                if (user.isNullOrEmpty() || password.isNullOrEmpty()) {
                    result.success(mapOf("ok" to false, "error" to ERROR_BAD_CREDENTIALS))
                } else {
                    login(user, password, result)
                }
            }
            "logout" -> {
                RaNative.nativeLogout()
                account.clear()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun login(user: String, password: String, result: MethodChannel.Result) {
        val login = PendingLogin(user, result)
        val previous = synchronized(lock) { pending.also { pending = login } }
        // A newer attempt replaces an older one, which is answered as failed.
        previous?.finish(false, ERROR_NETWORK)
        RaNative.loginListener = ::onLoginResult
        main.postDelayed(login.timeout, LOGIN_TIMEOUT_MS)
        RaNative.nativeLogin(user, password)
    }

    private fun onLoginResult(outcome: RaLoginResult) {
        val login = synchronized(lock) { pending } ?: return
        main.post {
            if (outcome.ok) {
                val token = outcome.token
                val saved = !token.isNullOrEmpty() && account.save(outcome.user ?: login.user, token)
                login.finish(saved, if (saved) null else ERROR_SERVER)
            } else {
                login.finish(false, outcome.error?.takeIf { it in KNOWN_ERRORS } ?: ERROR_SERVER)
            }
        }
    }
}
