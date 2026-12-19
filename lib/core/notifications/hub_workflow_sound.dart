import 'dart:async';

import 'alert_audio.dart';

/// أصوات موحّدة لتبويبات «صفحتي / إدارتي» وسير العقود (أصول WAV الحالية).
enum HubWorkflowSoundKind {
  /// عرض جديد أو رسالة عرض واردة.
  newOffer,

  /// قبول عرض، إنشاء عقد، توقيع ناجح.
  contractSuccess,

  /// تصريح، مهلة 72 ساعة، إلغاء، تحذير.
  permitWarning,
}

void playHubWorkflowSound(HubWorkflowSoundKind kind) {
  final sound = switch (kind) {
    HubWorkflowSoundKind.newOffer ||
    HubWorkflowSoundKind.permitWarning =>
      AlertSoundKind.deal,
    HubWorkflowSoundKind.contractSuccess => AlertSoundKind.system,
  };
  unawaited(AlertAudio.play(sound));
}
