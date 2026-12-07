import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../config.dart';
import '../services/location_service.dart';
import '../services/map_service.dart';
import '../services/watermark_data.dart';
import '../services/watermark_service.dart';
import '../widgets/watermark_overlay.dart';
import 'preview_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  final _loc = LocationService();
  final _map = MapService();

  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _camIndex = 0;
  FlashMode _flash = FlashMode.off;
  String? _cameraError;

  StreamSubscription<Position>? _posSub;
  Position? _pos;
  Position? _geocodedAt;
  String _title = 'Mencari lokasi...';
  String _address = 'Pastikan GPS/Lokasi aktif';
  String _mapType = 'hybrid';
  Uint8List? _mapBytes;
  String _mapSource = 'none';
  String? _shownGoogleError;
  DeviceOrientation _orientation = DeviceOrientation.portraitUp;

  Timer? _clock;
  DateTime _now = DateTime.now();
  bool _busy = false;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Uint8List? _lastPhoto;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    _initLocation();
    _initOrientation();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock?.cancel();
    _posSub?.cancel();
    _accelSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      final c = _controller;
      if (c == null) return;
      setState(() => _controller = null);
      c.dispose();
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && _cameras.isNotEmpty) {
        _startCamera(_cameras[_camIndex]);
      }
      if (_posSub == null) _initLocation();
    }
  }

  // ---------------- Kamera ----------------

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _cameraError = 'Kamera tidak ditemukan');
        return;
      }
      final back = _cameras
          .indexWhere((c) => c.lensDirection == CameraLensDirection.back);
      _camIndex = back >= 0 ? back : 0;
      await _startCamera(_cameras[_camIndex]);
    } on CameraException catch (e) {
      setState(() => _cameraError = _cameraMsg(e));
    }
  }

  Future<void> _startCamera(CameraDescription desc) async {
    final old = _controller;
    if (old != null) {
      setState(() => _controller = null);
      await old.dispose();
    }
    final c = CameraController(
      desc,
      ResolutionPreset.veryHigh,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await c.initialize();
      // Foto selalu diambil portrait, lalu diputar sesuai posisi HP
      // (dibaca dari sensor) supaya otomatis landscape.
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
    } on CameraException catch (e) {
      await c.dispose();
      if (mounted) setState(() => _cameraError = _cameraMsg(e));
      return;
    }
    try {
      await c.setFlashMode(
          desc.lensDirection == CameraLensDirection.front ? FlashMode.off : _flash);
    } catch (_) {}
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() {
      _controller = c;
      _cameraError = null;
    });
  }

  String _cameraMsg(CameraException e) {
    if (e.code.contains('AccessDenied') || e.code.contains('Permission')) {
      return 'Izin kamera ditolak. Aktifkan di Pengaturan.';
    }
    return 'Kamera error: ${e.description ?? e.code}';
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    _camIndex = (_camIndex + 1) % _cameras.length;
    await _startCamera(_cameras[_camIndex]);
  }

  Future<void> _toggleFlash() async {
    final next = switch (_flash) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      _ => FlashMode.off,
    };
    try {
      await _controller?.setFlashMode(next);
      setState(() => _flash = next);
    } catch (_) {}
  }

  IconData get _flashIcon => switch (_flash) {
        FlashMode.auto => Icons.flash_auto,
        FlashMode.always => Icons.flash_on,
        _ => Icons.flash_off,
      };

  // ---------------- Orientasi (sensor) ----------------

  void _initOrientation() {
    try {
      _accelSub = accelerometerEventStream(
              samplingPeriod: SensorInterval.uiInterval)
          .listen((e) {
        final ax = e.x.abs(), ay = e.y.abs();
        DeviceOrientation? o;
        // Butuh selisih jelas supaya tidak berkedip saat HP miring sedikit.
        if (ax > ay + 2.5 && ax > 5) {
          o = e.x > 0
              ? DeviceOrientation.landscapeLeft // atas HP di kiri
              : DeviceOrientation.landscapeRight; // atas HP di kanan
        } else if (ay > ax + 2.5 && ay > 5) {
          o = e.y > 0
              ? DeviceOrientation.portraitUp
              : DeviceOrientation.portraitDown;
        }
        if (o != null && o != _orientation && mounted) {
          setState(() => _orientation = o!);
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  /// Putaran foto (kelipatan 90° searah jarum jam) agar tersimpan tegak.
  ///
  /// Kamera depan menghadap ke arah sebaliknya, sehingga arah putar
  /// landscape-nya terbalik dibanding kamera belakang (kalau tidak,
  /// foto selfie landscape tersimpan terbalik 180°).
  int get _photoTurns {
    final front = _cameras.isNotEmpty &&
        _cameras[_camIndex].lensDirection == CameraLensDirection.front;
    return switch (_orientation) {
      DeviceOrientation.landscapeLeft => front ? 1 : 3,
      DeviceOrientation.landscapeRight => front ? 3 : 1,
      DeviceOrientation.portraitDown => 2,
      _ => 0,
    };
  }

  // ---------------- Lokasi ----------------

  Future<void> _initLocation() async {
    await _map.load();
    final granted = await _loc.ensurePermission();
    if (!granted) {
      setState(() {
        _title = 'Izin lokasi ditolak';
        _address = 'Ketuk ikon lokasi untuk membuka Pengaturan';
      });
      return;
    }
    if (!await _loc.isServiceEnabled()) {
      setState(() {
        _title = 'GPS tidak aktif';
        _address = 'Nyalakan Lokasi/GPS di HP Anda';
      });
    }
    final first = await _loc.current();
    if (first != null) _onPosition(first);

    await _posSub?.cancel();
    _posSub = _loc.positions().listen(
      _onPosition,
      onError: (_) {
        _posSub = null;
        if (mounted) {
          setState(() {
            _title = 'GPS tidak aktif';
            _address = 'Nyalakan Lokasi/GPS lalu buka ulang aplikasi';
          });
        }
      },
    );
  }

  void _onPosition(Position p) {
    if (!mounted) return;
    setState(() => _pos = p);
    final last = _geocodedAt;
    if (last == null ||
        Geolocator.distanceBetween(
                last.latitude, last.longitude, p.latitude, p.longitude) >
            20) {
      _geocodedAt = p;
      _refreshPlace(p);
    }
  }

  Future<void> _refreshPlace(Position p) async {
    final (title, address) =
        await _loc.reverseGeocode(p.latitude, p.longitude);
    if (!mounted) return;
    setState(() {
      _title = title;
      _address = address;
    });
    await _loadMap(p);
  }

  Future<void> _loadMap(Position p) async {
    final r = await _map.fetch(p.latitude, p.longitude, _mapType);
    if (!mounted) return;
    setState(() {
      if (r.bytes != null) _mapBytes = r.bytes;
      _mapSource = r.source;
    });
    final err = r.googleError;
    if (err != null && err != _shownGoogleError) {
      _shownGoogleError = err;
      _snack(r.source == 'osm'
          ? '$err. Sementara memakai peta OpenStreetMap. Ketuk ⚙ untuk isi API key.'
          : '$err. Peta tidak tersedia (cek internet).');
    }
  }

  Future<void> _openSettings() async {
    final ctrl = TextEditingController(text: _map.apiKey);
    final srcLabel = switch (_mapSource) {
      'google' => 'Google Maps',
      'osm' => 'OpenStreetMap (cadangan)',
      _ => 'tidak tersedia',
    };
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('API key Google Maps'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tempel API key dari Google Cloud Console (aktifkan "Maps Static API" '
              'dan billing). Kosongkan untuk memakai OpenStreetMap.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                hintText: 'AIza...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Text('Peta saat ini: $srcLabel',
                style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (saved != true) return;
    await _map.saveKey(ctrl.text);
    _shownGoogleError = null;
    final p = _geocodedAt ?? _pos;
    if (p != null) {
      await _loadMap(p);
      if (_mapSource == 'google') _snack('Peta Google Maps aktif');
    }
  }

  Future<void> _cycleMapType() async {
    final i = MapService.mapTypes.indexOf(_mapType);
    setState(() =>
        _mapType = MapService.mapTypes[(i + 1) % MapService.mapTypes.length]);
    if (!_map.hasGoogleKey) {
      _snack('Jenis peta hanya berlaku untuk Google Maps (isi API key di ⚙)');
      return;
    }
    _snack('Peta: ${MapService.mapTypeLabels[_mapType]}');
    final p = _geocodedAt ?? _pos;
    if (p != null) await _loadMap(p);
  }

  WatermarkData _data(DateTime t) => WatermarkData(
        title: _title,
        address: _address,
        lat: _pos?.latitude,
        lng: _pos?.longitude,
        accuracy: _pos?.accuracy,
        altitude: _pos?.altitude,
        time: t,
        mapBytes: _mapBytes,
      );

  // ---------------- Ambil foto ----------------

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      final shot = await c.takePicture();
      final data = _data(DateTime.now());
      final jpg = await WatermarkService.compose(shot.path, data,
          rotateTurns: _photoTurns);

      var access = await Gal.hasAccess(toAlbum: true);
      if (!access) access = await Gal.requestAccess(toAlbum: true);
      if (access) {
        await Gal.putImageBytes(
          jpg,
          album: AppConfig.albumName,
          name: 'GPSMap_${DateFormat('yyyyMMdd_HHmmss').format(data.time)}',
        );
        _snack('Foto tersimpan di Galeri (${AppConfig.albumName})');
      } else {
        _snack('Izin galeri ditolak, foto tidak tersimpan');
      }
      setState(() => _lastPhoto = jpg);
      try {
        await File(shot.path).delete();
      } catch (_) {}
    } catch (e) {
      _snack('Gagal mengambil foto: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
  }

  // ---------------- UI ----------------

  /// Putaran (kelipatan 90° searah jarum jam) agar teks tegak bagi pengguna.
  int get _quarterTurns => switch (_orientation) {
        DeviceOrientation.landscapeLeft => 1,
        DeviceOrientation.landscapeRight => 3,
        DeviceOrientation.portraitDown => 2,
        _ => 0,
      };

  double get _iconTurns => switch (_orientation) {
        DeviceOrientation.landscapeLeft => 0.25,
        DeviceOrientation.landscapeRight => -0.25,
        DeviceOrientation.portraitDown => 0.5,
        _ => 0,
      };

  Widget _rot(Widget child) => AnimatedRotation(
        turns: _iconTurns,
        duration: const Duration(milliseconds: 250),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: Center(
                child: c != null && c.value.isInitialized
                    ? AspectRatio(
                        aspectRatio: 1 / c.value.aspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CameraPreview(c),
                            LayoutBuilder(
                              builder: (context, box) => RotatedBox(
                                quarterTurns: _quarterTurns,
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: WatermarkOverlay(
                                    data: _data(_now),
                                    shortSide: box.biggest.shortestSide,
                                  ),
                                ),
                              ),
                            ),
                            if (_busy)
                              const ColoredBox(
                                color: Colors.black38,
                                child: Center(
                                    child: CircularProgressIndicator()),
                              ),
                          ],
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(24),
                        child: _cameraError != null
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_cameraError!,
                                      textAlign: TextAlign.center),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                    onPressed: () async {
                                      await Geolocator.openAppSettings();
                                    },
                                    child: const Text('Buka Pengaturan'),
                                  ),
                                ],
                              )
                            : const CircularProgressIndicator(),
                      ),
              ),
            ),
            _bottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _topBar() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            IconButton(
                onPressed: _toggleFlash,
                icon: _rot(Icon(_flashIcon)),
                tooltip: 'Flash'),
            IconButton(
                onPressed: _cycleMapType,
                icon: _rot(const Icon(Icons.layers)),
                tooltip: 'Jenis peta'),
            IconButton(
                onPressed: _openSettings,
                icon: _rot(const Icon(Icons.settings)),
                tooltip: 'Pengaturan peta'),
            const Spacer(),
            Text(
              _pos == null
                  ? 'GPS: mencari...'
                  : 'GPS ±${_pos!.accuracy.toStringAsFixed(0)} m',
              style: TextStyle(
                  color: _pos == null ? Colors.orangeAccent : Colors.greenAccent),
            ),
            IconButton(
              onPressed: () async {
                if (_pos == null) {
                  await Geolocator.openAppSettings();
                } else {
                  _geocodedAt = null;
                  _onPosition(_pos!);
                  _snack('Memperbarui lokasi...');
                }
              },
              icon: _rot(const Icon(Icons.my_location)),
              tooltip: 'Perbarui lokasi',
            ),
          ],
        ),
      );

  Widget _bottomBar() => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            GestureDetector(
              onTap: _lastPhoto == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => PreviewScreen(bytes: _lastPhoto!))),
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white54),
                  color: Colors.white10,
                ),
                clipBehavior: Clip.antiAlias,
                child: _lastPhoto == null
                    ? _rot(const Icon(Icons.photo, color: Colors.white54))
                    : _rot(Image.memory(_lastPhoto!, fit: BoxFit.cover)),
              ),
            ),
            GestureDetector(
              onTap: _capture,
              child: Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 5),
                ),
                padding: const EdgeInsets.all(5),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _busy ? Colors.grey : Colors.white,
                  ),
                ),
              ),
            ),
            IconButton(
              iconSize: 34,
              onPressed: _cameras.length > 1 ? _switchCamera : null,
              icon: _rot(const Icon(Icons.cameraswitch)),
              tooltip: 'Ganti kamera',
            ),
          ],
        ),
      );
}
