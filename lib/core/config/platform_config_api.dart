import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'app_config.dart';

class PlatformConfigApi {
  String _normalizedBaseUrl() {
    return AppConfig.apiBaseUrl.trim().replaceFirst(RegExp(r'/$'), '');
  }

  Future<bool> getDisplayAdvertisementEnabled() async {
    final baseUrl = _normalizedBaseUrl();
    if (baseUrl.isEmpty) {
      return false;
    }

    final uri = Uri.parse('$baseUrl/api/v1/platform/config/');

    http.Response response;
    try {
      response = await http.get(uri, headers: const {
        'Content-Type': 'application/json'
      }).timeout(const Duration(seconds: 8));
    } on TimeoutException {
      return false;
    } on SocketException {
      return false;
    } catch (_) {
      return false;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return false;
    }

    if (response.body.trim().isEmpty) {
      return false;
    }

    try {
      final payload = jsonDecode(response.body);
      if (payload is! Map) {
        return false;
      }
      return payload['display_advertisement'] == true;
    } catch (_) {
      return false;
    }
  }
}

final platformConfigApiProvider = Provider<PlatformConfigApi>((ref) {
  return PlatformConfigApi();
});

final displayAdvertisementEnabledProvider = FutureProvider<bool>((ref) async {
  return ref.read(platformConfigApiProvider).getDisplayAdvertisementEnabled();
});
