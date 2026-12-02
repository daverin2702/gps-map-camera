import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Mengambil gambar peta mini dari Google Maps Static API.
class MapService {
  static const mapTypes = ['hybrid', 'roadmap', 'satellite', 'terrain'];
  static const mapTypeLabels = {
    'hybrid': 'Hybrid',
    'roadmap': 'Normal',
    'satellite': 'Satelit',
    'terrain': 'Terrain',
  };

  final _cache = <String, Uint8List>{};

  Future<Uint8List?> fetch(double lat, double lng, String mapType) async {
    if (!AppConfig.hasApiKey) return null;
    final key = '${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)},$mapType';
    final cached = _cache[key];
    if (cached != null) return cached;

    final uri = Uri.https('maps.googleapis.com', '/maps/api/staticmap', {
      'center': '$lat,$lng',
      'zoom': '17',
      'size': '300x300',
      'scale': '2',
      'maptype': mapType,
      'markers': 'color:red|$lat,$lng',
      'key': AppConfig.googleMapsApiKey,
    });

    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      final type = res.headers['content-type'] ?? '';
      if (res.statusCode == 200 && type.startsWith('image')) {
        _cache[key] = res.bodyBytes;
        return res.bodyBytes;
      }
    } catch (_) {}
    return null;
  }
}
