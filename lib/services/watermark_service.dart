import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../config.dart';
import 'watermark_data.dart';

/// Menempelkan watermark (peta + alamat + koordinat + waktu) ke foto
/// dalam resolusi penuh, lalu mengembalikan JPEG.
class WatermarkService {
  /// [rotateTurns]: putar foto 90° x n searah jarum jam sebelum diberi
  /// watermark (dipakai untuk foto landscape).
  static Future<Uint8List> compose(String photoPath, WatermarkData d,
      {int rotateTurns = 0}) async {
    final photo = await _decode(await File(photoPath).readAsBytes());
    final q = rotateTurns % 4;
    final pw = photo.width.toDouble();
    final ph = photo.height.toDouble();
    final w = q.isOdd ? ph : pw;
    final h = q.isOdd ? pw : ph;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(q * math.pi / 2);
    canvas.drawImage(photo, Offset(-pw / 2, -ph / 2), Paint());
    canvas.restore();

    // Semua ukuran relatif terhadap sisi terpendek foto (1 unit = 1%).
    final u = math.min(w, h) / 100;
    final margin = u * 2.5;
    final pad = u * 2.5;
    final cardW = w - margin * 2;
    final mapSize = u * 26;
    final textW = cardW - pad * 3 - mapSize;
    final gap = u * 0.9;

    final paras = <ui.Paragraph>[
      _para(d.title, u * 4.2, FontWeight.w700, textW, 2),
      _para(d.address, u * 3.0, FontWeight.w400, textW, 3),
      _para(d.coordText, u * 3.0, FontWeight.w500, textW, 1),
      if (d.extraText.isNotEmpty)
        _para(d.extraText, u * 2.7, FontWeight.w400, textW, 1),
      _para(d.timeText, u * 3.0, FontWeight.w400, textW, 2),
    ];
    final textH = paras.fold<double>(0, (s, p) => s + p.height) +
        gap * (paras.length - 1);

    final cardH = math.max(mapSize, textH) + pad * 2;
    final top = h - margin - cardH;
    final radius = Radius.circular(u * 2);

    // Kartu latar semi-transparan
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(margin, top, cardW, cardH), radius),
      Paint()..color = const Color(0x99000000),
    );

    // Label kecil di atas kartu (kanan)
    final badge = _para(AppConfig.badgeText, u * 2.6, FontWeight.w600,
        cardW, 1);
    final bw = badge.longestLine + u * 3;
    final bh = badge.height + u * 1.2;
    final bRect = Rect.fromLTWH(margin + cardW - bw, top - bh - u, bw, bh);
    canvas.drawRRect(RRect.fromRectAndRadius(bRect, Radius.circular(u * 1.2)),
        Paint()..color = const Color(0x99000000));
    canvas.drawParagraph(badge, Offset(bRect.left + u * 1.5, bRect.top + u * 0.6));

    // Peta mini
    final mapRect = Rect.fromLTWH(
        margin + pad, top + (cardH - mapSize) / 2, mapSize, mapSize);
    final mapRRect = RRect.fromRectAndRadius(mapRect, Radius.circular(u * 1.5));
    canvas.save();
    canvas.clipRRect(mapRRect);
    if (d.mapBytes != null) {
      final map = await _decode(d.mapBytes!);
      canvas.drawImageRect(
        map,
        Rect.fromLTWH(0, 0, map.width.toDouble(), map.height.toDouble()),
        mapRect,
        Paint()..filterQuality = FilterQuality.high,
      );
    } else {
      canvas.drawRect(mapRect, Paint()..color = const Color(0xFF455A64));
      final ph = _para('Peta tidak\ntersedia', u * 2.6, FontWeight.w500,
          mapSize, 2, align: TextAlign.center);
      canvas.drawParagraph(
          ph, Offset(mapRect.left, mapRect.center.dy - ph.height / 2));
    }
    canvas.restore();
    canvas.drawRRect(
        mapRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.3
          ..color = Colors.white70);

    // Teks
    var y = top + (cardH - textH) / 2;
    final x = margin + pad * 2 + mapSize;
    for (final p in paras) {
      canvas.drawParagraph(p, Offset(x, y));
      y += p.height + gap;
    }

    final outW = w.round(), outH = h.round();
    final out = await recorder.endRecording().toImage(outW, outH);
    final raw = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
    return compute(_encodeJpg, {
      'w': outW,
      'h': outH,
      'bytes': raw!.buffer.asUint8List(),
    });
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  }

  static ui.Paragraph _para(
    String text,
    double size,
    FontWeight weight,
    double width,
    int maxLines, {
    TextAlign align = TextAlign.left,
  }) {
    final b = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    ))
      ..pushStyle(ui.TextStyle(
        color: Colors.white,
        fontSize: size,
        fontWeight: weight,
        height: 1.15,
        shadows: [
          Shadow(color: Colors.black54, blurRadius: size * 0.15),
        ],
      ))
      ..addText(text);
    return b.build()..layout(ui.ParagraphConstraints(width: width));
  }
}

Uint8List _encodeJpg(Map<String, dynamic> a) {
  final bytes = a['bytes'] as Uint8List;
  final image = img.Image.fromBytes(
    width: a['w'] as int,
    height: a['h'] as int,
    bytes: bytes.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(img.encodeJpg(image, quality: 92));
}
