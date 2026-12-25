import 'dart:async';
import 'package:aqar_user/core/dashboard_loads.dart';

Future<void> main() async {
  final loads = DashboardLoads();
  final gate = Completer<void>();
  var calls = 0;
  Future<void> read() async {
    calls++;
    await gate.future;
  }

  final first = loads.run('a', 1, 'cards', read);
  final same = loads.run('a', 1, 'cards', read);
  if (!identical(first, same) || calls != 1) throw StateError('duplicate');
  final other = loads.run('b', 1, 'cards', read);
  final session = loads.run('a', 2, 'cards', read);
  final tab = loads.run('a', 1, 'favorites', read);
  if (calls != 4) throw StateError('scope');
  final refresh = loads.run('a', 1, 'cards', read, force: true);
  if (calls != 4) throw StateError('overlap');
  gate.complete();
  await Future.wait([first, same, other, session, tab, refresh]);
  if (calls != 5) throw StateError('missing refresh');
  try {
    await loads.run('a', 1, 'cards', () => throw StateError('offline'));
    throw Exception('error swallowed');
  } on StateError {
    await loads.run('a', 1, 'cards', read);
  }
  if (calls != 6) throw StateError('retry');
  print('Dashboard loads: 6 checks passed');
}
