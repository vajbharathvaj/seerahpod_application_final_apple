import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/paywall/paywall_utils.dart';
import 'home_models.dart';
import 'home_repository.dart';

class HomeApiException implements Exception {
  final String message;

  const HomeApiException(this.message);

  @override
  String toString() => message;
}

class ApiHomeRepository implements HomeRepository {
  String? _resolvedBaseUrl;
  static const String _cachePrefix = 'home_cache_v1_';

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

  Future<Map<String, dynamic>> _getJson({
    required String path,
    String? accessToken,
    bool allowAnonymousFallback = true,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }

    final baseUrl = await _resolveBaseUrl();
    final uri = Uri.parse('$baseUrl$path');

    http.Response response;
    try {
      response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw HomeApiException('Home request timed out to $baseUrl.');
    } on SocketException {
      throw HomeApiException('Cannot reach backend at $baseUrl.');
    } catch (err) {
      throw HomeApiException('Network error: $err');
    }

    Map<String, dynamic> payload = const {};
    if (response.body.isNotEmpty) {
      try {
        payload = (jsonDecode(response.body) as Map).cast<String, dynamic>();
      } catch (_) {}
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return payload;
    }

    if (response.statusCode == 403 &&
        (payload['code'] ?? '').toString().trim().toLowerCase() ==
            'paywall_required') {
      if (allowAnonymousFallback &&
          accessToken != null &&
          accessToken.isNotEmpty) {
        return _getJson(
          path: path,
          accessToken: null,
          allowAnonymousFallback: false,
        );
      }
      throw PaywallRequiredException(
        message:
            (payload['detail'] ?? 'Upgrade to continue.').toString().trim(),
      );
    }

    final detail = (payload['detail'] ?? 'Request failed.').toString();
    throw HomeApiException('HTTP ${response.statusCode}: $detail');
  }

