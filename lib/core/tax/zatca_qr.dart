import 'dart:convert';

class ZatcaQr {
  const ZatcaQr._();

  static String tlvBase64({
    required String sellerName,
    required String vatNumber,
    required String issuedAtUtc,
    required int grossHalalas,
    required int vatHalalas,
    String invoiceHash = '',
    String digitalSignature = '',
    String publicKey = '',
    String signingCertificate = '',
  }) {
    if (sellerName.trim().isEmpty ||
        !RegExp(r'^3\d{13}3$').hasMatch(vatNumber.trim())) {
      return '';
    }
    final tags = <int, String>{
      1: sellerName.trim(),
      2: vatNumber.trim(),
      3: issuedAtUtc.trim(),
      4: (grossHalalas / 100).toStringAsFixed(2),
      5: (vatHalalas / 100).toStringAsFixed(2),
    };
    if (invoiceHash.trim().isNotEmpty) {
      tags[6] = invoiceHash.trim();
    }
    if (digitalSignature.trim().isNotEmpty) {
      tags[7] = digitalSignature.trim();
    }
    if (publicKey.trim().isNotEmpty) {
      tags[8] = publicKey.trim();
    }
    if (signingCertificate.trim().isNotEmpty) {
      tags[9] = signingCertificate.trim();
    }
    final bytes = <int>[];
    for (final entry in tags.entries) {
      final value = utf8.encode(entry.value);
      if (value.length > 255) continue;
      bytes.add(entry.key);
      bytes.add(value.length);
      bytes.addAll(value);
    }
    return base64Encode(bytes);
  }
}
