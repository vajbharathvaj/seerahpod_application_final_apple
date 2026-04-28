bool _isTruthy(dynamic raw) {
  if (raw is bool) {
    return raw;
  }
  if (raw is num) {
    return raw != 0;
  }
  final value = (raw ?? '').toString().trim().toLowerCase();
  if (value.isEmpty) {
    return false;
  }
  return value == 'true' || value == '1' || value == 'yes' || value == 'active';
}

String _normalizeStatus(dynamic raw) {
  return (raw ?? '').toString().trim().toLowerCase();
}

bool subscriptionStatusIsActive(Map<String, dynamic> payload) {
  if (_isTruthy(payload['is_active'])) {
    return true;
  }
  if (_normalizeStatus(payload['status']) == 'active') {
    return true;
  }

  final nested = payload['subscription'];
  if (nested is Map) {
    final nestedMap = nested.cast<dynamic, dynamic>();
    if (_isTruthy(nestedMap['is_active'])) {
      return true;
    }
    if (_normalizeStatus(nestedMap['status']) == 'active') {
      return true;
    }
  }

  return false;
}

bool subscriptionStatusIsPaywallLocked(Map<String, dynamic> payload) {
  if (subscriptionStatusIsActive(payload)) {
    return false;
  }
  return _isTruthy(payload['is_paywall_locked']);
}

