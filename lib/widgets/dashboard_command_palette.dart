import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/profile/profile_avatar_hub.dart';

class DashboardCommand {
  const DashboardCommand({
    required this.titleAr,
    required this.titleEn,
    required this.hintAr,
    required this.hintEn,
    required this.icon,
    required this.onTap,
  });

  final String titleAr;
  final String titleEn;
  final String hintAr;
  final String hintEn;
  final IconData icon;
  final VoidCallback onTap;
}

/// لوحة أوامر: Ctrl+K أو ضغطة على الصورة. تنقّل فوري بلا انتظار الرئيسية.
Future<void> showDashboardCommandPalette({
  required BuildContext context,
  required bool isAr,
  required List<DashboardCommand> commands,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CommandPaletteDialog(isAr: isAr, commands: commands),
  );
}

class _CommandPaletteDialog extends StatefulWidget {
  const _CommandPaletteDialog({required this.isAr, required this.commands});

  final bool isAr;
  final List<DashboardCommand> commands;

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  final _query = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<DashboardCommand> get _visible {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return widget.commands;
    return widget.commands.where((c) {
      final blob = '${c.titleAr} ${c.titleEn} ${c.hintAr} ${c.hintEn}'
          .toLowerCase();
      return blob.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isAr;
    final cs = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return Directionality(
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: wide ? 24 : 12,
          vertical: wide ? 24 : 12,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide ? 560 : 440,
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ValueListenableBuilder<String>(
                      valueListenable: ProfileAvatarHub.url,
                      builder: (context, avatar, _) {
                        final show = avatar.trim().isNotEmpty;
                        return CircleAvatar(
                          radius: 18,
                          backgroundImage:
                              show ? NetworkImage(avatar) : null,
                          child: show
                              ? null
                              : Icon(Icons.person, color: cs.primary),
                        );
                      },
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isAr ? 'تنقّل فوري' : 'Quick jump',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            isAr
                                ? 'Ctrl+K من أي تبويب'
                                : 'Ctrl+K from any tab',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: isAr ? 'إغلاق' : 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _query,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(appGlyph(Icons.search_rounded)),
                    hintText: isAr
                        ? 'ابحث: رئيسية، صفحتي، دعم…'
                        : 'Search: Home, My page, Support…',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: _visible.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            isAr ? 'لا توجد نتيجة' : 'No matches',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.manual,
                          itemCount: _visible.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, i) {
                            final c = _visible[i];
                            return ListTile(
                              dense: true,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              leading: Icon(c.icon, color: cs.primary),
                              title: Text(
                                isAr ? c.titleAr : c.titleEn,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                isAr ? c.hintAr : c.hintEn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () {
                                Navigator.pop(context);
                                c.onTap();
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// يلتقط Ctrl+K أو Cmd+K بينما اللوحة مركّبة.
bool dashboardCommandPaletteKey(KeyEvent event) {
  if (event is! KeyDownEvent) return false;
  if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
  return HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;
}
