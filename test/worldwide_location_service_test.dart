import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:melsava/core/services/worldwide_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const geolocatorChannel = MethodChannel('flutter.baseflow.com/geolocator');
  const locationSettingsChannel = MethodChannel(
    'com.technorchid.melsava/location_settings',
  );

  late bool serviceEnabled;
  late int permissionInt;
  late String nativePromptResult;
  late int nativePromptCalls;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    serviceEnabled = false;
    permissionInt = 2; // LocationPermission.whileInUse
    nativePromptResult = 'enabled';
    nativePromptCalls = 0;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(geolocatorChannel, (call) async {
          switch (call.method) {
            case 'checkPermission':
              return permissionInt;
            case 'requestPermission':
              return permissionInt;
            case 'isLocationServiceEnabled':
              return serviceEnabled;
            case 'getCurrentPosition':
              return <String, dynamic>{
                'latitude': 19.0760,
                'longitude': 72.8777,
                'timestamp': DateTime.now().millisecondsSinceEpoch,
                'accuracy': 10.0,
                'altitude': 0.0,
                'heading': 0.0,
                'speed': 0.0,
                'speed_accuracy': 0.0,
                'is_mocked': false,
              };
            default:
              return null;
          }
        });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationSettingsChannel, (call) async {
          if (call.method == 'requestLocationService') {
            nativePromptCalls++;
            if (nativePromptResult == 'enabled') {
              serviceEnabled = true;
            }
            return nativePromptResult;
          }
          return null;
        });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(geolocatorChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(locationSettingsChannel, null);
  });

  WorldwideLocationService createService() {
    final mockClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'locality': 'Bandra West',
          'city': 'Mumbai',
          'countryName': 'India',
          'countryCode': 'IN',
        }),
        200,
      );
    });
    return WorldwideLocationService(client: mockClient);
  }

  test(
    'prompts native Turn On dialog when location service is off and succeeds when user enables it',
    () async {
      serviceEnabled = false;
      nativePromptResult = 'enabled';

      final result = await createService().getCurrentGpsLocationWithStatus();

      expect(nativePromptCalls, 1);
      expect(result.status, GpsLocationStatus.success);
      expect(result.location?.city, 'Mumbai');
      expect(result.location?.name, 'Bandra West');
    },
  );

  test(
    'returns serviceDisabled when user declines native Turn On dialog',
    () async {
      serviceEnabled = false;
      nativePromptResult = 'declined';

      final result = await createService().getCurrentGpsLocationWithStatus();

      expect(nativePromptCalls, 1);
      expect(result.status, GpsLocationStatus.serviceDisabled);
      expect(result.location, isNull);
    },
  );

  test(
    'returns permissionDeniedForever without prompting location service when permanently denied',
    () async {
      permissionInt = 1; // LocationPermission.deniedForever
      serviceEnabled = false;

      final result = await createService().getCurrentGpsLocationWithStatus();

      expect(nativePromptCalls, 0);
      expect(result.status, GpsLocationStatus.permissionDeniedForever);
      expect(result.location, isNull);
    },
  );
}
