package com.vinhbui.vios

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Logs waiting wallet payments while viOS is closed: runs `walletBackgroundMain`
 * (lib/wallet_background.dart) in a headless Flutter engine. Everything here
 * happens on the main thread.
 */
object WalletBackgroundRunner {
    // A run that never says it's done (no network, a hung call) is cut off.
    private const val TIMEOUT_MS = 60_000L

    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    private var engine: FlutterEngine? = null
    private var runAgain = false

    // Bumped on every start, so a loader callback from a run that already
    // timed out can't build a second engine.
    private var generation = 0
    private var appContext: Context? = null
    private val timeout = Runnable { stop(restart = true) }

    /** Starts a run, or asks the current one to go round again. */
    fun run(context: Context) {
        val app = context.applicationContext
        handler.post { start(app) }
    }

    /**
     * The app opened: stop any headless run so two engines never share the
     * session. The app's own sync logs whatever the run hadn't, and
     * wallet_key stops anything logged twice.
     */
    fun cancel() {
        handler.post {
            runAgain = false
            stop(restart = false)
        }
    }

    /** Called when Dart reports `done`. */
    fun finish() {
        handler.post { stop(restart = true) }
    }

    private fun start(app: Context) {
        // The open app logs it (inboxChanged). Two engines sharing one session
        // could each refresh the token and sign the user out.
        if (MainActivity.isOpen && !running) {
            MainActivity.notifyInboxChanged()
            return
        }
        if (running) {
            // A payment that arrived mid-run may have missed its inbox read.
            runAgain = true
            return
        }
        appContext = app
        running = true
        runAgain = false
        val mine = ++generation
        handler.postDelayed(timeout, TIMEOUT_MS)

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationCompleteAsync(app, null, handler) {
            if (!running || mine != generation) return@ensureInitializationCompleteAsync
            val flutterEngine = FlutterEngine(app)
            engine = flutterEngine
            WalletChannel.register(app, flutterEngine.dartExecutor.binaryMessenger)
            flutterEngine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:vi_os/wallet_background.dart",
                    "walletBackgroundMain",
                ),
            )
        }
    }

    private fun stop(restart: Boolean) {
        if (!running) return
        handler.removeCallbacks(timeout)
        engine?.destroy()
        engine = null
        running = false
        // The app, if it's open, shows what the run added.
        MainActivity.notifyInboxChanged()
        val again = runAgain
        runAgain = false
        if (restart && again) {
            appContext?.let { start(it) }
        }
    }
}
