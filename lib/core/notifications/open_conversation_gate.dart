/// المحادثة المفتوحة الآن. الإشعار لنفس الخيط لا يشغّل صوتاً ولا شريطاً.
abstract final class OpenConversationGate {
  static String? _openId;

  static String? get openId => _openId;

  static bool get hasOpen => (_openId ?? '').trim().isNotEmpty;

  static void setOpen(String? conversationId) {
    final id = (conversationId ?? '').trim();
    _openId = id.isEmpty ? null : id;
  }

  static bool isOpen(String? conversationId) {
    final id = (conversationId ?? '').trim();
    final open = (_openId ?? '').trim();
    return id.isNotEmpty && open.isNotEmpty && id == open;
  }

  static void clearIf(String? conversationId) {
    if (isOpen(conversationId) || (conversationId ?? '').trim().isEmpty) {
      _openId = null;
    }
  }
}
