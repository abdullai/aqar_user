// lib/services/marketing_flow_service.dart
//
// Marketing / REGA workflow calls the Supabase PostgREST + RPC layer (JSON over HTTPS,
// auth via Supabase session). Heavy or third-party integrations belong in Edge Functions
// or external microservices; this client stays a thin, typed facade.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_interceptor.dart';

import '../core/contracts/marketing_contract_template.dart';
import '../core/tax/real_estate_tax_engine.dart';
import '../core/notifications/in_app_notifications.dart';
import '../core/listing/listing_media_hydration.dart';
import '../core/utils/profile_greeting_from_row.dart';
import '../core/utils/users_profiles_safe_select.dart';
import '../core/workflow/listing_workflow.dart';
import '../shared/core/supabase_schema_selects.dart';

class MarketingFlowService {
  final SupabaseClient sb;
  MarketingFlowService(this.sb);

  // ----------------------------
  // Helpers
  // ----------------------------
  List<Map<String, dynamic>> _asListOfMaps(dynamic rows) {
    final list = (rows as List);
    return list
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList(growable: false);
  }

  Map<String, dynamic> _asMap(dynamic row) {
    return Map<String, dynamic>.from(row as Map);
  }

  /// بعض المشاريع تستخدم `listing_request_id` بدل `request_id`؛ واختلاف أسماء الأعمدة
  /// في `select(...)` يسبب PostgREST 400.
  Future<List<Map<String, dynamic>>> _listingInvitesForRequestId(
    String requestId,
  ) async {
    Future<List<Map<String, dynamic>>> pull(String fk) async {
      final rows = await sb
          .from('listing_request_invites')
          .select()
          .eq(fk, requestId)
          .order('created_at', ascending: false);
      return _asListOfMaps(rows);
    }

    for (final fk in const ['request_id', 'listing_request_id']) {
      try {
        final list = await pull(fk);
        for (final m in list) {
          final lr = m['listing_request_id'];
          final rr = m['request_id'];
          final rrs = rr == null ? '' : rr.toString().trim();
          if (rrs.isEmpty && lr != null) {
            m['request_id'] = lr;
          }
        }
        return list;
      } catch (_) {}
    }
    return [];
  }

  String _marketerDisplayName(
    Map<String, dynamic>? p, {
    bool preferArabic = true,
  }) {
    if (p == null) return '';
    final row = Map<String, dynamic>.from(p);
    final primary =
        ProfileGreetingFromRow.displayName(row, isAr: preferArabic)?.trim();
    if (primary != null && primary.isNotEmpty) return primary;
    final alt =
        ProfileGreetingFromRow.displayName(row, isAr: !preferArabic)?.trim();
    if (alt != null && alt.isNotEmpty) return alt;
    for (final k in const [
      'full_name_ar',
      'full_name_en',
      'full_name',
    ]) {
      final s = (p[k] ?? '').toString().trim();
      if (s.isNotEmpty) return s;
    }
    final user = (p['username'] ?? '').toString().trim();
    if (user.isNotEmpty) return user;
    final phone = (p['phone'] ?? '').toString().trim();
    if (phone.isNotEmpty) return phone;
    final lic = (p['license_no'] ?? '').toString().trim();
    if (lic.isNotEmpty) return lic;
    return '';
  }

  Future<String> displayNameForUserId(
    String userId, {
    required bool preferArabic,
  }) async {
    final id = userId.trim();
    if (id.isEmpty) return '';
    final by = await _usersProfilesByIds([id]);
    return _marketerDisplayName(by[id], preferArabic: preferArabic);
  }

  Future<Map<String, Map<String, dynamic>>> _usersProfilesByIds(
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    final uniq = ids.toSet().toList();
    return UsersProfilesSafeSelect.fetchProfilesByIds(
      sb,
      uniq,
      columnAttempts: UsersProfilesSafeSelect.structuredLegalNameColumns,
    );
  }

  String _contractEntityTypeLabel(Map<String, dynamic>? row, bool isAr) {
    final type = (row?['account_type'] ?? '').toString().trim().toLowerCase();
    switch (type) {
      case 'office':
      case 'brokerage_office':
        return isAr ? 'مكتب عقاري' : 'Real estate office';
      case 'company':
        return isAr ? 'شركة عقارية' : 'Real estate company';
      case 'establishment':
      case 'institution':
        return isAr ? 'مؤسسة عقارية' : 'Real estate establishment';
      case 'marketer':
        return isAr ? 'مسوق عقاري مرخص' : 'Licensed real estate marketer';
      default:
        return isAr ? 'مسوق عقاري' : 'Real estate marketer';
    }
  }

  Future<
      ({
        String ownerName,
        String marketerName,
        String marketerEntityType,
        String marketerLicenseNo,
      })> _contractPartiesContext({
    required String ownerId,
    required String marketerId,
    required bool isAr,
  }) async {
    final profs = await _usersProfilesByIds([ownerId, marketerId]);
    final owner = profs[ownerId];
    final marketer = profs[marketerId];
    return (
      ownerName: _marketerDisplayName(owner, preferArabic: isAr),
      marketerName: _marketerDisplayName(marketer, preferArabic: isAr),
      marketerEntityType: _contractEntityTypeLabel(marketer, isAr),
      marketerLicenseNo: (marketer?['license_no'] ?? '').toString().trim(),
    );
  }

  String _uidOrThrow() {
    final uid = sb.auth.currentUser?.id;
    if (uid == null) {
      throw const AuthException('Not authenticated');
    }
    return uid;
  }

  /// يضمن صف `marketer_profiles` قبل إدراج عرض (FK listing_offers.marketer_id).
  Future<void> ensureMarketerProfileRow() async {
    final uid = _uidOrThrow();
    try {
      await sb.rpc('ensure_marketer_profile', params: {'p_uid': uid});
      return;
    } catch (_) {}
    try {
      await sb.from('marketer_profiles').upsert({'user_id': uid});
    } catch (_) {}
  }

  // ----------------------------
  // Role
  // ----------------------------
  Future<bool> isMarketer() async {
    final uid = sb.auth.currentUser?.id;
    if (uid == null) return false;
    final row = await sb
        .from('marketer_profiles')
        .select('user_id')
        .eq('user_id', uid)
        .maybeSingle();
    return row != null;
  }

