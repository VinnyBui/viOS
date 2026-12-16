package com.vinhbui.vios

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject
import java.security.MessageDigest

/**
 * Keeps payment notifications from Google Wallet and Samsung Wallet and
 * starts [WalletBackgroundRunner] to log them as transactions. What the
 * background run can't log waits until the app is next opened, when Dart
 * reads it (see [WalletInbox]).
 *
 * Android hands a notification listener every notification on the phone;
 * there's no way to ask for one app's only. Anything not posted by a wallet
 * in [WALLET_PACKAGES] is dropped here, unread and unstored.
 */
class WalletNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val posted = sbn ?: return
        if (posted.packageName !in WALLET_PACKAGES) return
        // Nobody signed in on this phone: the payment isn't anyone's to keep.
        if (!WalletInbox.signedIn(this)) return
        if (posted.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val extras = posted.notification.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString().orEmpty()
        if (title.isBlank() && text.isBlank() && bigText.isBlank()) return

        // A wallet that updates a notification in place ("Pending" to final)
        // keeps its key, so the update lands on the same id and overwrites
        // the entry. The `when` is kept in the hash because a wallet that
        // reuses one key for every payment would otherwise merge them; it
        // stays put across reposts and falls back to postTime when unset.
        val at = posted.notification.`when`.takeIf { it > 0 } ?: posted.postTime
        val id = sha1("${posted.packageName}|$at|${posted.key}")

        // A Keystore that can't seal it means the payment isn't kept, rather
        // than kept as plain text or crashing the listener.
        val kept = runCatching {
            WalletInbox.add(
                this,
                id,
                JSONObject()
                    .put("id", id)
                    .put("package", posted.packageName)
                    .put("title", title)
                    .put("text", text)
                    .put("bigText", bigText)
                    .put("postedAt", at),
            )
        }.isSuccess
        if (!kept) return

        // Log it now, while viOS is closed; the inbox keeps it if that fails.
        WalletBackgroundRunner.run(this)
        MainActivity.notifyInboxChanged()
    }

    private fun sha1(value: String): String =
        MessageDigest.getInstance("SHA-1")
            .digest(value.toByteArray())
            .joinToString("") { "%02x".format(it) }

    companion object {
        val WALLET_PACKAGES = setOf(
            "com.google.android.apps.walletnfcrel", // Google Wallet
            "com.samsung.android.spay", // Samsung Wallet
        )
    }
}

/** Wallet notifications waiting for the app, kept in their own prefs file. */
object WalletInbox {
    private const val FILE = "vios_wallet_inbox"

    // Kept apart from the inbox so counting and trimming entries never
    // touch it. Unset means nobody has signed in yet: collect nothing.
    private const val STATE = "vios_wallet_state"
    private const val SIGNED_IN = "signed_in"

    // The oldest go first past this; a wallet sends a few a day at most.
    private const val MAX = 200
    private const val MAX_AGE_MS = 60L * 24 * 60 * 60 * 1000

    private fun prefs(context: Context) =
        context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    private fun state(context: Context) =
        context.getSharedPreferences(STATE, Context.MODE_PRIVATE)

    @Synchronized
    fun signedIn(context: Context): Boolean =
        state(context).getBoolean(SIGNED_IN, false)

    /** Signing out empties the inbox: those payments belonged to that user. */
    @Synchronized
    fun setSignedIn(context: Context, signedIn: Boolean) {
        state(context).edit().putBoolean(SIGNED_IN, signedIn).apply()
        if (!signedIn) prefs(context).edit().clear().apply()
    }

    @Synchronized
    fun add(context: Context, id: String, entry: JSONObject) {
        val kept = read(context).toMutableMap()
        kept[id] = entry.toString()
        // Waiting payments past the importer's 60 days are never logged; don't
        // keep their text on the phone either.
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        kept.entries.removeAll { it.key != id && postedAt(it.value) < cutoff }
        // The oldest go first past the cap; an update to an entry already
        // kept doesn't grow the inbox.
        if (kept.size > MAX) {
            kept.entries
                .filter { it.key != id }
                .sortedBy { postedAt(it.value) }
                .take(kept.size - MAX)
                .forEach { kept.remove(it.key) }
        }
        write(context, kept)
    }

    @Synchronized
    fun pending(context: Context): List<String> = read(context).values.toList()

    @Synchronized
    fun remove(context: Context, ids: List<String>) {
        val kept = read(context).toMutableMap()
        ids.forEach { kept.remove(it) }
        write(context, kept)
    }

    /**
     * What's waiting, id to JSON, decrypted. Entries saved before encryption
     * existed are read as they are and sealed on the next write; entries that
     * can't be decrypted are dropped.
     */
    private fun read(context: Context): Map<String, String> {
        val prefs = prefs(context)
        val plain = LinkedHashMap<String, String>()
        var needsWrite = false
        for ((id, stored) in prefs.all) {
            val text = (stored as? String)?.let { WalletCrypto.decrypt(it) }
            if (text == null) {
                needsWrite = true
                continue
            }
            if (!WalletCrypto.isEncrypted(stored as String)) needsWrite = true
            plain[id] = text
        }
        if (needsWrite) write(context, plain)
        return plain
    }

    private fun write(context: Context, entries: Map<String, String>) {
        val editor = prefs(context).edit().clear()
        entries.forEach { (id, json) -> editor.putString(id, WalletCrypto.encrypt(json)) }
        editor.apply()
    }

    private fun postedAt(json: String): Long =
        runCatching { JSONObject(json).optLong("postedAt") }.getOrDefault(0L)
}
