package com.pospro.pos_pro

/** Un pago recibido, leído del texto de un aviso. */
data class PaymentRead(val sender: String, val cents: Long, val code: String)

/**
 * Reconoce solo dinero que llega. Ejemplos:
 *   "Yape! Juan P. te envió un pago por S/ 180. El cód. de seguridad es: 849"
 *   "Juan Pérez te plineó S/20.00"
 * Pagos enviados, solicitudes y promociones no coinciden.
 */
object PaymentText {
    // "15,50" es dudoso: no se lee antes que leerlo mal.
    private const val AMOUNT = """S/\.?\s*(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?(?!\d|[.,]\d)"""
    private const val VERB =
        """(?:te envi[oó](?: un pago| un plin| dinero)?|te yape[oó]|te pline[oó]|te ha (?:plineado|yapeado))"""
    private val sent = Regex("""(.*?)\s*\b$VERB\s*(?:por|de|con)?:?\s*$AMOUNT""", RegexOption.IGNORE_CASE)
    private val got = Regex(
        """\b(?:recibiste|has recibido)(?: un)? (?:plin|yape|yapeo)\s*(?:por|de)?:?\s*$AMOUNT(?:\s+de\s+([^.\n]+))?""",
        RegexOption.IGNORE_CASE)
    private val code = Regex("""seguridad(?: es)?\s*:?\s*(\d{3,8})""", RegexOption.IGNORE_CASE)

    fun read(text: String): PaymentRead? {
        val clean = text.replace('\u00a0', ' ').replace(Regex("""\s+"""), " ").trim()
        val first = sent.find(clean)
        val second = if (first == null) got.find(clean) else null
        val (sender, whole, part) = when {
            first != null -> Triple(first.groupValues[1], first.groupValues[2], first.groupValues[3])
            second != null -> Triple(second.groupValues[3], second.groupValues[1], second.groupValues[2])
            else -> return null
        }
        val soles = whole.replace(",", "").toLongOrNull() ?: return null
        val cents = soles * 100 + part.padEnd(2, '0').toLong()
        if (cents <= 0 || cents > 100_000_000) return null
        val name = sender.replace(Regex("""^.*(?:Yape!|Plin!|:)\s*""", RegexOption.IGNORE_CASE), "")
            .replace(Regex("""^(?:Confirmaci[oó]n de Pago|Interbank|BBVA(?: Per[uú])?|Scotiabank|Yape|Plin)\b[\s:|]*""",
                RegexOption.IGNORE_CASE), "").trim().take(60)
        return PaymentRead(name, cents, code.find(clean)?.groupValues?.get(1) ?: "")
    }
}
