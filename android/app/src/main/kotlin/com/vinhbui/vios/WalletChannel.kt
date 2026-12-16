package com.vinhbui.vios

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The `vios/wallet` channel, shared by the app's engine ([MainActivity]) and
 * the headless one [WalletBackgroundRunner] starts, so Dart reads the same
 * inbox either way.
 */
object WalletChannel {
    const val NAME = "vios/wallet"

    fun register(context: Context, messenger: BinaryMessenger): MethodChannel {
        val channel = MethodChannel(messenger, NAME)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pending" -> result.success(WalletInbox.pending(context))
                "remove" -> {
                    WalletInbox.remove(context, call.argument<List<String>>("ids").orEmpty())
                    result.success(null)
                }
                "setSignedIn" -> {
                    val signedIn = call.argument<Boolean>("signedIn") ?: false
                    WalletInbox.setSignedIn(context, signedIn)
                    // A run already going would log under the session that just ended.
                    if (!signedIn) WalletBackgroundRunner.cancel()
                    result.success(null)
                }
                "hasAccess" -> result.success(
                    Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
                        .orEmpty()
                        .split(':')
                        .any { ComponentName.unflattenFromString(it)?.packageName == context.packageName },
                )
                "openAccessSettings" -> result.success(openAccessSettings(context))
                // The headless run is finished; its engine can go.
                "done" -> {
                    result.success(null)
                    WalletBackgroundRunner.finish()
                }
                else -> result.notImplemented()
            }
        }
        return channel
    }

    private fun openAccessSettings(context: Context): Boolean {
        val component = ComponentName(context, WalletNotificationListener::class.java)
        val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
            .putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                component.flattenToString(),
            )
        val list = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
        if (context !is Activity) {
            detail.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            list.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return runCatching { context.startActivity(detail) }.isSuccess ||
            runCatching { context.startActivity(list) }.isSuccess
    }
}
