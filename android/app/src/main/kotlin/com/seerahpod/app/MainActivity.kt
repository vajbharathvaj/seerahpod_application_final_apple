package com.seerahpod.app

import android.os.Environment
import android.os.StatFs
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val storageChannelName = "com.seerahpod.app/storage_stats"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storageChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "getStorageStats") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val dataDir = Environment.getDataDirectory()
                    val statFs = StatFs(dataDir.absolutePath)
                    val freeBytes = statFs.availableBytes
                    val totalBytes = statFs.totalBytes
                    result.success(
                        mapOf(
                            "freeBytes" to freeBytes,
                            "totalBytes" to totalBytes,
                        )
                    )
                } catch (error: Throwable) {
                    result.error("storage_stats_error", error.message, null)
                }
            }
    }
}
