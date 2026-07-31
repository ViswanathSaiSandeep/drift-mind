package com.driftmind.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.driftmind.app/usage_stats"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val helper = UsageStatsHelper(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(helper.hasPermission())
                "openSettings" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(null)
                }
                "hasOverlayPermission" -> result.success(helper.hasOverlayPermission())
                "openOverlaySettings" -> {
                    helper.openOverlaySettings()
                    result.success(null)
                }
                "openOemPermissions" -> {
                    helper.openOemPermissions()
                    result.success(null)
                }
                "hasFullScreenIntentPermission" -> {
                    if (Build.VERSION.SDK_INT >= 34) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        result.success(nm.canUseFullScreenIntent())
                    } else {
                        result.success(true) // Always granted before API 34
                    }
                }
                "openFullScreenIntentSettings" -> {
                    if (Build.VERSION.SDK_INT >= 34) {
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                data = Uri.parse("package:$packageName")
                            }
                            startActivity(intent)
                        } catch (e: Exception) {
                            // Fallback to app notification settings
                            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            }
                            startActivity(intent)
                        }
                    }
                    result.success(null)
                }
                "hasAccessibilityPermission" -> {
                    val isRunning = AppLockAccessibilityService.isServiceRunning
                    result.success(isRunning)
                }
                "openAccessibilitySettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "Error opening accessibility settings: ${e.message}")
                    }
                    result.success(null)
                }
                "startLockService" -> {
                    val intent = Intent(this, AppLockService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(true)
                }
                "stopLockService" -> {
                    val intent = Intent(this, AppLockService::class.java)
                    stopService(intent)
                    result.success(true)
                }
                "isLockServiceRunning" -> result.success(AppLockService.isServiceRunning(this))
                "syncAppLimits" -> {
                    val limitsJson = call.argument<String>("limitsJson") ?: "[]"
                    val prefs = getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
                    prefs.edit().putString("limits_json", limitsJson).apply()
                    result.success(true)
                }
                "setSecurityPin" -> {
                    val pin = call.argument<String>("pin") ?: "0000"
                    val prefs = getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
                    prefs.edit().putString("security_pin", pin).apply()
                    result.success(true)
                }
                "getSecurityPin" -> {
                    val prefs = getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
                    result.success(prefs.getString("security_pin", "0000"))
                }
                "getTotalScreenTime" -> {
                    val cal = java.util.Calendar.getInstance()
                    cal.set(java.util.Calendar.HOUR_OF_DAY, 0)
                    cal.set(java.util.Calendar.MINUTE, 0)
                    cal.set(java.util.Calendar.SECOND, 0)
                    cal.set(java.util.Calendar.MILLISECOND, 0)
                    val todayStart = cal.timeInMillis
                    val startTime = call.argument<Long>("startTime") ?: todayStart
                    val endTime = call.argument<Long>("endTime") ?: System.currentTimeMillis()
                    result.success(helper.getTotalScreenTime(startTime, endTime))
                }
                "getDailyUsageStats" -> result.success(helper.getDailyUsageStats())
                "getWeeklyUsage" -> result.success(helper.getWeeklyUsage())
                "getAppActivity" -> result.success(helper.getAppActivity(call.argument<String>("packageName") ?: ""))
                "getAppIcon" -> result.success(helper.getAppIcon(call.argument<String>("packageName") ?: ""))
                "getUnlockCount" -> result.success(helper.getUnlockCount())
                "getSleepStats" -> result.success(helper.getSleepStats())
                "getFocusStats" -> result.success(helper.getFocusStats())
                else -> result.notImplemented()
            }
        }
    }
}
