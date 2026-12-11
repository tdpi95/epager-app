package one.tdpi.epager

import android.Manifest.permission.ACCESS_COARSE_LOCATION
import android.Manifest.permission.ACCESS_FINE_LOCATION
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import io.flutter.plugin.common.MethodChannel

/** One foreground scan. Only network names cross the platform channel. */
class WifiScanner(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var registered = false
    private val timeout = Runnable { cancel() }
    private val wifi get() = activity.applicationContext.getSystemService(WifiManager::class.java)

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (!registered) return
            if (!intent.getBooleanExtra(WifiManager.EXTRA_RESULTS_UPDATED, false)) return cancel()
            try {
                @Suppress("DEPRECATION") // SSID is available across all supported Android versions.
                val names = wifi?.scanResults.orEmpty().sortedByDescending { it.level }
                    .mapNotNull { it.SSID }
                    .filter { it.isNotEmpty() && it != WifiManager.UNKNOWN_SSID }
                    .distinct()
                finish()?.success(names)
            } catch (_: SecurityException) {
                fail("permission")
            }
        }
    }

    fun scan(result: MethodChannel.Result) {
        if (pending != null) return result.error("busy", null, null)
        pending = result
        if (hasPermission()) {
            start()
        } else {
            activity.requestPermissions(arrayOf(ACCESS_COARSE_LOCATION, ACCESS_FINE_LOCATION), REQUEST)
        }
    }

    private fun hasPermission() =
        activity.checkSelfPermission(ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    fun onPermissionResult() {
        if (pending == null || registered) return
        if (hasPermission()) start() else fail("permission")
    }

    @Suppress("DEPRECATION") // startScan is the public API for a user-requested refresh.
    private fun start() {
        try {
            val manager = wifi ?: return cancel()
            if (!manager.isWifiEnabled) return fail("wifi_off")
            val location = activity.getSystemService(LocationManager::class.java) ?: return cancel()
            if (!LocationManagerCompat.isLocationEnabled(location)) return fail("location_off")
            ContextCompat.registerReceiver(
                activity, receiver, IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION),
                ContextCompat.RECEIVER_EXPORTED,
            )
            registered = true
            handler.postDelayed(timeout, 15000)
            if (!manager.startScan()) cancel()
        } catch (_: SecurityException) {
            fail("permission")
        }
    }

    fun cancel() = fail("unavailable")

    private fun fail(code: String) {
        finish()?.error(code, null, null)
    }

    private fun finish(): MethodChannel.Result? {
        handler.removeCallbacks(timeout)
        if (registered) activity.unregisterReceiver(receiver)
        registered = false
        return pending.also { pending = null }
    }

    companion object {
        const val REQUEST = 4103
    }
}
