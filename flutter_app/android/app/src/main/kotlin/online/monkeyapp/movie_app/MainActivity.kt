package online.monkeyapp.movie_app

import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var ready = false
    private var pending: ((Boolean) -> Unit)? = null
    private var generation = 0
    private val timeout = Runnable { shutdownVoice() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "monkey/offline/tools")
            .setMethodCallHandler { call, result ->
                if (call.method != "prepare") {
                    result.notImplemented()
                } else {
                    OfflineTools.prepare(applicationContext, call.arguments == true, result)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "monkey/academy/speech")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "stop" -> {
                        stopVoice()
                        result.success(null)
                    }
                    "speak" -> {
                        val args = call.arguments as? List<*>
                        val lang = args?.getOrNull(0) as? String
                        val text = args?.getOrNull(1) as? String
                        if (lang == null || lang !in listOf("en", "es") || text.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            speak(lang, text, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun speak(lang: String, text: String, result: MethodChannel.Result) {
        stopVoice()
        val play: (Boolean) -> Unit = { available ->
            val engine = tts
            val success = available && engine != null && runCatching {
                // Only use installed voices. No cloud TTS for phrases from a conversation.
                val voice = engine.voices.orEmpty()
                    .filter { it.locale.language == lang && !it.isNetworkConnectionRequired }
                    .maxByOrNull { it.quality }
                voice != null && engine.setVoice(voice) == TextToSpeech.SUCCESS &&
                    engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "lesson") == TextToSpeech.SUCCESS
            }.getOrDefault(false)
            result.success(success)
        }
        if (ready) return play(true)
        pending = play
        if (tts != null) return
        val attempt = ++generation
        handler.postDelayed(timeout, 8000)
        try {
            tts = TextToSpeech(applicationContext) { status ->
                handler.post {
                    if (attempt != generation) return@post
                    handler.removeCallbacks(timeout)
                    ready = status == TextToSpeech.SUCCESS
                    val callback = pending
                    pending = null
                    callback?.invoke(ready)
                    if (!ready) shutdownVoice()
                }
            }
        } catch (_: RuntimeException) {
            shutdownVoice()
        }
    }

    private fun stopVoice() {
        pending?.invoke(false)
        pending = null
        if (ready) tts?.stop()
    }

    private fun shutdownVoice() {
        generation++
        handler.removeCallbacks(timeout)
        stopVoice()
        tts?.shutdown()
        tts = null
        ready = false
    }

    override fun onStop() {
        stopVoice()
        super.onStop()
    }

    override fun onDestroy() {
        shutdownVoice()
        super.onDestroy()
    }
}
