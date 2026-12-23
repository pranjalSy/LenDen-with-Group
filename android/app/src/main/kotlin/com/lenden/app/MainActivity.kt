package com.lenden.app

import android.app.ActivityManager
import android.content.Context
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth (fingerprint).
// Screenshots are allowed: FLAG_SECURE was removed at the owner's request.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.lenden.app/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "needsSolidGlass") result.success(needsSolidGlass()) else result.notImplemented()
            }
    }

    // Blur is too heavy on Android 9 or lower and on phones with 3 GB RAM or less (PRD "Glass level").
    private fun needsSolidGlass(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        return Build.VERSION.SDK_INT <= Build.VERSION_CODES.P || am.isLowRamDevice || mem.totalMem < 3_300_000_000L
    }
}
