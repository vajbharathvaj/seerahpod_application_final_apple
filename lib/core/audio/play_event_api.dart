import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class PlayEventApi {
  PlayEventApi._();

  static final PlayEventApi instance = PlayEventApi._();

  String? _resolvedBaseUrl;

  List<String> _candidateBaseUrls() {
    final values = <String>[];
    void add(String value) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty && !values.contains(trimmed)) {
        values.add(trimmed);
      }
    }

    add(AppConfig.apiBaseUrl);
    add('https://seerahpod.com');
    return values;
  }

  Future<String> _resolveBaseUrl() async {
    if (_resolvedBaseUrl != null && _resolvedBaseUrl!.isNotEmpty) {
      return _resolvedBaseUrl!;
    }

    for (final baseUrl in _candidateBaseUrls()) {
      try {
        final response = await http
            .get(Uri.parse('$baseUrl/api/health/'))
            .timeout(const Duration(seconds: 2));
        if (response.statusCode > 0 && response.statusCode < 500) {
          _resolvedBaseUrl = baseUrl;
          return baseUrl;
        }
      } catch (_) {}
    }

    _resolvedBaseUrl = AppConfig.apiBaseUrl;
    return _resolvedBaseUrl!;
  }

  Future<bool> postPlayEvent({
    required String accessToken,
    required String trackId,
    required int playedSeconds,
    required int totalDuration,
    required double completionPercentage,
    required String source,
    required String devicePlatform,
  }) async {
    if (accessToken.trim().isEmpty || trackId.trim().isEmpty) {
      return false;
    }

    final baseUrl = await _resolveBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/play-events/');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${accessToken.trim()}',
    };
    final body = jsonEncode(
      <String, dynamic>{
        'track_id': trackId.trim(),
        'played_seconds': playedSeconds < 0 ? 0 : playedSeconds,
        'total_duration': totalDuration <= 0 ? 1 : totalDuration,
        'completion_percentage': completionPercentage.clamp(0, 100),
        'source': source,
        'device_platform': devicePlatform,
      },
    );

    try {
      final response = await http
          .post(uri, headers: headers, body: body)
          .timeout(const Duration(seconds: 8));
      return response.statusCode >= 200 && response.statusCode < 300;
    } on TimeoutException {
      return false;
    } on SocketException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
