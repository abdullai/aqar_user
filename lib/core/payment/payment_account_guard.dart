import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// An open payment screen belongs to the account that opened it.
mixin PaymentAccountGuard<T extends StatefulWidget> on State<T> {
  final _auth = Supabase.instance.client.auth;
  String? _owner;
  StreamSubscription<AuthState>? _subscription;

  bool get paymentAccountActive =>
      mounted && _owner != null && _owner == _auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _owner = _auth.currentUser?.id;
    _subscription = _auth.onAuthStateChange.listen((event) {
      if (!mounted || _owner == null) return;
      if (event.session?.user.id != _owner || !paymentAccountActive) {
        setState(() => _owner = null);
      }
    }, onError: (Object error) {
      if (mounted && !paymentAccountActive) setState(() => _owner = null);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Widget accountChangedView(bool isAr) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              isAr
                  ? 'تغيّر الحساب. افتح الشاشة مجددًا للمتابعة.'
                  : 'Account changed. Reopen this screen to continue.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
}
