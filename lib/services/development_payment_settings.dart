import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/payment/development_payment_policy.dart';
import 'connectivity_guard.dart';

class DevelopmentPaymentSettings extends ChangeNotifier
    with WidgetsBindingObserver {
  DevelopmentPaymentSettings._();
  static final instance = DevelopmentPaymentSettings._();

  SupabaseClient get _client => Supabase.instance.client;
  DevelopmentPaymentPolicy? _policy;
  String? _owner;
  int _generation = 0;
  int _revision = -1;
  bool _started = false;
  bool _offline = false;
  Timer? _retry;
  RealtimeChannel? _channel;
  StreamSubscription<AuthState>? _auth;
  StreamSubscription<bool>? _network;

  bool get ready => _policy != null && _owner == _client.auth.currentUser?.id;
  bool get enabled => ready && _policy!.enabled;
  bool get cardsVisible => ready && _policy!.cardsVisible;

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _auth = _client.auth.onAuthStateChange
        .listen((_) => _syncOwner(), onError: (Object error) => _invalidate());
    _network = ConnectivityGuard.onStatusChange().listen((connected) {
      _offline = !connected;
      if (_offline) {
        _invalidate();
      } else {
        unawaited(refresh());
      }
    }, onError: (Object error) => _invalidate());
    _syncOwner();
  }

  void _syncOwner() {
    final next = _client.auth.currentUser?.id;
    if (next == _owner) return;
    _owner = next;
    _revision = -1;
    _invalidate();
    final old = _channel;
    if (old != null) _client.removeChannel(old).ignore();
    _channel = null;
    if (next == null) return;
    final channel =
        _client.channel('development-payment-settings-$_generation');
    _channel = channel;
    channel
        .onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'development_payment_settings',
      callback: (_) {
        if (channel != _channel) return;
        _invalidate();
        unawaited(refresh());
      },
    )
        .subscribe((status, error) {
      if (channel == _channel && status == RealtimeSubscribeStatus.subscribed) {
        unawaited(refresh());
      }
    });
    unawaited(refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  void _invalidate() {
    _generation++;
    _retry?.cancel();
    if (_policy == null) return;
    _policy = null;
    notifyListeners();
  }

  Future<bool> refresh() => _request(null);

  Future<bool> save({required bool enabled, required bool cardsVisible}) async {
    if (!ready) return false;
    final owner = _owner;
    final result = await _request({
      'p_enabled': enabled,
      'p_cards_visible': enabled && cardsVisible,
      'p_revision': _revision,
    });
    if (owner != _owner) return false;
    if (!result) await refresh();
    return result && owner == _owner;
  }

  Future<bool> _request(Map<String, dynamic>? params) async {
    final owner = _owner;
    if (_offline || owner == null || owner != _client.auth.currentUser?.id) {
      return false;
    }
    final generation = ++_generation;
    final saving = params != null;
    try {
      final data = await _client
          .rpc(
            saving
                ? 'set_development_payment_settings'
                : 'get_development_payment_settings',
            params: params,
          )
          .timeout(const Duration(seconds: 8));
      if (_owner != owner || _client.auth.currentUser?.id != owner) {
        return false;
      }
      final next = DevelopmentPaymentPolicy.parse(data);
      if (generation != _generation) {
        return saving && next != null && data['ok'] == true;
      }
      if (next == null ||
          next.revision < _revision ||
          (saving && data['ok'] != true)) {
        _invalidate();
        return false;
      }
      final changed = !ready ||
          _revision != next.revision ||
          enabled != next.enabled ||
          cardsVisible != next.cardsVisible;
      _policy = next;
      _revision = next.revision;
      if (changed) notifyListeners();
      return true;
    } catch (_) {
      if (generation == _generation) _invalidate();
      return false;
    } finally {
      if (!_offline &&
          _started &&
          owner == _owner &&
          generation >= _generation - 1) {
        _retry?.cancel();
        _retry = Timer(const Duration(minutes: 2), () => unawaited(refresh()));
      }
    }
  }

  @override
  void dispose() {
    _started = false;
    _owner = null;
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    _network?.cancel();
    _retry?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) _client.removeChannel(channel).ignore();
    super.dispose();
  }
}
