import 'dart:convert';

import 'package:aqar_user/services/ads_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final requests = <Uri>[];
  var failAds = false;
  final ads = [
    {'id': 'login', 'placement': 'login', 'published': true, 'app': true},
    {'id': 'app', 'placement': 'in_app', 'published': true, 'app': true},
    {'id': 'team', 'placement': 'team', 'published': true, 'app': true},
    {
      'id': 'support',
      'placement': 'support_card',
      'published': true,
      'app': true
    },
    {'id': 'legacy', 'placement': 'login', 'published': false, 'app': true},
    {'id': 'hidden', 'placement': 'in_app', 'published': true, 'app': false},
  ];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      anonKey: 'test-key',
      httpClient: MockClient((request) async {
        requests.add(request.url);
        if (request.url.path.endsWith('/platform_ad_media')) {
          return http.Response('[]', 200,
              request: request, headers: {'content-type': 'application/json'});
        }
        if (failAds) return http.Response('unavailable', 400, request: request);
        final q = request.url.queryParameters;
        var result = ads.where((ad) {
          if (q['select']!.contains('platform_ad_publications!inner') &&
              ad['published'] != true) {
            return false;
          }
          if (q['placement'] != null &&
              q['placement'] != 'eq.${ad['placement']}') {
            return false;
          }
          if (q['or'] ==
                  '(platform_ad_publications.is.null,placement.eq.in_app)' &&
              ad['published'] == true &&
              ad['placement'] != 'in_app') {
            return false;
          }
          if (q['show_on_app'] == 'eq.true' && ad['app'] != true) return false;
          return true;
        });
        return http.Response(
          jsonEncode(result.toList()),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  setUp(() {
    requests.clear();
    failAds = false;
  });

  tearDownAll(() async {
    await Supabase.instance.dispose();
  });

  test('login feed requests only visible published login ads', () async {
    final result = await AdsService.loadLoginAds();
    expect(result.map((ad) => ad.id), ['login']);
    final q = requests.first.queryParameters;
    expect(q['select'], contains('platform_ad_publications!inner(ad_id)'));
    expect(q['placement'], 'eq.login');
    expect(q['show_on_app'], 'eq.true');
    expect(q['is_active'], 'eq.true');
    expect(q['deleted_at'], 'is.null');
    expect(q['limit'], '50');
  });

  test('in-app feed excludes other platform placements but retains legacy ads',
      () async {
    final result = await AdsService.loadAds(fallbackDemo: false);
    expect(result.map((ad) => ad.id), ['app', 'legacy']);
    final q = requests.first.queryParameters;
    expect(q['select'], contains('platform_ad_publications(ad_id)'));
    expect(q['or'], '(platform_ad_publications.is.null,placement.eq.in_app)');
    expect(q['show_on_app'], 'eq.true');
    expect(q['order'], 'created_at.desc.nullslast');
    expect(q['limit'], '50');
  });

  test('ignoring device visibility does not bypass placement separation',
      () async {
    final result =
        await AdsService.loadAds(fallbackDemo: false, ignorePlatform: true);
    expect(result.map((ad) => ad.id), ['app', 'legacy', 'hidden']);
    expect(requests.first.queryParameters['show_on_app'], isNull);
    expect(requests.first.queryParameters['or'],
        '(platform_ad_publications.is.null,placement.eq.in_app)');
  });

  test('staff management feed retains all platform placements and flags',
      () async {
    final result = await AdsService.loadPlatformAds();
    expect(result.map((ad) => ad.id),
        ['login', 'app', 'team', 'support', 'hidden']);
    final q = requests.first.queryParameters;
    expect(q['select'], contains('platform_ad_publications!inner(ad_id)'));
    expect(q['placement'], isNull);
    expect(q['or'], isNull);
    expect(q['show_on_app'], isNull);
  });

  test('legacy feed preserves its error fallback options', () async {
    failAds = true;
    expect(await AdsService.loadAds(fallbackDemo: false), isEmpty);
    expect(await AdsService.loadAds(), isNotEmpty);
    await expectLater(AdsService.loadLoginAds(), throwsA(anything));
  });
}
