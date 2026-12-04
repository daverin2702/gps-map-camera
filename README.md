# GPS Map Camera (Android & iOS)

Aplikasi kamera Flutter yang menambahkan watermark lokasi ke setiap foto:

- Peta mini Google Maps (titik merah di lokasi Anda), bisa diganti Hybrid / Normal / Satelit / Terrain
- Nama wilayah dan alamat lengkap
- Latitude & longitude (6 desimal), akurasi GPS, ketinggian
- Hari, tanggal, jam, dan zona waktu (contoh: Rabu, 02/12/2026 10:30:15 WIB GMT +07:00)
- Pratinjau watermark langsung di layar kamera
- Flash (mati/otomatis/nyala), ganti kamera depan/belakang
- Foto tersimpan otomatis di Galeri, album **GPS Map Camera**
- **Otomatis landscape**: miringkan HP, foto & watermark ikut landscape (dideteksi dari sensor gerak)
- API key Google Maps bisa diisi langsung di aplikasi lewat ikon ⚙ (tanpa build ulang)
- Peta cadangan OpenStreetMap jika API key belum diisi atau ditolak Google

## 1. Siapkan API key Google Maps
1. Buka https://console.cloud.google.com → buat project.
2. Menu **APIs & Services → Library** → aktifkan **Maps Static API**.
3. **Credentials → Create credentials → API key**. Sebaiknya batasi key hanya untuk *Maps Static API*.
4. Google mewajibkan akun penagihan (billing) aktif, tapi ada kuota gratis bulanan.

Alamat diambil dari geocoder bawaan HP (gratis, tanpa key). Tanpa API key, peta mini memakai OpenStreetMap. Jika Google menolak key (billing belum aktif, API belum diaktifkan, dsb.), alasannya muncul di layar.

## 2a. Build APK tanpa install apa pun (GitHub Actions)
1. Upload seluruh folder ini ke repository GitHub baru.
2. Repo → **Settings → Secrets and variables → Actions → New repository secret**
   Nama: `MAPS_API_KEY`, isi: API key Anda.
3. Tab **Actions → Build APK → Run workflow**.
4. Setelah selesai (±5–8 menit), unduh `gps-map-camera-apk` dari bagian **Artifacts**, ekstrak, lalu pasang `app-release.apk` di HP Android.

## 2b. Build di komputer sendiri
Butuh [Flutter SDK](https://docs.flutter.dev/get-started/install) dan Android Studio.

```bash
cd gps_map_camera
flutter create . --platforms=android,ios --org com.gpsmapcamera --project-name gps_map_camera
flutter pub get

# Android (APK)
flutter build apk --release --dart-define=MAPS_API_KEY=AIza_KEY_ANDA
# hasil: build/app/outputs/flutter-apk/app-release.apk

# Coba langsung di HP yang tersambung USB
flutter run --dart-define=MAPS_API_KEY=AIza_KEY_ANDA
```

`flutter create .` hanya membuat file yang belum ada; `AndroidManifest.xml` dan `Info.plist` (berisi izin kamera, lokasi, galeri) yang sudah disediakan tidak akan ditimpa.

Atau isi API key langsung di `lib/config.dart` agar tidak perlu `--dart-define`.

## iOS

### Cara A — tanpa Mac (GitHub Actions + Sideloadly)
1. Setiap push, GitHub otomatis mem-build iOS di server Mac. Buka tab **Actions** → run terbaru → **Artifacts** → unduh **gps-map-camera-ipa** dan ekstrak (`gps-map-camera-unsigned.ipa`).
2. Di komputer Windows/Mac, pasang **Sideloadly** (https://sideloadly.io) dan iTunes/Apple Devices.
3. Sambungkan iPhone pakai kabel, buka Sideloadly, seret file .ipa, isi **Apple ID** Anda, klik **Start**.
4. Di iPhone: **Pengaturan → Umum → VPN & Manajemen Perangkat** → percayai Apple ID Anda. Untuk iOS 16+, aktifkan juga **Pengaturan → Privasi & Keamanan → Mode Pengembang**.

Dengan Apple ID gratis, aplikasi berlaku **7 hari** lalu perlu dipasang ulang (Sideloadly bisa refresh otomatis). Dengan Apple Developer Program (berbayar) berlaku 1 tahun dan bisa dibagikan lewat TestFlight.

### Cara B — dengan Mac
```bash
flutter create . --platforms=android,ios --org com.gpsmapcamera --project-name gps_map_camera
cd ios && pod install && cd ..
open ios/Runner.xcworkspace   # pilih Team (Apple ID) di Signing & Capabilities
flutter run --release --dart-define=MAPS_API_KEY=AIza_KEY_ANDA
```
Jika `pod install` meminta versi iOS, buka `ios/Podfile` dan set `platform :ios, '13.0'`.

## Struktur kode
```
lib/
  main.dart                      # entry point
  config.dart                    # API key, nama album
  screens/camera_screen.dart     # layar kamera utama
  screens/preview_screen.dart    # lihat foto terakhir
  services/location_service.dart # GPS + alamat
  services/map_service.dart      # gambar peta Google Static Maps
  services/watermark_service.dart# menggambar watermark ke foto resolusi penuh
  services/watermark_data.dart   # format teks koordinat & waktu
  widgets/watermark_overlay.dart # pratinjau watermark di kamera
```

## Ubah tampilan
- Teks label: `AppConfig.badgeText` di `lib/config.dart`
- Zoom peta: `'zoom': '17'` di `map_service.dart`
- Ukuran/warna kartu: `watermark_service.dart` (foto) dan `watermark_overlay.dart` (pratinjau) — ubah keduanya agar sama.
