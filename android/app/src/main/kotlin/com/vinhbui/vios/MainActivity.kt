package com.vinhbui.vios

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vios/wallet")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pending" -> result.success(WalletInbox.pending(this))
                    "remove" -> {
                        WalletInbox.remove(this, call.argument<List<String>>("ids").orEmpty())
                        result.success(null)
                    }
                    "hasAccess" -> result.success(
                        Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                            .orEmpty()
                            .split(':')
                            .any { ComponentName.unflattenFromString(it)?.packageName == packageName },
                    )
                    "openAccessSettings" -> {
                        val component = ComponentName(this, WalletNotificationListener::class.java)
                        val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                            .putExtra(
                                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                                component.flattenToString(),
                            )
                        val opened = runCatching { startActivity(detail) }.isSuccess ||
                            runCatching {
                                startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            }.isSuccess
                        result.success(opened)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
