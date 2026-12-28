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
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.drawable.Icon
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

    const val EXTRA = "cajazo_stock"

    private fun open(context: Context, target: String, code: Int): PendingIntent =
        PendingIntent.getActivity(context, code,
            Intent(context, MainActivity::class.java).putExtra(EXTRA, target)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    /** Foto cuadrada con esquinas suaves, como la muestra Android en sus avisos. */
    private fun thumbnail(bytes: ByteArray?): Bitmap? = try {
        val photo = bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
        if (photo == null) null else {
            val size = 192
            val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val area = RectF(0f, 0f, size.toFloat(), size.toFloat())
            val scale = minOf(size.toFloat() / photo.width, size.toFloat() / photo.height)
            val w = photo.width * scale
            val h = photo.height * scale
            Canvas(out).apply {
                clipPath(Path().apply { addRoundRect(area, 36f, 36f, Path.Direction.CW) })
                drawColor(Color.WHITE)
                drawBitmap(photo, null, RectF((size - w) / 2, (size - h) / 2,
                    (size + w) / 2, (size + h) / 2), Paint(Paint.FILTER_BITMAP_FLAG))
            }
            out
        }
    } catch (_: Exception) { null }

    fun post(context: Context, title: String, body: String, sku: String = "",
             photo: ByteArray? = null, id: Int = (sku.ifEmpty { title }).hashCode()) {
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
        thumbnail(photo)?.let { builder.setLargeIcon(it) }
        val action = if (sku.isEmpty()) open(context, "", 1) else open(context, sku, id)
        builder.addAction(Notification.Action.Builder(null as Icon?,
            if (sku.isEmpty()) "Ver inventario" else "Agregar stock", action).build())
        manager.notify(id, builder.setSmallIcon(R.drawable.ic_stat_cajazo)
            .setColor(0xFF0067AC.toInt()).setContentTitle(title)
            .setContentText(body.replace("\n", ", "))
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(open(context, "", 1)).setAutoCancel(true).build())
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
        if (title.isNotEmpty()) post(context, title, prefs(context).getString("body", "").orEmpty(), id = SUMMARY_ID)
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
