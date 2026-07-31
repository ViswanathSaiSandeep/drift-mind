package com.driftmind.app

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Base64
import java.io.ByteArrayOutputStream
import java.util.*

class UsageStatsHelper(private val context: Context) {

    fun hasPermission(): Boolean {
        val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as android.app.AppOpsManager
        val mode = appOps.checkOpNoThrow(
            android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
            android.os.Process.myUid(),
            context.packageName
        )
        return mode == android.app.AppOpsManager.MODE_ALLOWED
    }

    fun hasOverlayPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(context)
        } else {
            true
        }
    }

    fun openOverlaySettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:${context.packageName}")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
            } catch (e1: Exception) {
                try {
                    val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(intent)
                } catch (e2: Exception) {
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:${context.packageName}")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(intent)
                    } catch (e3: Exception) {
                        android.util.Log.e("UsageStatsHelper", "Could not open overlay settings: ${e3.message}")
                    }
                }
            }
        }
    }

    fun openOemPermissions() {
        try {
            val intent = Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                setClassName("com.miui.securitycenter", "com.miui.permcenter.permissions.PermissionsEditorActivity")
                putExtra("extra_pkgname", context.packageName)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        } catch (e: Exception) {
            try {
                val intent = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${context.packageName}")
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
            } catch (e2: Exception) {
                android.util.Log.e("UsageStatsHelper", "Error opening OEM permissions: ${e2.message}")
            }
        }
    }

    fun getTodayUsageForPackage(targetPackage: String): Long {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val calendar = Calendar.getInstance()
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        calendar.set(Calendar.SECOND, 0)
        calendar.set(Calendar.MILLISECOND, 0)
        val startTime = calendar.timeInMillis
        val endTime = System.currentTimeMillis()

        return try {
            val aggregatedStats = usageStatsManager.queryAndAggregateUsageStats(startTime, endTime)
            val usageStats = aggregatedStats[targetPackage]
            usageStats?.totalTimeInForeground ?: 0L
        } catch (e: Exception) {
            android.util.Log.e("UsageStatsHelper", "Error getting today usage: ${e.message}")
            0L
        }
    }

    fun isLauncherPackage(pkg: String): Boolean {
        if (pkg == context.packageName) return false
        if (pkg.contains("launcher") || pkg.contains("home") || pkg.contains("trebuchet") || pkg.contains("systemui")) return true
        return try {
            val intent = Intent(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_HOME) }
            val resolveInfo = context.packageManager.resolveActivity(intent, 0)
            resolveInfo?.activityInfo?.packageName == pkg
        } catch (e: Exception) {
            false
        }
    }

    fun isSystemPackage(pkg: String): Boolean {
        if (pkg == context.packageName) return false
        if (pkg.contains("systemui") || pkg.contains("inputmethod") || pkg.contains("keyboard") || pkg.contains("permissioncontroller")) return true
        return try {
            val pm = context.packageManager
            val appInfo = pm.getApplicationInfo(pkg, 0)
            (appInfo.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM) != 0 && !pkg.contains("android.apps")
        } catch (e: Exception) {
            false
        }
    }

    fun getForegroundPackage(): String? {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val endTime = System.currentTimeMillis()
        val startTime = endTime - (2 * 60 * 1000L) // Look back 2 minutes for active state

        val events = usageStatsManager.queryEvents(startTime, endTime)
        val event = UsageEvents.Event()

        var lastFgPackage: String? = null
        var lastFgTime = 0L
        var lastBgTime = 0L

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val type = event.eventType
            val pkg = event.packageName

            // Type 1 = MOVE_TO_FOREGROUND, Type 23 = ACTIVITY_RESUMED
            if (type == 1 || type == 23) {
                if (event.timeStamp >= lastFgTime) {
                    lastFgPackage = pkg
                    lastFgTime = event.timeStamp
                }
            }
            // Type 2 = MOVE_TO_BACKGROUND, Type 24 = ACTIVITY_PAUSED
            else if (type == 2 || type == 24) {
                if (pkg == lastFgPackage && event.timeStamp >= lastBgTime) {
                    lastBgTime = event.timeStamp
                }
            }
        }

        // If the latest pause/background event for lastFgPackage occurred AFTER its resume/foreground event,
        // then the app is no longer in foreground (e.g. user went to Home Screen).
        if (lastBgTime > lastFgTime) {
            return null
        }

        return lastFgPackage
    }

    /**
     * Returns the most recent foreground package EXCLUDING our own app (com.driftmind.app).
     * Tracks both FG and BG events so it returns null when the last non-self app was backgrounded.
     *
     * Use this from AppLockActivity to determine what the "underlying" app is,
     * without being confused by our own lock activity being in the foreground.
     */
    fun getForegroundPackageExcludingSelf(): String? {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val endTime = System.currentTimeMillis()
        val startTime = endTime - (2 * 60 * 1000L)

        val events = usageStatsManager.queryEvents(startTime, endTime)
        val event = UsageEvents.Event()

        var lastFgPackage: String? = null
        var lastFgTime = 0L
        var lastBgTimeForFgPkg = 0L

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val type = event.eventType
            val pkg = event.packageName

            // Skip our own package entirely
            if (pkg == context.packageName) continue

            // Type 1 = MOVE_TO_FOREGROUND, Type 23 = ACTIVITY_RESUMED
            if (type == 1 || type == 23) {
                if (event.timeStamp >= lastFgTime) {
                    lastFgPackage = pkg
                    lastFgTime = event.timeStamp
                    // Reset BG time when a new FG event is found
                    lastBgTimeForFgPkg = 0L
                }
            }
            // Type 2 = MOVE_TO_BACKGROUND, Type 24 = ACTIVITY_PAUSED
            else if (type == 2 || type == 24) {
                if (pkg == lastFgPackage && event.timeStamp > lastFgTime) {
                    lastBgTimeForFgPkg = event.timeStamp
                }
            }
        }

        // If the last non-self foreground app was subsequently backgrounded, return null
        if (lastBgTimeForFgPkg > lastFgTime) {
            return null
        }

        return lastFgPackage
    }

    fun getTotalScreenTime(startTime: Long, endTime: Long): Long {
        val stats = getDailyUsageStatsForRange(startTime, endTime)
        return stats.sumOf { it["totalTimeVisible"] as Long }
    }

    private fun getDailyUsageStatsForRange(startTime: Long, endTime: Long): List<Map<String, Any>> {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val queryStart = startTime - (12 * 60 * 60 * 1000L)
        val prepEvents = usageStatsManager.queryEvents(queryStart, startTime)
        val event = UsageEvents.Event()
        
        var activePkgAtStart: String? = null
        var isScreenOnAtStart = false
        
        while (prepEvents.hasNextEvent()) {
            prepEvents.getNextEvent(event)
            when (event.eventType) {
                1 -> activePkgAtStart = event.packageName
                2 -> if (activePkgAtStart == event.packageName) activePkgAtStart = null
                15 -> isScreenOnAtStart = true
                16 -> isScreenOnAtStart = false
            }
        }

        val events = usageStatsManager.queryEvents(startTime, endTime)
        val appDurations = mutableMapOf<String, Long>()
        val lastForegroundTime = mutableMapOf<String, Long>()
        var currentScreenOn = isScreenOnAtStart

        if (currentScreenOn && activePkgAtStart != null) {
            lastForegroundTime[activePkgAtStart] = startTime
        }

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val pkg = event.packageName
            val ts = event.timeStamp

            when (event.eventType) {
                15 -> { 
                    currentScreenOn = true
                    if (activePkgAtStart != null) lastForegroundTime[activePkgAtStart] = ts
                }
                16 -> {
                    if (currentScreenOn) {
                        for ((p, start) in lastForegroundTime) {
                            appDurations[p] = (appDurations[p] ?: 0L) + (ts - start)
                        }
                        lastForegroundTime.clear()
                    }
                    currentScreenOn = false
                }
                1 -> {
                    if (currentScreenOn) {
                        for ((p, start) in lastForegroundTime) {
                            appDurations[p] = (appDurations[p] ?: 0L) + (ts - start)
                        }
                        lastForegroundTime.clear()
                        lastForegroundTime[pkg] = ts
                    }
                    activePkgAtStart = pkg
                }
                2 -> {
                    val start = lastForegroundTime[pkg]
                    if (start != null) {
                        appDurations[pkg] = (appDurations[pkg] ?: 0L) + (ts - start)
                        lastForegroundTime.remove(pkg)
                    }
                    if (activePkgAtStart == pkg) activePkgAtStart = null
                }
            }
        }

        if (currentScreenOn) {
            for ((p, start) in lastForegroundTime) {
                appDurations[p] = (appDurations[p] ?: 0L) + (endTime - start)
            }
        }

        val result = mutableListOf<Map<String, Any>>()
        val pm = context.packageManager
        for ((packageName, totalTime) in appDurations) {
            if (totalTime > 1000) {
                val appInfo = try { pm.getApplicationInfo(packageName, 0) } catch (e: Exception) { null }
                val appName = appInfo?.let { pm.getApplicationLabel(it).toString() } ?: packageName
                if (appName != packageName || pm.getLaunchIntentForPackage(packageName) != null || totalTime > 30_000L) {
                    result.add(mapOf("appName" to appName, "packageName" to packageName, "totalTimeVisible" to totalTime))
                }
            }
        }
        return result.sortedByDescending { it["totalTimeVisible"] as Long }
    }

    fun getWeeklyUsage(): List<Long> {
        val result = mutableListOf<Long>()
        val calendar = Calendar.getInstance()
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        calendar.set(Calendar.SECOND, 0)
        calendar.set(Calendar.MILLISECOND, 0)
        val todayStart = calendar.timeInMillis
        for (i in 6 downTo 0) {
            val dayStart = todayStart - (i * 24 * 60 * 60 * 1000L)
            val dayEnd = dayStart + (24 * 60 * 60 * 1000L)
            result.add(getTotalScreenTime(dayStart, minOf(dayEnd, System.currentTimeMillis())))
        }
        return result
    }

    fun getDailyUsageStats(): List<Map<String, Any>> {
        val calendar = Calendar.getInstance()
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        calendar.set(Calendar.SECOND, 0)
        calendar.set(Calendar.MILLISECOND, 0)
        return getDailyUsageStatsForRange(calendar.timeInMillis, System.currentTimeMillis())
    }

    fun getAppActivity(packageName: String): List<Long> {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val calendar = Calendar.getInstance()
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        calendar.set(Calendar.SECOND, 0)
        calendar.set(Calendar.MILLISECOND, 0)
        val startTime = calendar.timeInMillis
        val endTime = System.currentTimeMillis()
        val events = usageStatsManager.queryEvents(startTime, endTime)
        val hourlyActivity = LongArray(24) { 0L }
        val event = UsageEvents.Event()
        var lastForegroundTime = 0L

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.packageName == packageName) {
                if (event.eventType == 1) lastForegroundTime = event.timeStamp
                else if (event.eventType == 2 && lastForegroundTime != 0L) {
                    distributeHourly(lastForegroundTime, event.timeStamp, startTime, hourlyActivity)
                    lastForegroundTime = 0L
                }
            }
        }
        if (lastForegroundTime != 0L) distributeHourly(lastForegroundTime, endTime, startTime, hourlyActivity)
        return hourlyActivity.toList()
    }

    private fun distributeHourly(sessionStart: Long, sessionEnd: Long, dayStart: Long, hourlyActivity: LongArray) {
        var current = sessionStart
        while (current < sessionEnd) {
            val hourIndex = ((current - dayStart) / (60 * 60 * 1000L)).toInt()
            if (hourIndex in 0..23) {
                val nextHourBoundary = dayStart + ((hourIndex + 1) * 60 * 60 * 1000L)
                val segmentEnd = minOf(sessionEnd, nextHourBoundary)
                hourlyActivity[hourIndex] += (segmentEnd - current)
                current = segmentEnd
            } else break
        }
    }

    fun getUnlockCount(): Int {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val calendar = Calendar.getInstance()
        calendar.set(Calendar.HOUR_OF_DAY, 0)
        calendar.set(Calendar.MINUTE, 0)
        val startTime = calendar.timeInMillis
        val events = usageStatsManager.queryEvents(startTime, System.currentTimeMillis())
        var unlocks = 0
        val event = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.eventType == 18) unlocks++
        }
        return unlocks
    }

    /**
     * Refined Sleep Logic: Detects the longest nighttime gap between 9 PM and 11 AM.
     */
    fun getSleepStats(): Map<String, Any>? {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        
        val cal = Calendar.getInstance()
        cal.add(Calendar.DAY_OF_YEAR, -1)
        cal.set(Calendar.HOUR_OF_DAY, 21) // 9 PM
        cal.set(Calendar.MINUTE, 0)
        val startScan = cal.timeInMillis
        
        val calEnd = Calendar.getInstance()
        calEnd.set(Calendar.HOUR_OF_DAY, 11) // 11 AM
        calEnd.set(Calendar.MINUTE, 0)
        val endScan = minOf(System.currentTimeMillis(), calEnd.timeInMillis)

        val events = usageStatsManager.queryEvents(startScan, endScan)
        val event = UsageEvents.Event()
        
        var maxGap = 0L
        var sleepStart = 0L
        var sleepEnd = 0L
        var lastActivity = startScan

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.eventType == 1 || event.eventType == 15 || event.eventType == 18) {
                val gap = event.timeStamp - lastActivity
                // Prioritize gaps that are late at night
                if (gap > maxGap) {
                    maxGap = gap
                    sleepStart = lastActivity
                    sleepEnd = event.timeStamp
                }
                lastActivity = event.timeStamp
            }
        }
        
        val finalGap = endScan - lastActivity
        if (finalGap > maxGap) {
            maxGap = finalGap
            sleepStart = lastActivity
            sleepEnd = endScan
        }

        if (maxGap < 4 * 60 * 60 * 1000L) return null

        return mapOf(
            "sleepStart" to sleepStart,
            "sleepEnd" to sleepEnd,
            "duration" to maxGap
        )
    }

    /**
     * Focus Logic: Analyze switches and session length in the last 2 hours.
     */
    fun getFocusStats(): Map<String, Any> {
        val usageStatsManager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val endTime = System.currentTimeMillis()
        val startTime = endTime - (2 * 60 * 60 * 1000L) // Last 2 hours

        val events = usageStatsManager.queryEvents(startTime, endTime)
        val event = UsageEvents.Event()
        
        var switches = 0
        var longestSession = 0L
        var currentSessionStart = 0L
        var lastPkg = ""
        
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.eventType == 1) { // MOVE_TO_FOREGROUND
                if (event.packageName != lastPkg) {
                    if (lastPkg.isNotEmpty()) {
                        val sessionDuration = event.timeStamp - currentSessionStart
                        if (sessionDuration > longestSession && !isSystemApp(lastPkg)) {
                            longestSession = sessionDuration
                        }
                        switches++
                    }
                    currentSessionStart = event.timeStamp
                    lastPkg = event.packageName
                }
            }
        }
        
        // Check final session
        if (lastPkg.isNotEmpty()) {
            val finalSession = endTime - currentSessionStart
            if (finalSession > longestSession && !isSystemApp(lastPkg)) longestSession = finalSession
        }

        val focusScore = (100 - (switches * 5)).coerceIn(0, 100)

        return mapOf(
            "focusScore" to focusScore,
            "interruptions" to switches,
            "longestSessionMs" to longestSession
        )
    }

    private fun isSystemApp(pkg: String): Boolean {
        return pkg.contains("launcher") || pkg.contains("systemui") || pkg.contains("settings")
    }

    fun getAppIcon(packageName: String): String? {
        val pm = context.packageManager
        return try {
            val icon = pm.getApplicationIcon(packageName)
            val bitmap = Bitmap.createBitmap(icon.intrinsicWidth.coerceAtLeast(1), icon.intrinsicHeight.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            icon.setBounds(0, 0, canvas.width, canvas.height)
            icon.draw(canvas)
            val outputStream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, outputStream)
            Base64.encodeToString(outputStream.toByteArray(), Base64.NO_WRAP)
        } catch (e: Exception) { null }
    }
}
