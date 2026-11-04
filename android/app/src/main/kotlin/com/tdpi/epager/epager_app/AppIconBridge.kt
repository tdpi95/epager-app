package com.tdpi.epager.epager_app

import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Handler
import android.os.Looper
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Supplies app images for the board's `app_icon` assets (protocol.md section 6.4) as RGBA pixels;
 * Dart scales and packs them. The notification small icon is only reachable from a notification,
 * so the listener hands each app's first one to [remember], which keeps it as a small PNG in the
 * cache directory. Nothing here is logged: an app id identifies the app.
 */
object AppIconBridge : MethodChannel.MethodCallHandler {
    private const val METHODS = "com.tdpi.epager/app_icons"
    private const val SMALL_ICON_SIZE = 96
    private const val LAUNCHER_ICON_SIZE = 128

    private lateinit var appContext: Context
    private val main = Handler(Looper.getMainLooper())

    // One thread: a `load` right after a `remember` for the same app sees its file.
    private val worker = Executors.newSingleThreadExecutor()

    fun attach(context: Context, messenger: BinaryMessenger) {
        appContext = context.applicationContext
        MethodChannel(messenger, METHODS).setMethodCallHandler(this)
    }

    /** Keeps the small icon of the notification's app if none is stored yet. */
    fun remember(notification: StatusBarNotification) {
        if (!::appContext.isInitialized) return
        val file = smallIconFile(notification.packageName)
        if (file.exists()) return
        worker.execute { storeSmallIcon(notification, file) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "load") {
            result.notImplemented()
            return
        }
        val appId = call.argument<String>("appId")
        val kind = call.argument<String>("kind")
        if (appId == null || kind == null) {
            result.error("bad_args", "appId and kind are required", null)
            return
        }
        worker.execute {
            val image = try {
                when (kind) {
                    "smallIcon" -> loadSmallIcon(appId)
                    "launcher" -> loadLauncherIcon(appId)
                    else -> null
                }
            } catch (_: RuntimeException) {
                null // a broken drawable of another app: the board keeps its category icon
            }
            main.post { result.success(image) }
        }
    }

    private fun smallIconFile(appId: String): File {
        val safe = if (appId.all { it.isLetterOrDigit() || it == '.' || it == '_' }) {
            appId
        } else {
            appId.hashCode().toUInt().toString(16)
        }
        return File(File(appContext.cacheDir, "app_icons").apply { mkdirs() }, "$safe.png")
    }

    private fun storeSmallIcon(notification: StatusBarNotification, file: File) {
        try {
            val drawable = notification.notification.smallIcon?.loadDrawable(appContext) ?: return
            val bitmap = render(drawable, SMALL_ICON_SIZE)
            file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        } catch (_: RuntimeException) {
            file.delete()
        }
    }

    private fun loadSmallIcon(appId: String): Map<String, Any>? {
        val file = smallIconFile(appId)
        if (!file.exists()) {
            // The app was seen before this process started: its notification may still be active.
            AndroidNotificationBridge.activeNotifications()
                .firstOrNull { it.packageName == appId }
                ?.let { storeSmallIcon(it, file) }
        }
        val bitmap = BitmapFactory.decodeFile(file.path) ?: return null
        return toRgba(bitmap)
    }

    private fun loadLauncherIcon(appId: String): Map<String, Any>? {
        val drawable = try {
            appContext.packageManager.getApplicationIcon(appId)
        } catch (_: PackageManager.NameNotFoundException) {
            return null
        }
        return toRgba(render(drawable, LAUNCHER_ICON_SIZE))
    }

    /** Draws [drawable] with its alpha kept, longest side [size], aspect ratio kept. */
    private fun render(drawable: Drawable, size: Int): Bitmap {
        val w = drawable.intrinsicWidth.takeIf { it > 0 } ?: size
        val h = drawable.intrinsicHeight.takeIf { it > 0 } ?: size
        val scale = size.toFloat() / max(w, h)
        val bw = max(1, (w * scale).roundToInt())
        val bh = max(1, (h * scale).roundToInt())
        val bitmap = Bitmap.createBitmap(bw, bh, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, bw, bh)
        drawable.draw(Canvas(bitmap))
        return bitmap
    }

    /** `getPixels` gives non-premultiplied ARGB; Dart wants RGBA bytes. */
    private fun toRgba(bitmap: Bitmap): Map<String, Any> {
        val pixels = IntArray(bitmap.width * bitmap.height)
        bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
        val rgba = ByteArray(pixels.size * 4)
        for ((i, p) in pixels.withIndex()) {
            rgba[i * 4] = (p shr 16).toByte()
            rgba[i * 4 + 1] = (p shr 8).toByte()
            rgba[i * 4 + 2] = p.toByte()
            rgba[i * 4 + 3] = (p ushr 24).toByte()
        }
        return mapOf("width" to bitmap.width, "height" to bitmap.height, "rgba" to rgba)
    }
}
