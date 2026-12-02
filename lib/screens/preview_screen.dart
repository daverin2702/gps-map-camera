import 'dart:typed_data';

import 'package:flutter/material.dart';

class PreviewScreen extends StatelessWidget {
  final Uint8List bytes;
  const PreviewScreen({super.key, required this.bytes});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Foto terakhir'),
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 6,
          child: Image.memory(bytes),
        ),
      ),
    );
  }
}
