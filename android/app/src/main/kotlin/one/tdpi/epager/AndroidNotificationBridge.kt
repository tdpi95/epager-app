package one.tdpi.epager

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.bluetooth.BluetoothManager
import android.companion.CompanionDeviceManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

object AndroidNotificationBridge : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private const val METHODS = "one.tdpi.epager/notifications"
    private const val EVENTS = "one.tdpi.epager/notification_events"
    private const val MAX_BUFFERED_EVENTS = 100

    /** Channel of the test notification; the listener marks notifications on it as `selfTest`. */
    const val TEST_CHANNEL_ID = "epager_test"

    private lateinit var appContext: Context
    private var activity = WeakReference<MainActivity>(null)
    private var listener = WeakReference<EpagerNotificationListener>(null)
    private var sink: EventChannel.EventSink? = null
    private val buffered = ArrayDeque<Map<String, Any?>>()

    fun attach(context: Context, messenger: BinaryMessenger) {
        appContext = context.applicationContext
        MethodChannel(messenger, METHODS).setMethodCallHandler(this)
        EventChannel(messenger, EVENTS).setStreamHandler(this)
    }

    fun attachActivity(value: MainActivity?) {
        activity = WeakReference(value)
    }

    fun attachListener(value: EpagerNotificationListener?) {
        listener = WeakReference(value)
    }

    /** Notifications posted now, or none while the listener is not connected. */
    fun activeNotifications(): List<StatusBarNotification> =
        listener.get()?.activeNotifications?.toList().orEmpty()

    @Synchronized
    fun emit(event: Map<String, Any?>) {
        val current = sink
        if (current == null) {
            if (buffered.size == MAX_BUFFERED_EVENTS) buffered.removeFirst()
            buffered.addLast(event)
        } else {
            current.success(event)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        synchronized(this) {
            sink = events
            while (buffered.isNotEmpty()) events.success(buffered.removeFirst())
        }
    }

    override fun onCancel(arguments: Any?) {
        synchronized(this) { sink = null }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "activeNotifications" -> result.success(listener.get()?.activeForDart() ?: emptyList<Any>())
            "cancel" -> {
                listener.get()?.cancelNotification(call.argument<String>("key") ?: "")
                result.success(null)
            }
            "postTestNotification" -> {
                postTestNotification(
                    call.argument<String>("title").orEmpty(),
                    call.argument<String>("body").orEmpty(),
                )
                result.success(null)
            }
            "onboardingState" -> result.success(onboardingState(call.argument<String>("deviceAddress")))
            "scanWifi" -> requireActivity(result) { it.wifiScanner.scan(result) }
            "phoneDeviceName" -> result.success(phoneDeviceName())
            "openNotificationAccess" -> {
                appContext.startActivity(
                    Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "requestPostNotifications" -> requireActivity(result) {
                it.requestPostNotifications(result)
            }
            "associateCompanion" -> requireActivity(result) {
                val address = call.argument<String>("deviceAddress")
                if (address == null) result.error("bad_args", "deviceAddress is required", null)
                else it.associateCompanion(address, result)
            }
            "removeCompanionBond" -> {
                val address = call.argument<String>("deviceAddress")
                if (address == null) result.error("bad_args", "deviceAddress is required", null)
                else CompanionBondRemoval.remove(appContext, address) { result.success(it) }
            }
            "openBatterySettings" -> {
                appContext.startActivity(
                    Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                result.success(null)
            }
            "setServiceEnabled" -> {
                EpagerConnectionService.setEnabled(
                    appContext,
                    call.argument<Boolean>("enabled") == true,
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun phoneDeviceName(): String {
        val deviceName = try {
            Settings.Global.getString(appContext.contentResolver, Settings.Global.DEVICE_NAME)
        } catch (_: SecurityException) {
            null
        }
        if (!deviceName.isNullOrBlank()) return deviceName
        val bluetoothName = try {
            appContext.getSystemService(BluetoothManager::class.java)?.adapter?.name
        } catch (_: SecurityException) {
            null
        }
        return bluetoothName?.takeUnless { it.isBlank() } ?: Build.MODEL
    }

    /** A real system notification: the listener service sees it like any other app's. */
    private fun postTestNotification(title: String, body: String) {
        val manager = appContext.getSystemService(Context.NOTIFICATION_SERVICE)
            as NotificationManager
        manager.createNotificationChannel(
            NotificationChannel(
                TEST_CHANNEL_ID,
                "ePager test notifications",
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
        val notification = NotificationCompat.Builder(appContext, TEST_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_epager)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .build()
        manager.notify(System.currentTimeMillis().toInt(), notification)
    }

    private fun requireActivity(result: MethodChannel.Result, action: (MainActivity) -> Unit) {
        val current = activity.get()
        if (current == null) result.error("no_activity", "This step needs the app on screen", null)
        else action(current)
    }

    private fun onboardingState(deviceAddress: String?): Map<String, Boolean> {
        val companion = appContext.getSystemService(CompanionDeviceManager::class.java)
        val associated = if (companion == null || deviceAddress == null) {
            false
        } else if (Build.VERSION.SDK_INT >= 33) {
            companion.myAssociations.any {
                deviceAddress.equals(it.deviceMacAddress?.toString(), ignoreCase = true)
            }
        } else {
            @Suppress("DEPRECATION")
            companion.associations.any { deviceAddress.equals(it, ignoreCase = true) }
        }
        val postGranted = Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(appContext, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        val power = appContext.getSystemService(Context.POWER_SERVICE) as PowerManager
        return mapOf(
            "notificationAccess" to NotificationManagerCompat.getEnabledListenerPackages(appContext)
                .contains(appContext.packageName),
            "postNotifications" to postGranted,
            "companionAssociated" to associated,
            "ignoringBatteryOptimizations" to
                power.isIgnoringBatteryOptimizations(appContext.packageName),
            "serviceEnabled" to EpagerConnectionService.isEnabled(appContext),
        )
    }
}
