package com.vinhbui.vios

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        WalletBackgroundRunner.cancel()
        channel = WalletChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    companion object {
        // The open app's channel, so a payment kept (or logged) in the
        // background can tell Dart to refresh. Null while viOS isn't open.
        @Volatile
        private var channel: MethodChannel? = null

        /** Whether the app's own engine is alive to log payments itself. */
        val isOpen: Boolean get() = channel != null

        /** Safe from any thread; does nothing when the app isn't open. */
        fun notifyInboxChanged() {
            val open = channel ?: return
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                open.invokeMethod("inboxChanged", null)
            }
        }
    }
}
