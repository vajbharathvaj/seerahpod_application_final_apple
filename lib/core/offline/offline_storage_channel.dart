import 'package:flutter/services.dart';

import 'offline_models.dart';

class OfflineStorageChannel {
  OfflineStorageChannel._();

  static final OfflineStorageChannel instance = OfflineStorageChannel._();
  static const MethodChannel _channel =
      MethodChannel('com.seerahpod.app/storage_stats');

  Future<OfflineStorageStats> getStorageStats({
    required int usedBytes,
  }) async {
    int? freeBytes;
    int? totalBytes;
    try {
      final result =
          await _channel.invokeMethod<Map<Object?, Object?>>('getStorageStats');
      if (result != null) {
        final normalized = <String, Object?>{};
        for (final entry in result.entries) {
          normalized[entry.key.toString()] = entry.value;
        }
        freeBytes = _asInt(normalized['freeBytes']);
        totalBytes = _asInt(normalized['totalBytes']);
      }
    } catch (_) {
      freeBytes = null;
      totalBytes = null;
    }

    return OfflineStorageStats(
      usedBytes: usedBytes,
      freeBytes: freeBytes,
      totalBytes: totalBytes,
    );
  }

  int? _asInt(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is num) {
      return raw.toInt();
    }
    if (raw is String) {
      return int.tryParse(raw);
    }
    return null;
  }
}
