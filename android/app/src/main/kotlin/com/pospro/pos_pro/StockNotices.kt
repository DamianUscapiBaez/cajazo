package com.pospro.pos_pro

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import java.util.Calendar

/**
 * Avisos de inventario. El inmediato sale al vender; el resumen de la mañana
 * funciona con la app cerrada, con lo último que Cajazo dejó anotado.
 */
object StockNotices {
    private const val CHANNEL = "stock_alerts"
    private const val HOUR = 9
    private const val SUMMARY_ID = 9001

    private fun prefs(context: Context) =
        context.getSharedPreferences("cajazo_stock", Context.MODE_PRIVATE)

    fun allowed(context: Context): Boolean = Build.VERSION.SDK_INT < 33 ||
        context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun post(context: Context, title: String, body: String, id: Int = title.hashCode()) {
        if (!allowed(context)) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.deleteNotificationChannel("stock")
            // Importancia alta: aparece arriba de la pantalla y suena.
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "Avisos de inventario", NotificationManager.IMPORTANCE_HIGH))
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        val open = PendingIntent.getActivity(context, 0,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        manager.notify(id, builder.setSmallIcon(R.drawable.ic_stat_cajazo)
            .setColor(0xFF0067AC.toInt()).setContentTitle(title)
            .setContentText(body.replace("\n", ", "))
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(open).setAutoCancel(true).build())
    }

    /** Guarda el pendiente de hoy. Vacío: no queda nada que recordar. */
    fun remember(context: Context, title: String, body: String) {
        prefs(context).edit().putString("title", title).putString("body", body).apply()
        schedule(context)
    }

    /** Verdadero solo la primera vez, para no insistir con el permiso. */
    fun firstAsk(context: Context): Boolean {
        if (allowed(context) || prefs(context).getBoolean("asked", false)) return false
        prefs(context).edit().putBoolean("asked", true).apply()
        return true
    }

    fun showSummary(context: Context) {
        val title = prefs(context).getString("title", "").orEmpty()
        if (title.isNotEmpty()) post(context, title, prefs(context).getString("body", "").orEmpty(), SUMMARY_ID)
    }

    fun schedule(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = PendingIntent.getBroadcast(context, 0,
            Intent(context, StockReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        if (prefs(context).getString("title", "").isNullOrEmpty()) { alarms.cancel(intent); return }
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, HOUR); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        // Hora aproximada: gasta menos batería y no pide permisos especiales.
        alarms.setInexactRepeating(AlarmManager.RTC_WAKEUP, next.timeInMillis,
            AlarmManager.INTERVAL_DAY, intent)
    }
}

/** Resumen de la mañana. Android borra las alarmas al reiniciar: se vuelven a poner. */
class StockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) StockNotices.schedule(context)
        else StockNotices.showSummary(context)
    }
}
