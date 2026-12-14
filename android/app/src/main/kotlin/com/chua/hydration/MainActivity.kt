package com.chua.hydration

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 自动更新：引导 Android 安装下载好的 APK
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.chua.hydration/installer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> {
                        // Android 8+ 需要用户允许本 APP 安装未知来源应用
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }
                    "openInstallSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                        }
                        result.success(null)
                    }
                    "installApk" -> {
                        try {
                            val path = call.argument<String>("path")
                                ?: throw IllegalArgumentException("missing path")
                            val file = File(path)
                            val uri = FileProvider.getUriForFile(
                                this, "$packageName.fileprovider", file
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("INSTALL_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // 喝水提醒：本地通知调度
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.chua.hydration/reminder")
            .setMethodCallHandler { call, result ->
                val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                fun reminderPendingIntent(extras: Intent.() -> Unit = {}): PendingIntent {
                    val intent = Intent(this, ReminderReceiver::class.java).apply(extras)
                    return PendingIntent.getBroadcast(
                        this, 2001, intent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                }
                when (call.method) {
                    "requestPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33) {
                            val granted = ContextCompat.checkSelfPermission(
                                this, Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                            if (!granted) {
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    2002
                                )
                            }
                            result.success(granted)
                        } else {
                            result.success(true)
                        }
                    }
                    "schedule" -> {
                        val triggerAtMs = call.argument<Number>("triggerAtMs")?.toLong()
                            ?: System.currentTimeMillis()
                        val pending = reminderPendingIntent {
                            putExtra("title", call.argument<String>("title") ?: "该喝水了")
                            putExtra("body", call.argument<String>("body") ?: "小口喝一点水，慢慢来。")
                            putExtra("sound", call.argument<Boolean>("sound") ?: true)
                        }
                        // 不用精确闹钟权限，系统会在附近时间送达
                        alarmManager.setAndAllowWhileIdle(
                            AlarmManager.RTC_WAKEUP, triggerAtMs, pending
                        )
                        result.success(null)
                    }
                    "cancel" -> {
                        alarmManager.cancel(reminderPendingIntent())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