  Future<void> _saveCache({
    required String key,
    required Map<String, dynamic> payload,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_cachePrefix$key', jsonEncode(payload));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _readCache({
    required String key,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cachePrefix$key');
      if (raw == null || raw.trim().isEmpty) {
        return const <String, dynamic>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const <String, dynamic>{};
      }
      return decoded.cast<String, dynamic>();
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  Future<Map<String, dynamic>> _getJsonWithCache({
    required String path,
    required String cacheKey,
    String? accessToken,
  }) async {
    try {
      final payload = await _getJson(path: path, accessToken: accessToken);
      unawaited(_saveCache(key: cacheKey, payload: payload));
      return payload;
    } catch (_) {
      final cached = await _readCache(key: cacheKey);
      if (cached.isNotEmpty) {
        return cached;
      }
      rethrow;
    }
  }

  String _resolveWithBase({
    required String baseUrl,
    required String rawUrl,
  }) {
    final raw = rawUrl.trim();
    if (raw.isEmpty) {
      return '';
    }
    final parsed = Uri.tryParse(raw);
    if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
      return raw;
    }

    final base = Uri.tryParse(baseUrl);
    if (base == null || !base.hasScheme || base.host.isEmpty) {
      return raw;
    }
    final normalizedBasePath =
        base.path.endsWith('/') ? base.path : '${base.path}/';
    final normalizedBase =
        base.replace(path: normalizedBasePath, query: null, fragment: null);
    return normalizedBase.resolve(raw).toString();
  }

  String _artworkLabelFromTitle(String title) {
    final words = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .toList();
    if (words.isEmpty) {
      return 'SP';
    }
    return words.map((word) => word[0].toUpperCase()).join();
  }

  List<String> _extractCoverImageUrls(
    Map<String, dynamic> row, {
    required String baseUrl,
  }) {
    final urls = <String>[];

    void addRaw(dynamic raw) {
      final value = (raw ?? '').toString().trim();
      if (value.isEmpty) {
        return;
      }
      final resolved = _resolveWithBase(baseUrl: baseUrl, rawUrl: value);
      if (resolved.isNotEmpty && !urls.contains(resolved)) {
        urls.add(resolved);
      }
    }

    final coverImageUrlsRaw = row['cover_image_urls'];
    if (coverImageUrlsRaw is List) {
      for (final entry in coverImageUrlsRaw) {
        addRaw(entry);
      }
    }

    final coverImagesRaw = row['cover_images'];
    if (coverImagesRaw is List) {
      for (final entry in coverImagesRaw) {
        if (entry is Map) {
          final map = entry.cast<dynamic, dynamic>();
          addRaw(map['image_url'] ?? map['url'] ?? map['cover_image_url']);
          continue;
        }
        addRaw(entry);
      }
    }

    addRaw(row['cover_image_url']);
    return urls;
  }

  RecommendationItem _toRecommendationItem(
    Map<String, dynamic> track, {
    required String baseUrl,
  }) {
    final id = (track['id'] ?? '').toString().trim();
    final title = (track['title'] ?? '').toString().trim();
    final author = (track['speaker_name'] ?? '').toString().trim();
    final audioUrlRaw = (track['audio_url'] ?? '').toString().trim();
    final videoUrlRaw = (track['video_url'] ?? '').toString().trim();
    final coverImageUrls = _extractCoverImageUrls(track, baseUrl: baseUrl);
    final coverImageUrl = coverImageUrls.isEmpty ? '' : coverImageUrls.first;
    final audioUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: audioUrlRaw,
    );
    final videoUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: videoUrlRaw,
    );
    final durationRaw = track['duration_seconds'];
    final durationSeconds =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw');
    return RecommendationItem(
      id: id,
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      artworkLabel: _artworkLabelFromTitle(title),
      coverImageUrl: coverImageUrl.isEmpty ? null : coverImageUrl,
      coverImageUrls: coverImageUrls,
      audioUrl: audioUrl.isEmpty ? null : audioUrl,
      videoUrl: videoUrl.isEmpty ? null : videoUrl,
      durationSeconds: durationSeconds,
    );
  }

  ListeningItem _toContinueListeningItem(
    Map<String, dynamic> row, {
    required String baseUrl,
  }) {
    final id = (row['id'] ?? '').toString().trim();
    final title = (row['title'] ?? '').toString().trim();
    final author = (row['speaker_name'] ?? '').toString().trim();
    final audioUrlRaw = (row['audio_url'] ?? '').toString().trim();
    final videoUrlRaw = (row['video_url'] ?? '').toString().trim();
    final coverImageUrls = _extractCoverImageUrls(row, baseUrl: baseUrl);
    final coverImageUrl = coverImageUrls.isEmpty ? '' : coverImageUrls.first;
    final audioUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: audioUrlRaw,
    );
    final videoUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: videoUrlRaw,
    );
    final durationRaw = row['duration_seconds'];
    final durationSeconds =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw');
    final playedRaw = row['played_seconds'];
    final playedSeconds =
        playedRaw is int ? playedRaw : int.tryParse('$playedRaw');
    final progressRaw = row['progress_percent'];
    final progressPercent = progressRaw is num
        ? progressRaw.toDouble()
        : double.tryParse('$progressRaw') ?? 0.0;
    final progress = (progressPercent / 100).clamp(0.0, 1.0);

    return ListeningItem(
      id: id,
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      progress: progress,
      artworkLabel: _artworkLabelFromTitle(title),
      coverImageUrl: coverImageUrl.isEmpty ? null : coverImageUrl,
      coverImageUrls: coverImageUrls,
      audioUrl: audioUrl.isEmpty ? null : audioUrl,
      videoUrl: videoUrl.isEmpty ? null : videoUrl,
      durationSeconds: durationSeconds,
      resumePositionSeconds: playedSeconds,
    );
  }

  PodcastItem _toPodcastItem(
    Map<String, dynamic> track, {
    required String baseUrl,
  }) {
    final title = (track['title'] ?? '').toString().trim();
    final author = (track['speaker_name'] ?? '').toString().trim();
    final audioUrlRaw = (track['audio_url'] ?? '').toString().trim();
    final videoUrlRaw = (track['video_url'] ?? '').toString().trim();
    final coverImageUrls = _extractCoverImageUrls(track, baseUrl: baseUrl);
    final coverImageUrl = coverImageUrls.isEmpty ? '' : coverImageUrls.first;
    final audioUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: audioUrlRaw,
    );
    final videoUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: videoUrlRaw,
    );
    final durationRaw = track['duration_seconds'];
    final durationSeconds =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw');
    return PodcastItem(
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      artworkLabel: _artworkLabelFromTitle(title),
      coverImageUrl: coverImageUrl.isEmpty ? null : coverImageUrl,
      coverImageUrls: coverImageUrls,
      audioUrl: audioUrl.isEmpty ? null : audioUrl,
      videoUrl: videoUrl.isEmpty ? null : videoUrl,
      durationSeconds: durationSeconds,
    );
  }

  RecentItem _toRecentItem(
    Map<String, dynamic> row, {
    required String baseUrl,
  }) {
    final id = (row['id'] ?? '').toString().trim();
    final title = (row['title'] ?? '').toString().trim();
    final author = (row['speaker_name'] ?? '').toString().trim();
    final audioUrlRaw = (row['audio_url'] ?? '').toString().trim();
    final videoUrlRaw = (row['video_url'] ?? '').toString().trim();
    final coverImageUrls = _extractCoverImageUrls(row, baseUrl: baseUrl);
    final coverImageUrl = coverImageUrls.isEmpty ? '' : coverImageUrls.first;
    final audioUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: audioUrlRaw,
    );
    final videoUrl = _resolveWithBase(
      baseUrl: baseUrl,
      rawUrl: videoUrlRaw,
    );
    final durationRaw = row['duration_seconds'];
    final durationSeconds =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw');
    final progressRaw = row['progress_percent'];
    final progressPercent = progressRaw is num
        ? progressRaw.toDouble()
        : double.tryParse('$progressRaw') ?? 0.0;
    final progress = (progressPercent / 100).clamp(0.0, 1.0);

    return RecentItem(
      id: id,
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      artworkLabel: _artworkLabelFromTitle(title),
      coverImageUrl: coverImageUrl.isEmpty ? null : coverImageUrl,
      coverImageUrls: coverImageUrls,
      audioUrl: audioUrl.isEmpty ? null : audioUrl,
      videoUrl: videoUrl.isEmpty ? null : videoUrl,
      durationSeconds: durationSeconds,
      progress: progress,
    );
  }

  @override
  Future<List<ListeningItem>> getContinueListening({
    String? accessToken,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final payload = await _getJsonWithCache(
      path: '/api/v1/home/continue-listening/?limit=5',
      cacheKey: 'continue_listening',
      accessToken: accessToken,
    );
    final results = (payload['results'] as List?) ?? const [];
    return results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toContinueListeningItem(row, baseUrl: baseUrl))
        .where((item) =>
            item.id.isNotEmpty && (item.audioUrl?.isNotEmpty ?? false))
        .toList(growable: false);
  }

  @override
  Future<List<RecommendationSection>> getRecommendations({
    String? userId,
    String? accessToken,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final userParam = (userId ?? '').trim();
    final path = userParam.isEmpty
        ? '/api/v1/recommendations/'
        : '/api/v1/recommendations/?user_id=$userParam';
    final payload = await _getJsonWithCache(
      path: path,
      cacheKey: userParam.isEmpty
          ? 'recommendations_guest'
          : 'recommendations_$userParam',
      accessToken: accessToken,
    );

    final sections = (payload['results'] as List?) ?? const [];
    final normalizedSections = <RecommendationSection>[];
    for (final section in sections) {
      final mapSection = (section as Map?)?.cast<String, dynamic>() ?? const {};
      final tracks = (mapSection['tracks'] as List?) ?? const [];
      final mappedItems = tracks
          .map((track) => (track as Map?)?.cast<String, dynamic>() ?? const {})
          .map((track) => _toRecommendationItem(track, baseUrl: baseUrl))
          .where((item) => item.id.isNotEmpty)
          .toList();

      final ruleKey = (mapSection['rule_key'] ?? '').toString().trim();
      final sectionName = (mapSection['name'] ?? '').toString().trim();
      final priorityRaw = mapSection['priority'];
      final priority =
          priorityRaw is int ? priorityRaw : int.tryParse('$priorityRaw') ?? 0;

      normalizedSections.add(
        RecommendationSection(
          ruleKey: ruleKey,
          name: sectionName.isEmpty ? 'Recommendations' : sectionName,
          priority: priority,
          items: mappedItems,
        ),
      );
    }
    return normalizedSections;
  }

  @override
  Future<List<PodcastItem>> getTrending({
    String? accessToken,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final payload = await _getJsonWithCache(
      path: '/api/v1/trending/podcasts/?days=30&limit=12',
      cacheKey: 'trending_podcasts',
      accessToken: accessToken,
    );
    final results = (payload['results'] as List?) ?? const [];
    return results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((track) => _toPodcastItem(track, baseUrl: baseUrl))
        .toList();
  }

  @override
  Future<List<RecentItem>> getRecentlyPlayed({
    String? accessToken,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final payload = await _getJsonWithCache(
      path: '/api/v1/home/recently-played/?limit=5',
      cacheKey: 'recently_played',
      accessToken: accessToken,
    );
    final results = (payload['results'] as List?) ?? const [];
    return results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toRecentItem(row, baseUrl: baseUrl))
        .where((item) =>
            item.id.isNotEmpty && (item.audioUrl?.isNotEmpty ?? false))
        .toList(growable: false);
  }
}
