package com.qinghan.aicheckin

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        const val CHANNEL = "com.qinghan.aicheckin/native"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val vault = Vault(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getAccounts" -> result.success(vault.accountsJsonString())
                        "putAccount" -> {
                            val raw = call.argument<String>("json")
                                ?: return@setMethodCallHandler result.error("ARG", "Missing account json", null)
                            vault.put(SignAccount.from(JSONObject(raw)))
                            result.success(true)
                        }
                        "removeAccount" -> {
                            val id = call.argument<String>("id")
                                ?: return@setMethodCallHandler result.error("ARG", "Missing account id", null)
                            vault.remove(id)
                            result.success(true)
                        }
                        "isAutoEnabled" -> result.success(vault.isAuto())
                        "setAutoEnabled" -> {
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            vault.auto(enabled)
                            Scheduler.update(applicationContext, enabled)
                            result.success(true)
                        }
                        "getLogs" -> result.success(vault.logs())
                        "appendLog" -> {
                            val msg = call.argument<String>("message") ?: ""
                            if (msg.isNotBlank()) vault.log(msg)
                            result.success(true)
                        }
                        "clearLogs" -> {
                            vault.clearLogs()
                            result.success(true)
                        }
                        "getUpdateCacheDir" -> {
                            val dir = File(cacheDir, "updates").apply { mkdirs() }
                            result.success(dir.absolutePath)
                        }
                        "installApk" -> {
                            val path = call.argument<String>("path")
                                ?: return@setMethodCallHandler result.error("ARG", "Missing apk path", null)
                            val file = File(path)
                            if (!file.exists()) {
                                return@setMethodCallHandler result.error("NOT_FOUND", "APK 文件不存在", null)
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                val permIntent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                ).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(permIntent)
                                return@setMethodCallHandler result.error(
                                    "INSTALL_PERMISSION",
                                    "请先在系统设置中允许领签「安装未知应用」，返回后再点下载安装",
                                    null,
                                )
                            }
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file,
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("NATIVE_ERR", e.message ?: "未知原生错误", null)
                }
            }
    }
}
