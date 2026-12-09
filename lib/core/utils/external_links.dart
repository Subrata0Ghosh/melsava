import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Launches an external HTTPS URL in the system browser, copying to the
/// clipboard as a fallback if no browser handler is available.
Future<void> openExternalUrl(
  BuildContext context,
  String url, {
  String? label,
}) async {
  HapticFeedback.lightImpact();
  final uri = Uri.tryParse(url);
  bool launched = false;
  if (uri != null) {
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
  }
  if (!launched) {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          label != null ? '$label link copied: $url' : 'Link copied: $url',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

/// Opens Google Maps / the device Maps app for turn-by-turn directions to a
/// venue or coordinate pair.
Future<void> openMapsDirections(
  BuildContext context, {
  double? lat,
  double? lon,
  required String label,
}) async {
  HapticFeedback.lightImpact();
  final hasCoords = lat != null && lon != null && (lat != 0.0 || lon != 0.0);
  final encodedLabel = Uri.encodeComponent(label.trim().isEmpty ? 'Meetup Spot' : label.trim());

  final candidates = <Uri>[
    if (hasCoords)
      Uri.parse('geo:$lat,$lon?q=$lat,$lon($encodedLabel)'),
    if (hasCoords)
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lon'),
    if (!hasCoords)
      Uri.parse('geo:0,0?q=$encodedLabel'),
    if (!hasCoords)
      Uri.parse('https://www.google.com/maps/search/?api=1&query=$encodedLabel'),
  ];

  for (final uri in candidates) {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Try next URI candidate
    }
  }

  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    const SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text('Could not open Maps app on this device.'),
      duration: Duration(seconds: 2),
    ),
  );
}

/// Opens the MELSAVA app listing on Google Play Store (using the native
/// `market://` intent first, falling back to the HTTPS Play Store URL).
Future<void> openPlayStoreListing(
  BuildContext context, {
  String packageName = 'com.technorchid.melsava',
  String? customUrl,
}) async {
  HapticFeedback.lightImpact();
  final candidates = <Uri>[
    if (customUrl != null && customUrl.trim().isNotEmpty)
      Uri.parse(customUrl.trim()),
    Uri.parse('market://details?id=$packageName'),
    Uri.parse('https://play.google.com/store/apps/details?id=$packageName'),
  ];

  for (final uri in candidates) {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Try next URI candidate
    }
  }

  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    const SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text('Could not open Play Store on this device.'),
      duration: Duration(seconds: 2),
    ),
  );
}
