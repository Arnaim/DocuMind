import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('approved branding artwork decodes to the expected dimensions', () async {
    for (final (name, width, height) in [
      ('launcher', 192, 192),
      ('wordmark', 420, 137),
    ]) {
      final encoded = await rootBundle.loadString('assets/branding/$name.webp.b64');
      final codec = await ui.instantiateImageCodec(base64Decode(encoded.trim()));
      final frame = await codec.getNextFrame();
      expect(frame.image.width, width);
      expect(frame.image.height, height);
      frame.image.dispose();
      codec.dispose();
    }
  });
}
