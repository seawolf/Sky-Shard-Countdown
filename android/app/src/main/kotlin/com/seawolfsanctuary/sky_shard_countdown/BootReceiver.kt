package com.seawolfsanctuary.sky_shard_countdown

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager

/**
 * Receives BOOT_COMPLETED / MY_PACKAGE_REPLACED and uses WorkManager to
 * trigger the workmanager plugin's BackgroundWorker, which calls the Dart
 * [callbackDispatcher] to reschedule shard notifications.
 *
 * Class and key names checked against workmanager_android 0.10.9 (unchanged since 0.9.x):
 *   dev.fluttercommunity.workmanager.BackgroundWorker
 *   key: "dev.fluttercommunity.workmanager.DART_TASK"
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val validActions = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
        )
        if (intent.action !in validActions) return

        val inputData = Data.Builder()
            .putString(
                "dev.fluttercommunity.workmanager.DART_TASK",
                "reschedule_notifications",
            )
            .build()

        val request =
            OneTimeWorkRequestBuilder<dev.fluttercommunity.workmanager.BackgroundWorker>()
                .setInputData(inputData)
                .build()

        WorkManager.getInstance(context).enqueueUniqueWork(
            "boot_reschedule",
            ExistingWorkPolicy.REPLACE,
            request,
        )
    }
}
