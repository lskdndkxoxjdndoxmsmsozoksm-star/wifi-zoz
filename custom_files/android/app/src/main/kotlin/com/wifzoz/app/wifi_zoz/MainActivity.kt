package com.wifzoz.app.wifi_zoz

import android.app.AppOpsManager
import android.app.usage.NetworkStatsManager
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.VpnService
import android.os.ParcelFileDescriptor
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.wifzoz.app/quota"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermissions" -> {
                    if (!hasUsageStatsPermission()) {
                        startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    }
                    val vpnIntent = VpnService.prepare(this)
                    if (vpnIntent != null) startActivityForResult(vpnIntent, 100)
                    result.success(true)
                }
                "getWifiUsageGb" -> {
                    result.success(getWifiBytes() / (1024.0 * 1024.0 * 1024.0))
                }
                "startVpnBlock" -> {
                    startService(Intent(this, QuotaVpnService::class.java).apply { action = "START" })
                    result.success(true)
                }
                "stopVpnBlock" -> {
                    startService(Intent(this, QuotaVpnService::class.java).apply { action = "STOP" })
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName)
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun getWifiBytes(): Long {
        if (!hasUsageStatsPermission()) return 0L
        return try {
            val nsm = getSystemService(Context.NETWORK_STATS_SERVICE) as NetworkStatsManager
            val bucket = nsm.querySummaryForDevice(ConnectivityManager.TYPE_WIFI, "", 0L, System.currentTimeMillis())
            bucket.rxBytes + bucket.txBytes
        } catch (e: Exception) { 0L }
    }
}

class QuotaVpnService : VpnService() {
    private var vpnInterface: ParcelFileDescriptor? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "STOP") {
            vpnInterface?.close()
            vpnInterface = null
            stopSelf()
        } else if (vpnInterface == null) {
            vpnInterface = Builder()
                .setSession("WifiZozBlock")
                .addAddress("10.0.0.2", 32)
                .addRoute("0.0.0.0", 0)
                .establish()
        }
        return START_STICKY
    }
}
