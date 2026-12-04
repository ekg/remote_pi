package work.jacobmoura.remotepi

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import android.view.inputmethod.InputMethodManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Bridge between the Flutter composer and an *independently installed*
 * Triggered Whisper IME.
 *
 * Design constraints (see docs/voice-integration.md):
 *
 *  * Remote Pi does **not** implement speech recognition and does not bundle
 *    the IME. The IME is a separate GPLv3 app; Remote Pi is MIT. They talk only
 *    through Android IPC — `InputMethodManager.sendAppPrivateCommand` in, and a
 *    package-scoped broadcast out — so neither project's code ends up in the
 *    other, and the GPL boundary is the process boundary.
 *  * The transcript is committed by the IME with `InputConnection.commitText`,
 *    which types into the focused composer field. That is exactly a keyboard's
 *    normal behaviour: it inserts text, it never sends a message.
 *  * Nothing here touches audio, models or the Whisper backend: all of that
 *    stays configured inside Triggered Whisper.
 */
class ImeVoiceBridge(private val activity: FlutterActivity) {

    companion object {
        private const val TAG = "ime-voice"

        /** MethodChannel with the Dart side (`ImeVoiceService`). */
        const val METHOD_CHANNEL = "remote_pi/ime_voice"

        /** EventChannel carrying recording-state feedback. */
        const val EVENT_CHANNEL = "remote_pi/ime_voice/events"

        /** Component of the supported IME (Triggered Whisper). */
        private const val TRIGGERED_WHISPER_SERVICE =
            "com.example.whispertoinput/.WhisperInputService"

        // Protocol constants — mirror of Triggered Whisper's ImeControlProtocol.
        private const val ACTION_PREFIX = "com.triggeredwhisper."
        private const val ACTION_START = "${ACTION_PREFIX}START_RECORDING"
        private const val ACTION_STOP = "${ACTION_PREFIX}STOP_RECORDING"
        private const val ACTION_CANCEL = "${ACTION_PREFIX}CANCEL_RECORDING"
        private const val ACTION_STATE = "${ACTION_PREFIX}RECORDING_STATE"
        private const val EXTRA_RESPOND_TO = "respond_to_package"
        private const val EXTRA_STATE = "state"
        private const val EXTRA_MESSAGE = "message"
        private const val EXTRA_TEXT = "text"
    }

    private var eventSink: EventChannel.EventSink? = null
    private var receiver: BroadcastReceiver? = null

    /**
     * Registers both channels. Call from `configureFlutterEngine`.
     *
     * The receiver is exported because the IME is a different app; the IME
     * scopes its broadcasts with `Intent.setPackage(ourPackage)`, so no other
     * app's state frames reach us, and a spoofed frame could at most change a
     * button glyph (no payload is ever executed).
     */
    fun register(engine: io.flutter.embedding.engine.FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(statusMap())
                    "start" -> result.success(sendCommand(ACTION_START))
                    "stop" -> result.success(sendCommand(ACTION_STOP))
                    "cancel" -> result.success(sendCommand(ACTION_CANCEL))
                    "showImePicker" -> {
                        val imm = activity.getSystemService(Context.INPUT_METHOD_SERVICE)
                            as InputMethodManager
                        imm.showInputMethodPicker()
                        result.success(true)
                    }
                    "openImeSettings" -> {
                        activity.startActivity(
                            Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(engine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    startReceiver()
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    stopReceiver()
                }
            })
    }

    fun dispose() {
        stopReceiver()
        eventSink = null
    }

    // --- state -----------------------------------------------------------------

    private fun currentIme(): String? =
        Settings.Secure.getString(
            activity.contentResolver,
            Settings.Secure.DEFAULT_INPUT_METHOD
        )

    /**
     * What the composer needs to decide whether to offer the mic at all.
     *
     * `installed` and `enabled` are advisory: the IME list is what Android
     * documents for this, and a false negative only hides a button, never
     * breaks anything (the existing hold-to-talk path stays available).
     */
    private fun statusMap(): Map<String, Any> {
        val current = currentIme()
        val installed = isImeInstalled()
        return mapOf(
            "available" to (current == TRIGGERED_WHISPER_SERVICE),
            "installed" to installed,
            "currentIme" to (current ?: ""),
            "expectedIme" to TRIGGERED_WHISPER_SERVICE,
        )
    }

    private fun isImeInstalled(): Boolean {
        val imm = activity.getSystemService(Context.INPUT_METHOD_SERVICE)
            as InputMethodManager
        return try {
            imm.enabledInputMethodList.any {
                it.packageName == "com.example.whispertoinput"
            }
        } catch (e: Exception) {
            Log.w(TAG, "enabledInputMethodList failed: $e")
            false
        }
    }

    // --- commands --------------------------------------------------------------

    /**
     * Sends an app private command to the currently attached IME.
     *
     * The command travels over the *existing* input connection, so the composer
     * must be focused for the IME to receive it — the Dart side focuses the
     * composer before calling. Returns false when there is no connection, which
     * the UI reports as "keyboard not shown".
     */
    private fun sendCommand(action: String): Boolean {
        val imm = activity.getSystemService(Context.INPUT_METHOD_SERVICE)
            as InputMethodManager
        val view = activity.window?.decorView ?: return false
        val data = Bundle().apply {
            putString(EXTRA_RESPOND_TO, activity.packageName)
        }
        return try {
            imm.sendAppPrivateCommand(view, action, data)
            true
        } catch (e: Exception) {
            Log.w(TAG, "sendAppPrivateCommand($action) failed: $e")
            false
        }
    }

    // --- feedback --------------------------------------------------------------

    private fun startReceiver() {
        if (receiver != null) return
        val r = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != ACTION_STATE) return
                eventSink?.success(
                    mapOf(
                        "state" to (intent.getStringExtra(EXTRA_STATE) ?: "idle"),
                        "message" to intent.getStringExtra(EXTRA_MESSAGE),
                        "text" to intent.getStringExtra(EXTRA_TEXT),
                    )
                )
            }
        }
        receiver = r
        val filter = IntentFilter(ACTION_STATE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.registerReceiver(
                activity, r, filter, ContextCompat.RECEIVER_EXPORTED
            )
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            activity.registerReceiver(r, filter)
        }
    }

    private fun stopReceiver() {
        receiver?.let {
            try {
                activity.unregisterReceiver(it)
            } catch (_: IllegalArgumentException) {
                // Already unregistered (activity teardown raced dispose()).
            }
        }
        receiver = null
    }
}
