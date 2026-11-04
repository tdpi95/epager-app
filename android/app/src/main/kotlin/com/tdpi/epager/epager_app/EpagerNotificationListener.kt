package com.tdpi.epager.epager_app

import android.app.Notification
import android.os.Build
import android.content.pm.PackageManager
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class EpagerNotificationListener : NotificationListenerService() {
    override fun onCreate() {
        super.onCreate()
        AndroidNotificationBridge.attachListener(this)
    }

    override fun onDestroy() {
        AndroidNotificationBridge.attachListener(null)
        super.onDestroy()
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        AndroidNotificationBridge.emit(
            mapOf("type" to "resync", "active" to activeForDart(preExisting = true)),
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        AndroidNotificationBridge.emit(
            mapOf("type" to "posted", "notification" to notificationForDart(sbn, false)),
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        AndroidNotificationBridge.emit(mapOf("type" to "removed", "key" to sbn.key))
    }

    fun activeForDart(preExisting: Boolean = true): List<Map<String, Any?>> =
        activeNotifications.orEmpty().map { notificationForDart(it, preExisting) }

    private fun notificationForDart(
        sbn: StatusBarNotification,
        preExisting: Boolean,
    ): Map<String, Any?> {
        AppIconBridge.remember(sbn)
        val notification = sbn.notification
        val extras = notification.extras
        val ranking = Ranking()
        val importance = if (currentRanking.getRanking(sbn.key, ranking)) ranking.importance else 3
        val channel = if (Build.VERSION.SDK_INT >= 26) ranking.channel else null
        val silent = if (channel != null) {
            channel.sound == null && !channel.shouldVibrate()
        } else {
            notification.sound == null &&
                notification.vibrate == null &&
                (notification.defaults and
                    (Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)) == 0
        }
        val actions = notification.actions.orEmpty()
        val positive = Build.VERSION.SDK_INT >= 28 && actions.any {
            it.semanticAction == Notification.Action.SEMANTIC_ACTION_REPLY ||
                it.semanticAction == Notification.Action.SEMANTIC_ACTION_MARK_AS_READ
        }
        val negative = Build.VERSION.SDK_INT >= 28 && actions.any {
            it.semanticAction == Notification.Action.SEMANTIC_ACTION_DELETE
        }
        return mapOf(
            "key" to sbn.key,
            "appId" to sbn.packageName,
            "appName" to appName(sbn.packageName),
            "title" to extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            "subtitle" to extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString(),
            "body" to (
                extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                    ?: extras.getCharSequence(Notification.EXTRA_TEXT)
                )?.toString(),
            "timestampMs" to sbn.postTime,
            "category" to notification.category,
            "importance" to importance,
            // Notification.isSilent() is hidden; channel alert settings are the public signal.
            "silent" to silent,
            "ongoing" to sbn.isOngoing,
            "selfTest" to (
                sbn.packageName == packageName &&
                    notification.channelId == AndroidNotificationBridge.TEST_CHANNEL_ID
                ),
            "groupSummary" to
                ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0),
            "preExisting" to preExisting,
            "hasPositiveAction" to positive,
            "hasNegativeAction" to negative,
        )
    }

    private fun appName(packageName: String): String? = try {
        val info = packageManager.getApplicationInfo(packageName, 0)
        packageManager.getApplicationLabel(info).toString()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }
}
