import 'dart:typed_data';

import 'package:aqar_user/services/platform_ad_media.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps approved extensions and enforces per-type size limits', () {
    expect(
        PlatformAdMedia.forFile('cover.JPG', 10 * 1024 * 1024)?.kind, 'image');
    expect(PlatformAdMedia.forFile('cover.jpg', 10 * 1024 * 1024 + 1), isNull);
    expect(PlatformAdMedia.forFile('clip.mp4', 25 * 1024 * 1024)?.mime,
        'video/mp4');
    expect(PlatformAdMedia.forFile('clip.mp4', 25 * 1024 * 1024 + 1), isNull);
    expect(PlatformAdMedia.forFile('brochure.pdf', 1)?.kind, 'pdf');
    expect(PlatformAdMedia.forFile('bad.svg', 100), isNull);
    expect(PlatformAdMedia.forFile('empty.pdf', 0), isNull);
  });

  test('rejects file content that does not match the selected extension', () {
    final png = PlatformAdMedia.forFile('image.png', 8)!;
    expect(
        png.matchesBytes(
            Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10])),
        isTrue);
    expect(png.matchesBytes(Uint8List.fromList('%PDF-'.codeUnits)), isFalse);
    expect(png.matchesBytes(Uint8List(0)), isFalse);
    final mp4 = PlatformAdMedia.forFile('movie.mp4', 8)!;
    expect(
        mp4.matchesBytes(
            Uint8List.fromList([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70])),
        isTrue);
  });

  test('accepts only optional HTTPS links without credentials', () {
    expect(PlatformAdMedia.validHttps(''), isTrue);
    expect(PlatformAdMedia.validHttps('https://example.com/post'), isTrue);
    expect(PlatformAdMedia.validHttps('http://example.com'), isFalse);
    expect(PlatformAdMedia.validHttps('https://user@example.com'), isFalse);
    expect(PlatformAdMedia.validHttps('javascript:alert(1)'), isFalse);
  });

  test('uploads a validated picker stream with a staff prefix and MIME',
      () async {
    final bytes = Uint8List.fromList('%PDF-1.7'.codeUnits);
    final file = PlatformFile(
        name: 'brochure.PDF',
        size: bytes.length,
        readStream: Stream.value(bytes));
    String? sentPath;
    String? sentMime;
    Uint8List? sentBytes;
    final path = await PlatformAdMedia.uploadForStaff(file, uid: 'staff-uid',
        put: (path, data, mime) async {
      sentPath = path;
      sentMime = mime;
      sentBytes = data;
    });
    expect(path, matches(RegExp(r'^staff-uid/[0-9]+\.pdf$')));
    expect(sentPath, path);
    expect(sentMime, 'application/pdf');
    expect(sentBytes, bytes);
  });

  test('does not upload mismatched or incorrectly sized picker streams',
      () async {
    var sent = false;
    Future<void> put(String path, Uint8List data, String mime) async {
      sent = true;
    }

    final wrongContent = PlatformFile(
        name: 'bad.png',
        size: 5,
        readStream: Stream.value(Uint8List.fromList('%PDF-'.codeUnits)));
    await expectLater(
        PlatformAdMedia.uploadForStaff(wrongContent, uid: 'staff', put: put),
        throwsFormatException);
    final wrongSize = PlatformFile(
        name: 'bad.pdf',
        size: 6,
        readStream: Stream.value(Uint8List.fromList('%PDF-'.codeUnits)));
    await expectLater(
        PlatformAdMedia.uploadForStaff(wrongSize, uid: 'staff', put: put),
        throwsFormatException);
    expect(sent, isFalse);
  });
}
