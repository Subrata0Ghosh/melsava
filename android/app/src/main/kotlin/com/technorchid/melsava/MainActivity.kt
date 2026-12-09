package com.technorchid.melsava

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import com.google.android.gms.common.api.ResolvableApiException
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.LocationSettingsRequest
import com.google.android.gms.location.LocationSettingsStatusCodes
import com.google.android.gms.location.Priority
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val LOCATION_SETTINGS_CHANNEL = "com.technorchid.melsava/location_settings"
        private const val NOTIFICATIONS_CHANNEL = "com.technorchid.melsava/notifications"
        private const val LOCATION_SETTINGS_REQUEST_CODE = 10042
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 10043
        private const val ALERT_CHANNEL_ID = "melsava_alerts"
        private const val ALERT_CHANNEL_NAME = "MELSAVA Alerts"
        private const val ALERT_CHANNEL_DESC =
            "RSVP updates, mutual matches, messages, and meetup reminders"
    }

    private var pendingLocationResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LOCATION_SETTINGS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "requestLocationService") {
                requestLocationService(result)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATIONS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "initialize" -> {
                    ensureNotificationChannel()
                    result.success(true)
                }
                "requestPermission" -> requestNotificationPermission(result)
                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: 1001
                    val title = call.argument<String>("title") ?: "MELSAVA"
                    val body = call.argument<String>("body") ?: ""
                    val playSound = call.argument<Boolean>("playSound") ?: true
                    showLocalNotification(id, title, body, playSound)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun requestLocationService(result: MethodChannel.Result) {
        // Complete any superseded request cleanly so callers never hang.
        pendingLocationResult?.success("declined")
        pendingLocationResult = result

        try {
            val locationRequest = LocationRequest.Builder(
                Priority.PRIORITY_HIGH_ACCURACY,
                10_000L,
            ).build()

            val settingsRequest = LocationSettingsRequest.Builder()
                .addLocationRequest(locationRequest)
                .setAlwaysShow(true)
                .build()

            LocationServices.getSettingsClient(this)
                .checkLocationSettings(settingsRequest)
                .addOnSuccessListener {
                    finishPendingLocationResult("enabled")
                }
                .addOnFailureListener { exception ->
                    if (exception is ResolvableApiException &&
                        exception.statusCode == LocationSettingsStatusCodes.RESOLUTION_REQUIRED
                    ) {
                        try {
                            exception.startResolutionForResult(this, LOCATION_SETTINGS_REQUEST_CODE)
                        } catch (_: IntentSender.SendIntentException) {
                            finishPendingLocationResult("unavailable")
                        }
                    } else {
                        finishPendingLocationResult("unavailable")
                    }
                }
        } catch (_: Throwable) {
            finishPendingLocationResult("unavailable")
        }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (manager.getNotificationChannel(ALERT_CHANNEL_ID) != null) return

        val channel = NotificationChannel(
            ALERT_CHANNEL_ID,
            ALERT_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = ALERT_CHANNEL_DESC
            enableVibration(true)
            val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            setSound(
                soundUri,
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
        }
        manager.createNotificationChannel(channel)
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        ensureNotificationChannel()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST_CODE,
        )
    }

    @Suppress("DEPRECATION")
    private fun showLocalNotification(
        id: Int,
        title: String,
        body: String,
        playSound: Boolean,
    ) {
        ensureNotificationChannel()
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            id,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(this, ALERT_CHANNEL_ID)
        } else {
            android.app.Notification.Builder(this)
        }

        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(android.app.Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)

        if (!playSound) {
            builder.setOnlyAlertOnce(true)
        }

        manager.notify(id, builder.build())
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == LOCATION_SETTINGS_REQUEST_CODE) {
            finishPendingLocationResult(
                if (resultCode == Activity.RESULT_OK) "enabled" else "declined",
            )
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val pending = pendingNotificationPermissionResult
            pendingNotificationPermissionResult = null
            pending?.success(granted)
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        finishPendingLocationResult("declined")
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = null
        super.onDestroy()
    }

    private fun finishPendingLocationResult(status: String) {
        val pending = pendingLocationResult ?: return
        pendingLocationResult = null
        pending.success(status)
    }
}
