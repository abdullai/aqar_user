import 'dart:typed_data';

import 'package:aqar_user/core/shorts/shorts_branded_export.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;

void main() {
  test('exports a decodable image with a visible branded bar', () {
    final image = im.Image(width: 120, height: 100);
    im.fill(image, color: im.ColorRgb8(255, 255, 255));
    final jpeg = ShortsBrandedExport.stamp(
      raw: Uint8List.fromList(im.encodePng(image)),
      brandLine: 'Mawthuq Line',
      idLine: '',
    );
    final result = im.decodeJpg(jpeg);
    expect(result, isNotNull);
    expect(result!.getPixel(60, 90).r, lessThan(200));
  });

  test('does not return unmarked bytes when decoding fails', () {
    expect(
      () => ShortsBrandedExport.stamp(
        raw: Uint8List.fromList([1, 2, 3]),
        brandLine: 'Mawthuq Line',
        idLine: '',
      ),
      throwsFormatException,
    );
  });
}
