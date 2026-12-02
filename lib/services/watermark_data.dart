import 'dart:typed_data';

import 'package:intl/intl.dart';

/// Semua informasi yang dicetak di watermark.
class WatermarkData {
  final String title;
  final String address;
  final double? lat;
  final double? lng;
  final double? accuracy;
  final double? altitude;
  final DateTime time;
  final Uint8List? mapBytes;

  const WatermarkData({
    required this.title,
    required this.address,
    required this.time,
    this.lat,
    this.lng,
    this.accuracy,
    this.altitude,
    this.mapBytes,
  });

  String get coordText {
    if (lat == null || lng == null) return 'Menunggu sinyal GPS...';
    return 'Lat ${lat!.toStringAsFixed(6)}°   Long ${lng!.toStringAsFixed(6)}°';
  }

  String get extraText {
    final parts = <String>[];
    if (accuracy != null) parts.add('Akurasi ±${accuracy!.toStringAsFixed(0)} m');
    if (altitude != null && altitude != 0) {
      parts.add('Alt ${altitude!.toStringAsFixed(0)} m');
    }
    return parts.join('   ');
  }

  String get timeText {
    final day = DateFormat('EEEE, dd/MM/yyyy HH:mm:ss', 'id_ID').format(time);
    final off = time.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final hh = off.inHours.abs().toString().padLeft(2, '0');
    final mm = (off.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final tz = time.timeZoneName.startsWith('GMT') ? '' : '${time.timeZoneName} ';
    return '$day ${tz}GMT $sign$hh:$mm';
  }
}
