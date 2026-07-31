package com.driftmind.app

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.util.Log
import android.view.accessibility.AccessibilityEvent

class AppLockAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "AppLockAccessibility"
        var isServiceRunning = false
            private set
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        isServiceRunning = true
        Log.d(TAG, "AppLockAccessibilityService connected")
    }

    private var lastPackage: String? = null
    private var lastEventTime: Long = 0L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        // TYPE_WINDOW_STATE_CHANGED is the ONLY event for actual activity/window switches.
        // TYPE_WINDOW_CONTENT_CHANGED causes 60Hz redraw spam and severe flickering.
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {

            val pkgName = event.packageName?.toString() ?: return

            // Ignore window changes within our own app
            if (pkgName == packageName) return

            // Ignore rapid duplicate events within 150ms
            val now = System.currentTimeMillis()
            if (pkgName == lastPackage && (now - lastEventTime) < 150L) {
                return
            }
            lastPackage = pkgName
            lastEventTime = now

            // Dispatch to AppLockService for instant evaluation
            AppLockService.onPackageChanged(this, pkgName)
        }
    }

    override fun onInterrupt() {
        Log.d(TAG, "AppLockAccessibilityService interrupted")
    }

    override fun onDestroy() {
        isServiceRunning = false
        super.onDestroy()
        Log.d(TAG, "AppLockAccessibilityService destroyed")
    }
}
