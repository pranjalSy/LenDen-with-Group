package com.lenden.app

import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required by local_auth (fingerprint).
// Screenshots are allowed: FLAG_SECURE was removed at the owner's request.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.lenden.app/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "needsSolidGlass" -> result.success(needsSolidGlass())
                    "network" -> result.success(networkState(connectivity.getNetworkCapabilities(connectivity.activeNetwork)))
                    "internetSettings" -> {
                        openInternetSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.lenden.app/network")
            .setStreamHandler(NetworkChanges())
    }

    private val connectivity get() = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    // For lib/features/online/network.dart. "ok": Android has reached the internet through this network.
    private fun networkState(caps: NetworkCapabilities?): String = when {
        caps == null || !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) -> "none"
        caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) -> "ok"
        else -> "unsure"
    }

    /** The network state now, then whenever it changes. */
    private inner class NetworkChanges : EventChannel.StreamHandler {
        private val main = Handler(Looper.getMainLooper())
        private var callback: ConnectivityManager.NetworkCallback? = null

        override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
            var last: String? = null
            fun send(state: String) = main.post {
                if (callback != null && state != last) {
                    last = state
                    events.success(state)
                }
            }
            val watch = object : ConnectivityManager.NetworkCallback() {
                override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                    send(networkState(caps))
                }

                override fun onLost(network: Network) {
                    send("none")
                }
            }
            callback = watch
            // With no network at all the callback stays silent, so say it first.
            send(networkState(connectivity.getNetworkCapabilities(connectivity.activeNetwork)))
            connectivity.registerDefaultNetworkCallback(watch)
        }

        override fun onCancel(arguments: Any?) {
            callback?.let { connectivity.unregisterNetworkCallback(it) }
            callback = null
        }
    }

    private fun openInternetSettings() {
        val action = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            Settings.Panel.ACTION_INTERNET_CONNECTIVITY
        } else {
            Settings.ACTION_WIRELESS_SETTINGS
        }
        try {
            startActivity(Intent(action))
        } catch (e: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    // Blur is too heavy on Android 9 or lower and on phones with 3 GB RAM or less (PRD "Glass level").
    private fun needsSolidGlass(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mem = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        return Build.VERSION.SDK_INT <= Build.VERSION_CODES.P || am.isLowRamDevice || mem.totalMem < 3_300_000_000L
    }
}
