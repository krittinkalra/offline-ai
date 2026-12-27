package com.writecream.offlineai

import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// The app's activity. The launcher opens it through one of the activity
// aliases in AndroidManifest.xml: .MainActivity has the standard icon, and
// .IconMidnight etc. the Supporter icons. Only one alias is enabled at a time.
class OfflineAiActivity : FlutterActivity() {
    private val icons = listOf("midnight", "sunset", "forest", "grape")

    override fun onCreate(savedInstanceState: Bundle?) {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "offline_ai/app_icon")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "get" -> result.success(icons.firstOrNull { isEnabled(alias(it)) })
                    "set" -> {
                        val chosen = call.arguments as String?
                        if (chosen != null && chosen !in icons) {
                            result.success(false)
                        } else {
                            // Enable the new alias before disabling the old one,
                            // so the app always has a launcher entry.
                            setEnabled(alias(chosen), true)
                            for (other in listOf<String?>(null) + icons) {
                                if (other != chosen) setEnabled(alias(other), false)
                            }
                            result.success(true)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // The device's name for Multiple devices; Dart's hostname is just
        // "localhost" on Android.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "offline_ai/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "name") result.success(deviceName()) else result.notImplemented()
            }
    }

    // The name set in Settings > About phone, else the maker and model.
    private fun deviceName(): String {
        Settings.Global.getString(contentResolver, "device_name")
            ?.takeIf { it.isNotBlank() }
            ?.let { return it }
        val maker = Build.MANUFACTURER.replaceFirstChar(Char::uppercase)
        return if (Build.MODEL.startsWith(maker, ignoreCase = true)) Build.MODEL
        else "$maker ${Build.MODEL}"
    }

    private fun alias(icon: String?) = ComponentName(
        this,
        "$packageName." + (icon?.let { "Icon" + it.replaceFirstChar(Char::uppercase) } ?: "MainActivity"),
    )

    private fun isEnabled(component: ComponentName): Boolean =
        when (packageManager.getComponentEnabledSetting(component)) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            // Default: as declared in the manifest, where only .MainActivity is enabled.
            else -> component.className.endsWith(".MainActivity")
        }

    private fun setEnabled(component: ComponentName, enabled: Boolean) {
        packageManager.setComponentEnabledSetting(
            component,
            if (enabled) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
    }
}
