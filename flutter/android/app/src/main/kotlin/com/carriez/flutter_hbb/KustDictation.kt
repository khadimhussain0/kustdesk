package com.carriez.flutter_hbb

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import com.hjq.permissions.OnPermissionCallback
import com.hjq.permissions.Permission
import com.hjq.permissions.XXPermissions
import io.flutter.plugin.common.MethodChannel

// Kustdesk: voice typing with the phone's speech recognizer and no popup.
// Listening ends by itself after a pause, or when stop() is called; the
// recognized text (or null) is returned to Flutter through the pending result.
object KustDictation {
    private var recognizer: SpeechRecognizer? = null
    private var pending: MethodChannel.Result? = null
    private val main = Handler(Looper.getMainLooper())

    fun start(activity: Activity, result: MethodChannel.Result) {
        if (pending != null) {
            stop()
            result.success(null)
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
            result.error("unavailable", "No speech recognizer on this phone", null)
            return
        }
        val granted = activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) {
            listen(activity, result)
            return
        }
        XXPermissions.with(activity)
            .permission(Permission.RECORD_AUDIO)
            .request(object : OnPermissionCallback {
                override fun onGranted(permissions: MutableList<String>, allGranted: Boolean) {
                    if (allGranted) {
                        main.post { listen(activity, result) }
                    } else {
                        result.error("permission", "Microphone permission denied", null)
                    }
                }

                override fun onDenied(permissions: MutableList<String>, doNotAskAgain: Boolean) {
                    result.error("permission", "Microphone permission denied", null)
                }
            })
    }

    fun stop() {
        recognizer?.stopListening()
    }

    private fun listen(activity: Activity, result: MethodChannel.Result) {
        release()
        val r = SpeechRecognizer.createSpeechRecognizer(activity)
        recognizer = r
        pending = result
        r.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                finish(results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull())
            }

            override fun onError(error: Int) {
                when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH,
                    SpeechRecognizer.ERROR_SPEECH_TIMEOUT,
                    SpeechRecognizer.ERROR_CLIENT -> finish(null)
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                        fail("permission", "Microphone permission denied")
                    SpeechRecognizer.ERROR_NETWORK,
                    SpeechRecognizer.ERROR_NETWORK_TIMEOUT ->
                        fail("network", "Voice typing needs an internet connection")
                    else -> fail("failed", "Voice typing failed (error $error)")
                }
            }

            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partialResults: Bundle?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
        }
        r.startListening(intent)
    }

    private fun finish(text: String?) {
        pending?.success(text)
        pending = null
        main.post { release() }
    }

    private fun fail(code: String, message: String) {
        pending?.error(code, message, null)
        pending = null
        main.post { release() }
    }

    private fun release() {
        recognizer?.destroy()
        recognizer = null
    }
}
