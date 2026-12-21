package com.sebappz.dsnes

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Small secrets (the RetroAchievements web API key) encrypted with an
 * AES-256-GCM key that lives in the Android Keystore and never leaves it.
 * Only the ciphertext (IV + data, Base64) is written to private
 * SharedPreferences. Channel `com.sebappz.dsnes/secrets`: get{name},
 * set{name, value} (null value deletes).
 *
 * Values are never logged.
 */
class SecretStore(context: Context) {

    companion object {
        private const val TAG = "DSnesSecrets"
        private const val KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "dsnes_secrets_v1"
        private const val PREFS = "dsnes_secrets"
        private const val TRANSFORMATION = "AES/GCM/NoPadding"
        private const val IV_BYTES = 12
        private const val TAG_BITS = 128
    }

    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name") ?: return result.error("bad_args", null, null)
        when (call.method) {
            "get" -> result.success(get(name))
            "set" -> result.success(set(name, call.argument<String>("value")))
            else -> result.notImplemented()
        }
    }

    fun get(name: String): String? {
        val stored = prefs.getString(name, null) ?: return null
        return try {
            val bytes = Base64.decode(stored, Base64.NO_WRAP)
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(TAG_BITS, bytes, 0, IV_BYTES))
            String(cipher.doFinal(bytes, IV_BYTES, bytes.size - IV_BYTES), Charsets.UTF_8)
        } catch (e: Exception) {
            // Key lost (e.g. data restored on another device): forget the value.
            Log.w(TAG, "Could not decrypt '$name'; removing it (${e.javaClass.simpleName})")
            prefs.edit().remove(name).apply()
            null
        }
    }

    /** Returns true when stored (or removed). */
    fun set(name: String, value: String?): Boolean {
        if (value.isNullOrEmpty()) {
            return prefs.edit().remove(name).commit()
        }
        return try {
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, key())
            val iv = cipher.iv
            val data = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
            prefs.edit().putString(name, Base64.encodeToString(iv + data, Base64.NO_WRAP)).commit()
        } catch (e: Exception) {
            Log.e(TAG, "Could not encrypt '$name' (${e.javaClass.simpleName})")
            false
        }
    }

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (ks.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        gen.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return gen.generateKey()
    }
}