  // ----------------------------
  // Owner: Requests
  // ----------------------------
  Future<String> createListingRequest({
    required String title,
    required String city,
    required double lat,
    required double lng,
    Map<String, dynamic>? payloadJson,
  }) async {
    final uid = _uidOrThrow();
    final payload = <String, dynamic>{
      'owner_id': uid,
      'title': title,
      'city': city,
      'lat': lat,
      'lng': lng,
      'status': 'new',
      'owner_regulatory_ack_at': DateTime.now().toUtc().toIso8601String(),
      if (payloadJson != null) 'payload_json': payloadJson,
    };
    try {
      final inserted = await sb
          .from('listing_requests')
          .insert(payload)
          .select('id,listing_request_public_code')
          .single();
      return _asMap(inserted)['id'] as String;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('listing_request_public_code') &&
          (msg.contains('column') ||
              msg.contains('schema') ||
              msg.contains('could not find'))) {
        final inserted = await sb
            .from('listing_requests')
            .insert(payload)
            .select('id')
            .single();
        return _asMap(inserted)['id'] as String;
      }
      rethrow;
    }
  }

  /// إقرار تنظيمي لطلبات قديمة (owner_regulatory_ack_at كان NULL) — مرة واحدة.
  Future<void> ownerAckListingRequestRegulatoryAck({
    required String requestId,
  }) async {
    await sb.rpc(
      'listing_request_owner_ack_regulatory',
      params: {'p_request_id': requestId},
    );
  }

  Future<List<Map<String, dynamic>>> ownerMyRequests() async {
    final uid = _uidOrThrow();
    final rows = await sb
        .from('listing_requests')
        .select(
          'id,listing_request_public_code,title,city,status,created_at,selected_marketer_id,contract_id,permits_due_at',
        )
        .eq('owner_id', uid)
        .order('created_at', ascending: false);

    return _asListOfMaps(rows);
  }

  Future<Map<String, dynamic>?> requestById(String requestId) async {
    final row = await sb
        .from('listing_requests')
        .select(
          'id,owner_id,listing_request_public_code,title,city,lat,lng,status,workflow_stage,selected_offer_id,selected_marketer_id,contract_id,permits_due_at,created_at',
        )
        .eq('id', requestId)
        .maybeSingle();

    if (row == null) return null;
    return _asMap(row);
  }

  // ----------------------------
  // Owner: Offers
  // ----------------------------
  Future<List<Map<String, dynamic>>> ownerOffers(
    String requestId, {
    bool includeDeclined = false,
  }) async {
    final rows = await sb
        .from('listing_offers')
        .select(
          'id,marketer_id,price,notes,status,created_at,expires_at,'
          'offer_amount,commission_type,commission_value,marketer_type,round_no,updated_at,owner_responded_at,'
          'owner_decline_reason,decline_kind',
        )
        .eq('request_id', requestId)
        .order('created_at', ascending: false);

    final list = _asListOfMaps(rows);
    if (includeDeclined) return list;
    return list.where((o) {
      final st = (o['status'] ?? '').toString().toLowerCase().trim();
      // الرفض الصريح يُخرج العرض. «owner_rejected» يبقى في قائمة المالك
      // حتى النشر، لأن مسوّقاً آخر اختير وما زالت مهلة 72 ساعة قائمة.
      return !const {'rejected', 'declined', 'owner_declined'}.contains(st);
    }).toList();
  }

  /// عروض الطلب مع محاولة جلب اسم المسوق من `users_profiles` (آمن إن اختلفت الأعمدة).
  Future<List<Map<String, dynamic>>> ownerOffersEnriched(
    String requestId, {
    bool preferArabicNames = true,
  }) async {
    final offers = await ownerOffers(requestId);
    if (offers.isEmpty) return offers;

    final ids = offers
        .map((e) => (e['marketer_id'] ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (ids.isEmpty) return offers;

    final byUser = await _usersProfilesByIds(ids);
    Map<String, Map<String, dynamic>> photographyByOffer = {};
    try {
      final photoRows = await sb
          .from('listing_offer_photography')
          .select('offer_id,amount_sar,details')
          .inFilter('offer_id', offers.map((offer) => offer['id']).toList());
      photographyByOffer = {
        for (final row in _asListOfMaps(photoRows))
          (row['offer_id'] ?? '').toString(): row,
      };
    } catch (_) {}

    return offers.map((o) {
      final mid = (o['marketer_id'] ?? '').toString();
      final prof = byUser[mid];
      return {
        ...o,
        '_photography_component':
            photographyByOffer[(o['id'] ?? '').toString()],
        '_marketer_display_name':
            _marketerDisplayName(prof, preferArabic: preferArabicNames),
        '_marketer_office_name': (prof?['office_name'] ?? '').toString().trim(),
        '_marketer_account_type': (prof?['account_type'] ?? '').toString(),
        '_marketer_entity_label':
            _contractEntityTypeLabel(prof, preferArabicNames),
        '_marketer_phone': (prof?['phone'] ?? '').toString().trim(),
        '_marketer_avatar_url': (prof?['avatar_url'] ?? '').toString().trim(),
        '_marketer_license_no': (prof?['license_no'] ?? '').toString().trim(),
        '_marketer_city': (prof?['city'] ?? prof?['city_ar'] ?? '').toString().trim(),
        '_marketer_district': (prof?['district'] ?? '').toString().trim(),
        '_marketer_lat': prof?['lat'] ?? prof?['latitude'],
        '_marketer_lng': prof?['lng'] ?? prof?['longitude'],
      };
    }).toList();
  }

  /// عروضي النشطة على طلبات سوق الآخرين (متابعة قبول/رفض من السلة).
  Future<List<Map<String, dynamic>>> myActiveMarketRequestOffers() async {
    final uid = sb.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return const [];

    try {
      dynamic rows;
      try {
        rows = await sb
            .from('market_request_offers')
            .select(
              'id,market_request_id,status,created_at,updated_at,message,price_offer,owner_accepted_at,'
              'market_property_requests(id,title,description,purpose,property_type,'
              'city,districts,budget_min,budget_max,area_min_m2,created_at,updated_at,'
              'requester_id,show_requester_name,requester_public_name,'
              'cover_image_storage_path,status,selected_offer_id,completed_at,'
              'deal_completion_note)',
            )
            .eq('offerer_id', uid)
            .order('created_at', ascending: false);
      } catch (_) {
        rows = await sb
            .from('market_request_offers')
            .select(
              'id,market_request_id,status,created_at,message,price_offer',
            )
            .eq('offerer_id', uid)
            .order('created_at', ascending: false);
      }

      final list = _asListOfMaps(rows);
      return list
          .map(_decorateMarketOfferRow)
          .where(_marketOfferRowIsActiveForCart)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// عروض منتهية/مرفوضة أو فاز بها غيرك — لإظهارها في «صفقاتي» مع إخفاء محلي.
  Future<List<Map<String, dynamic>>> myArchivedMarketRequestOffers() async {
    final uid = sb.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return const [];

    try {
      dynamic rows;
      try {
        rows = await sb
            .from('market_request_offers')
            .select(
              'id,market_request_id,status,created_at,updated_at,message,price_offer,owner_accepted_at,'
              'owner_rejection_reason,owner_rejected_at,owner_rejected_by,'
              'market_property_requests(id,title,description,purpose,property_type,'
              'city,districts,budget_min,budget_max,area_min_m2,created_at,updated_at,'
              'requester_id,show_requester_name,requester_public_name,'
              'cover_image_storage_path,status,selected_offer_id,completed_at,'
              'deal_completion_note)',
            )
            .eq('offerer_id', uid)
            .order('created_at', ascending: false)
            .limit(80);
      } catch (_) {
        try {
          rows = await sb
              .from('market_request_offers')
              .select(
                'id,market_request_id,status,created_at,updated_at,message,price_offer,owner_accepted_at,'
                'market_property_requests(id,title,description,purpose,property_type,'
                'city,districts,budget_min,budget_max,area_min_m2,created_at,updated_at,'
                'requester_id,show_requester_name,requester_public_name,'
                'cover_image_storage_path,status,selected_offer_id,completed_at,'
                'deal_completion_note)',
              )
              .eq('offerer_id', uid)
              .order('created_at', ascending: false)
              .limit(80);
        } catch (_) {
          rows = await sb
              .from('market_request_offers')
              .select(
                'id,market_request_id,status,created_at,message,price_offer',
              )
              .eq('offerer_id', uid)
              .order('created_at', ascending: false)
              .limit(80);
        }
      }

      final list = _asListOfMaps(rows);
      return list.map(_decorateMarketOfferRow).where((m) {
        // العروض المسحوبة من قِبل المستخدم نفسه: لا تظهر في الأرشيف
        // (طلب «حذف وإرجاع للرئيسية» في «صفقاتي» يعني الإزالة من السلة).
        final st = (m['status'] ?? '').toString().toLowerCase().trim();
        if (st == 'withdrawn') return false;
        final requestSt =
            (m['_request_status'] ?? '').toString().toLowerCase().trim();
        final selectedOfferId =
            (m['_selected_offer_id'] ?? '').toString().trim();
        final offerId = (m['id'] ?? '').toString().trim();
        if ((requestSt == 'completed' || requestSt == 'closed') &&
            selectedOfferId.isNotEmpty &&
            selectedOfferId != offerId) {
          return false;
        }
        return !_marketOfferRowIsActiveForCart(m);
      }).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Map<String, dynamic> _decorateMarketOfferRow(Map<String, dynamic> m) {
    final nested = m['market_property_requests'];
    String title = '';
    String requestStatus = '';
    String selectedOfferId = '';
    String note = '';
    String completedAt = '';
    String requesterId = '';
    String requesterPublic = '';
    Map<String, dynamic>? requestRow;
    if (nested is Map) {
      requestRow = Map<String, dynamic>.from(nested);
      title = (nested['title'] ?? '').toString().trim();
      requestStatus = (nested['status'] ?? '').toString().trim();
      selectedOfferId = (nested['selected_offer_id'] ?? '').toString().trim();
      note = (nested['deal_completion_note'] ?? '').toString().trim();
      completedAt = (nested['completed_at'] ?? '').toString().trim();
      requesterId = (nested['requester_id'] ?? '').toString().trim();
      requesterPublic =
          (nested['requester_public_name'] ?? '').toString().trim();
    }
    return {
      ...m,
      if (title.isNotEmpty) '_request_title': title,
      if (requestStatus.isNotEmpty) '_request_status': requestStatus,
      if (selectedOfferId.isNotEmpty) '_selected_offer_id': selectedOfferId,
      if (note.isNotEmpty) '_deal_completion_note': note,
      if (completedAt.isNotEmpty) '_request_completed_at': completedAt,
      if (requesterId.isNotEmpty) '_requester_id': requesterId,
      if (requesterPublic.isNotEmpty)
        '_requester_display_name': requesterPublic,
      if (requestRow != null) '_request_row': requestRow,
    };
  }

  static bool _marketOfferRowIsActiveForCart(Map<String, dynamic> m) {
    final st = (m['status'] ?? '').toString().toLowerCase().trim();
    final requestSt =
        (m['_request_status'] ?? '').toString().toLowerCase().trim();
    final selectedOfferId = (m['_selected_offer_id'] ?? '').toString().trim();
    final offerId = (m['id'] ?? '').toString().trim();
    if (requestSt == 'completed' ||
        requestSt == 'closed' ||
        requestSt == 'cancelled' ||
        requestSt == 'canceled') {
      return false;
    }
    if (selectedOfferId.isNotEmpty &&
        offerId.isNotEmpty &&
        selectedOfferId != offerId) {
      // اختار المالك شريكاً آخر — تبقى معلّقة حتى الإتمام أو الإلغاء.
      return st.isEmpty ||
          st == 'submitted' ||
          st == 'pending' ||
          st == 'accepted' ||
          st == 'approved' ||
          st == 'selected';
    }
    return st.isEmpty ||
        st == 'submitted' ||
        st == 'pending' ||
        st == 'accepted' ||
        st == 'approved' ||
        st == 'selected';
  }

  static bool marketOfferIsCompletedWin(Map<String, dynamic> m) {
    final st = (m['status'] ?? '').toString().toLowerCase().trim();
    final requestSt =
        (m['_request_status'] ?? '').toString().toLowerCase().trim();
    final selectedOfferId = (m['_selected_offer_id'] ?? '').toString().trim();
    final offerId = (m['id'] ?? '').toString().trim();
    if (requestSt != 'completed' && requestSt != 'closed') return false;
    if (st == 'rejected' ||
        st == 'declined' ||
        st == 'lost' ||
        st == 'withdrawn') {
      return false;
    }
    if (selectedOfferId.isNotEmpty &&
        offerId.isNotEmpty &&
        selectedOfferId != offerId) {
      return false;
    }
    return true;
  }

  /// صف واحد من `market_property_requests` (مثلاً فتح الطلب من السلة بعد إخفائه عن الرئيسية).
  Future<Map<String, dynamic>?> marketPropertyRequestSnapshotById(
      String id) async {
    final clean = id.trim();
    if (clean.isEmpty) return null;

    bool missingColumn(Object e, String col) {
      final s = e.toString().toLowerCase();
      return s.contains(col.toLowerCase()) &&
          (s.contains('column') ||
              s.contains('schema') ||
              s.contains('could not find'));
    }

    const selFull = 'id,title,description,purpose,property_type,city,districts,'
        'budget_min,budget_max,area_min_m2,created_at,updated_at,'
        'requester_id,show_requester_name,requester_public_name,'
        'cover_image_storage_path,default_cover_used,request_priority,details_json,status,'
        'request_public_code,edit_count,max_edits,deletion_requested_at,'
        'completed_at,selected_offer_id';
    const selMid = 'id,title,description,purpose,property_type,city,districts,'
        'budget_min,budget_max,area_min_m2,created_at,updated_at,'
        'requester_id,show_requester_name,requester_public_name,'
        'cover_image_storage_path,default_cover_used,request_priority,status,'
        'request_public_code,edit_count,max_edits,deletion_requested_at,'
        'completed_at,selected_offer_id';
    const selLegacy =
        'id,title,description,purpose,property_type,city,districts,'
        'budget_min,budget_max,area_min_m2,created_at,updated_at,'
        'requester_id,show_requester_name,requester_public_name,'
        'cover_image_storage_path,default_cover_used,status';

    Future<Map<String, dynamic>?> one(String cols) async {
      final row = await sb
          .from('market_property_requests')
          .select(cols)
          .eq('id', clean)
          .maybeSingle();
      if (row == null) return null;
      return Map<String, dynamic>.from(row as Map);
    }

    try {
      try {
        final rpc = await sb.rpc(
          'market_property_request_for_participant',
          params: {'p_id': clean},
        );
        if (rpc is Map && (rpc['id'] ?? '').toString().trim().isNotEmpty) {
          final m = Map<String, dynamic>.from(rpc);
          final uid = (m['requester_id'] ?? '').toString().trim();
          if (uid.isNotEmpty) {
            final profiles = await UsersProfilesSafeSelect.fetchProfilesByIds(
              sb,
              [uid],
            );
            final url = (profiles[uid]?['avatar_url'] ?? '').toString().trim();
            if (url.isNotEmpty) m['requester_avatar_url'] = url;
          }
          return m;
        }
      } catch (_) {}

      Map<String, dynamic>? m;
      try {
        m = await one(selFull);
      } catch (e) {
        if (missingColumn(e, 'request_public_code') ||
            missingColumn(e, 'edit_count') ||
            missingColumn(e, 'selected_offer_id')) {
          m = await one(selLegacy);
        } else if (missingColumn(e, 'details_json')) {
          try {
            m = await one(selMid);
          } catch (e2) {
            if (missingColumn(e2, 'request_public_code') ||
                missingColumn(e2, 'edit_count') ||
                missingColumn(e2, 'selected_offer_id') ||
                missingColumn(e2, 'request_priority')) {
              m = await one(selLegacy);
            } else {
              rethrow;
            }
          }
        } else if (missingColumn(e, 'request_priority')) {
          m = await one(selLegacy);
        } else {
          rethrow;
        }
      }
      m ??= await _marketPropertyRequestViaMyOffer(clean);
      if (m == null) return null;
      final uid = (m['requester_id'] ?? '').toString().trim();
      if (uid.isNotEmpty) {
        final profiles = await UsersProfilesSafeSelect.fetchProfilesByIds(
          sb,
          [uid],
        );
        final url = (profiles[uid]?['avatar_url'] ?? '').toString().trim();
        if (url.isNotEmpty) m['requester_avatar_url'] = url;
      }
      return m;
    } catch (_) {
      try {
        return await _marketPropertyRequestViaMyOffer(clean);
      } catch (_) {
        return null;
      }
    }
  }

  /// جلب طلب السوق عبر عرض المستخدم الحالي (تجاوز قيود قراءة الصف العام).
  Future<Map<String, dynamic>?> _marketPropertyRequestViaMyOffer(
    String requestId,
  ) async {
    final uid = sb.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return null;
    const nestedCols =
        'id,title,description,purpose,property_type,city,districts,'
        'budget_min,budget_max,area_min_m2,created_at,updated_at,'
        'requester_id,show_requester_name,requester_public_name,'
        'cover_image_storage_path,default_cover_used,status,'
        'request_public_code,selected_offer_id';
    const nestedLegacy =
        'id,title,description,purpose,property_type,city,districts,'
        'budget_min,budget_max,area_min_m2,created_at,updated_at,'
        'requester_id,show_requester_name,requester_public_name,'
        'cover_image_storage_path,default_cover_used,status';
    try {
      dynamic row;
      try {
        row = await sb
            .from('market_request_offers')
            .select(
              'id,market_request_id,'
              'market_property_requests($nestedCols)',
            )
            .eq('offerer_id', uid)
            .eq('market_request_id', requestId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      } catch (_) {
        row = await sb
            .from('market_request_offers')
            .select(
              'market_request_id,'
              'market_property_requests($nestedLegacy)',
            )
            .eq('offerer_id', uid)
            .eq('market_request_id', requestId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      }
      if (row is! Map) return null;
      final nested = row['market_property_requests'];
      if (nested is! Map) return null;
      return Map<String, dynamic>.from(nested);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> ownerListingRequestSnapshot(
      String requestId) async {
    final row = await sb
        .from('listing_requests')
        .select(SupabaseSchemaSelects.listingRequestsLookup)
        .eq('id', requestId)
        .maybeSingle();
    if (row == null) return null;
    return _asMap(row);
  }

  /// أحدث طلب تسويق مرتبط بمعرّف معاينة العقار (يخضع لـ RLS: المالك أو المسوّق المرتبط).
  Future<Map<String, dynamic>?> listingRequestSummaryForPreviewProperty(
    String previewPropertyId,
  ) async {
    final pid = previewPropertyId.trim();
    if (pid.isEmpty) return null;
    try {
      final row = await sb
          .from('listing_requests')
          .select(
            'id,owner_id,workflow_stage,status,contract_id,preview_property_id,'
            'contract_started_at,selected_marketer_id,selected_offer_id,'
            'permit_deadline_at,permits_due_at,marketer_selected_at,updated_at',
          )
          .eq('preview_property_id', pid)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      return _asMap(row);
    } catch (_) {
      try {
        final row = await sb
            .from('listing_requests')
            .select(
              'id,owner_id,workflow_stage,status,contract_id,preview_property_id,'
              'contract_started_at,selected_marketer_id,selected_offer_id',
            )
            .eq('preview_property_id', pid)
            .order('updated_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (row == null) return null;
        return _asMap(row);
      } catch (_) {
        return null;
      }
    }
  }

  /// عروض ما زالت بانتظار قرار، ومع العروض المعلّقة بعد انتهاء 72 ساعة.
  Future<int> ownerActionableOffersCount(
    String requestId, {
    required bool includeHeld,
  }) async {
    final rid = requestId.trim();
    if (rid.isEmpty) return 0;
    try {
      final rows = await sb
          .from('listing_offers')
          .select('status')
          .eq('request_id', rid);
      var n = 0;
      for (final row in _asListOfMaps(rows)) {
        final st = (row['status'] ?? '').toString().toLowerCase().trim();
        if (const {'submitted', 'pending', ''}.contains(st)) {
          n++;
        } else if (includeHeld && st == 'owner_rejected') {
          n++;
        }
      }
      return n;
    } catch (_) {
      return 0;
    }
  }

  /// عدد العروض على الطلب (للمالك عبر RLS).
  Future<int> ownerOffersCountForRequest(String requestId) async {
    final rid = requestId.trim();
    if (rid.isEmpty) return 0;
    try {
      final rows = await sb.from('listing_offers').select('id').eq(
            'request_id',
            rid,
          );
      return _asListOfMaps(rows).length;
    } catch (_) {
      return 0;
    }
  }

  /// عقود التسويق المرتبطة بالطلب (للمالك — يعتمد RLS).
  Future<List<Map<String, dynamic>>> contractsForListingRequest(
    String requestId,
  ) async {
    try {
      final rows = await sb
          .from('listing_contracts')
          .select(
            'id,request_id,owner_id,marketer_id,offer_id,status,'
            'created_at,updated_at,sent_at,owner_signed_at,marketer_signed_at,'
            'returned_at,cancelled_at',
          )
          .eq('request_id', requestId)
          .order('created_at', ascending: false);
      return _asListOfMaps(rows);
    } catch (_) {
      return [];
    }
  }

  /// دعوات المسوّقين لهذا الطلب.
  Future<List<Map<String, dynamic>>> ownerInvitesForRequest(
    String requestId,
  ) async {
    try {
      return await _listingInvitesForRequestId(requestId);
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> ownerInvitesEnriched(
    String requestId, {
    bool preferArabicNames = true,
  }) async {
    final invites = await ownerInvitesForRequest(requestId);
    if (invites.isEmpty) return invites;

    final ids = invites
        .map((e) => (e['marketer_id'] ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (ids.isEmpty) return invites;

    final byUser = await _usersProfilesByIds(ids);

    return invites.map((i) {
      final mid = (i['marketer_id'] ?? '').toString();
      final prof = byUser[mid];
      return {
        ...i,
        '_marketer_display_name':
            _marketerDisplayName(prof, preferArabic: preferArabicNames),
        '_marketer_account_type': (prof?['account_type'] ?? '').toString(),
        '_marketer_phone': (prof?['phone'] ?? '').toString().trim(),
      };
    }).toList();
  }

  /// تتبع موحّد للمالك: طلب محدّث، دعوات، عروض، عقود، عقار مرتبط.
  Future<Map<String, dynamic>> ownerRequestActivityBundle(
    String requestId,
  ) async {
    final req = await ownerListingRequestSnapshot(requestId);
    final offers = await ownerOffersEnriched(requestId);
    final invites = await ownerInvitesEnriched(requestId);
    final contractsRaw = await contractsForListingRequest(requestId);
    final linkedProperty = await linkedPropertyForListingRequest(requestId);

    final ids = <String>{};
    for (final c in contractsRaw) {
      final m = (c['marketer_id'] ?? '').toString().trim();
      if (m.isNotEmpty) ids.add(m);
    }
    final byUser = await _usersProfilesByIds(ids.toList());
    final contracts = contractsRaw.map((c) {
      final mid = (c['marketer_id'] ?? '').toString().trim();
      final prof = byUser[mid];
      return {
        ...c,
        '_marketer_display_name':
            _marketerDisplayName(prof, preferArabic: true),
      };
    }).toList();

    return {
      'request': req,
      'offers': offers,
      'contracts': contracts,
      'invites': invites,
      'linkedProperty': linkedProperty,
    };
  }

  /// حزمة واحدة لشاشة التتبع: للمالك نفس [ownerRequestActivityBundle]،
  /// وللمسوّق عروضه وعقوده على الطلب فقط.
  Future<Map<String, dynamic>> getRequestTrackingBundle(
    String requestId, {
    required String viewerUserId,
    bool preferArabicNames = true,
  }) async {
    final rid = requestId.trim();
    final vid = viewerUserId.trim();
    if (rid.isEmpty || vid.isEmpty) {
      return {
        'viewerRole': 'unknown',
        'request': null,
        'offers': <Map<String, dynamic>>[],
        'invites': <Map<String, dynamic>>[],
        'contracts': <Map<String, dynamic>>[],
        'linkedProperty': null,
      };
    }
    final req = await ownerListingRequestSnapshot(rid);
    if (req == null) {
      return {
        'viewerRole': 'unknown',
        'request': null,
        'offers': <Map<String, dynamic>>[],
        'invites': <Map<String, dynamic>>[],
        'contracts': <Map<String, dynamic>>[],
        'linkedProperty': null,
      };
    }
    final ownerId = (req['owner_id'] ?? '').toString().trim();
    if (ownerId == vid) {
      final b = await ownerRequestActivityBundle(rid);
      return {...b, 'viewerRole': 'owner'};
    }

    final allOffers = await ownerOffers(rid, includeDeclined: true);
    final mine = allOffers
        .where((o) => (o['marketer_id'] ?? '').toString().trim() == vid)
        .toList();
    final ids = mine
        .map((e) => (e['marketer_id'] ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    final byUser = ids.isEmpty
        ? await _usersProfilesByIds([vid])
        : await _usersProfilesByIds(ids);
    final enriched = mine.map((o) {
      final mid = (o['marketer_id'] ?? '').toString();
      final prof = byUser[mid];
      return {
        ...o,
        '_marketer_display_name':
            _marketerDisplayName(prof, preferArabic: preferArabicNames),
        '_marketer_account_type': (prof?['account_type'] ?? '').toString(),
        '_marketer_phone': (prof?['phone'] ?? '').toString().trim(),
      };
    }).toList();

    final contractsAll = await contractsForListingRequest(rid);
    final mineContracts = contractsAll
        .where((c) => (c['marketer_id'] ?? '').toString().trim() == vid)
        .toList();

    return {
      'viewerRole': 'marketer',
      'request': req,
      'offers': enriched,
      'contracts': mineContracts,
      'invites': <Map<String, dynamic>>[],
      'linkedProperty': await linkedPropertyForListingRequest(rid),
    };
  }

  /// أحدث عقار مرتبط بالطلب (رقم الإعلان، السعر، صورة الغلاف، الصك).
  Future<Map<String, dynamic>?> linkedPropertyForListingRequest(
    String requestId,
  ) async {
    const propSelect = '*';
    try {
      final req = await ownerListingRequestSnapshot(requestId);
      final previewId = (req?['preview_property_id'] ?? '').toString().trim();
      if (previewId.isNotEmpty) {
        try {
          final byPreview = await sb
              .from('properties')
              .select(propSelect)
              .eq('id', previewId)
              .maybeSingle();
          if (byPreview != null) {
            return ListingMediaHydration.resolveRequest(
              sb,
              request: req ?? const <String, dynamic>{},
              property: _asMap(byPreview),
            );
          }
        } catch (_) {}
      }
      final rows = await sb
          .from('properties')
          .select(propSelect)
          .eq('request_id', requestId)
          .order('created_at', ascending: false)
          .limit(1);
      final list = _asListOfMaps(rows);
      if (list.isEmpty) return null;
      return ListingMediaHydration.resolveRequest(
        sb,
        request: req ?? const <String, dynamic>{},
        property: list.first,
      );
    } catch (_) {
      return null;
    }
  }

  /// ينشئ `listing_contracts` بحالة `draft` ويبقي `workflow_stage = marketer_selected`.
  Future<String> createListingContractFromOffer(String offerId) async {
    final res = await sb.rpc(
      'create_listing_contract_from_offer',
      params: {'p_offer_id': offerId},
    );
    if (res == null) {
      throw Exception('create_listing_contract_from_offer: empty response');
    }
    return res.toString();
  }

  /// يملأ نص مسودة العقد بعد إنشاء الصف عبر RPC؛ لا ينشئ عقداً جديداً.
  Future<void> ensureListingContractDraftText({
    required String contractId,
    required String requestId,
    required String offerId,
    required bool isAr,
  }) async {
    final req = await _safeFetchRequestForContract(requestId);
    final offer = await sb
        .from('listing_offers')
        .select('price,notes,marketer_id')
        .eq('id', offerId)
        .eq('request_id', requestId)
        .maybeSingle();
    if (req == null || offer == null) return;

    final fee = (offer['price'] is num)
        ? (offer['price'] as num).toDouble()
        : double.tryParse('${offer['price']}') ?? 0.0;
    final notes = (offer['notes'] ?? '').toString();
    final now = DateTime.now().toUtc();
    final parties = await _contractPartiesContext(
      ownerId: (req['owner_id'] ?? '').toString(),
      marketerId: (offer['marketer_id'] ?? req['selected_marketer_id'] ?? '')
          .toString(),
      isAr: isAr,
    );
    final pricing = _contractListingPricing(req);
    final body = MarketingContractTemplate.build(
      isAr: isAr,
      contractId: contractId,
      requestId: requestId,
      listingTitle: (req['title'] ?? '').toString(),
      city: (req['city'] ?? '').toString(),
      marketingFee: fee,
      currency: 'SAR',
      ownerName: parties.ownerName,
      marketerName: parties.marketerName,
      marketerEntityType: parties.marketerEntityType,
      marketerLicenseNo: parties.marketerLicenseNo,
      offerNotes: notes.isEmpty ? null : notes,
      signatureDateIso: now.toIso8601String().split('T').first,
      listingEnteredPrice: pricing.enteredPrice,
      listingPriceIncludesVat: pricing.priceIncludesVat,
      listingVatRate: pricing.vatRate,
      listingCommissionKind: pricing.commissionKind,
      listingCommissionRate: pricing.commissionRate,
      listingCommissionAmount: pricing.commissionAmount,
    );

    await sb.from('listing_contracts').update({
      'contract_text': body,
      'updated_at': now.toIso8601String(),
    }).eq('id', contractId);
  }

  Future<void> ownerSelectOffer({
    required String requestId,
    required String offerId,
  }) async {
    await sb.rpc('owner_select_offer', params: {
      'p_request_id': requestId,
      'p_offer_id': offerId,
    });
  }

  // ----------------------------
  // Contracts
  // ----------------------------
  Future<Map<String, dynamic>?> contractById(String contractId) async {
    final row = await sb
        .from('listing_contracts')
        .select(
          'id,request_id,owner_id,marketer_id,offer_id,status,'
          'contract_text,contract_pdf_url,verify_public_token,'
          'owner_signed_at,marketer_signed_at,sent_at,returned_at,returned_reason,'
          'cancelled_at,cancelled_reason,created_at,updated_at',
        )
        .eq('id', contractId)
        .maybeSingle();

    if (row == null) return null;
    return _asMap(row);
  }

  /// يتحقق من تطابق [token] مع عمود `verify_public_token` (للـ QR).
  Future<bool> assertListingContractVerifyToken({
    required String contractId,
    required String token,
  }) async {
    try {
      final res = await sb.rpc(
        'assert_listing_contract_verify_token',
        params: {
          'p_contract_id': contractId,
          'p_token': token,
        },
      );
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> sendListingContractToOwner(String contractId) async {
    await sb.rpc(
      'send_listing_contract_to_owner',
      params: {'p_contract_id': contractId},
    );
  }

  Future<void> ownerReturnListingContract({
    required String contractId,
    String? reason,
  }) async {
    await sb.rpc(
      'owner_return_listing_contract',
      params: {
        'p_contract_id': contractId,
        'p_reason': reason,
      },
    );
  }

  Future<void> ownerSignListingContract(String contractId) async {
    await sb.rpc(
      'owner_sign_listing_contract',
      params: {'p_contract_id': contractId},
    );
  }

  Future<void> cancelListingContract({
    required String contractId,
    String? reason,
  }) async {
    await sb.rpc(
      'cancel_listing_contract',
      params: {
        'p_contract_id': contractId,
        'p_reason': reason,
      },
    );
  }

  /// بلاغ عدم مطابقة ترخيص الإعلان مع فال/REGA — يزيد العداد؛ عند 3 يُفسَخ العقد غير الموقّع (خادم).
  Future<Map<String, dynamic>> reportRegaLicenseMismatch(
      String requestId) async {
    final res = await sb.rpc(
      'report_rega_license_mismatch',
      params: {'p_request_id': requestId},
    );
    if (res is Map<String, dynamic>) return res;
    if (res is Map) {
      return Map<String, dynamic>.from(
        res.map((k, v) => MapEntry(k.toString(), v)),
      );
    }
    return <String, dynamic>{'ok': res != null};
  }

  /// بعد `contract_signed`: إنشاء/ترقية `properties` و`workflow_stage = published`.
  Future<String> publishPropertyFromContract(String contractId) async {
    final res = await sb.rpc(
      'publish_property_from_contract',
      params: {'p_contract_id': contractId},
    );
    if (res == null) {
      throw Exception('publish_property_from_contract: empty response');
    }
    return res.toString();
  }

  /// @deprecated Use [ownerSignListingContract] (RPC `owner_sign_listing_contract`).
  Future<void> ownerSignContract(String contractId) async {
    await ownerSignListingContract(contractId);
  }

  /// غير مستخدم في مسار `contract_status` الحالي (التوقيع عبر [ownerSignListingContract] فقط لهذه المرحلة).
  Future<void> marketerSignContract(String contractId) async {
    throw UnsupportedError(
      'marketerSignContract is not part of the current listing contract_status flow',
    );
  }

  // ----------------------------
  // Marketer: Invites (list)
  // ----------------------------
  Future<List<Map<String, dynamic>>> marketerInvites() async {
    final uid = _uidOrThrow();
    final rows = await sb
        .from('listing_request_invites')
        .select(
          'id,request_id,status,created_at,'
          'listing_requests(id,title,city,status,workflow_stage)',
        )
        .eq('marketer_id', uid)
        .order('created_at', ascending: false);

    return _asListOfMaps(rows);
  }

  Future<void> markInviteSeen(String inviteId) async {
    try {
      await sb.rpc('mark_invite_seen', params: {'p_invite_id': inviteId});
    } catch (e, st) {
      // الدالة قد لا تكون منشورة بعد على مشروع Supabase (404) — لا نكسر التدفق.
      if (kDebugMode) {
        debugPrint('mark_invite_seen skipped: $e\n$st');
      }
    }
  }

  // ----------------------------
  // Marketer: Invite details + accept + direct offer (NEW)
  // ملاحظة: هذه الدوال "مباشرة" بدون RPC، لتخدم صفحات التفاصيل بسهولة.
  // إذا تفضل كل شيء عبر RPC، يمكن لاحقًا تحويلها لاستدعاء دوالك الموجودة.
  // ----------------------------

  /// يرجع: { invite: {...}, request: {...} }
  /// يعتمد على وجود relationship FK بين invites.request_id و requests.id.
  ///
  /// إن كان [inviteId] غير صالح (مثلاً وُضع `id` لصف عرض بدل دعوة)، يُعاد البحث
  /// بـ [fallbackRequestId] + `marketer_id` ثم تحميل الطلب مباشرة إن لزم.
  Future<Map<String, dynamic>> marketerInviteDetails(
    String inviteId, {
    String? fallbackRequestId,
  }) async {
    final uid = _uidOrThrow();

    final reqEmbed = SupabaseSchemaSelects.listingRequestsLookup
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final invCols =
        'id, request_id, marketer_id, status, created_at, updated_at, listing_requests ($reqEmbed)';
    final invColsAlt =
        'id, listing_request_id, marketer_id, status, created_at, updated_at, listing_requests ($reqEmbed)';

    dynamic inv;
    final idTrim = inviteId.trim();
    if (idTrim.isNotEmpty) {
      try {
        inv = await sb
            .from('listing_request_invites')
            .select(invCols)
            .eq('id', idTrim)
            .eq('marketer_id', uid)
            .maybeSingle();
      } catch (_) {
        try {
          inv = await sb
              .from('listing_request_invites')
              .select(invColsAlt)
              .eq('id', idTrim)
              .eq('marketer_id', uid)
              .maybeSingle();
        } catch (_) {}
      }
    }

    final reqTrim = (fallbackRequestId ?? '').trim();
    if (inv == null && reqTrim.isNotEmpty) {
      try {
        inv = await sb
            .from('listing_request_invites')
            .select(invCols)
            .eq('request_id', reqTrim)
            .eq('marketer_id', uid)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
      } catch (_) {
        try {
          inv = await sb
              .from('listing_request_invites')
              .select(invColsAlt)
              .eq('listing_request_id', reqTrim)
              .eq('marketer_id', uid)
              .order('created_at', ascending: false)
              .limit(1)
              .maybeSingle();
        } catch (_) {}
      }
    }

    Map<String, dynamic>? reqOnly;
    if (inv == null && reqTrim.isNotEmpty) {
      try {
        final row = await sb
            .from('listing_requests')
            .select(reqEmbed)
            .eq('id', reqTrim)
            .maybeSingle();
        if (row != null) {
          reqOnly = Map<String, dynamic>.from(row as Map);
        }
      } catch (_) {}
    }

    if (inv == null) {
      if (reqOnly != null) {
        return {
          'invite': <String, dynamic>{
            'id': '',
            'request_id': reqTrim,
            'marketer_id': uid,
            'status': 'seen',
          },
          'request': reqOnly,
        };
      }
      throw Exception('Invite not found');
    }

    final invMap = (inv as Map).cast<String, dynamic>();
    final rid = invMap['request_id'] ?? invMap['listing_request_id'];
    if (rid != null) {
      invMap['request_id'] = rid;
    }
    final reqMap =
        (invMap['listing_requests'] as Map?)?.cast<String, dynamic>();

    return {
      'invite': invMap,
      'request': reqMap,
    };
  }

  /// قبول الدعوة بتحديث جدول listing_request_invites
  Future<void> acceptInvite(String inviteId) async {
    final uid = _uidOrThrow();

    await sb
        .from('listing_request_invites')
        .update({
          // enum invite_status في البيئة الحالية لا يحتوي accepted.
          // seen تعني أن المسوق اطّلع/اعتمد الدعوة قبل إرسال العرض.
          'status': 'seen',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', inviteId)
        .eq('marketer_id', uid);
  }

  /// إرسال عرض مباشرة عبر insert ثم تحديث حالة الدعوة
  /// افتراض الحقول: listing_offers(request_id, invite_id, marketer_id, price, notes/message, created_at)
  /// عدّل keys حسب جدولك (عندك في الخدمة السابقة notes).
  Future<void> submitOfferDirect({
    required String inviteId,
    required String requestId,
    required double price,
    required String notes,
    bool shareDeviceLocation = false,
  }) async {
    final uid = _uidOrThrow();
    if (shareDeviceLocation) {
      await _snapshotGrantedLocation(uid);
    }

    await sb.from('listing_offers').insert({
      'request_id': requestId,
      'invite_id': inviteId,
      'marketer_id': uid,
      'price': price,
      'notes': notes, // عندك في ownerOffers اسمها notes
      'status': 'submitted',
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });

    await sb
        .from('listing_request_invites')
        .update({
          'status': 'seen',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', inviteId)
        .eq('marketer_id', uid);
  }

  Future<void> ownerNudgeOfferMarketer(String offerId) async {
    final id = offerId.trim();
    if (id.isEmpty) return;
    await sb.rpc('owner_nudge_offer_marketer', params: {'p_offer_id': id});
  }

  /// يحفظ الموقع فقط بعد تأشير المستخدم في نموذج العرض، وبإذن ممنوح مسبقاً.
  Future<void> _snapshotGrantedLocation(String uid) async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always &&
          perm != LocationPermission.whileInUse) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 6),
      );
      await sb.from('users_profiles').update({
        'lat': pos.latitude,
        'lng': pos.longitude,
      }).eq('user_id', uid);
    } catch (_) {}
  }

  // ----------------------------
  // Marketer: Offers + Permits (RPC)
  // ----------------------------
  /// هل للمسوق الحالي عرض نشط في جولة الطلب الحالية؟
  Future<bool> marketerHasLiveOfferForRequestRound(String requestId) async {
    final row = await marketerLiveOfferRowForRequestRound(requestId);
    return row != null;
  }

  /// صف العرض النشط للمسوّق الحالي في الجولة الحالية (إن وُجد).
  ///
  /// يُرجع `null` إن لم يكن للمسوّق عرض ضمن الجولة الحالية، وإلا يُرجع صفّاً
  /// مختصراً يحوي: `id`, `status`, `round_no`, `created_at`, `last_call_at`,
  /// `last_call_count`, `expires_at` لاستخدامه في واجهات «إشعار آخر»
  /// و«حالة عرضك».
  Future<Map<String, dynamic>?> marketerLiveOfferRowForRequestRound(
    String requestId,
  ) async {
    final uid = _uidOrThrow();
    final req = await sb
        .from('listing_requests')
        .select('marketing_round,selected_marketer_id')
        .eq('id', requestId)
        .maybeSingle();
    final round =
        (req == null) ? 1 : ((req['marketing_round'] as num?)?.toInt() ?? 1);

    final rows = await sb
        .from('listing_offers')
        .select(
          'id,status,round_no,created_at,updated_at,'
          'last_call_at,last_call_count,expires_at',
        )
        .eq('request_id', requestId)
        .eq('marketer_id', uid)
        .inFilter('status', ['submitted', 'pending']).order('created_at',
            ascending: false);
    final list = _asListOfMaps(rows);
    for (final o in list) {
      final rno = (o['round_no'] as num?)?.toInt() ?? 1;
      if (rno == round) return o;
    }
    return null;
  }

  Future<String> marketerSubmitOffer({
    required String requestId,
    required double price,
    required String notes,
    double? photographyAmountSar,
    String? photographyDetails,
    bool shareDeviceLocation = false,
  }) async {
    await ensureMarketerProfileRow();
    if (shareDeviceLocation) {
      await _snapshotGrantedLocation(_uidOrThrow());
    }
    String parseRes(dynamic res) {
      if (res is String) return res;
      if (res is Map && res['id'] != null) return res['id'].toString();
      return res.toString();
    }

    try {
      final bundledPhotography = photographyAmountSar != null &&
          photographyDetails != null &&
          photographyDetails.trim().isNotEmpty;
      final res = await sb.rpc(
        bundledPhotography
            ? 'submit_listing_offer_with_photography'
            : 'submit_listing_offer',
        params: {
          'p_request_id': requestId,
          'p_offer_amount': price,
          'p_notes': notes,
          if (bundledPhotography) ...{
            'p_photography_amount': photographyAmountSar,
            'p_photography_details': photographyDetails.trim(),
          },
        },
      );
      return parseRes(res);
    } on PostgrestException catch (e) {
      if (SupabaseRequestInterceptor.isConflict(e)) {
        throw const ListingOfferConflictException();
      }
      if (photographyAmountSar != null || photographyDetails != null) {
        rethrow;
      }
      try {
        final res = await sb.rpc('marketer_submit_offer', params: {
          'p_request_id': requestId,
          'p_price': price,
          'p_notes': notes,
        });
        return parseRes(res);
      } on PostgrestException catch (e2) {
        if (SupabaseRequestInterceptor.isConflict(e2)) {
          throw const ListingOfferConflictException();
        }
        rethrow;
      }
    }
  }

  /// سحب عرض المسوّق يدوياً (حالة `withdrawn`) — يُزال من تبويب «عروضي» بعد التحديث.
  Future<void> marketerWithdrawListingOffer(String offerId) async {
    final uid = _uidOrThrow();
    await sb
        .from('listing_offers')
        .update({
          'status': 'withdrawn',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', offerId)
        .eq('marketer_id', uid);
  }

  /// قبول عرض (تحديث مرحلة الطلب) دون مسار العقد الكامل.
  Future<void> acceptListingOfferById(String offerId) async {
    await sb.rpc('accept_listing_offer', params: {'p_offer_id': offerId});
    try {
      final off = await sb
          .from('listing_offers')
          .select('request_id')
          .eq('id', offerId)
          .maybeSingle();
      final rid = (off?['request_id'] ?? '').toString().trim();
      if (rid.isNotEmpty) {
        await markSelectionWindow(requestId: rid);
        await flagPriorMarketerIssuedPermitForSupport(requestId: rid);
      }
    } catch (_) {}
  }

  /// يمدد مهلة التصريح من الآن بالمدة التي يختارها المالك، دون فتح زر العروض.
  Future<DateTime> grantPermitGraceHours({
    required String requestId,
    required int hours,
  }) async {
    final uid = _uidOrThrow();
    final allowed = {12, 24, 48, 72};
    final span = allowed.contains(hours) ? hours : 24;
    final until = DateTime.now().toUtc().add(Duration(hours: span));
    final iso = until.toIso8601String();
    final patch = <String, dynamic>{
      'permit_deadline_at': iso,
      'permits_due_at': iso,
      'workflow_stage': 'permit_pending',
      'status': 'permit_pending',
      'inactive_72h_at': null,
      'owner_action_required_at': null,
    };
    try {
      await sb
          .from('listing_requests')
          .update(patch)
          .eq('id', requestId)
          .eq('owner_id', uid);
    } catch (_) {
      await sb.from('listing_requests').update({
        'permit_deadline_at': iso,
        'workflow_stage': 'permit_pending',
      }).eq('id', requestId).eq('owner_id', uid);
    }
    await _setPermitForfeitMembership(requestId, forfeited: false);
    final snap = await ownerListingRequestSnapshot(requestId);
    final mid = (snap?['selected_marketer_id'] ?? '').toString().trim();
    if (mid.isNotEmpty) {
      try {
        await sb
            .from('listing_offers')
            .update({
              'status': 'owner_accepted',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('request_id', requestId)
            .eq('marketer_id', mid)
            .inFilter('status', ['owner_rejected', 'cancelled', 'declined']);
      } catch (_) {}
    }
    return until.toLocal();
  }

  /// بعد 72 ساعة من انتهاء مهلة التصريح دون نشر: يُفسخ هذا المسوق ويعود الطلب للسوق.
  /// العروض المعلقة لمسوقين آخرين تبقى، وهذا المسوق لا يعود لنفس الطلب.
  Future<void> releaseForfeitedPermit({
    required String requestId,
    required bool othersWaiting,
  }) async {
    final uid = _uidOrThrow();
    final req = await ownerListingRequestSnapshot(requestId);
    if (req == null) return;
    final stage = (req['workflow_stage'] ?? req['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (stage == 'published' || stage == 'reserved' || stage == 'live') {
      return;
    }
    final mid = (req['selected_marketer_id'] ?? '').toString().trim();
    await _setPermitForfeitMembership(
      requestId,
      forfeited: true,
      marketerId: mid,
      snapshot: req,
    );
    final patch = <String, dynamic>{
      'workflow_stage': 'waiting_marketers',
      'status': othersWaiting ? 'offers_received' : 'waiting_marketers',
      'selected_offer_id': null,
      'selected_marketer_id': null,
      'allow_previous_marketers_retry': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (mid.isNotEmpty) patch['prev_selected_marketer_id'] = mid;
    try {
      await sb
          .from('listing_requests')
          .update(patch)
          .eq('id', requestId)
          .eq('owner_id', uid);
    } catch (_) {
      patch.remove('prev_selected_marketer_id');
      patch.remove('allow_previous_marketers_retry');
      try {
        await sb
            .from('listing_requests')
            .update(patch)
            .eq('id', requestId)
            .eq('owner_id', uid);
      } catch (_) {}
    }
    if (mid.isEmpty) return;
    try {
      await sb
          .from('listing_offers')
          .update({
            'status': 'owner_rejected',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('request_id', requestId)
          .eq('marketer_id', mid)
          .inFilter('status', [
        'owner_accepted',
        'selected',
        'approved',
        'submitted',
        'pending',
        'converted_to_contract',
      ]);
    } catch (_) {}
  }

  Future<void> _setPermitForfeitMembership(
    String requestId, {
    required bool forfeited,
    String? marketerId,
    Map<String, dynamic>? snapshot,
  }) async {
    final uid = _uidOrThrow();
    final req = snapshot ?? await ownerListingRequestSnapshot(requestId);
    if (req == null) return;
    final mid = (marketerId ?? req['selected_marketer_id'] ?? '')
        .toString()
        .trim();
    final payload = <String, dynamic>{};
    final raw = req['payload_json'] ?? req['payload'];
    if (raw is Map) {
      payload.addAll(Map<String, dynamic>.from(raw));
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) payload.addAll(Map<String, dynamic>.from(decoded));
      } catch (_) {}
    }
    List<String> idsOf(String key) {
      final v = payload[key];
      if (v is! List) return <String>[];
      return v
          .map((e) => '$e'.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
    }

    final blocked = idsOf('marketing_blocked_marketer_ids');
    final forfeitedIds = idsOf('permit_forfeit_marketer_ids');
    final retry = idsOf('marketing_retry_marketer_ids');
    if (mid.isNotEmpty) {
      if (forfeited) {
        if (!blocked.contains(mid)) blocked.add(mid);
        if (!forfeitedIds.contains(mid)) forfeitedIds.add(mid);
        retry.remove(mid);
      } else {
        blocked.remove(mid);
        forfeitedIds.remove(mid);
      }
    }
    payload
      ..['marketing_blocked_marketer_ids'] = blocked
      ..['permit_forfeit_marketer_ids'] = forfeitedIds
      ..['marketing_retry_marketer_ids'] = retry;
    try {
      await sb.from('listing_requests').update({
        'payload_json': payload,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', requestId).eq('owner_id', uid);
    } catch (_) {}
  }

  /// يلغي تكليف المسوق الحالي ويعيد الطلب لاستقبال العروض.
  /// [allowSameMarketer] يُبقي هذا المسوق في السوق مع من لم يقدّم عرضاً.
  Future<void> cancelMarketingAssignment({
    required String requestId,
    required String marketerId,
    required bool allowSameMarketer,
    required String note,
  }) async {
    final uid = _uidOrThrow();
    final mid = marketerId.trim();
    final req = await ownerListingRequestSnapshot(requestId);
    final published = (req?['workflow_stage'] ?? req?['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (published == 'published' || published == 'reserved' || published == 'live') {
      throw Exception('already_published');
    }
    var cleared = false;
    try {
      final res = await sb.rpc(
        'owner_return_request_to_market_with_ack',
        params: {
          'p_request_id': requestId,
          'p_allow_same_marketer': allowSameMarketer,
          'p_legal_acknowledged': true,
        },
      );
      final map = res is Map ? Map<String, dynamic>.from(res) : const {};
      cleared = map.isEmpty || map['ok'] == true || map['ok'] == 'true';
    } catch (_) {
      cleared = false;
    }
    if (!cleared) {
      await sb.from('listing_requests').update({
        'workflow_stage': 'waiting_marketers',
        'status': 'waiting_marketers',
        'selected_offer_id': null,
        'selected_marketer_id': null,
        'permit_deadline_at': null,
        'allow_previous_marketers_retry': allowSameMarketer,
        'prev_selected_marketer_id': mid.isEmpty ? null : mid,
        'exclusive_reopen_marketer_id': null,
      }).eq('id', requestId).eq('owner_id', uid);
    }
    final payload = <String, dynamic>{};
    final fresh = await ownerListingRequestSnapshot(requestId);
    final raw = fresh?['payload_json'] ?? fresh?['payload'] ?? req?['payload_json'];
    if (raw is Map) {
      payload.addAll(Map<String, dynamic>.from(raw));
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) payload.addAll(Map<String, dynamic>.from(decoded));
      } catch (_) {}
    }
    final retry = <String>[];
    final blocked = <String>[];
    void take(String key, List<String> into) {
      final v = payload[key];
      if (v is! List) return;
      for (final e in v) {
        final id = '$e'.trim();
        if (id.isNotEmpty && !into.contains(id)) into.add(id);
      }
    }
    take('marketing_retry_marketer_ids', retry);
    take('marketing_blocked_marketer_ids', blocked);
    if (mid.isNotEmpty) {
      if (allowSameMarketer) {
        if (!retry.contains(mid)) retry.add(mid);
        blocked.remove(mid);
      } else {
        retry.remove(mid);
        if (!blocked.contains(mid)) blocked.add(mid);
      }
    }
    payload
      ..['marketing_retry_marketer_ids'] = retry
      ..['marketing_blocked_marketer_ids'] = blocked
      ..remove('exclusive_reopen_marketer_id')
      ..['owner_marketing_decision'] =
          allowSameMarketer ? 'return_market' : 'exclude_marketer'
      ..['owner_marketing_marketer_id'] = mid
      ..['owner_marketing_note'] = note.trim()
      ..['owner_marketing_decision_at'] =
          DateTime.now().toUtc().toIso8601String();
    try {
      await sb.from('listing_requests').update({
        'payload_json': payload,
        'allow_previous_marketers_retry': allowSameMarketer,
        'selected_offer_id': null,
        'selected_marketer_id': null,
        'workflow_stage': 'waiting_marketers',
        'status': 'waiting_marketers',
      }).eq('id', requestId).eq('owner_id', uid);
    } catch (_) {}
    if (mid.isEmpty) return;
    try {
      await sb
          .from('listing_offers')
          .update({'status': 'owner_rejected'})
          .eq('request_id', requestId)
          .eq('marketer_id', mid)
          .inFilter('status', [
        'owner_accepted',
        'selected',
        'approved',
        'submitted',
        'pending',
      ]);
    } catch (_) {}
  }

  /// تبدأ مهلة 72 ساعة من لحظة الاختيار، وتتكرر مع كل مسوق يُختار.
  Future<void> markSelectionWindow({
    required String requestId,
  }) async {
    final uid = _uidOrThrow();
    final start = DateTime.now().toUtc();
    final due = start.add(const Duration(hours: 72));
    final stamp = start.toIso8601String();
    final until = due.toIso8601String();
    try {
      await sb.from('listing_requests').update({
        'marketer_selected_at': stamp,
        'permit_deadline_at': until,
        'permits_due_at': until,
      }).eq('id', requestId).eq('owner_id', uid);
    } catch (_) {
      try {
        await sb.from('listing_requests').update({
          'permit_deadline_at': until,
        }).eq('id', requestId).eq('owner_id', uid);
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>> marketerGrant72hOpportunity(
    String requestId,
  ) async {
    final rid = requestId.trim();
    if (rid.isEmpty) {
      return {'ok': false, 'error': 'request_not_found'};
    }
    try {
      final res = await sb.rpc(
        'marketer_grant_72h_opportunity',
        params: {'p_request_id': rid},
      );
      if (res is Map) return Map<String, dynamic>.from(res);
      return {'ok': true, 'request_id': rid};
    } catch (e) {
      return {'ok': false, 'error': '$e'};
    }
  }

  /// يحدّث انتهاء مهلة ٧٢ ساعة بعد موافقة المعلن حتى النشر.
  Future<int> syncExpiredContractCreationWindows() async {
    try {
      final raw = await sb.rpc('cron_expire_marketer_permit_72h');
      if (raw is Map) {
        final count = raw['expired_count'];
        if (count is num) return count.toInt();
      }
    } catch (_) {}

    // توافق مع البيئات التي لم تُركّب فيها دورة التصريح الجديدة بعد.
    try {
      final raw = await sb.rpc('sync_expired_accepted_offer_contract_windows');
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
    } catch (_) {}
    return 0;
  }

  /// إعادة طرح طلب تسويق (listing_requests).
  Future<void> relistListingRequestForMarketing({
    required String requestId,
    bool allowPreviousMarketersRetry = false,
  }) async {
    await sb.rpc(
      'relist_property_for_marketing',
      params: {
        'p_request_id': requestId,
        'p_allow_previous_marketers_retry': allowPreviousMarketersRetry,
      },
    );
  }

  Future<void> marketerSubmitPermits({
    required String requestId,
    required Map<String, dynamic> payload,
  }) async {
    await sb.rpc('submit_permits', params: {
      'p_request_id': requestId,
      'p_payload': payload,
    });
  }

  // ----------------------------
  // Permits Flow (new stage RPCs)
  // ----------------------------
  Future<String> createOrUpdateListingPermit({
    required String requestId,
    required String permitNo,
    required String authorityName,
    required String licenseNo,
    required String notes,
    required Map<String, dynamic> payload,
    DateTime? expiresAt,
  }) async {
    final res = await sb.rpc(
      'create_or_update_listing_permit',
      params: {
        'p_request_id': requestId,
        'p_permit_no': permitNo,
        'p_authority_name': authorityName,
        'p_license_no': licenseNo,
        'p_notes': notes,
        'p_expires_at': expiresAt?.toUtc().toIso8601String(),
        'p_payload': payload,
      },
    );

    if (res == null) {
      throw Exception('create_or_update_listing_permit: empty response');
    }
    if (res is String) return res;
    if (res is Map && res['id'] != null) return res['id'].toString();
    return res.toString();
  }

  Future<String> marketerSetRequestToPermitPending(String requestId) async {
    final rid = requestId.trim();
    if (rid.isEmpty) {
      throw Exception('request_not_found');
    }
    final res = await sb.rpc(
      'marketer_set_request_to_permit_pending',
      params: {'p_request_id': rid},
    );
    if (res == null) return 'permit_pending';
    return res.toString();
  }

  Future<String> issueListingPermit({
    required String requestId,
    String? permitId,
  }) async {
    final params = <String, dynamic>{
      'p_request_id': requestId,
    };
    if (permitId != null && permitId.trim().isNotEmpty) {
      params['p_permit_id'] = permitId;
    }

    final res = await sb.rpc(
      'issue_listing_permit',
      params: params,
    );

    if (res == null) throw Exception('issue_listing_permit: empty response');
    if (res is String) return res;
    return res.toString();
  }

  Future<String> publishPropertyAfterPermit(String requestId) async {
    final res = await sb.rpc(
      'publish_property_after_permit',
      params: {'p_request_id': requestId},
    );
    if (res == null) {
      throw Exception('publish_property_after_permit: empty response');
    }
    if (res is String) return res;
    if (res is Map && res['id'] != null) return res['id'].toString();
    return res.toString();
  }

  // ----------------------------
  // Owner: Approve & Publish
  // ----------------------------
  Future<String> ownerApproveAndPublish(String requestId) async {
    final res = await sb.rpc('approve_permits_and_publish', params: {
      'p_request_id': requestId,
    });

    if (res is String) return res;
    if (res is Map && res['id'] != null) return res['id'].toString();
    return res.toString();
  }

  /// توحيد استدعاءات النشر من الواجهة: تصريح → عقد موقّع → موافقة عامة.
  Future<String> publishListingDispatch({
    required String requestId,
    required bool preferPermitPath,
    String? contractId,
  }) async {
    final String outId;
    if (preferPermitPath) {
      outId = await publishPropertyAfterPermit(requestId);
    } else {
      final cid = (contractId ?? '').trim();
      if (cid.isNotEmpty) {
        outId = await publishPropertyFromContract(cid);
      } else {
        outId = await ownerApproveAndPublish(requestId);
      }
    }
    try {
      await _notifyListingPublishedParties(
          requestId: requestId, propertyId: outId);
    } catch (_) {}
    return outId;
  }

  /// تسجيل أول زيارة للمالك لشاشة عروض المسوقين (يتطلب migration الدالة في Supabase).
  Future<void> recordOwnerViewedListingOffers(String requestId) async {
    try {
      await sb.rpc('record_owner_viewed_listing_offers', params: {
        'p_request_id': requestId,
      });
    } catch (_) {}
  }

  /// طلب مراجعة إدارية / إيقاف التسويق من المالك.
  Future<void> ownerRequestMarketingAdminEscalation({
    required String requestId,
    String? reason,
  }) async {
    await sb.rpc('owner_request_marketing_admin_escalation', params: {
      'p_request_id': requestId,
      'p_reason': reason,
    });
  }

  /// بعد حجز فعّال: المشتري أو المالك أو المسوّق المنشّر يضع الإعلان كـ «مباع» (يتطلب RPC في Supabase).
  Future<void> completePropertySale(String propertyId, {String? note}) async {
    final id = propertyId.trim();
    if (id.isEmpty) throw ArgumentError('propertyId');
    await sb.rpc('complete_property_sale', params: {
      'p_property_id': id,
      'p_note': (note ?? '').trim(),
    });
  }

  /// يعيد نشر عقار من صفقة مكتملة كرحلة تسويق جديدة باسم المشتري الحالي.
  Future<String?> relistCompletedPropertyAsNew(String propertyId) async {
    final id = propertyId.trim();
    if (id.isEmpty) throw ArgumentError('propertyId');
    final res = await sb.rpc(
      'relist_completed_property_as_new',
      params: {'p_property_id': id},
    );
    final out = (res ?? '').toString().trim();
    return out.isEmpty ? null : out;
  }

  /// يعيد نشر طلب عقاري مكتمل كطلب جديد باسم المستخدم الحالي.
  Future<String?> relistCompletedMarketRequestAsNew(String requestId) async {
    final id = requestId.trim();
    if (id.isEmpty) throw ArgumentError('requestId');
    final res = await sb.rpc(
      'relist_completed_market_request_as_new',
      params: {'p_market_request_id': id},
    );
    final out = (res ?? '').toString().trim();
    return out.isEmpty ? null : out;
  }

  // ----------------------------
  // In-app notifications
  // ----------------------------
  Future<List<Map<String, dynamic>>> myInAppNotifications() async {
    final uid = _uidOrThrow();
    const cols = 'id,username,user_id,type,title,body,data,created_at,is_read';
    Future<List<Map<String, dynamic>>> pullByUserId() async {
      final rows = await sb
          .from('in_app_notifications')
          .select(cols)
          .eq('user_id', uid)
          .order('created_at', ascending: false);
      return _asListOfMaps(rows);
    }

    try {
      final list = await pullByUserId();
      final mine = list.where((r) => _notificationOwnedBy(r, uid)).toList();
      final broadcasts = await _platformBroadcastNotifications(cols);
      return _mergeNotificationRows(mine, broadcasts);
    } catch (_) {
      try {
        return await pullByUserId();
      } catch (_) {
        final rows = await sb
            .from('in_app_notifications')
            .select('id,username,type,title,body,data,created_at')
            .eq('user_id', uid)
            .order('created_at', ascending: false);
        return _asListOfMaps(rows);
      }
    }
  }

  /// إشعارات صندوق الوارد داخل التطبيق — بدون رموز OTP/تحقق حتى لا تختلط بالعمليات.
  /// [includeArchived] = true لإظهار المؤرشَفة (تبويب «الأرشيف»).
  /// [archivedOnly] = true لجلب المؤرشَفة فقط.
  Future<List<Map<String, dynamic>>> myInAppNotificationsInbox({
    bool includeArchived = false,
    bool archivedOnly = false,
  }) async {
    final all = await myInAppNotifications();
    return all.where((r) {
      if (isSecurityNoiseNotificationRow(r)) return false;
      final arch = isArchivedNotificationRow(r);
      if (archivedOnly) return arch;
      if (!includeArchived && arch) return false;
      return true;
    }).toList();
  }

  static bool isSecurityNoiseNotificationRow(Map<String, dynamic> row) {
    final type = (row['type'] ?? '').toString().toLowerCase();
    if (type.contains('otp') ||
        type.contains('pin') ||
        type.contains('verify') ||
        type.contains('verification') ||
        type.contains('recovery') ||
        type.contains('password_reset') ||
        type.contains('mfa') ||
        type.contains('2fa')) {
      return true;
    }
    dynamic data = row['data'];
    if (data is String && data.trim().isNotEmpty) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    if (data is Map) {
      final m = Map<String, dynamic>.from(data);
      final dr = (m['deep_route'] ?? '').toString().toLowerCase();
      if (dr.contains('otp') || dr.contains('verify')) return true;
    }
    final title = (row['title'] ?? '').toString().toLowerCase();
    final body = (row['body'] ?? '').toString().toLowerCase();
    if (title.contains('رمز') && title.contains('تحقق')) return true;
    if (body.contains('otp') || body.contains('verification code')) return true;
    return false;
  }

  /// إشعار حملة المنصة / إعلان داخل التطبيق (تبويب الإعلانات في مركز الجرس).
  static bool isOpsCampaignNotificationRow(Map<String, dynamic> row) {
    final type = (row['type'] ?? '').toString().toLowerCase().trim();
    if (type == InAppNotifTypes.opsPush ||
        type == InAppNotifTypes.opsTeam ||
        type == 'ops_push' ||
        type == 'ops_team') {
      return true;
    }
    dynamic data = row['data'];
    if (data is String && data.trim().isNotEmpty) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    if (data is Map) {
      final m = Map<String, dynamic>.from(data);
      if ((m['campaign_id'] ?? '').toString().trim().isNotEmpty) return true;
    }
    return false;
  }

  /// غير مقروء — يدعم bool / null / نص.
  static bool isUnreadNotificationRow(Map<String, dynamic> row) {
    final v = row['is_read'];
    if (v == null) return true;
    if (v is bool) return !v;
    final s = v.toString().toLowerCase().trim();
    return s != 'true' && s != '1';
  }

  /// يظهر في القائمة الرئيسية (بدون OTP وبدون الأرشيف).
  static bool isVisibleInMainInbox(Map<String, dynamic> row) {
    if (isSecurityNoiseNotificationRow(row)) return false;
    if (isArchivedNotificationRow(row)) return false;
    return true;
  }

  /// إشعار دردشة/مراسلة — يُعرض في تبويب «مراسلة» ويُحسب في شارة المحادثات لا الجرس مرتين.
  static bool isChatStyleNotificationRow(Map<String, dynamic> row) {
    final type = (row['type'] ?? '').toString().toLowerCase().trim();
    if (type == InAppNotifTypes.chatMessage ||
        type == 'message' ||
        type == 'chat') {
      return true;
    }
    dynamic data = row['data'];
    if (data is String && data.trim().isNotEmpty) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    if (data is Map) {
      final m = Map<String, dynamic>.from(data);
      final dr = (m['deep_route'] ?? '').toString().toLowerCase().trim();
      if (dr == 'chat') return true;
      final tab = (m['main_tab'] ?? m['dashboard_tab'] ?? '')
          .toString()
          .toLowerCase()
          .trim();
      if (tab == 'chat') return true;
      if ((m['conversation_id'] ?? m['cid'] ?? '')
          .toString()
          .trim()
          .isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  /// يُحسب في شارة الجرس: غير مقروء + ظاهر في الصندوق − دردشات (لها شارة مستقلة).
  static bool countsForInboxUnreadBadge(Map<String, dynamic> row) {
    if (isChatStyleNotificationRow(row)) return false;
    return isVisibleInMainInbox(row) && isUnreadNotificationRow(row);
  }

  static bool countsForGeneralInboxBadge(Map<String, dynamic> row) {
    return countsForInboxUnreadBadge(row);
  }

  static bool countsForCampaignInboxBadge(Map<String, dynamic> row) {
    if (!isOpsCampaignNotificationRow(row)) return false;
    return countsForInboxUnreadBadge(row);
  }

  bool _notificationOwnedBy(Map<String, dynamic> row, String uid) {
    final rowUid = (row['user_id'] ?? '').toString().trim();
    if (rowUid.isEmpty) return InAppNotificationCatalog.isPlatformBroadcast(row);
    return rowUid == uid;
  }

  Future<List<Map<String, dynamic>>> _platformBroadcastNotifications(
    String cols,
  ) async {
    try {
      final rows = await sb
          .from('in_app_notifications')
          .select(cols)
          .filter('data->>audience', 'in', '("platform","all")')
          .order('created_at', ascending: false)
          .limit(40);
      return _asListOfMaps(rows).where((r) {
        final rowUid = (r['user_id'] ?? '').toString().trim();
        return rowUid.isEmpty && InAppNotificationCatalog.isPlatformBroadcast(r);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  List<Map<String, dynamic>> _mergeNotificationRows(
    List<Map<String, dynamic>> mine,
    List<Map<String, dynamic>> extra,
  ) {
    final seen = mine.map((e) => '${e['id']}').toSet();
    final out = List<Map<String, dynamic>>.from(mine);
    for (final r in extra) {
      final id = '${r['id']}';
      if (id.isEmpty || !seen.add(id)) continue;
      out.add(r);
    }
    out.sort((a, b) {
      final ta = DateTime.tryParse('${a['created_at']}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final tb = DateTime.tryParse('${b['created_at']}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return tb.compareTo(ta);
    });
    return out;
  }

  Future<void> deleteInAppNotification(String id) async {
    final sid = id.trim();
    if (sid.isEmpty) return;
    final uid = _uidOrThrow();
    await sb.from('in_app_notifications').delete().eq('id', sid).eq('user_id', uid);
  }

  /// أرشفة إشعار بدون حذفه: نضع علامة `archived: true` داخل `data` JSON. لا يتطلّب
  /// عموداً مخصّصاً في قاعدة البيانات؛ يتم تصفية الصفوف المؤرشَفة في طبقة العرض.
  /// عند توفّر عمود `is_archived` لاحقاً يمكن استبدال التحديث بالتوازي.
  Future<void> archiveInAppNotification(String id) async {
    final sid = id.trim();
    if (sid.isEmpty) return;
    final uid = _uidOrThrow();
    try {
      final row = await sb
          .from('in_app_notifications')
          .select('data')
          .eq('id', sid)
          .eq('user_id', uid)
          .maybeSingle();
      Map<String, dynamic> dataMap = const <String, dynamic>{};
      final raw = row?['data'];
      if (raw is Map) {
        dataMap = Map<String, dynamic>.from(raw);
      } else if (raw is String && raw.trim().isNotEmpty) {
        try {
          final j = jsonDecode(raw);
          if (j is Map) dataMap = Map<String, dynamic>.from(j);
        } catch (_) {}
      }
      dataMap['archived'] = true;
      dataMap['archived_at'] = DateTime.now().toUtc().toIso8601String();
      await sb
          .from('in_app_notifications')
          .update({
            'data': dataMap,
            'is_read': true,
          })
          .eq('id', sid)
          .eq('user_id', uid);
    } catch (_) {
      // fallback: على الأقل علِّمه مقروءاً حتى يخرج من عدّاد الجرس.
      try {
        await sb
            .from('in_app_notifications')
            .update({'is_read': true})
            .eq('id', sid)
            .eq('user_id', uid);
      } catch (_) {}
    }
  }

  /// إلغاء الأرشفة (إعادة الإشعار للظهور في «الكل»).
  Future<void> unarchiveInAppNotification(String id) async {
    final sid = id.trim();
    if (sid.isEmpty) return;
    final uid = _uidOrThrow();
    try {
      final row = await sb
          .from('in_app_notifications')
          .select('data')
          .eq('id', sid)
          .eq('user_id', uid)
          .maybeSingle();
      Map<String, dynamic> dataMap = const <String, dynamic>{};
      final raw = row?['data'];
      if (raw is Map) {
        dataMap = Map<String, dynamic>.from(raw);
      } else if (raw is String && raw.trim().isNotEmpty) {
        try {
          final j = jsonDecode(raw);
          if (j is Map) dataMap = Map<String, dynamic>.from(j);
        } catch (_) {}
      }
      dataMap.remove('archived');
      dataMap.remove('archived_at');
      await sb
          .from('in_app_notifications')
          .update({'data': dataMap})
          .eq('id', sid)
          .eq('user_id', uid);
    } catch (_) {}
  }

  /// قاعدة موحَّدة لاكتشاف الإشعارات المؤرشَفة لاستخدامها في طبقات الفلترة.
  static bool isArchivedNotificationRow(Map<String, dynamic> row) {
    dynamic data = row['data'];
    if (data is String && data.trim().isNotEmpty) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    if (data is Map) {
      final v = data['archived'];
      if (v == true) return true;
      if (v is String && v.toLowerCase() == 'true') return true;
    }
    return false;
  }

  Future<void> markNotificationRead(String id) async {
    final sid = id.trim();
    if (sid.isEmpty) return;
    final uid = _uidOrThrow();
    try {
      await sb
          .from('in_app_notifications')
          .update({'is_read': true})
          .eq('id', sid)
          .eq('user_id', uid);
    } catch (_) {}
  }

  Future<void> markNotificationUnread(String id) async {
    final sid = id.trim();
    if (sid.isEmpty) return;
    final uid = _uidOrThrow();
    try {
      await sb
          .from('in_app_notifications')
          .update({'is_read': false})
          .eq('id', sid)
          .eq('user_id', uid);
    } catch (_) {}
  }

  static bool _notificationDataRefsProperty(
      Map<String, dynamic> data, String pid) {
    for (final k in ['property_id', 'preview_property_id']) {
      if ((data[k] ?? '').toString().trim() == pid) return true;
    }
    final eid = (data['entity_id'] ?? '').toString().trim();
    if (eid == pid) return true;
    final et = (data['entity_type'] ?? '').toString().toLowerCase().trim();
    if (et == 'property' && eid == pid) return true;
    return false;
  }

  /// يعلّم إشعارات المستخدم غير المقروءة المرتبطة بعقار كمقروءة (عند فتح بطاقة الإعلان).
  Future<void> markUnreadNotificationsForProperty(String propertyId) async {
    final pid = propertyId.trim();
    if (pid.isEmpty) return;
    final uid = _uidOrThrow();
    try {
      final rows = await sb
          .from('in_app_notifications')
          .select('id,data')
          .eq('user_id', uid)
          .eq('is_read', false)
          .limit(100);
      final list = _asListOfMaps(rows);
      for (final r in list) {
        final sid = (r['id'] ?? '').toString().trim();
        if (sid.isEmpty) continue;
        final raw = r['data'];
        if (raw is! Map) continue;
        final m = Map<String, dynamic>.from(raw);
        if (_notificationDataRefsProperty(m, pid)) {
          await markNotificationRead(sid);
        }
      }
    } catch (_) {}
  }

  Future<void> markAllInAppNotificationsRead() async {
    try {
      await sb.rpc('mark_all_in_app_notifications_read');
      return;
    } catch (_) {}
    final uid = _uidOrThrow();
    try {
      await sb
          .from('in_app_notifications')
          .update({'is_read': true})
          .eq('user_id', uid)
          .eq('is_read', false);
    } catch (_) {}
  }

  /// عدد غير المقروء (بدون إشعارات أمن/OTP).
  Future<int> unreadInAppNotificationCount() async {
    try {
      final uid = _uidOrThrow();
      final rows = await sb
          .from('in_app_notifications')
          .select('id,type,title,body,data,is_read')
          .eq('user_id', uid)
          .eq('is_read', false)
          .limit(300);
      final list = _asListOfMaps(rows);
      var n = 0;
      for (final r in list) {
        if (countsForInboxUnreadBadge(r)) n++;
      }
      return n;
    } catch (_) {
      final inbox = await myInAppNotificationsInbox();
      return inbox.where(countsForInboxUnreadBadge).length;
    }
  }

  /// إشعار المعلن داخل التطبيق عند تقديم مسوق عرضًا (مسار تفاصيل الدعوة / RPC).
  Future<void> notifyOwnerNewMarketingOffer({
    required String requestId,
    String? previewPropertyId,
  }) async {
    final row = await sb
        .from('listing_requests')
        .select('owner_id,title,status')
        .eq('id', requestId)
        .maybeSingle();
    if (row == null) return;

    final ownerId = (row['owner_id'] ?? '').toString().trim();
    if (ownerId.isEmpty) return;

    final data = <String, dynamic>{
      'role': 'owner',
      'status': 'offers_received',
      'main_tab': 'my_ads',
      WorkflowNotificationKeys.deepRoute: InAppDeepRoutes.ownerOffers,
      'title_ar': 'وصلك عرض تسويق جديد',
      'title_en': 'New marketing offer',
      'body_ar':
          'قدّم مسوق عقاري عرضًا على طلبك. افتح «عروض المسوقين» للموافقة أو الرفض.',
      'body_en':
          'A marketer submitted an offer. Open marketer offers to approve or decline.',
      'request_id': requestId,
      if (previewPropertyId != null && previewPropertyId.trim().isNotEmpty)
        'preview_property_id': previewPropertyId.trim(),
    };

    await InAppNotificationWriter.insert(
      sb,
      userId: ownerId,
      type: InAppNotifTypes.offerSubmitted,
      data: data,
      entityType: InAppEntityTypes.listingOffer,
      entityId: requestId,
    );
  }

  /// رفض عرض أو اعتذار — `owner_decline_listing_offer` (مع `p_decline_kind`: reject | apology).
  /// الاعتذار لا يُحسب ضمن حدّ 3 رفض لمسوّقين مميزين (بعد ترحيل SQL 20260418120000).
  Future<void> ownerDeclineOffer({
    required String offerId,
    required String requestId,
    String? ownerReason,

    /// `reject` = رفض يُحسب في الحدّ؛ `apology` = اعتذار للمسوّق دون إيقاف الطلب بهذا العدّاد.
    String declineKind = 'reject',
  }) async {
    final reason = (ownerReason ?? '').trim();
    final kind = declineKind.trim().toLowerCase();
    final k = kind == 'apology' ? 'apology' : 'reject';
    try {
      await sb.rpc(
        'owner_decline_listing_offer',
        params: {
          'p_offer_id': offerId,
          'p_reason': reason.isEmpty ? null : reason,
          'p_decline_kind': k,
        },
      );
      await _stampDeclineKind(offerId, k, reason);
      return;
    } catch (_) {
      try {
        await sb.rpc(
          'owner_decline_listing_offer',
          params: {
            'p_offer_id': offerId,
            'p_reason': reason.isEmpty ? null : reason,
          },
        );
        await _stampDeclineKind(offerId, k, reason);
        return;
      } catch (_) {
        // تحديث مباشر + إشعار إن لم يقبل الخادم الدالة.
      }
    }
    await sb
        .from('listing_offers')
        .update({
          'status': 'declined',
          if (reason.isNotEmpty) 'owner_decline_reason': reason,
          if (k == 'apology') 'decline_kind': 'apology',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', offerId)
        .eq('request_id', requestId);
    try {
      final offer = await sb
          .from('listing_offers')
          .select('marketer_id')
          .eq('id', offerId)
          .maybeSingle();
      final mid = (offer?['marketer_id'] ?? '').toString().trim();
      if (mid.isNotEmpty) {
        await notifyMarketerOfferDeclined(
          marketerId: mid,
          requestId: requestId,
          ownerReason: reason.isEmpty ? null : reason,
          isApology: k == 'apology',
        );
      }
    } catch (_) {}
    await _stampDeclineKind(offerId, k, reason);
  }

  Future<void> _stampDeclineKind(
    String offerId,
    String kind,
    String reason,
  ) async {
    try {
      await sb.from('listing_offers').update({
        'status': 'declined',
        'decline_kind': kind,
        if (reason.isNotEmpty) 'owner_decline_reason': reason,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', offerId);
    } catch (_) {}
  }

  /// بعد رفض عرض: إن لم يبقَ عرض معلّق يُعاد الطلب فوراً إلى انتظار المسوقين.
  /// السماح يعيد الطلب لذلك المسوق فقط، والمنع يخفيه عنه وحده.
  Future<bool> settleOwnerDeclineVisibility({
    required String requestId,
    required String marketerId,
    required bool allowRetry,
  }) async {
    final uid = _uidOrThrow();
    final mid = marketerId.trim();
    final pending = await ownerOffers(requestId);
    final req = await ownerListingRequestSnapshot(requestId);
    final banned = req?['banned_under_review'] == true;
    final stageNow = (req?['workflow_stage'] ?? '').toString().trim().toLowerCase();
    if (banned || stageNow == 'cancelled') return false;
    final payload = <String, dynamic>{};
    final raw = req?['payload_json'] ?? req?['payload'];
    if (raw is Map) {
      payload.addAll(Map<String, dynamic>.from(raw));
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          payload.addAll(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    List<String> idsOf(String key) {
      final v = payload[key];
      if (v is! List) return <String>[];
      return v
          .map((e) => '$e'.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
    }

    final retry = idsOf('marketing_retry_marketer_ids');
    final blocked = idsOf('marketing_blocked_marketer_ids');
    if (mid.isNotEmpty) {
      if (allowRetry) {
        if (!retry.contains(mid)) retry.add(mid);
        blocked.remove(mid);
      } else {
        retry.remove(mid);
        if (!blocked.contains(mid)) blocked.add(mid);
      }
    }

    final returned = pending.isEmpty;
    if (returned) {
      final history = await ownerOffers(requestId, includeDeclined: true);
      for (final row in history) {
        final offeredBy = (row['marketer_id'] ?? '').toString().trim();
        if (offeredBy.isEmpty || retry.contains(offeredBy)) continue;
        if (!blocked.contains(offeredBy)) blocked.add(offeredBy);
      }
      payload.remove('exclusive_reopen_marketer_id');
    }
    payload['marketing_retry_marketer_ids'] = retry;
    payload['marketing_blocked_marketer_ids'] = blocked;

    final patch = <String, dynamic>{
      'allow_previous_marketers_retry': false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'payload_json': payload,
    };
    if (returned) {
      patch['workflow_stage'] = 'waiting_marketers';
      patch['status'] = 'waiting_marketers';
      patch['selected_offer_id'] = null;
      patch['selected_marketer_id'] = null;
      patch['exclusive_reopen_marketer_id'] = null;
    }

    Future<void> write(Map<String, dynamic> data) {
      return sb
          .from('listing_requests')
          .update(data)
          .eq('id', requestId)
          .eq('owner_id', uid);
    }

    try {
      await write(patch);
    } catch (_) {
      final slim = Map<String, dynamic>.from(patch)
        ..remove('exclusive_reopen_marketer_id')
        ..remove('payload_json')
        ..remove('selected_offer_id')
        ..remove('selected_marketer_id');
      try {
        await write(slim);
      } catch (_) {}
    }
    return returned;
  }

  /// يحفظ أن إقرار إعادة فتح العروض ظهر لهذه الدورة، دون لمس updated_at حتى لا تُعاد مهلة 72 ساعة.
  Future<void> recordOffersReopenAck({
    required String requestId,
    required String cycleKey,
  }) async {
    final uid = _uidOrThrow();
    final key = cycleKey.trim();
    if (key.isEmpty) return;
    final req = await ownerListingRequestSnapshot(requestId);
    final payload = <String, dynamic>{};
    final raw = req?['payload_json'] ?? req?['payload'];
    if (raw is Map) {
      payload.addAll(Map<String, dynamic>.from(raw));
    } else if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) payload.addAll(Map<String, dynamic>.from(decoded));
      } catch (_) {}
    }
    payload['offers_reopen_ack_cycle'] = key;
    payload['offers_reopen_ack_at'] =
        DateTime.now().toUtc().toIso8601String();
    try {
      await sb.from('listing_requests').update({
        'payload_json': payload,
      }).eq('id', requestId).eq('owner_id', uid);
    } catch (_) {}
  }

  /// السماح لمسوّق مرفوض بإعادة رؤية الطلب في «السوق» عند تفعيل الخيار من واجهة المالك.
  Future<void> ownerSetAllowPreviousMarketersRetry({
    required String requestId,
    required bool allow,
  }) async {
    final uid = _uidOrThrow();
    await sb
        .from('listing_requests')
        .update({
          'allow_previous_marketers_retry': allow,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', requestId)
        .eq('owner_id', uid);
  }

  /// نص العقد للمعاينة قبل الموافقة (بدون استدعاء `owner_select_offer`).
  Future<String> ownerMarketingContractDraftText({
    required String requestId,
    required String offerId,
    required bool isAr,
  }) async {
    final uid = _uidOrThrow();

    final req = await _safeFetchRequestForContract(requestId);
    if (req == null) throw Exception('Request not found');
    if ((req['owner_id'] ?? '').toString().trim() != uid) {
      throw Exception('Not allowed');
    }

    final offer = await sb
        .from('listing_offers')
        .select('price,notes,status,marketer_id')
        .eq('id', offerId)
        .eq('request_id', requestId)
        .maybeSingle();
    if (offer == null) throw Exception('Offer not found');

    final st = (offer['status'] ?? '').toString().toLowerCase().trim();
    const open = {'submitted', 'pending', ''};
    if (!open.contains(st)) {
      throw Exception('Offer is not pending');
    }

    final fee = (offer['price'] is num)
        ? (offer['price'] as num).toDouble()
        : double.tryParse('${offer['price']}') ?? 0.0;
    final notes = (offer['notes'] ?? '').toString();
    final title = (req['title'] ?? '').toString();
    final city = (req['city'] ?? '').toString();
    final now = DateTime.now().toUtc();
    final dateStr = now.toIso8601String().split('T').first;
    final parties = await _contractPartiesContext(
      ownerId: (req['owner_id'] ?? '').toString(),
      marketerId: (offer['marketer_id'] ?? '').toString(),
      isAr: isAr,
    );
    final pricing = _contractListingPricing(req);

    return MarketingContractTemplate.build(
      isAr: isAr,
      requestId: requestId,
      listingTitle: title,
      city: city,
      marketingFee: fee,
      currency: 'SAR',
      ownerName: parties.ownerName,
      marketerName: parties.marketerName,
      marketerEntityType: parties.marketerEntityType,
      marketerLicenseNo: parties.marketerLicenseNo,
      offerNotes: notes.isEmpty ? null : notes,
      signatureDateIso: dateStr,
      listingEnteredPrice: pricing.enteredPrice,
      listingPriceIncludesVat: pricing.priceIncludesVat,
      listingVatRate: pricing.vatRate,
      listingCommissionKind: pricing.commissionKind,
      listingCommissionRate: pricing.commissionRate,
      listingCommissionAmount: pricing.commissionAmount,
    );
  }

  /// حفظ بيانات ترخيص الإعلان/QR على سجل العقار المرتبط بالطلب (للعرض في تفاصيل الإعلان).
  Future<void> syncPropertyMarketingLicenseSnapshot({
    required String requestId,
    required Map<String, dynamic> permitPayload,
  }) async {
    final pid = await _resolvePropertyIdForListingRequest(requestId);
    if (pid.isEmpty) return;

    final snapshot = Map<String, dynamic>.from(permitPayload);
    snapshot['captured_at'] = DateTime.now().toUtc().toIso8601String();
    snapshot['listing_request_id'] = requestId;

    try {
      Map<String, dynamic> merged = <String, dynamic>{};
      final cur = await sb
          .from('properties')
          .select('rega_payload')
          .eq('id', pid)
          .maybeSingle();
      final prev = cur?['rega_payload'];
      if (prev is Map) {
        merged.addAll(Map<String, dynamic>.from(prev));
      }
      merged.addAll(snapshot);
      final patch = <String, dynamic>{'rega_payload': merged};
      void putNum(String col, String key) {
        final raw = '${merged[key] ?? ''}'.replaceAll(RegExp(r'[^\d.]'), '');
        final n = double.tryParse(raw);
        if (n != null && n > 0) patch[col] = n;
      }

      void putText(String col, String key) {
        final t = '${merged[key] ?? ''}'.trim();
        if (t.isNotEmpty) patch[col] = t;
      }

      putNum('price', 'rega_unit_price');
      putNum('area', 'rega_area_sqm');
      putText('city', 'rega_city');
      putText('region', 'rega_region');
      putText('location', 'rega_district');
      putText('address_line', 'rega_street');
      putText('ad_license_no', 'rega_ad_license_number');
      putText('fal_license_no', 'fal_broker_license_number');
      putText('district', 'rega_district');
      final rooms = int.tryParse(
        RegExp(r'\d+').firstMatch('${merged['rega_rooms'] ?? ''}')?.group(0) ??
            '',
      );
      if (rooms != null && rooms > 0) patch['bedrooms'] = rooms;
      Future<void> applyPatch(Map<String, dynamic> p) {
        return sb.from('properties').update(p).eq('id', pid);
      }

      try {
        await applyPatch(patch);
      } catch (_) {
        patch.remove('district');
        patch.remove('address_line');
        patch.remove('ad_license_no');
        patch.remove('fal_license_no');
        patch.remove('bedrooms');
        try {
          await applyPatch(patch);
        } catch (_) {
          try {
            await applyPatch({'rega_payload': merged});
          } catch (_) {}
        }
      }
      try {
        final reqPatch = <String, dynamic>{
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        final city = '${merged['rega_city'] ?? ''}'.trim();
        if (city.isNotEmpty) reqPatch['city'] = city;
        if (reqPatch.length > 1) {
          await sb
              .from('listing_requests')
              .update(reqPatch)
              .eq('id', requestId);
        }
      } catch (_) {}
    } catch (_) {}
    await flagPriorMarketerIssuedPermitForSupport(requestId: requestId);
  }

  /// إن وُجد تصريح صادر لمسوّق سابق على نفس الطلب: إبلاغ الدعم.
  Future<void> flagPriorMarketerIssuedPermitForSupport({
    required String requestId,
  }) async {
    final uid = sb.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return;
    try {
      final rows = await sb
          .from('listing_permits')
          .select('id,marketer_id,permit_no,status')
          .eq('request_id', requestId);
      final others = _asListOfMaps(rows).where((p) {
        final mid = (p['marketer_id'] ?? '').toString().trim();
        if (mid.isEmpty || mid == uid) return false;
        final st = (p['status'] ?? '').toString().toLowerCase().trim();
        return const {
          'issued',
          'approved',
          'permit_issued',
          'active',
        }.contains(st);
      }).toList();
      if (others.isEmpty) return;
      final permitNo = (others.first['permit_no'] ?? '').toString().trim();
      await sb.rpc('support_submit_complaint_v1', params: {
        'p_kind': 'complaint',
        'p_subject': 'تعارض تصريح إعلان REGA',
        'p_body': 'طلب تسويق $requestId: وُجد تصريح صادر لمسوّق سابق'
            '${permitNo.isEmpty ? '' : ' (رقم $permitNo)'}'
            ' بينما يُستكمل المسار بمسوّق آخر. يلزم مراجعة الهيئة والدعم.',
        'p_contact_channel': 'in_app',
        'p_details': {
          'user_resolution': 'open',
          'request_id': requestId,
          'assist_category': 'rega_permit_conflict',
        },
      });
    } catch (_) {}
  }

  /// تحديث إظهار اسم المالك على الإعلان (صلاحية المسوق).
  Future<void> updatePropertyShowAdvertiserNameForRequest({
    required String requestId,
    required bool showAdvertiserName,
  }) async {
    final pid = await _resolvePropertyIdForListingRequest(requestId);
    if (pid.isEmpty) return;
    try {
      await sb.from('properties').update({
        'show_advertiser_name': showAdvertiserName,
      }).eq('id', pid);
    } catch (_) {}
  }

  /// جلب إعداد إظهار اسم المالك لعقار مرتبط بالطلب (لشاشة التصاريح).
  Future<bool> propertyShowAdvertiserNameForRequest(
    String requestId,
  ) async {
    final pid = await _resolvePropertyIdForListingRequest(requestId);
    if (pid.isEmpty) return true;
    try {
      final row = await sb
          .from('properties')
          .select('show_advertiser_name, show_owner_name')
          .eq('id', pid)
          .maybeSingle();
      if (row == null) return true;
      final v = row['show_advertiser_name'] ?? row['show_owner_name'];
      if (v == null) return true;
      if (v is bool) return v;
      final s = v.toString().trim().toLowerCase();
      if (s == 'false' || s == '0') return false;
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<String> _resolvePropertyIdForListingRequest(
    String requestId,
  ) async {
    try {
      final p = await sb
          .from('properties')
          .select('id')
          .eq('request_id', requestId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final id = (p?['id'] ?? '').toString().trim();
      if (id.isNotEmpty) return id;
    } catch (_) {}
    try {
      final req = await sb
          .from('listing_requests')
          .select('preview_property_id')
          .eq('id', requestId)
          .maybeSingle();
      return (req?['preview_property_id'] ?? '').toString().trim();
    } catch (_) {
      return '';
    }
  }

  /// بعد [ownerSelectOffer]: إنشاء/تحديث العقد، توقيع المعلن بتاريخ اليوم، وإشعار المسوق.
  Future<Map<String, dynamic>> ownerAcceptOfferSealContract({
    required String requestId,
    required String offerId,
    required bool isAr,
  }) async {
    final uid = _uidOrThrow();

    await ownerSelectOffer(
      requestId: requestId,
      offerId: offerId,
    );

    final offer = await sb
        .from('listing_offers')
        .select('marketer_id,price,notes')
        .eq('id', offerId)
        .maybeSingle();
    if (offer == null) {
      throw Exception('Offer not found');
    }
    final marketerId = (offer['marketer_id'] ?? '').toString().trim();
    if (marketerId.isEmpty) {
      throw Exception('Invalid marketer on offer');
    }

    final req = await _safeFetchRequestForContract(requestId,
        extraColumns: const ['contract_id']);
    if (req == null) throw Exception('Request not found');
    if ((req['owner_id'] ?? '').toString().trim() != uid) {
      throw Exception('Not allowed');
    }

    try {
      await sb
          .from('listing_offers')
          .update({
            'status': 'owner_rejected',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('request_id', requestId)
          .neq('id', offerId)
          .inFilter('status', ['submitted', 'pending']);
    } catch (_) {}

    try {
      await sb.from('listing_offers').update({
        'status': 'owner_accepted',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', offerId);
    } catch (_) {}

    final fee = (offer['price'] is num)
        ? (offer['price'] as num).toDouble()
        : double.tryParse('${offer['price']}') ?? 0.0;
    final notes = (offer['notes'] ?? '').toString();
    final title = (req['title'] ?? '').toString();
    final city = (req['city'] ?? '').toString();
    final now = DateTime.now().toUtc();
    final dateStr = now.toIso8601String().split('T').first;
    final parties = await _contractPartiesContext(
      ownerId: (req['owner_id'] ?? '').toString(),
      marketerId: marketerId,
      isAr: isAr,
    );
    final pricing = _contractListingPricing(req);

    var contractId = (req['contract_id'] ?? '').toString().trim();
    var body = MarketingContractTemplate.build(
      isAr: isAr,
      contractId: contractId.isEmpty ? null : contractId,
      requestId: requestId,
      listingTitle: title,
      city: city,
      marketingFee: fee,
      currency: 'SAR',
      ownerName: parties.ownerName,
      marketerName: parties.marketerName,
      marketerEntityType: parties.marketerEntityType,
      marketerLicenseNo: parties.marketerLicenseNo,
      offerNotes: notes.isEmpty ? null : notes,
      signatureDateIso: dateStr,
      listingEnteredPrice: pricing.enteredPrice,
      listingPriceIncludesVat: pricing.priceIncludesVat,
      listingVatRate: pricing.vatRate,
      listingCommissionKind: pricing.commissionKind,
      listingCommissionRate: pricing.commissionRate,
      listingCommissionAmount: pricing.commissionAmount,
    );

    if (contractId.isNotEmpty) {
      await sb.from('listing_contracts').update({
        'contract_text': body,
        'marketer_id': marketerId,
        'status': 'draft',
        'updated_at': now.toIso8601String(),
      }).eq('id', contractId);
    } else {
      final ins = await sb
          .from('listing_contracts')
          .insert({
            'request_id': requestId,
            'owner_id': uid,
            'marketer_id': marketerId,
            'status': 'draft',
            'contract_text': body,
            'created_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .select('id')
          .maybeSingle();
      contractId = (ins?['id'] ?? '').toString().trim();
      if (contractId.isEmpty) {
        throw Exception('Could not create marketing contract');
      }
      body = MarketingContractTemplate.build(
        isAr: isAr,
        contractId: contractId,
        requestId: requestId,
        listingTitle: title,
        city: city,
        marketingFee: fee,
        currency: 'SAR',
        ownerName: parties.ownerName,
        marketerName: parties.marketerName,
        marketerEntityType: parties.marketerEntityType,
        marketerLicenseNo: parties.marketerLicenseNo,
        offerNotes: notes.isEmpty ? null : notes,
        signatureDateIso: dateStr,
        listingEnteredPrice: pricing.enteredPrice,
        listingPriceIncludesVat: pricing.priceIncludesVat,
        listingVatRate: pricing.vatRate,
        listingCommissionKind: pricing.commissionKind,
        listingCommissionRate: pricing.commissionRate,
        listingCommissionAmount: pricing.commissionAmount,
      );
      await sb.from('listing_contracts').update({
        'contract_text': body,
        'updated_at': now.toIso8601String(),
      }).eq('id', contractId);
      await sb.from('listing_requests').update({
        'contract_id': contractId,
        'selected_marketer_id': marketerId,
        'workflow_stage': 'marketer_selected',
        'updated_at': now.toIso8601String(),
      }).eq('id', requestId);
    }

    await notifyMarketerContractPendingSignature(
      marketerId: marketerId,
      requestId: requestId,
      contractId: contractId,
    );

    return <String, dynamic>{
      'contract_id': contractId,
    };
  }

  Future<void> notifyMarketerContractPendingSignature({
    required String marketerId,
    required String requestId,
    required String contractId,
  }) async {
    final mid = marketerId.trim();
    if (mid.isEmpty) return;

    final data = <String, dynamic>{
      'role': 'marketer',
      // لا تستخدم القيمة "contract" هنا حتى لا تُخلط مع enum قاعدة البيانات عند أي مسار خادم.
      'status': ListingStatus.pendingMarketer,
      'main_tab': 'my_ads',
      WorkflowNotificationKeys.myAdsSubTab: '2',
      WorkflowNotificationKeys.hubTabSchemaV: '5',
      WorkflowNotificationKeys.deepRoute: InAppDeepRoutes.listingRequestStatus,
      'title_ar': 'عقد تسويق بانتظار توقيعك',
      'title_en': 'Marketing contract awaiting your signature',
      'body_ar':
          'وافق المعلن على العرض. أصدر الإعلان وانشره من تبويب التصريح 72 ساعة.',
      'body_en':
          'The owner approved the offer. Issue and publish the listing from the 72-hour permit tab.',
      'request_id': requestId,
      'contract_id': contractId,
    };

    await InAppNotificationWriter.insert(
      sb,
      userId: mid,
      type: InAppNotifTypes.contractPendingSignature,
      data: data,
      entityType: InAppEntityTypes.listingContract,
      entityId: contractId,
    );
  }

  /// رسائل الدردشة المرتبطة بعقد تسويق (المالك + المسوق فقط عبر RLS).
  Future<List<Map<String, dynamic>>> listingContractMessages(
    String contractId,
  ) async {
    final cid = contractId.trim();
    if (cid.isEmpty) return const [];
    try {
      final rows = await sb
          .from('listing_contract_messages')
          .select(
            'id,contract_id,sender_id,body,message_type,created_at',
          )
          .eq('contract_id', cid)
          .order('created_at', ascending: true);
      return _asListOfMaps(rows);
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, dynamic>?> sendListingContractMessage({
    required String contractId,
    required String body,
    String messageType = 'chat',
  }) async {
    final uid = _uidOrThrow();
    final cid = contractId.trim();
    final t = body.trim();
    if (cid.isEmpty || t.isEmpty) return null;
    Map<String, dynamic>? inserted;
    try {
      final row = await sb
          .from('listing_contract_messages')
          .insert({
            'contract_id': cid,
            'sender_id': uid,
            'body': t,
            'message_type': messageType,
          })
          .select('id, contract_id, sender_id, body, message_type, created_at')
          .maybeSingle();
      if (row != null) {
        inserted = Map<String, dynamic>.from(row);
      }
    } catch (_) {
      return null;
    }
    try {
      final c = await sb
          .from('listing_contracts')
          .select('owner_id,marketer_id,request_id')
          .eq('id', cid)
          .maybeSingle();
      if (c == null) return inserted;
      final oid = (c['owner_id'] ?? '').toString().trim();
      final mid = (c['marketer_id'] ?? '').toString().trim();
      final rid = (c['request_id'] ?? '').toString().trim();
      final target = uid == oid ? mid : oid;
      if (target.isEmpty || rid.isEmpty) return inserted;
      final typeLabel = messageType == 'chat' ? 'chat' : messageType;
      await InAppNotificationWriter.insert(
        sb,
        userId: target,
        type: InAppNotifTypes.chatMessage,
        data: {
          'role': target == mid ? 'marketer' : 'owner',
          WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
          WorkflowNotificationKeys.deepRoute:
              InAppDeepRoutes.listingRequestStatus,
          'title_ar': 'رسالة جديدة على عقد التسويق',
          'title_en': 'New contract message',
          'body_ar': 'لديك رسالة ($typeLabel) على عقد مرتبط بطلبك.',
          'body_en':
              'You have a new message ($typeLabel) on a listing contract.',
          'request_id': rid,
          'contract_id': cid,
        },
        entityType: InAppEntityTypes.listingContract,
        entityId: cid,
      );
    } catch (_) {}
    return inserted;
  }

  Future<void> notifyMarketerOfferAccepted({
    required String marketerId,
    required String requestId,
  }) async {
    final mid = marketerId.trim();
    final rid = requestId.trim();
    if (mid.isEmpty || rid.isEmpty) return;
    await InAppNotificationWriter.insert(
      sb,
      userId: mid,
      type: InAppNotifTypes.offerAccepted,
      data: {
        'role': 'marketer',
        WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
        WorkflowNotificationKeys.deepRoute:
            InAppDeepRoutes.listingRequestStatus,
        'title_ar': 'قبِل المعلن عرضك',
        'title_en': 'Your offer was accepted',
        'body_ar': 'تابع من تفاصيل طلب التسويق لإكمال العقد والخطوات التالية.',
        'body_en':
            'Open the marketing request to continue with the contract and next steps.',
        'request_id': rid,
      },
      entityType: InAppEntityTypes.listingRequest,
      entityId: rid,
    );
  }

  Future<void> notifyMarketerOfferDeclined({
    required String marketerId,
    required String requestId,
    String? ownerReason,
    bool isApology = false,
  }) async {
    final mid = marketerId.trim();
    final rid = requestId.trim();
    if (mid.isEmpty || rid.isEmpty) return;
    final r = (ownerReason ?? '').trim();
    await InAppNotificationWriter.insert(
      sb,
      userId: mid,
      type: InAppNotifTypes.offerDeclined,
      data: {
        'role': 'marketer',
        WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
        WorkflowNotificationKeys.deepRoute:
            InAppDeepRoutes.listingRequestStatus,
        'decline_kind': isApology ? 'apology' : 'reject',
        'title_ar': isApology ? 'اعتذار من المعلن' : 'تم رفض عرضك',
        'title_en':
            isApology ? 'Apology from the owner' : 'Your offer was declined',
        'body_ar': isApology
            ? (r.isEmpty
                ? 'سجّل المعلن اعتذاراً دون احتسابه ضمن حد الرفض. يمكنك متابعة طلبات أخرى.'
                : 'اعتذار من المالك عن عدم المتابعة. ملاحظة: $r')
            : (r.isEmpty
                ? 'يمكنك متابعة طلبات أخرى أو انتظار جولة عروض جديدة.'
                : 'رفض المالك عرضك. السبب: $r'),
        'body_en': isApology
            ? (r.isEmpty
                ? 'The owner sent an apology (not counted as a decline). You can pursue other requests.'
                : 'The owner apologized for not proceeding. Note: $r')
            : (r.isEmpty
                ? 'You can focus on other requests or wait for a new offer round.'
                : 'The owner declined your offer. Reason: $r'),
        'request_id': rid,
        if (r.isNotEmpty) 'owner_decline_reason': r,
      },
      entityType: InAppEntityTypes.listingRequest,
      entityId: rid,
    );
  }

  Future<void> notifyOwnerListingRequestSubmitted({
    required String ownerId,
    required String requestId,
    String? titleHint,
  }) async {
    final oid = ownerId.trim();
    final rid = requestId.trim();
    if (oid.isEmpty || rid.isEmpty) return;
    final hint = (titleHint ?? '').trim();
    await InAppNotificationWriter.insert(
      sb,
      userId: oid,
      type: InAppNotifTypes.listingRequestSubmitted,
      data: {
        'role': 'owner',
        WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
        WorkflowNotificationKeys.deepRoute:
            InAppDeepRoutes.listingRequestStatus,
        'title_ar': 'تم استلام طلب التسويق',
        'title_en': 'Marketing request received',
        'body_ar': hint.isNotEmpty
            ? 'طلبك «$hint» قيد المراجعة. تابع الحالة من «إعلاناتي».'
            : 'طلب تسويق جديد قيد المراجعة. تابع الحالة من «إعلاناتي».',
        'body_en': hint.isNotEmpty
            ? 'Your request "$hint" is being processed. Track it under My ads.'
            : 'Your marketing request is being processed. Track it under My ads.',
        'request_id': rid,
      },
      entityType: InAppEntityTypes.listingRequest,
      entityId: rid,
    );
  }

  Future<void> notifyOwnerPropertyListed({
    required String ownerId,
    required String propertyId,
    String? titleHint,
  }) async {
    final oid = ownerId.trim();
    final pid = propertyId.trim();
    if (oid.isEmpty || pid.isEmpty) return;
    final hint = (titleHint ?? '').trim();
    await InAppNotificationWriter.insert(
      sb,
      userId: oid,
      type: InAppNotifTypes.propertyCreated,
      data: {
        'role': 'owner',
        WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
        WorkflowNotificationKeys.deepRoute: InAppDeepRoutes.userDashboard,
        'title_ar': 'تم إنشاء إعلانك',
        'title_en': 'Your listing was created',
        'body_ar': hint.isNotEmpty
            ? 'الإعلان «$hint» أصبح في مسار التسويق أو النشر حسب نوع حسابك.'
            : 'أصبح إعلانك في مسار التسويق أو النشر حسب نوع حسابك.',
        'body_en': hint.isNotEmpty
            ? 'Listing "$hint" is now in marketing or publishing flow.'
            : 'Your listing is now in marketing or publishing flow.',
        'preview_property_id': pid,
        'property_id': pid,
      },
      entityType: InAppEntityTypes.property,
      entityId: pid,
    );
  }

  Future<void> notifyOwnerPermitPackageSubmitted({
    required String ownerId,
    required String requestId,
  }) async {
    final oid = ownerId.trim();
    final rid = requestId.trim();
    if (oid.isEmpty || rid.isEmpty) return;
    await InAppNotificationWriter.insert(
      sb,
      userId: oid,
      type: InAppNotifTypes.permitPackageSubmitted,
      data: {
        'role': 'owner',
        WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
        WorkflowNotificationKeys.deepRoute:
            InAppDeepRoutes.listingRequestStatus,
        'title_ar': 'رفع المسوّق بيانات التصاريح',
        'title_en': 'Marketer submitted permit details',
        'body_ar':
            'راجع الترخيص والبيانات ثم أكمل الموافقة أو النشر عند الجاهزية.',
        'body_en':
            'Review the permit details and proceed with approval or publishing.',
        'request_id': rid,
      },
      entityType: InAppEntityTypes.listingPermit,
      entityId: rid,
    );
  }

  Future<void> _notifyListingPublishedParties({
    required String requestId,
    required String propertyId,
  }) async {
    final rid = requestId.trim();
    final pid = propertyId.trim();
    if (rid.isEmpty) return;

    final req = await sb
        .from('listing_requests')
        .select('owner_id,title,selected_marketer_id')
        .eq('id', rid)
        .maybeSingle();
    if (req == null) return;

    final ownerId = (req['owner_id'] ?? '').toString().trim();
    final mk = (req['selected_marketer_id'] ?? '').toString().trim();
    final t = (req['title'] ?? '').toString().trim();

    final dataOwner = <String, dynamic>{
      'role': 'owner',
      WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
      WorkflowNotificationKeys.deepRoute: InAppDeepRoutes.userDashboard,
      'title_ar': 'تم نشر إعلانك',
      'title_en': 'Your listing is live',
      'body_ar': t.isNotEmpty
          ? 'الإعلان «$t» أصبح منشورًا للجميع.'
          : 'أصبح إعلانك منشورًا للجميع.',
      'body_en': t.isNotEmpty
          ? 'Listing "$t" is now published.'
          : 'Your listing is now published.',
      'request_id': rid,
      if (pid.isNotEmpty) 'preview_property_id': pid,
      if (pid.isNotEmpty) 'property_id': pid,
    };

    if (ownerId.isNotEmpty) {
      await InAppNotificationWriter.insert(
        sb,
        userId: ownerId,
        type: InAppNotifTypes.listingPublished,
        data: dataOwner,
        entityType: InAppEntityTypes.property,
        entityId: pid.isNotEmpty ? pid : rid,
      );
    }

    if (mk.isNotEmpty && mk != ownerId) {
      await InAppNotificationWriter.insert(
        sb,
        userId: mk,
        type: InAppNotifTypes.listingPublished,
        data: {
          'role': 'marketer',
          WorkflowNotificationKeys.mainTab: WorkflowMainSections.myAds,
          WorkflowNotificationKeys.deepRoute:
              InAppDeepRoutes.listingRequestStatus,
          'title_ar': 'نُشر الإعلان',
          'title_en': 'Listing published',
          'body_ar': t.isNotEmpty
              ? 'الإعلان «$t» أصبح منشورًا.'
              : 'أصبح الإعلان المرتبط بطلبك منشورًا.',
          'body_en': t.isNotEmpty
              ? 'Listing "$t" is now live.'
              : 'The listing for your request is now live.',
          'request_id': rid,
          if (pid.isNotEmpty) 'preview_property_id': pid,
        },
        entityType: InAppEntityTypes.listingRequest,
        entityId: rid,
      );
    }
  }

  // ----------------------------
  // Contract helpers (pricing for v9 invoice section)
  // ----------------------------
  //
  // — `_safeFetchRequestForContract`: يحاول جلب أعمدة الفوترة الجديدة (v9) من
  //   `listing_requests`. إن كان الترحيل لم يطبَّق على البيئة (الأعمدة غير
  //   موجودة) يعود لاختيار الأعمدة الأساسية فقط حتى لا ينكسر بناء العقد.
  // — `_contractListingPricing`: يستخرج قيم الفوترة من الصف بشكل آمن مع قيم
  //   افتراضية متوافقة مع السلوك القديم.
  Future<Map<String, dynamic>?> _safeFetchRequestForContract(
    String requestId, {
    List<String> extraColumns = const [],
  }) async {
    const baseCols = [
      'owner_id',
      'title',
      'city',
      'selected_marketer_id',
    ];
    const pricingCols = [
      'price',
      'price_includes_vat',
      'vat_rate',
      'marketing_commission_kind',
      'marketing_commission_rate',
      'marketing_commission_amount',
      'listing_guidance',
    ];
    final fullSel = {...baseCols, ...extraColumns, ...pricingCols}.join(',');
    try {
      return await sb
          .from('listing_requests')
          .select(fullSel)
          .eq('id', requestId)
          .maybeSingle();
    } catch (_) {
      final fallbackSel = {...baseCols, ...extraColumns}.join(',');
      try {
        return await sb
            .from('listing_requests')
            .select(fallbackSel)
            .eq('id', requestId)
            .maybeSingle();
      } catch (_) {
        return null;
      }
    }
  }

  _ContractListingPricing _contractListingPricing(Map<String, dynamic> req) {
    double? toD(Object? v) {
      if (v is num) return v.toDouble();
      if (v is String) {
        final s = v.trim();
        if (s.isEmpty) return null;
        return double.tryParse(s);
      }
      return null;
    }

    bool? toB(Object? v) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) {
        final s = v.trim().toLowerCase();
        if (s.isEmpty) return null;
        if (s == 'true' || s == '1' || s == 'yes') return true;
        if (s == 'false' || s == '0' || s == 'no') return false;
      }
      return null;
    }

    // أولاً نقرأ من الأعمدة المخصّصة، ثم من JSONB كنسخة احتياطية.
    final guidance = req['listing_guidance'];
    final guidanceMap = guidance is Map
        ? Map<String, dynamic>.from(guidance)
        : <String, dynamic>{};
    final pricingMap = guidanceMap['pricing'] is Map
        ? Map<String, dynamic>.from(guidanceMap['pricing'] as Map)
        : const <String, dynamic>{};

    final entered = toD(req['price']) ?? toD(pricingMap['entered_price']);
    final inclVat =
        toB(req['price_includes_vat']) ?? toB(pricingMap['price_includes_vat']);
    final vRate = toD(req['vat_rate']) ??
        toD(pricingMap['vat_rate']) ??
        RealEstateTaxEngine.rate;
    final kind = (req['marketing_commission_kind'] ??
            pricingMap['marketing_commission_kind'] ??
            'none')
        .toString();
    final cRate = toD(req['marketing_commission_rate']) ??
        toD(pricingMap['marketing_commission_rate']);
    final cAmt = toD(req['marketing_commission_amount']) ??
        toD(pricingMap['marketing_commission_amount']);

    return _ContractListingPricing(
      enteredPrice: entered,
      priceIncludesVat: inclVat,
      vatRate: vRate,
      commissionKind: kind,
      commissionRate: cRate,
      commissionAmount: cAmt,
    );
  }
}

/// قيم الفوترة الخفيفة المُستخرَجة من صف الطلب لتوليد قسم الفاتورة في العقد.
class _ContractListingPricing {
  final double? enteredPrice;
  final bool? priceIncludesVat;
  final double? vatRate;
  final String commissionKind;
  final double? commissionRate;
  final double? commissionAmount;

  const _ContractListingPricing({
    required this.enteredPrice,
    required this.priceIncludesVat,
    required this.vatRate,
    required this.commissionKind,
    required this.commissionRate,
    required this.commissionAmount,
  });
}
