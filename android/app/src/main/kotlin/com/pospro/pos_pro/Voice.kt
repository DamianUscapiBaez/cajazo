package com.pospro.pos_pro

import android.content.Context
import android.speech.tts.TextToSpeech
import java.util.Locale

/** La voz de Cajito: usa la que trae el celular. Si no hay, se queda callado. */
class Voice(private val context: Context) {
    private var engine: TextToSpeech? = null
    private var ready = false
    private var waiting: String? = null

    fun say(text: String) {
        val current = engine
        if (current == null) {
            waiting = text
            engine = TextToSpeech(context) { status -> start(status) }
        } else if (ready) {
            current.speak(text, TextToSpeech.QUEUE_FLUSH, null, "cajito")
        } else {
            waiting = text
        }
    }

    private fun start(status: Int) {
        val current = engine ?: return
        if (status != TextToSpeech.SUCCESS) return
        val found = listOf(Locale("es", "PE"), Locale("es", "US"), Locale("es", "MX"), Locale("es"))
            .firstOrNull { current.isLanguageAvailable(it) >= TextToSpeech.LANG_AVAILABLE } ?: return
        current.setLanguage(found)
        current.setSpeechRate(0.92f)
        ready = true
        waiting?.let { say(it) }
        waiting = null
    }

    fun stop() {
        waiting = null
        engine?.stop()
    }

    fun close() {
        engine?.shutdown()
        engine = null
        ready = false
    }
}
