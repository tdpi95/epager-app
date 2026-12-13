package one.tdpi.epager

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.companion.CompanionDeviceManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi
import androidx.core.content.ContextCompat
import java.util.Locale

internal object CompanionBondRemoval {
    @SuppressLint("MissingPermission") // BLUETOOTH_CONNECT is checked before accessing the adapter.
    fun remove(context: Context, deviceAddress: String, complete: (Boolean) -> Unit) {
        val address = deviceAddress.uppercase(Locale.ROOT)
        if (Build.VERSION.SDK_INT < 36 || !BluetoothAdapter.checkBluetoothAddress(address) ||
            !context.packageManager.hasSystemFeature(PackageManager.FEATURE_COMPANION_DEVICE_SETUP) ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            complete(false)
            return
        }
        try {
            val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter
            val manager = context.getSystemService(CompanionDeviceManager::class.java)
            if (adapter == null || !adapter.isEnabled || manager == null) {
                complete(false)
                return
            }
            val device = adapter.getRemoteDevice(address)
            if (device.bondState == BluetoothDevice.BOND_NONE) {
                complete(true)
                return
            }
            val association = manager.myAssociations.firstOrNull {
                address.equals(it.deviceMacAddress?.toString(), ignoreCase = true)
            }
            if (association == null) {
                complete(false)
                return
            }
            BondChange(context, adapter, device, complete).start {
                manager.removeBond(association.id)
            }
        } catch (_: RuntimeException) {
            complete(false)
        }
    }

    @RequiresApi(36)
    private class BondChange(
        private val context: Context,
        private val adapter: BluetoothAdapter,
        private val device: BluetoothDevice,
        private val complete: (Boolean) -> Unit,
    ) : BroadcastReceiver() {
        private val handler = Handler(Looper.getMainLooper())
        private val timeout = Runnable { finish(isUnbonded()) }
        private var finished = false

        fun start(remove: () -> Boolean) {
            // Bluetooth broadcasts can originate in a privileged process outside the system UID.
            ContextCompat.registerReceiver(
                context,
                this,
                IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED),
                ContextCompat.RECEIVER_EXPORTED,
            )
            val started = try {
                remove()
            } catch (_: RuntimeException) {
                false
            }
            val removed = isUnbonded()
            if (started && !removed) handler.postDelayed(timeout, 10_000)
            else finish(removed)
        }

        override fun onReceive(context: Context, intent: Intent) {
            val changed = intent.getParcelableExtra(
                BluetoothDevice.EXTRA_DEVICE,
                BluetoothDevice::class.java,
            )
            if (changed == device && isUnbonded()) finish(true)
        }

        @SuppressLint("MissingPermission") // Permission can be revoked while removal is pending.
        private fun isUnbonded(): Boolean = try {
            adapter.isEnabled && device.bondState == BluetoothDevice.BOND_NONE
        } catch (_: RuntimeException) {
            false
        }

        private fun finish(removed: Boolean) {
            if (finished) return
            finished = true
            handler.removeCallbacks(timeout)
            context.unregisterReceiver(this)
            complete(removed)
        }
    }
}
