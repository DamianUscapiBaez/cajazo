package com.pospro.pos_pro

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Lee los avisos de Yape y de los bancos con Plin. Los demás ni se abren. */
class PaymentListener : NotificationListenerService() {
    override fun onListenerConnected() {
        // Lo que llegó mientras el lector estaba apagado.
        try { activeNotifications?.forEach(::take) } catch (_: Exception) {}
        Payments.flush(applicationContext)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try { sbn?.let(::take) } catch (_: Exception) {}
    }

    private fun take(sbn: StatusBarNotification) {
        val app = Payments.apps[sbn.packageName] ?: return
        if (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        val extras = sbn.notification.extras
        fun part(key: String) = extras.getCharSequence(key)?.toString().orEmpty()
        val body = part(Notification.EXTRA_BIG_TEXT).ifEmpty { part(Notification.EXTRA_TEXT) }
        val title = part(Notification.EXTRA_TITLE)
        // Algunos avisos ponen el nombre en el título y el resto en el texto.
        val read = PaymentText.read(body)?.takeIf { it.sender.isNotEmpty() }
            ?: PaymentText.read("$title $body") ?: PaymentText.read(body)
        if (read == null) {
            if (app == "yape" || body.contains("plin", true)) Payments.unread(applicationContext, "$title | $body")
            return
        }
        Payments.add(applicationContext, app, read, sbn.postTime, "${sbn.key}|$body")
    }
}

/** Pagos leídos en este celular y, si se activó, su envío a la propia cuenta. */
object Payments {
    val apps = mapOf(
        "com.bcp.innovacxion.yapeapp" to "yape",
        "pe.com.interbank.mobilebanking" to "plin",
        "com.bbva.nxt_peru" to "plin",
        "pe.com.scotiabank.blpm.android.client" to "plin")
    private const val KEEP = 48 * 3600_000L
    private val worker = Executors.newSingleThreadScheduledExecutor()

    private fun prefs(c: Context) = c.getSharedPreferences("cajazo_payments", Context.MODE_PRIVATE)
    private fun component(c: Context) = ComponentName(c, PaymentListener::class.java)

    fun declared(c: Context) = try {
        c.packageManager.getServiceInfo(component(c), 0); true
    } catch (_: Exception) { false }

    fun granted(c: Context): Boolean =
        Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners").orEmpty()
            .split(':').any { ComponentName.unflattenFromString(it) == component(c) }

    fun wake(c: Context) {
        if (declared(c) && granted(c)) try {
            NotificationListenerService.requestRebind(component(c))
        } catch (_: Exception) {}
    }

    @Synchronized private fun all(c: Context): JSONArray =
        try { JSONArray(prefs(c).getString("list", "[]")) } catch (_: Exception) { JSONArray() }

    @Synchronized private fun edit(c: Context, change: (MutableList<JSONObject>) -> Unit) {
        val old = all(c)
        val items = MutableList(old.length()) { old.getJSONObject(it) }
        change(items)
        val limit = System.currentTimeMillis() - KEEP
        items.removeAll { it.getLong("at") < limit }
        prefs(c).edit().putString("list", JSONArray(items.takeLast(80)).toString()).apply()
    }

    fun unread(c: Context, text: String) =
        prefs(c).edit().putString("unread", text.take(240)).apply()

    fun add(c: Context, app: String, pay: PaymentRead, at: Long, source: String) {
        val mark = MessageDigest.getInstance("SHA-256").digest(source.toByteArray())
            .joinToString("") { "%02x".format(it) }.take(24)
        var added = false
        edit(c) { items ->
            // El mismo aviso puede publicarse dos veces en pocos segundos.
            if (items.none { it.optString("mark") == mark && Math.abs(it.getLong("at") - at) < 120_000 }) {
                items.add(JSONObject().put("id", "$mark-$at").put("mark", mark).put("app", app)
                    .put("sender", pay.sender).put("cents", pay.cents).put("code", pay.code).put("at", at))
                added = true
            }
        }
        if (added) { prefs(c).edit().remove("unread").apply(); flush(c) }
    }

    fun recent(c: Context): List<Map<String, Any>> {
        val list = all(c)
        return (0 until list.length()).map { list.getJSONObject(it) }.filter { !it.optBoolean("used") }
            .map { mapOf("id" to it.getString("id"), "app" to it.getString("app"),
                "sender" to it.getString("sender"), "cents" to it.getLong("cents"),
                "code" to it.getString("code"), "at" to it.getLong("at")) }
    }

    fun use(c: Context, ids: List<String>) =
        edit(c) { items -> items.forEach { if (it.getString("id") in ids) it.put("used", true) } }

    fun status(c: Context): Map<String, Any> = mapOf(
        "available" to declared(c), "granted" to granted(c),
        "sharing" to prefs(c).contains("token"), "unread" to prefs(c).getString("unread", "").orEmpty())

    fun share(c: Context, url: String, key: String, token: String) {
        // Solo lo que llegue desde ahora.
        edit(c) { items -> items.forEach { it.put("sent", true) } }
        prefs(c).edit().putString("url", url).putString("key", key).putString("token", token).apply()
    }

    fun stopSharing(c: Context) = prefs(c).edit().remove("url").remove("key").remove("token").apply()

    /** Envía lo pendiente. Sin Internet, insiste cada 20 segundos. */
    fun flush(c: Context) { worker.execute { send(c) } }

    private fun send(c: Context) {
        val p = prefs(c)
        val token = p.getString("token", null) ?: return
        val url = p.getString("url", null) ?: return
        val key = p.getString("key", null) ?: return
        val list = all(c)
        for (i in 0 until list.length()) {
            val item = list.getJSONObject(i)
            if (item.optBoolean("sent")) continue
            val body = JSONObject().put("p_key", token).put("p_id", item.getString("id"))
                .put("p_app", item.getString("app")).put("p_sender", item.getString("sender"))
                .put("p_cents", item.getLong("cents")).put("p_code", item.getString("code"))
                .put("p_at", item.getLong("at"))
            val status = try { post("$url/rest/v1/rpc/push_payment", key, body.toString()) } catch (_: Exception) { 0 }
            if (status == 0 || status == 429 || status >= 500) {
                worker.schedule({ send(c) }, 20, TimeUnit.SECONDS)
                return
            }
            val id = item.getString("id")
            edit(c) { items -> items.forEach { if (it.getString("id") == id) it.put("sent", true) } }
        }
    }

    private fun post(address: String, key: String, body: String): Int {
        val link = URL(address).openConnection() as HttpURLConnection
        try {
            link.requestMethod = "POST"
            link.connectTimeout = 10_000
            link.readTimeout = 10_000
            link.doOutput = true
            link.setRequestProperty("apikey", key)
            link.setRequestProperty("Content-Type", "application/json")
            link.outputStream.use { it.write(body.toByteArray()) }
            return link.responseCode
        } finally { link.disconnect() }
    }
}
