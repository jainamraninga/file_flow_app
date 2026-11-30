package com.jaranis.qpdf_flutter_poc

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import android.os.Handler
import android.os.Looper
import android.os.Debug
import android.os.SystemClock
import java.io.File
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.TimeUnit

/** QpdfFlutterPocPlugin */
class QpdfFlutterPocPlugin :
    FlutterPlugin,
    QpdfFlutterPocPluginApi {
    private val executor = Executors.newSingleThreadExecutor()
    private val memoryMonitor: ScheduledExecutorService =
        Executors.newSingleThreadScheduledExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val cancellations = ConcurrentHashMap<String, AtomicBoolean>()
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        QpdfFlutterPocPluginApi.setUp(flutterPluginBinding.binaryMessenger, this)
        System.loadLibrary("qpdf_poc")
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "fileflow/qpdf_poc")
        channel?.setMethodCallHandler(::handleCall)
    }

    override fun getPlatformVersion(): String = "Android ${android.os.Build.VERSION.RELEASE}"

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        cancellations.values.forEach { it.set(true) }
        cancellations.clear()
        executor.shutdown()
        memoryMonitor.shutdown()
        QpdfFlutterPocPluginApi.setUp(binding.binaryMessenger, null)
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "inspectAndRecover" -> {
                val args = call.arguments as? Map<*, *>
                val input = args?.get("inputPath") as? String
                val output = args?.get("outputPath") as? String
                val password = args?.get("password") as? String ?: ""
                val testDelayMs = args?.get("testDelayMs") as? Int ?: 0
                if (input.isNullOrBlank() || output.isNullOrBlank()) {
                    result.error("arguments", "Input and output paths are required.", null)
                    return
                }
                val id = args?.get("jobId") as? String ?: UUID.randomUUID().toString()
                val cancelled = AtomicBoolean(false)
                if (cancellations.putIfAbsent(id, cancelled) != null) {
                    result.error("duplicate_job", "A job with this identifier is already active.", null)
                    return
                }
                executor.execute {
                    try {
                        if (cancelled.get()) {
                            mainHandler.post {
                                result.success(mapOf("status" to "cancelled", "cleanupComplete" to true))
                            }
                            return@execute
                        }
                        val pssBeforeKb = Debug.getPss()
                        val peakPssKb = AtomicLong(pssBeforeKb)
                        val sampling = memoryMonitor.scheduleAtFixedRate(
                            { peakPssKb.accumulateAndGet(Debug.getPss()) { old, sample -> maxOf(old, sample) } },
                            0,
                            10,
                            TimeUnit.MILLISECONDS,
                        )
                        val startedAt = SystemClock.elapsedRealtime()
                        val summary: Array<String>
                        try {
                            summary = nativeInspectAndRecover(input, output, password, testDelayMs)
                        } finally {
                            sampling.cancel(false)
                        }
                        val elapsedMs = SystemClock.elapsedRealtime() - startedAt
                        peakPssKb.accumulateAndGet(Debug.getPss()) { old, sample -> maxOf(old, sample) }
                        if (cancelled.get()) {
                            val resultFile = File(output)
                            val cleanupComplete = !resultFile.exists() || resultFile.delete()
                            mainHandler.post {
                                result.success(
                                    mapOf(
                                        "status" to "cancelled",
                                        "cleanupComplete" to cleanupComplete,
                                        "pageCount" to summary[2].toIntOrNull(),
                                        "elapsedMs" to elapsedMs,
                                        "pssBeforeKb" to pssBeforeKb,
                                        "peakPssKb" to peakPssKb.get(),
                                    ),
                                )
                            }
                        } else {
                            mainHandler.post {
                                result.success(
                                    mapOf(
                                        "status" to summary[0],
                                        "diagnostic" to summary[1],
                                        "pageCount" to summary[2].toIntOrNull(),
                                        "outputValid" to (summary[3] == "true"),
                                        "outputPath" to output,
                                        "pageMetrics" to summary.getOrNull(4).orEmpty(),
                                        "annotationsPreserved" to (summary.getOrNull(5) == "true"),
                                        "formsPreserved" to (summary.getOrNull(6) == "true"),
                                        "signaturePresent" to (summary.getOrNull(7) == "true"),
                                        "elapsedMs" to elapsedMs,
                                        "pssBeforeKb" to pssBeforeKb,
                                        "peakPssKb" to peakPssKb.get(),
                                    ),
                                )
                            }
                        }
                    } catch (error: Throwable) {
                        mainHandler.post {
                            result.error("qpdf", error.message ?: "Native qpdf error", null)
                        }
                    } finally {
                        cancellations.remove(id, cancelled)
                    }
                }
            }
            "cancel" -> {
                val id = (call.arguments as? Map<*, *>)?.get("jobId") as? String
                val accepted = id?.let { cancellations[it]?.compareAndSet(false, true) } ?: false
                result.success(accepted)
            }
            else -> result.notImplemented()
        }
    }

    private external fun nativeInspectAndRecover(
        inputPath: String,
        outputPath: String,
        password: String,
        testDelayMs: Int,
    ): Array<String>
}
