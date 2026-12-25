import 'dart:async';

/// Share reads only within one authenticated session. A refresh after a
/// mutation must finish after the earlier read, even when that read fails.
class DashboardLoads {
  final _active = <(String, int, String), Future<void>>{};

  Future<void> run(
      String uid, int epoch, String name, Future<void> Function() read,
      {bool force = false}) {
    final key = (uid, epoch, name);
    final previous = _active[key];
    if (!force && previous != null) return previous;
    final result = Completer<void>();
    _active[key] = result.future;
    Future<void> execute() async {
      try {
        if (previous != null) {
          try {
            await previous;
          } catch (_) {
            // The previous caller receives its own error.
          }
        }
        await read();
        result.complete();
      } catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        if (identical(_active[key], result.future)) _active.remove(key);
      }
    }

    unawaited(execute());
    return result.future;
  }
}
