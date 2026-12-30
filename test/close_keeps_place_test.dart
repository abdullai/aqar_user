import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('closing a chat refreshes the inbox without recreating it', () {
    final src = _read('lib/screens/chat_page.dart');
    expect(src.contains('refreshTick: _listReloadTick'), isTrue);
    expect(src.contains('ValueKey(_listReloadTick)'), isFalse);
  });

  test('my page card lists keep scroll when row counts change', () {
    final src = _read('lib/screens/user_dashboard.my_ads_hub.dart');
    expect(src.contains(r'owner_pub_list_${items.length}'), isFalse);
    expect(src.contains(r'owner_pub_grid_${items.length}'), isFalse);
    expect(src.contains(r'_${rows.length}_${firstId}'), isFalse);
  });

  test('notification destinations open above the communication hub', () {
    final src = _read('lib/services/in_app_notification_router.dart');
    final start = src.indexOf('Future<T?> _pushRootNamed');
    final end = src.indexOf('_dataMap(', start);
    expect(
      src.substring(start, end).contains('_leaveHubIfCovering'),
      isFalse,
    );
  });
}
