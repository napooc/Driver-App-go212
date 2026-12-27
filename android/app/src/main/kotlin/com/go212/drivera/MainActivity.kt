package com.go212.drivera

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.go212.drivera/network"
    private val eventChannelName = "com.go212.drivera/network_events"
    private val mainHandler = Handler(Looper.getMainLooper())
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            startService(Intent(this, TaskShutdownService::class.java))
        } catch (_: Exception) {}
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStatus" -> result.success(readCurrentNetworkStatus())
                    "wasTaskRemoved" -> {
                        val prefs = getSharedPreferences(TaskShutdownService.PREFS_NAME, Context.MODE_PRIVATE)
                        result.success(prefs.getBoolean(TaskShutdownService.KEY_TASK_REMOVED, false))
                    }
                    "clearTaskRemovedFlag" -> {
                        getSharedPreferences(TaskShutdownService.PREFS_NAME, Context.MODE_PRIVATE)
                            .edit()
                            .putBoolean(TaskShutdownService.KEY_TASK_REMOVED, false)
                            .apply()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val sink = events ?: return
                    val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                    if (cm == null) {
                        mainHandler.post { sink.success(offlineStatus()) }
                        return
                    }

                    // Emit immediate snapshot on subscription.
                    mainHandler.post { sink.success(readCurrentNetworkStatus()) }

                    unregisterCallback(cm)
                    val cb = object : ConnectivityManager.NetworkCallback() {
                        override fun onAvailable(network: Network) {
                            dispatchStatus(sink, cm.getNetworkCapabilities(network))
                        }

                        override fun onCapabilitiesChanged(
                            network: Network,
                            networkCapabilities: NetworkCapabilities,
                        ) {
                            dispatchStatus(sink, networkCapabilities)
                        }

                        override fun onLost(network: Network) {
                            // Re-query active network in case another usable transport remains.
                            mainHandler.post { sink.success(readCurrentNetworkStatus()) }
                        }

                        override fun onUnavailable() {
                            mainHandler.post { sink.success(offlineStatus()) }
                        }
                    }
                    networkCallback = cb
                    try {
                        cm.registerDefaultNetworkCallback(cb)
                    } catch (_: Exception) {
                        mainHandler.post { sink.success(offlineStatus()) }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                    if (cm != null) {
                        unregisterCallback(cm)
                    }
                }
            })
    }

    override fun onDestroy() {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        if (cm != null) {
            unregisterCallback(cm)
        }
        super.onDestroy()
    }

    private fun unregisterCallback(cm: ConnectivityManager) {
        val cb = networkCallback ?: return
        networkCallback = null
        try {
            cm.unregisterNetworkCallback(cb)
        } catch (_: Exception) {
            // Already unregistered.
        }
    }

    private fun dispatchStatus(sink: EventChannel.EventSink, caps: NetworkCapabilities?) {
        val payload = statusFromCapabilities(caps)
        mainHandler.post { sink.success(payload) }
    }

    private fun readCurrentNetworkStatus(): Map<String, Any> {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return offlineStatus()
        val activeNetwork = cm.activeNetwork ?: return offlineStatus()
        val caps = cm.getNetworkCapabilities(activeNetwork) ?: return offlineStatus()
        return statusFromCapabilities(caps)
    }

    private fun statusFromCapabilities(caps: NetworkCapabilities?): Map<String, Any> {
        if (caps == null) return offlineStatus()
        val hasInternet = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        val hasValidated = caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        val transport = when {
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "cellular"
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
            hasInternet -> "other"
            else -> "none"
        }
        val hasInterface = hasInternet && transport != "none"
        return mapOf(
            "hasInterface" to hasInterface,
            "hasValidatedInternet" to (hasInterface && hasValidated),
            "transport" to if (hasInterface) transport else "none",
        )
    }

    private fun offlineStatus(): Map<String, Any> = mapOf(
        "hasInterface" to false,
        "hasValidatedInternet" to false,
        "transport" to "none",
    )
}
