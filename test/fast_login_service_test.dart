import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aqar_user/services/fast_login_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('resume identity is available synchronously after saveUserContext',
      () async {
    SharedPreferences.setMockInitialValues({});
    await FastLoginService.saveUserContext(
      uid: 'user-1',
      displayName: 'محمد علي صالح العمري',
      usernameNationalId: '1234567890',
    );
    final peek = FastLoginService.peekResumeAccount();
    expect(peek, isNotNull);
    expect(peek!.displayName, 'محمد علي صالح العمري');
    expect(peek.username, '1234567890');
  });

  test('enabling quick login selects it for the next inactivity lock', () async {
    SharedPreferences.setMockInitialValues({
      'login_prefer_password_surface': true,
      'last_auth_entry_route': '/login',
      'last_login_method': 'password',
    });

    await FastLoginService.setPinEnabled(true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('last_auth_entry_route'), '/fastLogin');
    expect(prefs.getString('last_login_method'), 'pin');
    expect(prefs.getBool('login_prefer_password_surface'), isNull);
  });

  test('opening the password surface keeps an enabled device lock', () async {
    SharedPreferences.setMockInitialValues({
      'fast_pin_enabled': true,
      'fast_bio_prefs_migrated_v2': true,
      'fast_bio_face_enabled': true,
      'fast_ctx_uid': 'owner-a',
      'fast_login_enabled': true,
      'fast_login_pin_set': true,
    });

    await FastLoginService.setPreferPasswordSurface(true);

    expect(await FastLoginService.preferPasswordSurface(), isTrue);
    expect(await FastLoginService.isPinEnabled(), isTrue);
    expect(await FastLoginService.isFaceLoginPreferred(), isTrue);
    expect(await FastLoginService.getCtxUid(), 'owner-a');
  });

  test('foreign lock offer names only what the previous user enabled', () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_ctx_uid': 'owner-a',
      'fast_pin_enabled': true,
      'fast_bio_fingerprint_enabled': true,
    });

    expect(await FastLoginService.foreignLockOffer('owner-a'), isNull);
    expect(await FastLoginService.foreignLockOffer(''), isNull);

    final offer = await FastLoginService.foreignLockOffer('owner-b');
    expect(offer, isNotNull);
    expect(offer!.pin, isTrue);
    expect(offer.face, isFalse);
    expect(offer.fingerprint, isTrue);
  });

  test('no offer when the device has no quick or biometric lock', () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_ctx_uid': 'owner-a',
    });

    expect(await FastLoginService.foreignLockOffer('owner-b'), isNull);
  });

  test('discarding a foreign lock removes previous secrets and trust', () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_ctx_uid': 'owner-a',
      'fast_ctx_display_name': 'الحساب السابق',
      'fast_pin_enabled': true,
      'fast_pin_length': 6,
      'fast_bio_face_enabled': true,
      'fast_bio_fingerprint_enabled': true,
      'login_trust_uid': 'owner-a',
      'login_trust_install_id': 'install-12345678',
      'login_first_password_done': true,
      'fast_login_enabled': true,
      'fast_login_pin_set': true,
    });

    await FastLoginService.discardForeignDeviceLock();

    final prefs = await SharedPreferences.getInstance();
    expect(await FastLoginService.isPinEnabled(), isFalse);
    expect(await FastLoginService.isFaceLoginPreferred(), isFalse);
    expect(await FastLoginService.isFingerprintLoginPreferred(), isFalse);
    expect(await FastLoginService.getCtxUid(), isNull);
    expect(prefs.getString('fast_ctx_display_name'), isNull);
    expect(prefs.getBool('login_first_password_done'), isNull);
    expect(prefs.getString('login_trust_uid'), isNull);
    expect(prefs.getBool('fast_login_enabled'), isFalse);
    expect(prefs.getBool('fast_login_pin_set'), isFalse);
  });

  test('claim without a signed-in session leaves the previous lock', () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_ctx_uid': 'owner-a',
      'fast_pin_enabled': true,
    });

    await FastLoginService.claimDeviceLockForSignedInUser();

    expect(await FastLoginService.isPinEnabled(), isTrue);
    expect(await FastLoginService.getCtxUid(), 'owner-a');
  });

  test('quick unlock matches only when no other session is present', () async {
    SharedPreferences.setMockInitialValues({
      'fast_ctx_uid': 'owner-a',
    });

    expect(await FastLoginService.sessionMatchesDeviceLock(), isTrue);
  });

  test('keeping a foreign lock does not rebind it to the new account', () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_retained_foreign_lock': true,
      'fast_ctx_uid': 'owner-a',
      'fast_ctx_display_name': 'الحساب السابق',
      'fast_pin_enabled': true,
      'fast_bio_face_enabled': true,
    });

    await FastLoginService.saveUserContext(
      uid: 'owner-b',
      displayName: 'حساب جديد',
      usernameNationalId: '1098765432',
    );
    await FastLoginService.markTrustedInstall(uid: 'owner-b');

    expect(await FastLoginService.getCtxUid(), 'owner-a');
    expect(await FastLoginService.getDisplayName(), 'الحساب السابق');
    expect(await FastLoginService.isPinEnabled(), isTrue);
    expect(await FastLoginService.isFaceLoginPreferred(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('login_trust_uid'), isNull);
  });

  test('enabling a lock for the new account wipes the kept previous lock',
      () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_retained_foreign_lock': true,
      'fast_retained_owner_uid': 'owner-a',
      'fast_ctx_uid': 'owner-a',
      'fast_ctx_display_name': 'الحساب السابق',
      'fast_pin_enabled': true,
      'fast_bio_face_enabled': true,
      'fast_bio_fingerprint_enabled': true,
      'login_trust_uid': 'owner-a',
      'login_trust_install_id': 'install-12345678',
      'login_first_password_done': true,
    });

    expect(
      FastLoginService.shouldReplaceDeviceLock(
        sessionUid: 'owner-b',
        ownerUid: 'owner-a',
        retained: true,
      ),
      isTrue,
    );
    expect(
      FastLoginService.shouldReplaceDeviceLock(
        sessionUid: 'owner-a',
        ownerUid: 'owner-a',
        retained: false,
      ),
      isFalse,
    );

    await FastLoginService.replaceDeviceLockIfForeign('owner-b');

    expect(await FastLoginService.hasRetainedForeignLock(), isFalse);
    expect(await FastLoginService.isPinEnabled(), isFalse);
    expect(await FastLoginService.isFaceLoginPreferred(), isFalse);
    expect(await FastLoginService.isFingerprintLoginPreferred(), isFalse);
    expect(await FastLoginService.getCtxUid(), 'owner-b');
    expect(await FastLoginService.getDisplayName(), isNull);
  });

  test('logout of the other account keeps the retained device lock', () async {
    SharedPreferences.setMockInitialValues({
      'fast_bio_prefs_migrated_v2': true,
      'fast_retained_foreign_lock': true,
      'fast_ctx_uid': 'owner-a',
      'fast_pin_enabled': true,
      'fast_bio_fingerprint_enabled': true,
    });

    await FastLoginService.clearSecretsKeepResume();

    expect(await FastLoginService.hasRetainedForeignLock(), isTrue);
    expect(await FastLoginService.isPinEnabled(), isTrue);
    expect(await FastLoginService.isFingerprintLoginPreferred(), isTrue);
    expect(await FastLoginService.getCtxUid(), 'owner-a');
  });
}
