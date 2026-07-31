package com.driftmind.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import org.json.JSONArray

class AppLockService : Service() {

    companion object {
        private const val TAG = "AppLockService"
        private const val CHANNEL_ID = "drift_mind_app_lock_channel"
        private const val NOTIFICATION_ID = 8801

        private var instance: AppLockService? = null

        fun isServiceRunning(context: Context): Boolean {
            return instance != null
        }

        fun onPackageChanged(context: Context, packageName: String) {
            instance?.evaluatePackage(packageName) ?: run {
                val intent = Intent(context, AppLockService::class.java).apply {
                    putExtra("target_package", packageName)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var helper: UsageStatsHelper

    private var windowManager: WindowManager? = null
    private var lockOverlayView: View? = null
    private var activeLockedPackage: String? = null

    private var isPolling = false

    private val fallbackPollingRunnable = object : Runnable {
        override fun run() {
            // Only poll if Accessibility Service is NOT active
            if (!AppLockAccessibilityService.isServiceRunning) {
                checkAppLimitsUsageStats()
            }
            if (isPolling) {
                handler.postDelayed(this, 800)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        helper = UsageStatsHelper(this)
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        createNotificationChannel()

        val notification = buildForegroundNotification()
        startForeground(NOTIFICATION_ID, notification)

        isPolling = true
        handler.post(fallbackPollingRunnable)
        Log.d(TAG, "AppLockService started as Foreground Service")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = buildForegroundNotification()
        startForeground(NOTIFICATION_ID, notification)

        intent?.getStringExtra("target_package")?.let { targetPkg ->
            evaluatePackage(targetPkg)
        }

        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /**
     * Instant package evaluation called directly from AccessibilityService or fallback polling.
     */
    fun evaluatePackage(pkg: String) {
        if (pkg.isEmpty() || !helper.hasPermission()) return

        // 1. If user is on Launcher / Home Screen -> Remove lock overlay
        if (helper.isLauncherPackage(pkg)) {
            removeLockOverlay()
            return
        }

        // 2. If package is our own app -> Maintain current lock state, do not dismiss
        if (pkg == packageName) {
            return
        }

        // 3. System packages (android, keyboard, status bar, MIUI security, settings popups)
        if (pkg == "android" || pkg.startsWith("com.android.systemui") || helper.isSystemPackage(pkg)) {
            return
        }

        // 4. Regular user app -> Check limit
        val (isLocked, appName, usedMs, limitMins) = checkPackageLimit(pkg)

        if (isLocked) {
            showLockOverlay(pkg, appName, usedMs, limitMins)
        } else {
            // User opened an allowed app -> Remove lock
            removeLockOverlay()
        }
    }

    /**
     * Fallback polling using UsageStatsManager when AccessibilityService is disabled.
     */
    private fun checkAppLimitsUsageStats() {
        val foregroundPkg = helper.getForegroundPackage() ?: return
        evaluatePackage(foregroundPkg)
    }

    private data class LimitResult(
        val isLocked: Boolean,
        val appName: String,
        val usedMs: Long,
        val limitMins: Int
    )

    private fun checkPackageLimit(pkg: String): LimitResult {
        val prefs = getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
        var limitsJsonStr = prefs.getString("limits_json", "[]") ?: "[]"

        // Fallback: Read Flutter SharedPreferences directly if sync wasn't called yet
        if (limitsJsonStr == "[]" || limitsJsonStr.isEmpty()) {
            val flutterPrefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            limitsJsonStr = flutterPrefs.getString("flutter.drift_mind_app_limits_v1", "[]") ?: "[]"
        }

        try {
            val limitsArray = JSONArray(limitsJsonStr)
            for (i in 0 until limitsArray.length()) {
                val obj = limitsArray.getJSONObject(i)
                val targetPkg = obj.optString("packageName", "")
                val isEnabled = obj.optBoolean("isEnabled", true)
                val limitMins = obj.optInt("limitMinutes", 0)

                // Flexible package matching (case-insensitive, substring)
                val isPkgMatch = targetPkg.equals(pkg, ignoreCase = true) ||
                                (targetPkg.isNotEmpty() && pkg.contains(targetPkg, ignoreCase = true)) ||
                                (pkg.isNotEmpty() && targetPkg.contains(pkg, ignoreCase = true))

                if (isPkgMatch && isEnabled && limitMins > 0) {
                    val bypassUntil = prefs.getLong("bypass_$targetPkg", 0L)
                    if (System.currentTimeMillis() < bypassUntil) {
                        return LimitResult(false, "", 0L, 0)
                    }

                    val usedMs = helper.getTodayUsageForPackage(pkg)
                    val limitMs = limitMins * 60 * 1000L

                    if (usedMs >= limitMs) {
                        val appName = obj.optString("appName", pkg)
                        return LimitResult(true, appName, usedMs, limitMins)
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error parsing app limits: ${e.message}")
        }

        return LimitResult(false, "", 0L, 0)
    }

    private fun showLockOverlay(pkg: String, appName: String, usedMs: Long, limitMins: Int) {
        // If lock is already active for this exact package (whether overlay or activity), DO NOT re-create or re-launch!
        if (activeLockedPackage == pkg) {
            return
        }

        removeLockOverlay()

        if (helper.hasOverlayPermission()) {
            try {
                val overlayView = buildOverlayView(pkg, appName, usedMs, limitMins)

                val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                } else {
                    @Suppress("DEPRECATION")
                    WindowManager.LayoutParams.TYPE_PHONE
                }

                val params = WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.MATCH_PARENT,
                    type,
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                    PixelFormat.TRANSLUCENT
                )
                params.gravity = Gravity.CENTER

                windowManager?.addView(overlayView, params)
                lockOverlayView = overlayView
                activeLockedPackage = pkg
                Log.d(TAG, "System overlay added for package: $pkg")
                return
            } catch (e: Exception) {
                Log.e(TAG, "Error displaying window overlay: ${e.message}")
            }
        }

        // Fallback: Launch AppLockActivity if overlay permission is missing or fails
        launchLockActivity(pkg, appName, usedMs, limitMins)
    }

    private fun removeLockOverlay() {
        lockOverlayView?.let { view ->
            try {
                windowManager?.removeView(view)
            } catch (e: Exception) {
                Log.e(TAG, "Error removing overlay: ${e.message}")
            }
            lockOverlayView = null
        }
        activeLockedPackage = null
    }

    private fun launchLockActivity(pkg: String, appName: String, usedMs: Long, limitMins: Int) {
        val intent = Intent(this, AppLockActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_NO_ANIMATION
            )
            putExtra("packageName", pkg)
            putExtra("appName", appName)
            putExtra("usedMs", usedMs)
            putExtra("limitMins", limitMins)
        }

        try {
            startActivity(intent)
            activeLockedPackage = pkg
        } catch (e: Exception) {
            // Fallback: Launch via PendingIntent fullScreenIntent to bypass Android background activity start restrictions
            try {
                val pendingIntent = android.app.PendingIntent.getActivity(
                    this, 0, intent,
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
                )
                pendingIntent.send()
                activeLockedPackage = pkg
            } catch (e2: Exception) {
                Log.e(TAG, "Failed to launch AppLockActivity via PendingIntent: ${e2.message}")
            }
        }
    }

    private fun buildOverlayView(pkg: String, appName: String, usedMs: Long, limitMins: Int): View {
        val usedMins = (usedMs / 60000).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#F5121826")) // Solid dark theme
            setPadding(64, 64, 64, 64)
            isClickable = true
            isFocusable = true
        }

        val cardDrawable = GradientDrawable().apply {
            setColor(Color.parseColor("#1E293B"))
            cornerRadius = 48f
            setStroke(2, Color.parseColor("#334155"))
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            background = cardDrawable
            setPadding(64, 64, 64, 64)
        }

        val lockIcon = TextView(this).apply {
            text = "🔒"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 48f)
            gravity = Gravity.CENTER
        }

        val titleText = TextView(this).apply {
            text = "Time Limit Reached"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
            gravity = Gravity.CENTER
            setPadding(0, 24, 0, 8)
        }

        val descText = TextView(this).apply {
            text = "You've used $appName for $usedMins mins today. Your daily limit is $limitMins mins."
            setTextColor(Color.parseColor("#94A3B8"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 32)
        }

        // PIN entry input
        val pinInput = EditText(this).apply {
            hint = "Enter PIN to unlock"
            setHintTextColor(Color.parseColor("#64748B"))
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(32, 24, 32, 24)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#0F172A"))
                cornerRadius = 24f
                setStroke(1, Color.parseColor("#475569"))
            }
            visibility = View.GONE
        }

        val prefs = getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
        val savedPin = prefs.getString("security_pin", "") ?: ""

        val unlockBtn = Button(this).apply {
            text = if (savedPin.isNotEmpty()) "Enter PIN" else "Bypass (15m)"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#6366F1")) // Indigo
                cornerRadius = 24f
            }
            setPadding(48, 20, 48, 20)
        }

        var isPinMode = false
        unlockBtn.setOnClickListener {
            if (savedPin.isNotEmpty() && !isPinMode) {
                isPinMode = true
                pinInput.visibility = View.VISIBLE
                unlockBtn.text = "Confirm PIN"
                return@setOnClickListener
            }

            if (savedPin.isNotEmpty() && isPinMode) {
                val entered = pinInput.text.toString()
                if (entered == savedPin) {
                    // Grant 15 minute bypass
                    val bypassTime = System.currentTimeMillis() + (15 * 60 * 1000L)
                    prefs.edit().putLong("bypass_$pkg", bypassTime).apply()
                    Toast.makeText(this@AppLockService, "Bypassed for 15 mins", Toast.LENGTH_SHORT).show()
                    removeLockOverlay()
                } else {
                    Toast.makeText(this@AppLockService, "Incorrect PIN", Toast.LENGTH_SHORT).show()
                }
                return@setOnClickListener
            }

            // No PIN set -> bypass 15m directly
            val bypassTime = System.currentTimeMillis() + (15 * 60 * 1000L)
            prefs.edit().putLong("bypass_$pkg", bypassTime).apply()
            Toast.makeText(this@AppLockService, "Bypassed for 15 mins", Toast.LENGTH_SHORT).show()
            removeLockOverlay()
        }

        val homeBtn = Button(this).apply {
            text = "Exit to Home"
            setTextColor(Color.parseColor("#94A3B8"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            background = GradientDrawable().apply {
                setColor(Color.TRANSPARENT)
            }
            setPadding(0, 16, 0, 0)
            setOnClickListener {
                // Send user directly to Home Screen
                val homeIntent = Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_HOME)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(homeIntent)
                removeLockOverlay()
            }
        }

        card.addView(lockIcon)
        card.addView(titleText)
        card.addView(descText)
        if (savedPin.isNotEmpty()) {
            card.addView(pinInput)
        }
        card.addView(unlockBtn)
        card.addView(homeBtn)

        root.addView(card)
        return root
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Drift Mind App Lock Protection",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Monitors app limits and protects digital wellbeing"
                setShowBadge(false)
            }
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildForegroundNotification(): Notification {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("App Protection Active")
            .setContentText("Drift Mind is enforcing daily screen time limits")
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        isPolling = false
        handler.removeCallbacks(fallbackPollingRunnable)
        removeLockOverlay()
        instance = null
        super.onDestroy()
        Log.d(TAG, "AppLockService destroyed")
    }
}
