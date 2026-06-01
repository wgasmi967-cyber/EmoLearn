package com.example.emolearn

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
	private val METHOD_CHANNEL = "com.emolearn/emotion"
	private val EVENT_CHANNEL = "com.emolearn/emotion_stream"
	private val APP_FOCUS_CHANNEL = "com.emolearn/app_focus"
	private var appFocusChannel: MethodChannel? = null

	@Volatile
	private var runningProcess: Process? = null

	@Volatile
	private var eventSink: EventChannel.EventSink? = null

	private fun emitToFlutter(message: String?) {
		val sink = eventSink ?: return
		runOnUiThread {
			sink.success(message)
		}
	}

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		appFocusChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_FOCUS_CHANNEL)

		MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
			.setMethodCallHandler { call: MethodCall, result ->
				when (call.method) {
					"startRecording" -> {
						val started = startPythonProcessIfNeeded()
						result.success(started)
					}
					"stopRecording" -> {
						stopPythonProcess()
						result.success(true)
					}
					else -> result.notImplemented()
				}
			}

		EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
			object : EventChannel.StreamHandler {
				override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
					eventSink = events
				}

				override fun onCancel(arguments: Any?) {
					eventSink = null
				}
			}
			)
	}

	override fun onWindowFocusChanged(hasFocus: Boolean) {
		super.onWindowFocusChanged(hasFocus)
		appFocusChannel?.invokeMethod("focusChanged", hasFocus)
	}

	private fun startPythonProcessIfNeeded(): Boolean {
		if (runningProcess != null && runningProcess!!.isAlive) return true

		return try {
			// Copy Python script from Flutter assets to app files dir
			val assetPath = "flutter_assets/assets/emotion_vit_huggingface.py"
			val input: InputStream = applicationContext.assets.open(assetPath)
			val outFile = File(applicationContext.filesDir, "emotion_vit_huggingface.py")
			
			// FORCE REFRESH: Delete old script if it exists
			if (outFile.exists()) {
				outFile.delete()
			}
			
			FileOutputStream(outFile).use { fos ->
				input.copyTo(fos)
			}

			// Try to execute using device 'python' binary.
			thread {
				try {
					val proc = Runtime.getRuntime().exec(arrayOf("python", outFile.absolutePath))
					runningProcess = proc

					// Read stdout
					val reader = proc.inputStream.bufferedReader()
					var line: String?
					while (reader.readLine().also { line = it } != null) {
						emitToFlutter(line)
					}

					// Wait for process completion
					proc.waitFor()
				} catch (e: Exception) {
					emitToFlutter("EMOTION_PROCESS_ERROR: ${e.message}")
				} finally {
					runningProcess = null
				}
			}

			true
		} catch (e: Exception) {
			false
		}
	}

	private fun stopPythonProcess() {
		try {
			runningProcess?.destroy()
			runningProcess = null
		} catch (_: Exception) {
		}
	}
}
