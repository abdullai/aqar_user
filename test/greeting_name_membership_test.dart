import 'package:aqar_user/core/utils/compound_display_name.dart';
import 'package:aqar_user/core/utils/dashboard_greeting.dart';
import 'package:aqar_user/services/partner_membership_service.dart';
import 'package:aqar_user/widgets/login_known_user_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('morning is midnight to noon, evening is noon to midnight', () {
    String at(int h, [int m = 0]) => DashboardGreeting.salutationOnly(
          isAr: true,
          riyadhNow: DateTime.utc(2026, 1, 1, h, m),
        );
    expect(at(0), 'صباح الخير');
    expect(at(11, 59), 'صباح الخير');
    expect(at(12), 'مساء الخير');
    expect(at(23, 59), 'مساء الخير');
    expect(
      DashboardGreeting.untilNextSalutation(DateTime.utc(2026, 1, 31, 23, 30)),
      const Duration(minutes: 30),
    );
  });

  test('shortened names keep compound units whole', () {
    final forms = CompoundDisplayName.fitCandidates(
      'عبد الله محمد بن سعد القحطاني',
    );
    expect(forms.first, contains('القحطاني'));
    expect(forms.last, 'عبد الله');
  });

  testWidgets('personal name shortens; trade name stays complete', (t) async {
    const style = TextStyle(fontSize: 16);
    late ({String text, double fontSize, int lines}) person;
    late ({String text, double fontSize, int lines}) office;
    const full = 'عبدالرحمن محمد سليمان القحطاني';
    const trade = 'مكتب النخبة الذهبية للخدمات العقارية';
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        person = fitIdentityName(context,
            fullName: full, tradeName: false, maxWidth: 320, style: style);
        office = fitIdentityName(context,
            fullName: trade, tradeName: true, maxWidth: 300, style: style);
        return const SizedBox();
      }),
    ));
    expect(person.text, 'عبد الرحمن القحطاني');
    expect(office.text, trade);
    expect(office.lines, 2);
    expect(office.fontSize, lessThan(16));
  });

  test('membership parses server payload and next threshold', () {
    const m = PartnerMembership({
      'tier': 2,
      'points': 386,
      'scores': {'profile': 180},
    });
    expect(m.nextThreshold, 600);
    expect(m.scores['profile'], 180);
    expect(const PartnerMembership({'tier': 4}).nextThreshold, isNull);
  });
}
