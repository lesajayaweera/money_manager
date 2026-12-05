package com.example.money_manager

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.provider.Telephony
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/**
 * Silent background SMS capture for the Auto Capture feature.
 *
 * This receiver only gates the incoming message against the user's sender
 * whitelist and appends the raw message to a bounded pending queue. All
 * parsing, filtering, and storage happens on the Flutter side (on-device).
 *
 * Personal messages from senders outside the whitelist are never touched.
 */
class SmsCaptureReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (Telephony.Sms.Intents.SMS_RECEIVED_ACTION != intent.action) return

        val prefs = prefs(context)
        if (!prefs.getBoolean(KEY_ENABLED, false)) return

        val whitelist = prefs.getStringSet(KEY_WHITELIST, emptySet()) ?: emptySet()
        if (whitelist.isEmpty()) return

        val result = goAsync()
        Thread {
            try {
                val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
                // A long SMS arrives as several parts; join them per sender so
                // the app sees the whole message once, as the inbox stores it.
                val joined = LinkedHashMap<String, Pair<StringBuilder, Long>>()
                for (message in messages) {
                    val sender =
                        message.displayOriginatingAddress ?: message.originatingAddress ?: ""
                    val part = joined.getOrPut(sender) {
                        Pair(StringBuilder(), message.timestampMillis)
                    }
                    part.first.append(message.messageBody ?: "")
                }
                for ((sender, part) in joined) {
                    if (!matchesWhitelist(sender, whitelist)) continue
                    // The message's own (sent) timestamp, which the inbox scan
                    // also reports, so both give the same dedup key.
                    appendCapture(prefs, sender, part.first.toString(), part.second)
                }
            } catch (t: Throwable) {
                Log.w(TAG, "SMS capture failed", t)
            } finally {
                result.finish()
            }
        }.start()
    }

    private fun matchesWhitelist(sender: String, whitelist: Set<String>): Boolean {
        if (sender.isBlank()) return false
        val normalized = sender.lowercase(Locale.ROOT).trim()
        return whitelist.any {
            val entry = it.lowercase(Locale.ROOT).trim()
            normalized == entry || normalized.contains(entry) || entry.contains(normalized)
        }
    }

    private fun appendCapture(
        prefs: SharedPreferences, sender: String, body: String, timestampMillis: Long
    ) = synchronized(QUEUE_LOCK) {
        // Two SMS arriving together are handled on two threads; the lock
        // keeps one from overwriting the other's queue entry.
        val raw = prefs.getString(KEY_PENDING, null)
        val array = if (raw.isNullOrBlank()) JSONArray() else JSONArray(raw)
        val entry = JSONObject()
            .put("sender", sender)
            .put("body", body)
            .put("date", timestampMillis)
        array.put(entry)
        while (array.length() > MAX_PENDING) {
            array.remove(0)
        }
        prefs.edit().putString(KEY_PENDING, array.toString()).commit()
    }

    companion object {
        private const val TAG = "SmsCaptureReceiver"
        const val PREFS_NAME = "moneygrow_sms"
        const val KEY_ENABLED = "capture_enabled"
        const val KEY_WHITELIST = "sender_whitelist"
        const val KEY_PENDING = "pending_captures"
        private const val MAX_PENDING = 500

        /** Guards every read-modify-write of the pending queue. */
        val QUEUE_LOCK = Any()

        fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }
}