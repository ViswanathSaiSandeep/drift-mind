package com.driftmind.app

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.*

class AppLockActivity : Activity() {

    private val TAG = "AppLockActivity"
    private var targetPackage: String = ""
    private var appName: String = ""
    private var usedMs: Long = 0L
    private var limitMins: Int = 0
    private var isUnlocked = false

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var helper: UsageStatsHelper

    // Re-check foreground state to ensure lock stays active over target app until user goes Home
    private val reCheckRunnable = object : Runnable {
        override fun run() {
            if (isUnlocked || isFinishing) return

            val lastApp = helper.getForegroundPackageExcludingSelf()

            if (lastApp != null && helper.isLauncherPackage(lastApp)) {
                // User went to Home screen -> finish lock activity cleanly
                finish()
                return
            }

            if (lastApp != null && lastApp != targetPackage) {
                // User switched to another allowed app -> finish lock activity
                finish()
                return
            }

            // Target app is still the active underlying app -> keep lock screen active!
            handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        helper = UsageStatsHelper(this)

        targetPackage = intent.getStringExtra("packageName") ?: ""
        appName = intent.getStringExtra("appName") ?: "App"
        usedMs = intent.getLongExtra("usedMs", 0L)
        limitMins = intent.getIntExtra("limitMins", 0)

        // Force fullscreen on top of everything including lockscreen
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
            WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_FULLSCREEN
        )

        // Make the window truly fullscreen
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
            View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
            View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_FULLSCREEN or
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        )

        // Dark status bar and nav bar
        window.statusBarColor = Color.parseColor("#121826")
        window.navigationBarColor = Color.parseColor("#121826")

        setContentView(buildUI())

        // Start re-checking to prevent dismissal
        handler.postDelayed(reCheckRunnable, 2000)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        // Update data from new intent
        intent?.let {
            targetPackage = it.getStringExtra("packageName") ?: targetPackage
            appName = it.getStringExtra("appName") ?: appName
            usedMs = it.getLongExtra("usedMs", usedMs)
            limitMins = it.getIntExtra("limitMins", limitMins)
        }
    }

    override fun onResume() {
        super.onResume()
        // Re-enable immersive mode
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
            View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
            View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_FULLSCREEN or
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        )
    }

    override fun onPause() {
        super.onPause()
        // No self-relaunch in onPause to prevent screen flickering
    }

    override fun onDestroy() {
        handler.removeCallbacks(reCheckRunnable)
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        // Back button sends to home instead of dismissing lock
        goHome()
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        // Block recent apps key
        if (keyCode == KeyEvent.KEYCODE_APP_SWITCH) {
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun buildUI(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#121826"))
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
            setPadding(48, 64, 48, 64)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        }

        // Lock Icon Container
        val iconCircle = GradientDrawable().apply {
            setColor(Color.parseColor("#EF4444"))
            shape = GradientDrawable.OVAL
        }

        val lockIconText = TextView(this).apply {
            text = "🔒"
            textSize = 40f
            gravity = Gravity.CENTER
            background = iconCircle
            layoutParams = LinearLayout.LayoutParams(160, 160).apply {
                bottomMargin = 32
            }
        }
        card.addView(lockIconText)

        // Header Title
        val titleText = TextView(this).apply {
            text = "Screen Time Limit Reached"
            textSize = 22f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = 16
            }
        }
        card.addView(titleText)

        // Subtitle / Description
        val usedMinutesStr = "${usedMs / (60 * 1000)} mins"
        val subtitleText = TextView(this).apply {
            text = "$appName is locked for today.\n\nYou have used it for $usedMinutesStr (Limit: $limitMins mins)."
            textSize = 15f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setLineSpacing(8f, 1f)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = 48
            }
        }
        card.addView(subtitleText)

        // Home Button
        val buttonDrawable = GradientDrawable().apply {
            setColor(Color.parseColor("#6366F1"))
            cornerRadius = 24f
        }

        val homeButton = Button(this).apply {
            text = "Go to Home Screen"
            setTextColor(Color.WHITE)
            textSize = 16f
            typeface = Typeface.DEFAULT_BOLD
            background = buttonDrawable
            setPadding(32, 24, 32, 24)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = 24
            }
            setOnClickListener {
                goHome()
            }
        }
        card.addView(homeButton)

        // Unlock Button
        val unlockButton = Button(this).apply {
            text = "Enter PIN to Unlock (+15m)"
            setTextColor(Color.parseColor("#818CF8"))
            textSize = 14f
            background = null
            setOnClickListener {
                showPasscodeDialog()
            }
        }
        card.addView(unlockButton)

        root.addView(card)
        return root
    }

    private fun goHome() {
        isUnlocked = true
        handler.removeCallbacks(reCheckRunnable)
        val homeIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        startActivity(homeIntent)
        finish()
    }

    private fun showPasscodeDialog() {
        val prefs = getSharedPreferences("drift_mind_limits", Context.MODE_PRIVATE)
        val savedPin = prefs.getString("security_pin", "0000") ?: "0000"

        val input = EditText(this).apply {
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD
            hint = "Enter 4-digit PIN"
            setPadding(48, 32, 48, 32)
        }

        AlertDialog.Builder(this)
            .setTitle("Unlock $appName")
            .setMessage("Enter security PIN to grant 15 minutes extension:")
            .setView(input)
            .setPositiveButton("Unlock") { dialog, _ ->
                val enteredPin = input.text.toString()
                if (enteredPin == savedPin || savedPin.isEmpty()) {
                    // Grant 15 minutes bypass
                    val bypassTime = System.currentTimeMillis() + (15 * 60 * 1000L)
                    prefs.edit().putLong("bypass_$targetPackage", bypassTime).apply()
                    Toast.makeText(this, "Granted 15 minutes extension for $appName", Toast.LENGTH_SHORT).show()
                    isUnlocked = true
                    handler.removeCallbacks(reCheckRunnable)
                    finish()
                } else {
                    Toast.makeText(this, "Incorrect PIN. Access denied.", Toast.LENGTH_SHORT).show()
                }
                dialog.dismiss()
            }
            .setNegativeButton("Cancel", null)
            .show()
    }
}
