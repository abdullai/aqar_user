import 'dart:async';

import 'package:flutter/material.dart';

import '../core/utils/dashboard_greeting.dart';

/// تحية تتبدل وحدها عند الظهر ومنتصف الليل، وعند العودة للتطبيق.
class LiveSalutationText extends StatefulWidget {
  const LiveSalutationText({super.key, required this.isAr, this.style});

  final bool isAr;
  final TextStyle? style;

  @override
  State<LiveSalutationText> createState() => _LiveSalutationTextState();
}

class _LiveSalutationTextState extends State<LiveSalutationText>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(
      DashboardGreeting.untilNextSalutation(
            DashboardGreeting.nowSaudiArabia(),
          ) +
          const Duration(seconds: 1),
      _refresh,
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _schedule();
  }

  // المؤقتات تتأخر في الخلفية.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
        DashboardGreeting.partnerSalutationLine(isAr: widget.isAr),
        maxLines: 1,
        softWrap: false,
        style: widget.style,
      );
}
