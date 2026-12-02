import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  /// Meminta izin lokasi. Mengembalikan true bila diizinkan.
  Future<bool> ensurePermission() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    return perm == LocationPermission.whileInUse ||
        perm == LocationPermission.always;
  }

  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  Stream<Position> positions() => Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 3,
        ),
      );

  Future<Position?> current() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (_) {
      return Geolocator.getLastKnownPosition();
    }
  }

  /// Ubah koordinat jadi (judul, alamat lengkap) memakai geocoder bawaan HP.
  Future<(String, String)> reverseGeocode(double lat, double lng) async {
    try {
      final list = await placemarkFromCoordinates(lat, lng);
      if (list.isEmpty) return ('Lokasi tidak dikenal', '');
      final p = list.first;

      bool ok(String? s) => s != null && s.trim().isNotEmpty;
      List<String> uniq(Iterable<String?> xs) {
        final out = <String>[];
        for (final x in xs) {
          if (ok(x) && !out.contains(x!.trim())) out.add(x.trim());
        }
        return out;
      }

      final title = uniq([
        p.subAdministrativeArea ?? p.locality,
        p.administrativeArea,
        p.country,
      ]).join(', ');

      final address = uniq([
        p.street,
        p.subLocality,
        p.locality,
        p.subAdministrativeArea,
        p.administrativeArea,
        p.postalCode,
        p.country,
      ]).join(', ');

      return (title.isEmpty ? 'Lokasi tidak dikenal' : title, address);
    } catch (_) {
      return ('Alamat tidak tersedia', 'Periksa koneksi internet');
    }
  }
}
