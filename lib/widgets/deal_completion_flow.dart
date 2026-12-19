import 'package:flutter/material.dart';

import '../core/deals/open_accepted_deal.dart';
import '../core/gestures/app_keyboard_popups.dart';
import '../l10n/app_localizations.dart';
import 'aqar_text_field.dart';
import 'deal_clasp_icon.dart';
import 'package:aqar_user/widgets/app_notice.dart';

enum DealEnterPromptChoice { yesDone, stillOpen }

/// تذكير عند دخول المشروع: هل اكتمل إتمام الصفقة خارج التطبيق؟
Future<DealEnterPromptChoice?> showDealEnterCompletionPrompt({
  required BuildContext context,
  required OpenAcceptedDeal deal,
}) {
  final t = AppLocalizations.of(context)!;
  return showAppDialog<DealEnterPromptChoice>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return AlertDialog(
        icon: DealClaspIcon(
          size: 32,
          color: Theme.of(ctx).colorScheme.primary,
        ),
        title: Text(t.dealEnterPromptTitle),
        content: SingleChildScrollView(
          child: Text(
            t.dealEnterPromptBody(deal.title.isEmpty ? '—' : deal.title),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(ctx, DealEnterPromptChoice.stillOpen),
            child: Text(t.dealEnterStillOpen),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, DealEnterPromptChoice.yesDone),
            child: Text(t.dealEnterYesDone),
          ),
        ],
      );
    },
  );
}

/// حذف صفقة مكتملة. لا يُغلق إلا بعد الإقرار.
Future<bool> showCompletedDealDeletePledgeDialog({
  required BuildContext context,
}) {
  final t = AppLocalizations.of(context)!;
  var agreed = false;
  return showAppDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            icon: Icon(
              Icons.delete_outline,
              color: Theme.of(ctx).colorScheme.error,
            ),
            title: Text(t.cartDeletePledgeTitle),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t.cartDeletePledgeBody,
                    style: const TextStyle(height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: agreed,
                    onChanged: (v) => setLocal(() => agreed = v == true),
                    title: Text(
                      t.cartDeletePledgeAgree,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
              ),
              FilledButton(
                onPressed: agreed ? () => Navigator.pop(ctx, true) : null,
                child: Text(t.cartDeleteCompleted),
              ),
            ],
          );
        },
      );
    },
  ).then((v) => v == true);
}

/// إخلاء وتعهد كامل. زر الإرسال يظهر بعد الإقرار فقط.
Future<String?> showDealCompletionPledgeDialog({
  required BuildContext context,
}) {
  final t = AppLocalizations.of(context)!;
  final noteCtrl = TextEditingController();
  var agreed = false;
  return showAppDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: Text(t.dealPledgeTitle),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(t.dealPledgeBody, style: const TextStyle(height: 1.45)),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: agreed,
                    onChanged: (v) => setLocal(() => agreed = v == true),
                    title: Text(
                      t.dealPledgeAgree,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  if (agreed) ...[
                    const SizedBox(height: 8),
                    AqarTextField(
                      controller: noteCtrl,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: t.dealCompleteNoteFieldHint,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(t.dealCompleteCancel),
              ),
              if (agreed)
                FilledButton(
                  onPressed: () {
                    final extra = noteCtrl.text.trim();
                    final note = extra.isEmpty ? t.dealPledgeAgree : extra;
                    Navigator.pop(ctx, note);
                  },
                  child: Text(t.dealCompleteSend),
                ),
            ],
          );
        },
      );
    },
  ).whenComplete(noteCtrl.dispose);
}

/// تفاصيل مبسّطة قبل إرسال إتمام الصفقة.
Future<String?> showDealCompletionNoteSheet({
  required BuildContext context,
}) {
  final t = AppLocalizations.of(context)!;
  final ctrl = TextEditingController();
  return showAppDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return AlertDialog(
        title: Text(t.dealCompleteNoteTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.dealCompleteNoteHint),
            const SizedBox(height: 12),
            AqarTextField(
              controller: ctrl,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: t.dealCompleteNoteFieldHint,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t.dealCompleteCancel),
          ),
          FilledButton(
            onPressed: () {
              final note = ctrl.text.trim();
              if (note.isEmpty) {
                AppNotice.offer(ctx, 
                  SnackBar(content: Text(t.dealCompleteNoteRequired)),
                );
                return;
              }
              Navigator.pop(ctx, note);
            },
            child: Text(t.dealCompleteSend),
          ),
        ],
      );
    },
  ).whenComplete(ctrl.dispose);
}

Future<void> showDealSlotCapDialog({
  required BuildContext context,
  required int used,
  required int max,
}) {
  final t = AppLocalizations.of(context)!;
  return showAppDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        Icons.inventory_2_outlined,
        color: Theme.of(ctx).colorScheme.primary,
      ),
      title: Text(t.dealSlotCapTitle),
      content: Text(t.dealSlotCapBody(used, max)),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t.dealSlotCapOk),
        ),
      ],
    ),
  );
}

Future<void> showInventorySlotCapDialog({
  required BuildContext context,
  required int used,
  required int max,
}) {
  final t = AppLocalizations.of(context)!;
  return showAppDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        Icons.layers_outlined,
        color: Theme.of(ctx).colorScheme.primary,
      ),
      title: Text(t.inventorySlotCapTitle),
      content: Text(t.inventorySlotCapBody(used, max)),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t.dealSlotCapOk),
        ),
      ],
    ),
  );
}
