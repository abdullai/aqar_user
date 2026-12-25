/// Effective settings returned by the server, never persisted on this device.
class DevelopmentPaymentPolicy {
  const DevelopmentPaymentPolicy._(
      this.enabled, this.cardsVisible, this.revision);

  final bool enabled;
  final bool cardsVisible;
  final int revision;

  static DevelopmentPaymentPolicy? parse(Object? data) {
    if (data is! Map || (data.containsKey('ok') && data['ok'] != true)) {
      return null;
    }
    final revision = data['revision'];
    final enabled = data['enabled'];
    final visible = data['cards_visible'];
    if (revision is! int ||
        revision < 0 ||
        enabled is! bool ||
        visible is! bool) {
      return null;
    }
    return DevelopmentPaymentPolicy._(enabled, enabled && visible, revision);
  }
}
