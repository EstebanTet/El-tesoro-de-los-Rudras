package com.sebappz.dsnes

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import kotlin.concurrent.thread

/**
 * Receives a ROM another app opens with VIEW and passes it to [MainActivity] in the task that
 * already runs it: CLEAR_TOP closes a game on top of it, and SINGLE_TOP gives the ROM to the
 * running instance, so a second game never stacks a second library and emulator.
 *
 * While a game runs the file is checked first, so one that is not a ROM leaves the game alone.
 * This activity stays open meanwhile: its permission to read the file ends with it.
 */
class OpenRomActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent.data
        if (intent.action != Intent.ACTION_VIEW || uri == null) {
            finish()
        } else if (!EmulatorActivity.isRunning) {
            open(uri)
        } else {
            thread {
                val isRom = OpenedFile.isRom(applicationContext, uri)
                runOnUiThread {
                    if (isFinishing || isDestroyed) return@runOnUiThread
                    // The game may have been closed during the check; the library shows the error then.
                    if (isRom || !EmulatorActivity.isRunning) {
                        open(uri)
                    } else {
                        EmulatorActivity.showNotARom()
                        finish()
                    }
                }
            }
        }
    }

    private fun open(uri: Uri) {
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_VIEW)
                .setData(uri)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_GRANT_READ_URI_PERMISSION,
                ),
        )
        finish()
    }
}
