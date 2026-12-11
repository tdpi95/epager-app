package one.tdpi.epager

import android.Manifest
import android.app.Activity
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.companion.AssociationInfo
import android.companion.AssociationRequest
import android.companion.BluetoothLeDeviceFilter
import android.companion.CompanionDeviceManager
import android.companion.ObservingDevicePresenceRequest
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.os.Build
import android.os.ParcelUuid
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

class MainActivity : FlutterActivity() {
    val wifiScanner = WifiScanner(this)
    private var permissionResult: MethodChannel.Result? = null
    private var associationResult: MethodChannel.Result? = null

    override fun provideFlutterEngine(context: Context): FlutterEngine =
        (application as EpagerApplication).ensureEngine()

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onStart() {
        super.onStart()
        AndroidNotificationBridge.attachActivity(this)
    }

    override fun onStop() {
        wifiScanner.cancel()
        AndroidNotificationBridge.attachActivity(null)
        super.onStop()
    }

    fun requestPostNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        permissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            POST_NOTIFICATIONS_REQUEST,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == WifiScanner.REQUEST) wifiScanner.onPermissionResult()
        if (requestCode == POST_NOTIFICATIONS_REQUEST) {
            permissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            permissionResult = null
        }
    }

    fun associateCompanion(serviceUuid: String, result: MethodChannel.Result) {
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_COMPANION_DEVICE_SETUP)) {
            result.success(false)
            return
        }
        associationResult = result
        val filter = BluetoothLeDeviceFilter.Builder()
            .setScanFilter(
                ScanFilter.Builder().setServiceUuid(ParcelUuid(UUID.fromString(serviceUuid))).build(),
            )
            .build()
        val request = AssociationRequest.Builder().addDeviceFilter(filter).setSingleDevice(true).build()
        val manager = getSystemService(Context.COMPANION_DEVICE_SERVICE) as CompanionDeviceManager
        val callback = object : CompanionDeviceManager.Callback() {
            override fun onAssociationPending(intentSender: IntentSender) {
                try {
                    startIntentSenderForResult(intentSender, COMPANION_REQUEST, null, 0, 0, 0)
                } catch (_: IntentSender.SendIntentException) {
                    finishAssociation(false)
                }
            }

            @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
            override fun onDeviceFound(chooserLauncher: IntentSender) {
                onAssociationPending(chooserLauncher)
            }

            override fun onAssociationCreated(associationInfo: AssociationInfo) {
                observePresence(manager, associationInfo.id, associationInfo.deviceMacAddress?.toString())
                finishAssociation(true)
            }

            override fun onFailure(error: CharSequence?) {
                finishAssociation(false)
            }
        }
        if (Build.VERSION.SDK_INT >= 33) {
            manager.associate(request, mainExecutor, callback)
        } else {
            @Suppress("DEPRECATION")
            manager.associate(request, callback, null)
        }
    }

    @Deprecated("Companion chooser result on API 26-32")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != COMPANION_REQUEST) return
        if (resultCode != Activity.RESULT_OK) {
            finishAssociation(false)
            return
        }
        if (Build.VERSION.SDK_INT < 33) {
            @Suppress("DEPRECATION")
            val scan = data?.getParcelableExtra<ScanResult>(CompanionDeviceManager.EXTRA_DEVICE)
            val manager = getSystemService(Context.COMPANION_DEVICE_SERVICE) as CompanionDeviceManager
            observePresence(manager, null, scan?.device?.address)
        }
        finishAssociation(true)
    }

    private fun observePresence(manager: CompanionDeviceManager, associationId: Int?, address: String?) {
        if (Build.VERSION.SDK_INT < 31) return
        try {
            if (Build.VERSION.SDK_INT >= 36 && associationId != null) {
                manager.startObservingDevicePresence(
                    ObservingDevicePresenceRequest.Builder().setAssociationId(associationId).build(),
                )
            } else if (address != null) {
                @Suppress("DEPRECATION")
                manager.startObservingDevicePresence(address)
            }
        } catch (_: RuntimeException) {
            // TODO(hw-verify): H4 records OEM/API-level presence behavior; association still succeeded.
        }
    }

    private fun finishAssociation(ok: Boolean) {
        associationResult?.success(ok)
        associationResult = null
    }

    companion object {
        private const val POST_NOTIFICATIONS_REQUEST = 4101
        private const val COMPANION_REQUEST = 4102
    }
}
