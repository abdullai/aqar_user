/// View and request scopes. RPC authorization remains authoritative.
class StaffDeskAccess {
  const StaffDeskAccess(this._profile);
  final Map<String, dynamic> _profile;

  bool get staff =>
      _profile['is_staff'] == true && _profile['is_active'] != false;
  bool get owner => staff && _profile['is_owner'] == true;
  bool _allows(String key) => staff && (owner || _profile[key] == true);
  bool get team => _allows('can_grant');
  bool get support => _allows('can_support');
  bool get moderation => _allows('can_moderate');
  bool get finance => _allows('can_finance');
  bool get ads => _allows('can_ads') || moderation;
  bool get promo => _allows('can_promo') || finance;
  bool get ban => _allows('can_ban') || moderation;
  bool get communications => _allows('can_team_comms');
  bool get campaigns => ads || communications || finance;
  bool get directory => team || support || ban;

  bool sameScope(StaffDeskAccess other) =>
      staff == other.staff &&
      owner == other.owner &&
      team == other.team &&
      support == other.support &&
      moderation == other.moderation &&
      finance == other.finance &&
      ads == other.ads &&
      promo == other.promo &&
      ban == other.ban &&
      communications == other.communications;
}
