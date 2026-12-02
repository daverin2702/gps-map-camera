import 'package:flutter/material.dart';

import '../config.dart';
import '../services/watermark_data.dart';

/// Pratinjau watermark di atas kamera (proporsinya sama dengan hasil foto).
class WatermarkOverlay extends StatelessWidget {
  final WatermarkData data;

  /// Sisi terpendek pratinjau kamera; ukuran watermark mengikuti ini
  /// (sama seperti di foto) agar tetap pas saat landscape.
  final double? shortSide;
  const WatermarkOverlay({super.key, required this.data, this.shortSide});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final u = (shortSide ?? c.maxWidth) / 100;
      TextStyle st(double s, [FontWeight w = FontWeight.w400]) => TextStyle(
            color: Colors.white,
            fontSize: u * s,
            fontWeight: w,
            height: 1.15,
            shadows: const [Shadow(color: Colors.black54, blurRadius: 2)],
          );

      final mapSize = u * 26;
      return Padding(
        padding: EdgeInsets.all(u * 2.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              margin: EdgeInsets.only(bottom: u),
              padding: EdgeInsets.symmetric(horizontal: u * 1.5, vertical: u * 0.6),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(u * 1.2),
              ),
              child: Text(AppConfig.badgeText, style: st(2.6, FontWeight.w600)),
            ),
            Container(
              padding: EdgeInsets.all(u * 2.5),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(u * 2),
              ),
              child: Row(
                children: [
                  Container(
                    width: mapSize,
                    height: mapSize,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(u * 1.5),
                      border: Border.all(color: Colors.white70, width: u * 0.3),
                      color: const Color(0xFF455A64),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: data.mapBytes != null
                        ? Image.memory(data.mapBytes!,
                            fit: BoxFit.cover, gaplessPlayback: true)
                        : Center(
                            child: Text('Peta tidak\ntersedia',
                                textAlign: TextAlign.center,
                                style: st(2.6, FontWeight.w500)),
                          ),
                  ),
                  SizedBox(width: u * 2.5),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(data.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: st(4.2, FontWeight.w700)),
                        SizedBox(height: u * 0.9),
                        Text(data.address,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: st(3.0)),
                        SizedBox(height: u * 0.9),
                        Text(data.coordText,
                            maxLines: 1, style: st(3.0, FontWeight.w500)),
                        if (data.extraText.isNotEmpty) ...[
                          SizedBox(height: u * 0.9),
                          Text(data.extraText, maxLines: 1, style: st(2.7)),
                        ],
                        SizedBox(height: u * 0.9),
                        Text(data.timeText, maxLines: 2, style: st(3.0)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}
