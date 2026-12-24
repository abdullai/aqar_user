import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PlatformAdMedia {
  const PlatformAdMedia(this.kind, this.mime, this.maxBytes);

  final String kind;
  final String mime;
  final int maxBytes;

  static const extensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'mp4',
    'webm',
    'pdf'
  ];

  static PlatformAdMedia? forFile(String name, int size) {
    final extension = name.split('.').last.toLowerCase();
    final media = switch (extension) {
      'jpg' ||
      'jpeg' =>
        const PlatformAdMedia('image', 'image/jpeg', 10 * 1024 * 1024),
      'png' => const PlatformAdMedia('image', 'image/png', 10 * 1024 * 1024),
      'webp' => const PlatformAdMedia('image', 'image/webp', 10 * 1024 * 1024),
      'mp4' => const PlatformAdMedia('video', 'video/mp4', 25 * 1024 * 1024),
      'webm' => const PlatformAdMedia('video', 'video/webm', 25 * 1024 * 1024),
      'pdf' =>
        const PlatformAdMedia('pdf', 'application/pdf', 10 * 1024 * 1024),
      _ => null,
    };
    return media != null && size > 0 && size <= media.maxBytes ? media : null;
  }

  bool matchesBytes(Uint8List bytes) {
    bool starts(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    return switch (mime) {
      'image/jpeg' => starts([0xff, 0xd8, 0xff]),
      'image/png' => starts([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      'image/webp' =>
        starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8),
      'video/mp4' => starts([0x66, 0x74, 0x79, 0x70], 4),
      'video/webm' => starts([0x1a, 0x45, 0xdf, 0xa3]),
      'application/pdf' => starts([0x25, 0x50, 0x44, 0x46, 0x2d]),
      _ => false,
    };
  }

  static bool validHttps(String value) {
    if (value.trim().isEmpty) return true;
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  static Future<String> upload(PlatformFile file) async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) throw StateError('Authentication required');
    return uploadForStaff(
      file,
      uid: uid,
      put: (path, bytes, mime) async {
        await client.storage.from('platform-ads').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: mime, upsert: false),
            );
      },
    );
  }

  @visibleForTesting
  static Future<String> uploadForStaff(
    PlatformFile file, {
    required String uid,
    required Future<void> Function(String path, Uint8List bytes, String mime)
        put,
  }) async {
    final media = forFile(file.name, file.size);
    if (media == null) throw const FormatException('Unsupported file or size');
    Uint8List bytes;
    if (file.readStream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.readStream!) {
        builder.add(chunk);
        if (builder.length > media.maxBytes) {
          throw const FormatException('File exceeds size limit');
        }
      }
      bytes = builder.takeBytes();
    } else {
      bytes = await file.xFile.readAsBytes();
    }
    if (bytes.length != file.size || !media.matchesBytes(bytes)) {
      throw const FormatException('File content does not match its extension');
    }
    final extension = file.name.split('.').last.toLowerCase();
    final path = '$uid/${DateTime.now().microsecondsSinceEpoch}.$extension';
    await put(path, bytes, media.mime);
    return path;
  }
}
