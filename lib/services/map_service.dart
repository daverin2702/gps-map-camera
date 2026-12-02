import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

class MapResult {
  final Uint8List? bytes;
  final String source; // 'google', 'osm', atau 'none'
  final String? googleError;
  const MapResult(this.bytes, this.source, [this.googleError]);
}

/// Peta mini: Google Maps Static API, cadangan OpenStreetMap.
class MapService {
  static const mapTypes = ['hybrid', 'roadmap', 'satellite', 'terrain'];
  static const mapTypeLabels = {
    'hybrid': 'Hybrid',
    'roadmap': 'Normal',
    'satellite': 'Satelit',
    'terrain': 'Terrain',
  };
  static const _prefKey = 'google_maps_api_key';

  final _cache = <String, MapResult>{};
  final _tileCache = <String, Uint8List>{};
  String _apiKey = '';

  String get apiKey => _apiKey;
  bool get hasGoogleKey => _apiKey.isNotEmpty;

  /// Ambil key: yang disimpan di HP lebih dulu, lalu dari saat build.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey) ?? '';
    _apiKey = saved.isNotEmpty
        ? saved
        : (AppConfig.hasApiKey ? AppConfig.googleMapsApiKey : '');
  }

  Future<void> saveKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, key.trim());
    _apiKey = key.trim().isNotEmpty
        ? key.trim()
        : (AppConfig.hasApiKey ? AppConfig.googleMapsApiKey : '');
    _cache.clear();
  }

  Future<MapResult> fetch(double lat, double lng, String mapType) async {
    final ck = '${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)},$mapType,$_apiKey';
    final cached = _cache[ck];
    if (cached != null) return cached;

    String? gErr;
    if (hasGoogleKey) {
      final (bytes, err) = await _google(lat, lng, mapType);
      if (bytes != null) return _cache[ck] = MapResult(bytes, 'google');
      gErr = err;
    } else {
      gErr = 'API key Google Maps belum diisi';
    }

    final osm = await _osm(lat, lng);
    final res = MapResult(osm, osm != null ? 'osm' : 'none', gErr);
    if (osm != null) _cache[ck] = res;
    return res;
  }

  Future<(Uint8List?, String?)> _google(
      double lat, double lng, String mapType) async {
    final uri = Uri.https('maps.googleapis.com', '/maps/api/staticmap', {
      'center': '$lat,$lng',
      'zoom': '17',
      'size': '300x300',
      'scale': '2',
      'maptype': mapType,
      'markers': 'color:red|$lat,$lng',
      'key': _apiKey,
    });
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      final type = res.headers['content-type'] ?? '';
      if (res.statusCode == 200 && type.startsWith('image')) {
        return (res.bodyBytes, null);
      }
      var body = '';
      if (!type.startsWith('image')) {
        body = res.body.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (body.length > 160) body = '${body.substring(0, 160)}…';
      }
      return (
        null,
        'Google menolak (HTTP ${res.statusCode})${body.isEmpty ? '' : ': $body'}'
      );
    } catch (e) {
      return (null, 'Tidak bisa menghubungi Google Maps');
    }
  }

  /// Susun peta 512x512 dari tile OpenStreetMap, titik di tengah.
  Future<Uint8List?> _osm(double lat, double lng) async {
    const z = 18;
    const size = 512.0;
    final n = math.pow(2, z).toDouble() * 256;
    final latR = lat * math.pi / 180;
    final px = (lng + 180) / 360 * n;
    final py = (1 - math.log(math.tan(latR) + 1 / math.cos(latR)) / math.pi) / 2 * n;
    final left = px - size / 2;
    final top = py - size / 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size),
        Paint()..color = const Color(0xFFE0E0E0));

    var got = 0;
    for (var tx = (left / 256).floor(); tx <= ((left + size - 1) / 256).floor(); tx++) {
      for (var ty = (top / 256).floor(); ty <= ((top + size - 1) / 256).floor(); ty++) {
        final bytes = await _tile(z, tx, ty);
        if (bytes == null) continue;
        try {
          final codec = await ui.instantiateImageCodec(bytes);
          final img = (await codec.getNextFrame()).image;
          canvas.drawImage(img, Offset(tx * 256 - left, ty * 256 - top), Paint());
          got++;
        } catch (_) {}
      }
    }
    if (got == 0) return null;

    // Pin merah
    const c = Offset(size / 2, size / 2);
    final pin = Path()
      ..moveTo(c.dx, c.dy)
      ..lineTo(c.dx - 15, c.dy - 30)
      ..lineTo(c.dx + 15, c.dy - 30)
      ..close()
      ..addOval(Rect.fromCircle(center: Offset(c.dx, c.dy - 40), radius: 19));
    canvas.drawShadow(pin, Colors.black, 4, false);
    canvas.drawPath(pin, Paint()..color = const Color(0xFFE53935));
    canvas.drawCircle(Offset(c.dx, c.dy - 40), 8, Paint()..color = Colors.white);

    // Atribusi (wajib untuk OpenStreetMap)
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 16))
      ..pushStyle(ui.TextStyle(color: const Color(0xFF333333), fontSize: 16))
      ..addText('© OpenStreetMap');
    final p = pb.build()..layout(const ui.ParagraphConstraints(width: size));
    canvas.drawRect(
        Rect.fromLTWH(size - p.longestLine - 10, size - p.height - 4,
            p.longestLine + 10, p.height + 4),
        Paint()..color = const Color(0xCCFFFFFF));
    canvas.drawParagraph(p, Offset(size - p.longestLine - 5, size - p.height - 2));

    final out = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<Uint8List?> _tile(int z, int x, int y) async {
    final k = '$z/$x/$y';
    final c = _tileCache[k];
    if (c != null) return c;
    try {
      final res = await http.get(
        Uri.https('tile.openstreetmap.org', '/$z/$x/$y.png'),
        headers: {'User-Agent': 'GPSMapCamera/1.0 (github.com/daverin2702/gps-map-camera)'},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) return _tileCache[k] = res.bodyBytes;
    } catch (_) {}
    return null;
  }
}
