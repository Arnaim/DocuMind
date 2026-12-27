import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BrandLogo extends StatefulWidget {
  const BrandLogo({super.key});

  @override
  State<BrandLogo> createState() => _BrandLogoState();
}

class _BrandLogoState extends State<BrandLogo> {
  late final Future<Uint8List> _art = rootBundle
      .loadString('assets/branding/wordmark.webp.b64')
      .then((value) => base64Decode(value.trim()));

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'DocuMind',
    child: Container(
      width: 170,
      height: 60,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF2ED),
        borderRadius: BorderRadius.circular(14),
      ),
      child: FutureBuilder<Uint8List>(
        future: _art,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('DocuMind', style: TextStyle(color: Color(0xFF4A0739), fontWeight: FontWeight.bold)));
          }
          if (!snapshot.hasData) return const SizedBox.expand();
          return Image.memory(snapshot.data!, fit: BoxFit.contain, excludeFromSemantics: true);
        },
      ),
    ),
  );
}
