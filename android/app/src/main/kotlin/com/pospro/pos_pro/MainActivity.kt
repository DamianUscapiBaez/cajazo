package com.pospro.pos_pro

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.Manifest
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Android Classic SPP/ESC-POS. Emparejamiento realizado por el sistema,
 * descubrimiento limitado por tiempo y E/S serializada fuera del hilo UI.
 */
class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val watchdog = Executors.newSingleThreadScheduledExecutor()
    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var connecting: BluetoothSocket? = null
    @Volatile private var connectedAddress: String? = null
    private var permissionResult: MethodChannel.Result? = null
    private var permissionAction: (() -> Unit)? = null
    private var scanResult: MethodChannel.Result? = null
    private var receiver: BroadcastReceiver? = null
    private val found = linkedMapOf<String, Map<String, Any>>()
    private val adapter: BluetoothAdapter?
        get() = getSystemService(BluetoothManager::class.java)?.adapter
    private val spp = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    private fun requiredPermissions(scan: Boolean): Array<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (scan) arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN)
            else arrayOf(Manifest.permission.BLUETOOTH_CONNECT)
        } else if (scan && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        } else emptyArray()

    private fun allowed(scan: Boolean, result: MethodChannel.Result, action: () -> Unit) {
        val missing = requiredPermissions(scan).filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) { action(); return }
        if (permissionResult != null) { result.error("BUSY", "Permiso pendiente", null); return }
        permissionResult = result
        permissionAction = action
        requestPermissions(missing.toTypedArray(), 721)
    }

    private fun readyAdapter(): BluetoothAdapter {
        val a = adapter ?: error("Bluetooth no disponible")
        if (!a.isEnabled) error("Activa Bluetooth en el teléfono")
        return a
    }

    private fun deviceData(d: BluetoothDevice): Map<String, Any> = mapOf(
        "name" to (d.name ?: "Dispositivo Bluetooth"),
        "address" to d.address, "paired" to (d.bondState == BluetoothDevice.BOND_BONDED)
    )

    @Suppress("DEPRECATION")
    private fun beginScan(result: MethodChannel.Result) {
        if (scanResult != null) { result.error("BUSY", "Búsqueda en curso", null); return }
        try {
            val a = readyAdapter()
            scanResult = result
            found.clear()
            a.bondedDevices.forEach { found[it.address] = deviceData(it) }
            val filter = IntentFilter().apply {
                addAction(BluetoothDevice.ACTION_FOUND)
                addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            }
            val r = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    try {
                        when (intent.action) {
                            BluetoothDevice.ACTION_FOUND -> {
                                val d = if (Build.VERSION.SDK_INT >= 33)
                                    intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                                else intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                                if (d != null) found[d.address] = deviceData(d)
                            }
                            BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> finishScan()
                        }
                    } catch (e: Exception) { finishScan(e.message ?: "No se pudo buscar") }
                }
            }
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(r, filter, Context.RECEIVER_EXPORTED)
            else registerReceiver(r, filter)
            receiver = r
            if (a.isDiscovering) {
                // Si Android ya está buscando, recibir los eventos hasta su final.
            } else if (!a.startDiscovery()) {
                finishScan("No se pudo iniciar la búsqueda. Revisa Bluetooth y ubicación.")
                return
            }
            handler.postDelayed(scanTimeout, 16000)
        } catch (e: Exception) {
            if (scanResult != null) finishScan(e.message ?: "Bluetooth no disponible")
            else result.error("BT", e.message, null)
        }
    }

    private val scanTimeout = Runnable { finishScan() }
    private fun finishScan(errorMessage: String? = null) {
        val result = scanResult ?: return
        scanResult = null
        handler.removeCallbacks(scanTimeout)
        receiver?.let { try { unregisterReceiver(it) } catch (_: Exception) {} }
        receiver = null
        try { adapter?.cancelDiscovery() } catch (_: Exception) {}
        if (errorMessage != null) result.error("SCAN", errorMessage, found.values.toList())
        else result.success(found.values.toList())
    }

    private fun closeSocket() {
        val old = socket
        socket = null
        connectedAddress = null
        try { old?.close() } catch (_: Exception) {}
    }

    private fun ensureSocket(address: String): BluetoothSocket {
        if (socket?.isConnected == true && connectedAddress == address) return socket!!
        closeSocket()
        val a = readyAdapter()
        try { a.cancelDiscovery() } catch (_: SecurityException) {}
        val d = a.getRemoteDevice(address)
        if (d.bondState != BluetoothDevice.BOND_BONDED) error("Empareja la impresora en Ajustes de Android")
        val next = d.createRfcommSocketToServiceRecord(spp)
        connecting = next
        val timeout = watchdog.schedule({ try { next.close() } catch (_: Exception) {} }, 15, TimeUnit.SECONDS)
        try {
            next.connect()
            socket = next
            connectedAddress = address
            return next
        } catch (e: Exception) {
            try { next.close() } catch (_: Exception) {}
            throw e
        } finally { timeout.cancel(false); connecting = null }
    }

    private fun io(result: MethodChannel.Result, task: () -> Unit) {
        worker.execute {
            try { task(); runOnUiThread { result.success(null) } }
            catch (e: Exception) {
                closeSocket()
                runOnUiThread { result.error("PRINT", e.message ?: "No se pudo conectar", null) }
            }
        }
    }

    // Efectos de venta: se cargan una vez y suenan sin demora.
    private var sounds: SoundPool? = null
    private val soundIds = HashMap<String, Int>()
    private val soundsReady = HashSet<Int>()
    private var soundWaiting = 0

    private fun loadSounds(): SoundPool {
        sounds?.let { return it }
        val pool = SoundPool.Builder().setMaxStreams(3).setAudioAttributes(
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        ).build()
        pool.setOnLoadCompleteListener { ready, id, status ->
            if (status == 0) {
                soundsReady.add(id)
                if (id == soundWaiting) { soundWaiting = 0; ready.play(id, 1f, 1f, 1, 0, 1f) }
            }
        }
        sounds = pool
        for (name in listOf("add", "scan", "sale", "error")) {
            try {
                val key = FlutterInjector.instance().flutterLoader()
                    .getLookupKeyForAsset("assets/sounds/$name.wav")
                assets.openFd(key).use { soundIds[name] = pool.load(it, 1) }
            } catch (_: Exception) {}
        }
        return pool
    }

    private fun playSound(name: String?) {
        val pool = loadSounds()
        val id = soundIds[name] ?: return
        if (id in soundsReady) pool.play(id, 1f, 1f, 1, 0, 1f) else soundWaiting = id
    }

    /** Separa el producto en el equipo y lo devuelve sobre fondo blanco. */
    private fun cutout(bytes: ByteArray, result: MethodChannel.Result) {
        val photo = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        if (photo == null) { result.error("PHOTO", "Foto inválida", null); return }
        val segmenter = SubjectSegmentation.getClient(
            SubjectSegmenterOptions.Builder().enableForegroundBitmap().build())
        segmenter.process(InputImage.fromBitmap(photo, 0))
            .addOnSuccessListener { found ->
                val subject = found.foregroundBitmap
                if (subject == null) result.error("EMPTY", "Sin producto", null)
                else try {
                    val clean = Bitmap.createBitmap(photo.width, photo.height, Bitmap.Config.ARGB_8888)
                    Canvas(clean).apply { drawColor(Color.WHITE); drawBitmap(subject, 0f, 0f, null) }
                    val out = ByteArrayOutputStream()
                    clean.compress(Bitmap.CompressFormat.JPEG, 90, out)
                    result.success(out.toByteArray())
                } catch (e: Exception) { result.error("PHOTO", e.message, null) }
            }
            .addOnFailureListener { result.error("MODEL", it.message, null) }
            .addOnCompleteListener { segmenter.close() }
    }

    /** Usa la carpeta temporal que ya publica el complemento `printing`. */
    private fun shareFile(name: String, bytes: ByteArray) {
        val folder = File(cacheDir, "share")
        folder.mkdirs()
        // La copia anterior no se queda en el equipo.
        folder.listFiles()?.filter { it.name.endsWith(".cajita") }?.forEach { it.delete() }
        File(folder, name).writeBytes(bytes)
        val uri = Uri.Builder().scheme("content").authority("$packageName.flutter.printing")
            .appendPath("share").appendPath(name).build()
        val send = Intent(Intent.ACTION_SEND).setType("application/octet-stream")
            .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(name, uri)
        startActivity(Intent.createChooser(send, "Enviar copia").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
    }

    // Avisos de stock. Tocarlos abre el inventario o la reposición.
    private class Notice(val title: String, val body: String, val sku: String, val photo: ByteArray?)
    private var pendingNotice: Notice? = null
    private var notices: MethodChannel? = null

    private fun showNotice(notice: Notice) {
        if (StockNotices.allowed(this)) {
            StockNotices.post(this, notice.title, notice.body, notice.sku, notice.photo)
            return
        }
        val asking = pendingNotice != null
        pendingNotice = notice
        if (!asking) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 722)
    }

    /** Lo tocado en el aviso, una sola vez. Nulo si la app se abrió normal. */
    private fun takeTarget(from: Intent?): String? {
        if (from == null || from.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val target = from.getStringExtra(StockNotices.EXTRA)
        from.removeExtra(StockNotices.EXTRA)
        return target
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeTarget(intent)?.let { sku ->
            getSystemService(android.app.NotificationManager::class.java)?.cancel(sku.hashCode())
            notices?.invokeMethod("open", sku)
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/sound").setMethodCallHandler { call, result ->
            if (call.method == "play") { playSound(call.arguments as? String); result.success(null) }
            else result.notImplemented()
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/photo").setMethodCallHandler { call, result ->
            val bytes = call.arguments as? ByteArray
            if (call.method != "cutout") result.notImplemented()
            else if (bytes == null) result.error("PHOTO", "Foto inválida", null)
            else try { cutout(bytes, result) } catch (e: Exception) { result.error("MODEL", e.message, null) }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/share").setMethodCallHandler { call, result ->
            val name = call.argument<String>("name")
            val bytes = call.argument<ByteArray>("bytes")
            if (call.method != "file") result.notImplemented()
            else if (name == null || bytes == null || File(name).name != name) result.error("SHARE", "Archivo inválido", null)
            else try { shareFile(name, bytes); result.success(null) }
            catch (e: Exception) { result.error("SHARE", e.message ?: "No se pudo enviar", null) }
        }
        notices = MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/notify")
        notices?.setMethodCallHandler { call, result ->
            if (call.method == "show") {
                showNotice(Notice(call.argument<String>("title") ?: "Cajita",
                    call.argument<String>("body") ?: "", call.argument<String>("sku") ?: "",
                    call.argument<ByteArray>("photo")))
                result.success(null)
            } else if (call.method == "target") {
                result.success(takeTarget(intent))
            } else if (call.method == "remember") {
                val title = call.argument<String>("title") ?: ""
                StockNotices.remember(applicationContext, title, call.argument<String>("body") ?: "")
                if (title.isNotEmpty() && pendingNotice == null && StockNotices.firstAsk(this))
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 722)
                result.success(null)
            } else result.notImplemented()
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/device").setMethodCallHandler { call, result ->
            // Propio de esta app y de este equipo; no cambia al reinstalar.
            if (call.method == "info") result.success(mapOf(
                "id" to (Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: ""),
                "name" to "${Build.MANUFACTURER} ${Build.MODEL}".take(100)))
            else result.notImplemented()
        }
        Payments.wake(applicationContext)
        MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/payments").setMethodCallHandler { call, result ->
            val app = applicationContext
            when (call.method) {
                "status" -> result.success(Payments.status(app))
                "recent" -> result.success(Payments.recent(app))
                "use" -> { Payments.use(app, call.arguments<List<String>>() ?: emptyList()); result.success(null) }
                "share" -> {
                    Payments.share(app, call.argument<String>("url") ?: "",
                        call.argument<String>("key") ?: "", call.argument<String>("token") ?: "")
                    result.success(null)
                }
                "stop" -> { Payments.stopSharing(app); result.success(null) }
                "settings" -> try {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)); result.success(null)
                } catch (e: Exception) { result.error("PAY", e.message, null) }
                "details" -> try {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.fromParts("package", packageName, null))); result.success(null)
                } catch (e: Exception) { result.error("PAY", e.message, null) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(engine.dartExecutor.binaryMessenger, "cajita/printer").setMethodCallHandler { call, result ->
            when (call.method) {
                "scan" -> allowed(true, result) { beginScan(result) }
                "devices" -> allowed(false, result) {
                    try { result.success(readyAdapter().bondedDevices.map(::deviceData)) }
                    catch (e: Exception) { result.error("BT", e.message, null) }
                }
                "settings" -> {
                    try { startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS)); result.success(null) }
                    catch (e: Exception) { result.error("BT", e.message, null) }
                }
                "status" -> result.success(if (socket?.isConnected == true) connectedAddress else null)
                "connect", "write", "test" -> allowed(false, result) {
                    val address = call.argument<String>("address")
                    if (address == null) { result.error("BT", "Selecciona una impresora", null); return@allowed }
                    val bytes = if (call.method == "write") call.argument<ByteArray>("bytes")
                        else if (call.method == "test") byteArrayOf(27,64) + "${applicationInfo.loadLabel(packageManager)}\nPrueba de impresion\n\n\n".toByteArray()
                        else null
                    if (call.method == "write" && (bytes == null || bytes.isEmpty() || bytes.size > 1024 * 1024)) {
                        result.error("PRINT", "Datos de impresión inválidos", null); return@allowed
                    }
                    io(result) {
                        val linked = ensureSocket(address)
                        if (bytes != null) {
                            val timeout = watchdog.schedule({ try { linked.close() } catch (_: Exception) {} }, 15, TimeUnit.SECONDS)
                            try { linked.outputStream.write(bytes); linked.outputStream.flush() }
                            finally { timeout.cancel(false) }
                        }
                    }
                }
                "disconnect" -> io(result) { closeSocket() }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 722) {
            val notice = pendingNotice
            pendingNotice = null
            if (notice != null && grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
                showNotice(notice)
            return
        }
        if (requestCode == 721) {
            val result = permissionResult ?: return
            val action = permissionAction
            permissionResult = null
            permissionAction = null
            if (grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }) action?.invoke()
            else result.error("PERMISSION", "Permite dispositivos cercanos o ubicación para buscar impresoras", null)
        }
    }

    override fun onDestroy() {
        finishScan()
        permissionResult?.error("BT", "Se cerró la actividad", null)
        permissionResult = null
        permissionAction = null
        try { connecting?.close() } catch (_: Exception) {}
        closeSocket()
        sounds?.release()
        sounds = null
        worker.shutdownNow()
        watchdog.shutdownNow()
        super.onDestroy()
    }
}
