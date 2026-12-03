package com.jaranis.fileflow

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.aspose.words.Document
import com.aspose.words.SaveFormat
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.UUID
import java.util.zip.ZipFile
import java.util.concurrent.Executors

/** Experimental bridge for the isolated Phase 5A DOCX-to-PDF evaluation. */
class MainActivity : FlutterActivity() {
    private val channelName = "com.jaranis.fileflow/phase5a_docx_pdf"
    private val worker = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "convert" -> {
                        val inputPath = call.argument<String>("inputPath")
                        if (inputPath.isNullOrBlank()) {
                            result.error("INVALID_INPUT", "A local DOCX path is required.", null)
                            return@setMethodCallHandler
                        }
                        worker.execute {
                            try {
                                val converted = convertDocx(inputPath)
                                mainHandler.post { result.success(converted) }
                            } catch (error: Exception) {
                                android.util.Log.e("Phase5A", "DOCX conversion failed", error)
                                mainHandler.post {
                                    result.error("CONVERSION_FAILED", error.message ?: "DOCX conversion failed.", null)
                                }
                            }
                        }
                    }
                    "deleteOutput" -> {
                        val path = call.argument<String>("outputPath")
                        result.success(path != null && deletePocOutput(path))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun convertDocx(inputPath: String): Map<String, Any> {
        val input = File(inputPath).canonicalFile
        require(input.isFile && input.extension.equals("docx", ignoreCase = true)) {
            "Select an accessible .docx file."
        }
        validateDocxPackage(input)
        val beforeHash = sha256(input)
        val outDir = File(cacheDir, "phase5a").apply { mkdirs() }.canonicalFile
        val id = UUID.randomUUID().toString()
        val temporary = File(outDir, "$id.partial")
        val output = File(outDir, "$id.pdf")
        val started = System.nanoTime()
        try {
            Document(input.absolutePath).save(temporary.absolutePath, SaveFormat.PDF)
            require(temporary.isFile && temporary.length() > 8) { "The converter produced no usable PDF." }
            FileInputStream(temporary).use { stream ->
                val header = ByteArray(5)
                require(stream.read(header) == 5 && String(header, Charsets.US_ASCII) == "%PDF-") {
                    "The converter output is not a PDF file."
                }
            }
            check(input.isFile && sha256(input) == beforeHash) { "The original DOCX changed during conversion." }
            check(temporary.renameTo(output)) { "Could not publish the converted PDF." }
            return mapOf(
                "outputPath" to output.absolutePath,
                "inputBytes" to input.length(),
                "outputBytes" to output.length(),
                "elapsedMs" to ((System.nanoTime() - started) / 1_000_000L),
                "inputSha256" to beforeHash,
            )
        } catch (error: Exception) {
            temporary.delete()
            output.delete()
            throw error
        }
    }

    private fun validateDocxPackage(input: File) {
        try {
            ZipFile(input).use { zip ->
                require(zip.getEntry("[Content_Types].xml") != null &&
                    zip.getEntry("_rels/.rels") != null &&
                    zip.getEntry("word/document.xml") != null) {
                    "The selected file is not a valid DOCX package."
                }
            }
        } catch (error: java.util.zip.ZipException) {
            throw IllegalArgumentException("The selected file is not a valid DOCX package.", error)
        }
    }

    private fun deletePocOutput(path: String): Boolean {
        val root = File(cacheDir, "phase5a").canonicalFile
        val target = File(path).canonicalFile
        return target.path.startsWith(root.path + File.separator) && (!target.exists() || target.delete())
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { stream ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = stream.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
