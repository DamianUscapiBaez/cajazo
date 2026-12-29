# Textos para Google Play

**Nombre** (máx. 30)

Cajita: ventas e inventario

**Descripción corta** (máx. 80)

Vende, cobra y controla el stock de tu negocio, incluso sin Internet.

**Descripción completa**

Cajita es un punto de venta para bodegas, tiendas de ropa, ferreterías, librerías y otros negocios pequeños. Controla tu stock por talla, color, peso o unidad. Tus datos se guardan en tu celular y puedes vender sin Internet.

VENDE RÁPIDO
• Escanea códigos de barras con la cámara y ve el total al instante
• Vende por unidad, por peso o por medida
• Cobra en efectivo o con otros medios de pago, muestra tu QR y anota el número de operación
• Vende al crédito y registra los abonos

CONTROLA TU INVENTARIO
• Productos con foto, categorías, marcas y variantes
• Lotes y fechas de vencimiento
• Alertas de stock bajo y movimientos de cada producto

LLEVA TUS CUENTAS
• Apertura y cierre de caja
• Historial de ventas y reportes
• Cotizaciones, recibos y catálogo en PDF
• Copia de seguridad de tus datos

Importante: los comprobantes son internos, no son facturas electrónicas. Cajita no confirma pagos: revisa siempre que el dinero llegó a tu cuenta.

**Categoría:** Empresa · **Gratis** · **Anuncios:** no

# Seguridad de los datos

Vale para la versión sin Supabase, que es la que genera `bash tool/celular.sh tienda`.

- Ventas, clientes, productos y fotos: se quedan en el celular. No se recopilan.
- El lector de códigos (ML Kit, de Google) envía datos técnicos. Declara **Sí recopila**:
  - Información y rendimiento de la app: diagnósticos.
  - Dispositivo u otros ID: identificador de la instalación.
  - Finalidad: estadísticas. Cifrado en tránsito: sí. Compartido con terceros: no.
- La app no crea cuentas en esta versión.

Revisa cada respuesta antes de enviarla: la declaración es tuya.

# Acceso para el revisor

No pide usuario ni contraseña. Para probar: crear un producto, abrir caja y registrar una venta.
