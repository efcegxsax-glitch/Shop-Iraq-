package iq.academy.academy_app

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// The floating window (lib/widgets/float_clock.dart): while a timer runs,
/// leaving the app keeps its clock in a small window over other apps.
class MainActivity : FlutterActivity() {
    private var armed = false
    private var channel: MethodChannel? = null

    private fun canFloat(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun params(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val b = PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            b.setAutoEnterEnabled(armed)
            b.setSeamlessResizeEnabled(false)
        }
        return b.build()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val c = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "akadmy/float")
        channel = c
        c.setMethodCallHandler { call, result ->
            when (call.method) {
                "can" -> result.success(canFloat())
                "arm" -> {
                    armed = call.arguments == true && canFloat()
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && canFloat()) {
                        try { setPictureInPictureParams(params()!!) } catch (_: Exception) {}
                    }
                    result.success(armed)
                }
                "enter" -> {
                    var ok = false
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && canFloat()) {
                        ok = try { enterPictureInPictureMode(params()!!) } catch (_: Exception) { false }
                    }
                    result.success(ok)
                }
                else -> result.notImplemented()
            }
        }
    }

    // before Android 12: the home button moves an armed timer to the window
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (armed && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S && canFloat()) {
            try { enterPictureInPictureMode(params()!!) } catch (_: Exception) {}
        }
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPip, newConfig)
        channel?.invokeMethod("floating", inPip)
    }
}
