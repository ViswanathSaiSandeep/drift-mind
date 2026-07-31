package com.driftmind.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/**
 * Restarts AppLockService after device reboot so that screen time limits
 * persist across reboots. Handles BOOT_COMPLETED and OEM-specific quickboot intents.
 */
class BootReceiver : BroadcastReceiver() {

    private val TAG = "BootReceiver"

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == "android.intent.action.QUICKBOOT_POWERON" ||
            action == "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            Log.d(TAG, "Boot completed, checking if AppLockService should restart")

            // Only restart if there are configured limits
            val prefs = context.getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
            val limitsJson = prefs.getString("limits_json", "[]") ?: "[]"

            if (limitsJson != "[]" && limitsJson.isNotEmpty()) {
                try {
                    val serviceIntent = Intent(context, AppLockService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(serviceIntent)
                    } else {
                        context.startService(serviceIntent)
                    }
                    Log.d(TAG, "AppLockService restarted after boot")
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to restart AppLockService after boot: ${e.message}")
                }
            } else {
                Log.d(TAG, "No app limits configured, skipping service restart")
            }
        }
    }
}
