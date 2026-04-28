import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/paywall/paywall_utils.dart';
import 'search_models.dart';

class SearchApiException implements Exception {
  final String message;

  const SearchApiException(this.message);

  @override
  String toString() => message;
}

class SearchApi {
  String? _resolvedBaseUrl;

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

  Future<Map<String, dynamic>> _getJson({
    required String path,
    String? accessToken,
    String? baseUrl,
    bool allowAnonymousFallback = true,
  }) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }

    final resolvedBaseUrl = (baseUrl == null || baseUrl.trim().isEmpty)
        ? await _resolveBaseUrl()
        : baseUrl.trim();
    final uri = Uri.parse('$resolvedBaseUrl$path');

    http.Response response;
    try {
      response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw SearchApiException('Search request timed out to $resolvedBaseUrl.');
    } on SocketException {
      throw SearchApiException('Cannot reach backend at $resolvedBaseUrl.');
    } catch (err) {
      throw SearchApiException('Network error: $err');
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
          baseUrl: resolvedBaseUrl,
          allowAnonymousFallback: false,
        );
      }
      throw PaywallRequiredException(
        message:
            (payload['detail'] ?? 'Upgrade to continue.').toString().trim(),
      );
    }

    final detail = (payload['detail'] ?? 'Request failed.').toString();
    throw SearchApiException('HTTP ${response.statusCode}: $detail');
  }

  SearchTrack _toTrack(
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
    final category =
        (row['category'] as Map?)?.cast<String, dynamic>() ?? const {};
    final categoryName = (category['name'] ?? '').toString().trim();

    return SearchTrack(
      id: id,
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      coverImageUrl: coverImageUrl.isEmpty ? null : coverImageUrl,
      coverImageUrls: coverImageUrls,
      audioUrl: audioUrl.isEmpty ? null : audioUrl,
      videoUrl: videoUrl.isEmpty ? null : videoUrl,
      durationSeconds: durationSeconds,
      categoryName: categoryName,
    );
  }

  SearchCategory _toCategory(Map<String, dynamic> row) {
    final id = (row['id'] ?? '').toString().trim();
    final name = (row['name'] ?? '').toString().trim();
    final trackCountRaw = row['track_count'];
    final trackCount = trackCountRaw is int
        ? trackCountRaw
        : int.tryParse('$trackCountRaw') ?? 0;
    return SearchCategory(
      id: id,
      name: name.isEmpty ? 'Unknown category' : name,
      trackCount: trackCount < 0 ? 0 : trackCount,
    );
  }

  SearchSuggestion _toSuggestion(Map<String, dynamic> row) {
    final query = (row['query'] ?? '').toString().trim();
    final searchCountRaw = row['search_count'];
    final searchCount = searchCountRaw is int
        ? searchCountRaw
        : int.tryParse('$searchCountRaw') ?? 0;
    return SearchSuggestion(
      query: query,
      searchCount: searchCount < 0 ? 0 : searchCount,
    );
  }

  Future<List<SearchTrack>> searchTracks({
    required String query,
    String? accessToken,
    int limit = 20,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const [];
    }

    final safeLimit = limit.clamp(1, 50);
    final encodedQuery = Uri.encodeQueryComponent(trimmed);
    final baseUrl = await _resolveBaseUrl();
    final payload = await _getJson(
      path: '/api/v1/search/tracks/?q=$encodedQuery&limit=$safeLimit',
      accessToken: accessToken,
      baseUrl: baseUrl,
    );
    final results = (payload['results'] as List?) ?? const [];
    return results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toTrack(row, baseUrl: baseUrl))
        .where(
            (row) => row.id.isNotEmpty && (row.audioUrl?.isNotEmpty ?? false))
        .toList(growable: false);
  }

  Future<List<SearchCategory>> getBrowseCategories({
    String? accessToken,
  }) async {
    final payload = await _getJson(
      path: '/api/v1/categories/',
      accessToken: accessToken,
    );
    final results = (payload['results'] as List?) ?? const [];
    return results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map(_toCategory)
        .where((row) => row.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<SearchSuggestion>> getSuggestedSearches({
    String? accessToken,
    int minCount = 100,
    int limit = 12,
  }) async {
    final safeMinCount = minCount < 1 ? 1 : minCount;
    final safeLimit = limit.clamp(1, 30);
    final payload = await _getJson(
      path:
          '/api/v1/search/suggestions/?min_count=$safeMinCount&limit=$safeLimit',
      accessToken: accessToken,
    );
    final results = (payload['results'] as List?) ?? const [];
    return results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map(_toSuggestion)
        .where((row) => row.query.isNotEmpty)
        .toList(growable: false);
  }

  Future<CategoryTracksResult> getCategoryTracks({
    required String categoryId,
    String? accessToken,
    int limit = 50,
    int offset = 0,
  }) async {
    final trimmedId = categoryId.trim();
    if (trimmedId.isEmpty) {
      throw const SearchApiException('Missing category id.');
    }

    final safeLimit = limit.clamp(1, 500);
    final safeOffset = offset < 0 ? 0 : offset;
    final baseUrl = await _resolveBaseUrl();
    final payload = await _getJson(
      path:
          '/api/v1/categories/$trimmedId/tracks/?limit=$safeLimit&offset=$safeOffset',
      accessToken: accessToken,
      baseUrl: baseUrl,
    );
    final mapCategory =
        (payload['category'] as Map?)?.cast<String, dynamic>() ?? const {};
    final category = _toCategory({
      ...mapCategory,
      'track_count': payload['count'],
    });

    final results = (payload['results'] as List?) ?? const [];
    final tracks = results
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toTrack(row, baseUrl: baseUrl))
        .where(
            (row) => row.id.isNotEmpty && (row.audioUrl?.isNotEmpty ?? false))
        .toList(growable: false);

    final totalCountRaw = payload['total_count'];
    final totalCount = totalCountRaw is int
        ? totalCountRaw
        : int.tryParse('$totalCountRaw') ?? tracks.length;
    final offsetRaw = payload['offset'];
    final payloadOffset =
        offsetRaw is int ? offsetRaw : int.tryParse('$offsetRaw') ?? safeOffset;
    final limitRaw = payload['limit'];
    final payloadLimit =
        limitRaw is int ? limitRaw : int.tryParse('$limitRaw') ?? safeLimit;
    final hasMore = payload['has_more'] == true;
    final nextOffsetRaw = payload['next_offset'];
    final nextOffset =
        nextOffsetRaw is int ? nextOffsetRaw : int.tryParse('$nextOffsetRaw');

    return CategoryTracksResult(
      category: category,
      tracks: tracks,
      totalCount: totalCount,
      offset: payloadOffset,
      limit: payloadLimit,
      hasMore: hasMore,
      nextOffset: nextOffset,
    );
  }
}
