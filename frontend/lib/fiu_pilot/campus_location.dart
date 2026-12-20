import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';

const gpsLimitMetres = 50;
typedef LocationReader = Future<CampusFix> Function();

class LocationProblem implements Exception {
  final String message;
  const LocationProblem(this.message);
  @override
  String toString() => message;
}

class CampusFix {
  final double lat, lon, accuracy;
  final DateTime measuredAt;
  const CampusFix(this.lat, this.lon, this.accuracy, this.measuredAt);

  void validate() {
    if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180) {
      throw const LocationProblem(
        'Invalid coordinates. Choose a starting point manually.',
      );
    }
    if (!accuracy.isFinite || accuracy <= 0 || accuracy > gpsLimitMetres) {
      throw const LocationProblem(
        'Location is too imprecise. Try outdoors or select a starting point.',
      );
    }
    if (DateTime.now().difference(measuredAt).abs() >
        const Duration(minutes: 1)) {
      throw const LocationProblem('This location is out of date. Try again.');
    }
  }

  double metresTo(double y, double x) {
    const rad = math.pi / 180;
    final a = math.sin((y - lat) * rad / 2);
    final b = math.sin((x - lon) * rad / 2);
    final h = a * a + math.cos(lat * rad) * math.cos(y * rad) * b * b;
    return 12742000 * math.asin(math.sqrt(h.clamp(0, 1)));
  }
}

Future<CampusFix> readCampusFix() async {
  const denied = LocationProblem(
    'Location access denied. Allow location in settings or choose a starting point.',
  );
  try {
    if (!kIsWeb) {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationProblem(
          'Turn on location services or choose a starting point.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw denied;
      }
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(const Duration(seconds: 18));
    return CampusFix(pos.latitude, pos.longitude, pos.accuracy, pos.timestamp);
  } on PermissionDeniedException {
    throw denied;
  } on TimeoutException {
    throw const LocationProblem(
      'Location request timed out. Try again or select a point.',
    );
  } on LocationProblem {
    rethrow;
  } catch (_) {
    throw const LocationProblem(
      'Location unavailable. Check permissions or choose a starting point.',
    );
  }
}
