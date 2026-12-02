/// Konfigurasi aplikasi.
///
/// API key Google Maps (aktifkan "Maps Static API" di Google Cloud Console).
/// Bisa diisi langsung di bawah, atau saat build:
///   flutter build apk --dart-define=MAPS_API_KEY=AIza....
class AppConfig {
  static const String googleMapsApiKey = String.fromEnvironment(
    'MAPS_API_KEY',
    defaultValue: 'ISI_API_KEY_ANDA',
  );

  static bool get hasApiKey =>
      googleMapsApiKey.isNotEmpty && googleMapsApiKey != 'ISI_API_KEY_ANDA';

  /// Nama album di galeri tempat foto disimpan.
  static const String albumName = 'GPS Map Camera';

  /// Teks label kecil di atas watermark.
  static const String badgeText = 'GPS Map Camera';
}
