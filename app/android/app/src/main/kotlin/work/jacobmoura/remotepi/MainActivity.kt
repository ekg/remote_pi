package work.jacobmoura.remotepi

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var imeVoice: ImeVoiceBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Voice input through an independently installed Triggered Whisper IME
        // (android-first fork). Optional: if the IME is absent the bridge just
        // reports so and the composer keeps its existing voice affordances.
        imeVoiceBridge().register(flutterEngine)
    }

    private fun imeVoiceBridge(): ImeVoiceBridge =
        imeVoice ?: ImeVoiceBridge(this).also { imeVoice = it }

    override fun onDestroy() {
        imeVoiceBridge().dispose()
        super.onDestroy()
    }
}
