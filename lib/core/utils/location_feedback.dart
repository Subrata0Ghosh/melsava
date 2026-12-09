import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../services/worldwide_location_service.dart';

/// Displays an actionable SnackBar when a live GPS lookup cannot complete.
void showGpsLocationIssueSnackBar(
  BuildContext context,
  GpsLocationStatus status, {
  ScaffoldMessengerState? messenger,
}) {
  final targetMessenger = messenger ?? ScaffoldMessenger.maybeOf(context);
  if (targetMessenger == null) return;

  final (String message, SnackBarAction? action) = switch (status) {
    GpsLocationStatus.serviceDisabled => (
      'Location is turned off. Turn on device location to detect your area.',
      SnackBarAction(
        label: 'Turn On',
        onPressed: () {
          Geolocator.openLocationSettings();
        },
      ),
    ),
    GpsLocationStatus.permissionDenied => (
      'Location permission is required to detect your current area.',
      null,
    ),
    GpsLocationStatus.permissionDeniedForever => (
      'Location permission is permanently denied. Enable it in app settings.',
      SnackBarAction(
        label: 'Settings',
        onPressed: () {
          Geolocator.openAppSettings();
        },
      ),
    ),
    GpsLocationStatus.failed || GpsLocationStatus.success => (
      'Could not get GPS signal right now. Please try again or search your city.',
      null,
    ),
  };

  targetMessenger.hideCurrentSnackBar();
  targetMessenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(message),
      action: action,
      duration: const Duration(seconds: 4),
    ),
  );
}
