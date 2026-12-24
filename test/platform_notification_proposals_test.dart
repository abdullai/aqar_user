import 'dart:io';

import 'package:aqar_user/screens/platform_notification_proposals_screen.dart';
import 'package:aqar_user/services/platform_notification_proposals_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeApi implements PlatformNotificationProposalsApi {
  int submissions = 0;
  Map<String, dynamic>? submitted;
  final List<bool> decisions = [];
  bool failReview = false;

  @override
  Future<List<Map<String, dynamic>>> list() async => [
        {
          'id': 'proposal',
          'title_ar': 'عنوان',
          'title_en': 'Title',
          'body_ar': 'نص',
          'body_en': 'Body',
          'audience': 'all_users',
          'bell': true,
          'device_push': false,
          'intended_at': '2030-01-01T10:00:00Z',
          'status': 'pending',
          'submitted_by': 'author',
          'submitted_at': '2029-01-01T00:00:00Z',
        }
      ];

  @override
  Future<void> submit(Map<String, dynamic> proposal) async {
    submissions++;
    submitted = proposal;
  }

  @override
  Future<void> review(String id, bool approve) async {
    if (failReview) throw StateError('forbidden');
    decisions.add(approve);
  }
}

void main() {
  test('navigation requires verified submit or review capability', () {
    expect(canAccessPlatformNotificationProposals({}), isFalse);
    expect(
        canAccessPlatformNotificationProposals(
            {'can_submit': false, 'can_review': false}),
        isFalse);
    expect(
        canAccessPlatformNotificationProposals(
            {'can_submit': true, 'can_review': false}),
        isTrue);
    expect(
        canAccessPlatformNotificationProposals(
            {'can_submit': false, 'can_review': true}),
        isTrue);
    final desk =
        File('lib/screens/platform_staff_desk_screen.dart').readAsStringSync();
    expect(
        desk,
        contains(
            'canAccessPlatformNotificationProposals(_notificationProposalCaps)'));
    expect(desk, contains("id: 'notification_proposals'"));
    expect(desk, contains("review only"));
    expect(desk, contains('.capabilities()'));
  });

  test('migration isolates proposals and only records decisions', () {
    final sql = File(
            'supabase/migrations/20261223050000_platform_notification_proposals.sql')
        .readAsStringSync();
    expect(sql, contains('ENABLE ROW LEVEL SECURITY'));
    expect(sql, contains('FROM PUBLIC, anon, authenticated'));
    expect(sql, contains('NOT (p_bell OR p_device_push)'));
    expect(sql, contains("AT TIME ZONE 'Asia/Riyadh'"));
    expect(sql, contains('v_proposal.submitted_by = auth.uid()'));
    expect(sql,
        contains("'can_submit', public.platform_notification_can_propose()"));
    expect(sql, contains("'can_review', public._staff_can_grant(auth.uid())"));
    expect(sql, contains('FOR UPDATE'));
    expect(sql, isNot(contains('INSERT INTO public.in_app_notifications')));
    expect(sql, isNot(contains('push_notification_outbox')));
    expect(sql, isNot(contains('send_push')));
  });

  testWidgets('bilingual form labels and proposal content follow UI language',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<void> render(String lang) async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('en'), Locale('ar')],
        home: PlatformNotificationProposalsScreen(
          key: ValueKey(lang),
          lang: lang,
          api: FakeApi(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    await render('en');
    expect(find.text('Title in Arabic'), findsOneWidget);
    expect(find.text('Title in English'), findsOneWidget);
    expect(find.text('Body in Arabic'), findsOneWidget);
    expect(find.text('Body in English'), findsOneWidget);
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('عنوان'), findsNothing);
    expect(find.text('العنوان بالعربية'), findsNothing);

    await render('ar');
    expect(find.text('العنوان بالعربية'), findsOneWidget);
    expect(find.text('العنوان بالإنجليزية'), findsOneWidget);
    expect(find.text('النص بالعربية'), findsOneWidget);
    expect(find.text('النص بالإنجليزية'), findsOneWidget);
    expect(find.text('عنوان'), findsOneWidget);
    expect(find.text('Title'), findsNothing);
    expect(find.text('Title in English'), findsNothing);
    await tester.tap(find.text('اختر الوقت المقترح — الرياض'));
    await tester.pumpAndSettle();
    final dialog = tester.element(find.byType(DatePickerDialog));
    expect(Localizations.localeOf(dialog).languageCode, 'ar');
    final cancel = MaterialLocalizations.of(dialog).cancelButtonLabel;
    expect(cancel, isNot('CANCEL'));
    expect(find.text(cancel), findsOneWidget);
  });

  testWidgets('roles only see their permitted actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: PlatformNotificationProposalsScreen(
          lang: 'en', api: FakeApi(), canSubmit: false, canReview: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Submit for review'), findsNothing);
    expect(find.text('Approve for review only'), findsOneWidget);
    expect(
        find.textContaining('no bell or device push delivery'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: PlatformNotificationProposalsScreen(
          lang: 'en', api: FakeApi(), canSubmit: true, canReview: false),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Submit for review'), findsOneWidget);
    expect(find.text('Approve for review only'), findsNothing);
    expect(find.text('Reject'), findsNothing);
  });

  testWidgets('explicit choices required and proposals show Riyadh time',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = FakeApi();
    await tester.pumpWidget(MaterialApp(
        home: PlatformNotificationProposalsScreen(lang: 'en', api: api)));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('no bell or device push delivery'), findsOneWidget);
    expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
            .value,
        false);
    expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile).last)
            .value,
        false);
    await tester.enterText(find.byType(TextFormField).at(0), 'عنوان');
    await tester.enterText(find.byType(TextFormField).at(1), 'Title');
    await tester.enterText(find.byType(TextFormField).at(2), 'نص');
    await tester.enterText(find.byType(TextFormField).at(3), 'Body');
    await tester.ensureVisible(find.text('Submit for review'));
    await tester.tap(find.text('Submit for review'));
    await tester.pump();
    expect(api.submissions, 0);
    expect(find.textContaining('Choose an audience'), findsOneWidget);
    await tester.ensureVisible(find.textContaining('2030-01-01 13:00'));
    expect(find.textContaining('2030-01-01 13:00'), findsOneWidget);
  });

  testWidgets('failed review does not report success', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = FakeApi()..failReview = true;
    await tester.pumpWidget(MaterialApp(
        home: PlatformNotificationProposalsScreen(lang: 'en', api: api)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Approve for review only'));
    await tester.tap(find.text('Approve for review only'));
    await tester.pumpAndSettle();
    expect(api.decisions, isEmpty);
    expect(find.textContaining('Could not confirm decision'), findsOneWidget);
    expect(find.textContaining('Decision recorded only'), findsNothing);
  });

  testWidgets('explicit channel and audience submit a review-only proposal',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = FakeApi();
    await tester.pumpWidget(MaterialApp(
        home: PlatformNotificationProposalsScreen(lang: 'en', api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'عنوان');
    await tester.enterText(find.byType(TextFormField).at(1), 'Title');
    await tester.enterText(find.byType(TextFormField).at(2), 'نص');
    await tester.enterText(find.byType(TextFormField).at(3), 'Body');
    await tester.tap(find.text('Intended audience'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Platform team').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Device push'));
    await tester.tap(find.text('Choose intended time — Riyadh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit for review'));
    await tester.pumpAndSettle();
    expect(api.submissions, 1);
    expect(api.submitted!['p_audience'], 'platform_team');
    expect(api.submitted!['p_bell'], false);
    expect(api.submitted!['p_device_push'], true);
    expect(api.submitted!['p_intended_riyadh'], isNot(contains('Z')));
    expect(find.textContaining('nothing was sent'), findsOneWidget);
  });
}
