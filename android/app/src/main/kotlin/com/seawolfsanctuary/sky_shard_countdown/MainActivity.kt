package com.seawolfsanctuary.sky_shard_countdown

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val CHANNEL = "sky_shard_countdown/icon"
    private val TOTAL   = 12

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setIcon" -> {
                        @Suppress("UNCHECKED_CAST")
                        val args    = call.arguments as? Map<String, Int>
                        val prevIdx = args?.get("prevIdx") ?: 11
                        val newIdx  = args?.get("newIdx")  ?: 11

                        if (newIdx in 0 until TOTAL) {
                            switchAlias(prevIdx, newIdx)
                            result.success(null)
                        } else {
                            result.error("INVALID_IDX", "Icon index $newIdx out of range", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Disables the previous alias and enables the new one. Just 2 IPC calls. */
    private fun switchAlias(prevIdx: Int, newIdx: Int) {
        val pm  = packageManager
        val pkg = packageName
        if (prevIdx != newIdx) {
            pm.setComponentEnabledSetting(
                ComponentName(pkg, "$pkg.CapeAlias_$prevIdx"),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP
            )
        }
        pm.setComponentEnabledSetting(
            ComponentName(pkg, "$pkg.CapeAlias_$newIdx"),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP
        )
    }
}
