package com.go212.drivera

import android.app.NotificationManager
import android.app.Service
import android.app.job.JobScheduler
import android.content.Context
import android.content.Intent
import android.os.IBinder

/**
 * Watches deliberate task removal (swiping GO212 Driver from recent apps).
 *
 * IMPORTANT:
 * - Does NOT fire when the screen is locked or the app is minimized (Home button),
 *   so authorized background tracking during working shifts stays intact.
 * - On onTaskRemoved: stops BackgroundService immediately, cancels notification 888,
 *   cancels pending JobScheduler jobs (including legacy WorkManager jobs), marks
 *   plugin config manually stopped, and flags `task_removed = true` so reopening
 *   requires a fresh authenticated presence handshake.
 */
class TaskShutdownService : Service() {
    companion object {
        const val PREFS_NAME = "go212_task_state"
        const val KEY_TASK_REMOVED = "task_removed"
        const val KEY_TASK_REMOVED_AT = "task_removed_at"
        private const val PLUGIN_PREFS = "id.flutter.background_service"
        private const val PLUGIN_MANUAL_STOP_KEY = "is_manually_stopped"
        private const val TRACKING_NOTIFICATION_ID = 888
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        try {
            getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_TASK_REMOVED, true)
                .putLong(KEY_TASK_REMOVED_AT, System.currentTimeMillis())
                .commit()
        } catch (_: Exception) {}

        try {
            getSharedPreferences(PLUGIN_PREFS, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(PLUGIN_MANUAL_STOP_KEY, true)
                .commit()
        } catch (_: Exception) {}

        try {
            val js = getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
            js?.cancelAll()
        } catch (_: Exception) {}

        try {
            val bgIntent = Intent().setClassName(
                packageName,
                "id.flutter.flutter_background_service.BackgroundService",
            )
            stopService(bgIntent)
        } catch (_: Exception) {}

        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(TRACKING_NOTIFICATION_ID)
        } catch (_: Exception) {}

        stopSelf()
        super.onTaskRemoved(rootIntent)
    }
}
