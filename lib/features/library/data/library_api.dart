import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/paywall/paywall_utils.dart';
import 'library_models.dart';

class LibraryApiException implements Exception {
  final String message;

  const LibraryApiException(this.message);

  @override
  String toString() => message;
}

class LibraryApi {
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
      throw LibraryApiException('Library request timed out to $baseUrl.');
    } on SocketException {
      throw LibraryApiException('Cannot reach backend at $baseUrl.');
    } catch (err) {
      throw LibraryApiException('Network error: $err');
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
    throw LibraryApiException('HTTP ${response.statusCode}: $detail');
  }

  Future<Map<String, dynamic>> _postJson({
    required String path,
    Map<String, dynamic>? body,
    String? accessToken,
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
          .post(
            uri,
            headers: headers,
            body: jsonEncode(body ?? const <String, dynamic>{}),
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw LibraryApiException('Library request timed out to $baseUrl.');
    } on SocketException {
      throw LibraryApiException('Cannot reach backend at $baseUrl.');
    } catch (err) {
      throw LibraryApiException('Network error: $err');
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
      throw PaywallRequiredException(
        message:
            (payload['detail'] ?? 'Upgrade to continue.').toString().trim(),
      );
    }

    final detail = (payload['detail'] ?? 'Request failed.').toString();
    throw LibraryApiException('HTTP ${response.statusCode}: $detail');
  }

  LibraryPlaylist _toPlaylist(
    Map<String, dynamic> row, {
    required String baseUrl,
  }) {
    final id = (row['id'] ?? '').toString().trim();
    final title = (row['title'] ?? '').toString().trim();
    final description = (row['description'] ?? '').toString().trim();
    final coverRaw = (row['cover_image_url'] ?? '').toString().trim();
    final visibility =
        (row['visibility'] ?? '').toString().trim().toLowerCase();
    final trackCountRaw = row['track_count'];
    final trackCount = trackCountRaw is int
        ? trackCountRaw
        : int.tryParse('$trackCountRaw') ?? 0;
    final clickCountRaw = row['click_count'];
    final clickCount = clickCountRaw is int
        ? clickCountRaw
        : int.tryParse('$clickCountRaw') ?? 0;
    final createdAtRaw = (row['created_at'] ?? '').toString().trim();
    final createdAt =
        createdAtRaw.isEmpty ? null : DateTime.tryParse(createdAtRaw);
    final resolvedCover = _resolveWithBase(baseUrl: baseUrl, rawUrl: coverRaw);
    final previewRaw = (row['preview_cover_image_urls'] as List?) ?? const [];
    final previewCoverImageUrls = previewRaw
        .map((entry) => (entry ?? '').toString().trim())
        .where((entry) => entry.isNotEmpty)
        .map((entry) => _resolveWithBase(baseUrl: baseUrl, rawUrl: entry))
        .where((entry) => entry.isNotEmpty)
        .toList(growable: false);

    return LibraryPlaylist(
      id: id,
      title: title.isEmpty ? 'Untitled Playlist' : title,
      description: description.isEmpty ? null : description,
      coverImageUrl: resolvedCover.isEmpty ? null : resolvedCover,
      previewCoverImageUrls: previewCoverImageUrls,
      visibility: visibility,
      trackCount: trackCount < 0 ? 0 : trackCount,
      clickCount: clickCount < 0 ? 0 : clickCount,
      createdAt: createdAt,
    );
  }

  LibraryPlaylistTrack _toPlaylistTrack(
    Map<String, dynamic> row, {
    required String baseUrl,
  }) {
    final id = (row['id'] ?? '').toString().trim();
    final title = (row['title'] ?? '').toString().trim();
    final author = (row['speaker_name'] ?? '').toString().trim();
    final audioRaw = (row['audio_url'] ?? '').toString().trim();
    final videoRaw = (row['video_url'] ?? '').toString().trim();
    final coverImageUrls = _extractCoverImageUrls(row, baseUrl: baseUrl);
    final durationRaw = row['duration_seconds'];
    final durationSeconds =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw');
    final positionRaw = row['position'];
    final position =
        positionRaw is int ? positionRaw : int.tryParse('$positionRaw') ?? 0;

    final resolvedAudio = _resolveWithBase(baseUrl: baseUrl, rawUrl: audioRaw);
    final resolvedVideo = _resolveWithBase(baseUrl: baseUrl, rawUrl: videoRaw);
    final resolvedCover = coverImageUrls.isEmpty ? '' : coverImageUrls.first;

    return LibraryPlaylistTrack(
      id: id,
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      audioUrl: resolvedAudio.isEmpty ? null : resolvedAudio,
      videoUrl: resolvedVideo.isEmpty ? null : resolvedVideo,
      coverImageUrl: resolvedCover.isEmpty ? null : resolvedCover,
      coverImageUrls: coverImageUrls,
      durationSeconds: durationSeconds,
      position: position < 0 ? 0 : position,
    );
  }

  LibraryTrackItem _toLibraryTrack(
    Map<String, dynamic> row, {
    required String baseUrl,
  }) {
    final id = (row['id'] ?? '').toString().trim();
    final title = (row['title'] ?? '').toString().trim();
    final author = (row['speaker_name'] ?? '').toString().trim();
    final audioRaw = (row['audio_url'] ?? '').toString().trim();
    final videoRaw = (row['video_url'] ?? '').toString().trim();
    final coverImageUrls = _extractCoverImageUrls(row, baseUrl: baseUrl);
    final durationRaw = row['duration_seconds'];
    final durationSeconds =
        durationRaw is int ? durationRaw : int.tryParse('$durationRaw');
    final categoryMap = (row['category'] as Map?)?.cast<String, dynamic>();
    final categoryName = (categoryMap?['name'] ?? '').toString().trim();

    final resolvedAudio = _resolveWithBase(baseUrl: baseUrl, rawUrl: audioRaw);
    final resolvedVideo = _resolveWithBase(baseUrl: baseUrl, rawUrl: videoRaw);
    final resolvedCover = coverImageUrls.isEmpty ? '' : coverImageUrls.first;

    return LibraryTrackItem(
      id: id,
      title: title.isEmpty ? 'Untitled' : title,
      author: author.isEmpty ? 'Unknown speaker' : author,
      audioUrl: resolvedAudio.isEmpty ? null : resolvedAudio,
      videoUrl: resolvedVideo.isEmpty ? null : resolvedVideo,
      coverImageUrl: resolvedCover.isEmpty ? null : resolvedCover,
      coverImageUrls: coverImageUrls,
      durationSeconds: durationSeconds,
      categoryName: categoryName.isEmpty ? null : categoryName,
    );
  }

  int _toInt(dynamic raw, {required int fallback}) {
    if (raw is int) {
      return raw;
    }
    return int.tryParse('$raw') ?? fallback;
  }

  Future<List<LibraryPlaylist>> getPlaylists({
    String? accessToken,
    String? query,
  }) async {
    final page = await getPlaylistsPage(
      accessToken: accessToken,
      limit: 500,
      offset: 0,
      query: query,
    );
    return page.items;
  }

  Future<LibraryPlaylistsPage> getPlaylistsPage({
    String? accessToken,
    int limit = 30,
    int offset = 0,
    String? query,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final safeLimit = limit.clamp(1, 500);
    final safeOffset = offset < 0 ? 0 : offset;
    final normalizedQuery = (query ?? '').trim();
    final params = <String, String>{
      'limit': '$safeLimit',
      'offset': '$safeOffset',
      if (normalizedQuery.isNotEmpty) 'q': normalizedQuery,
    };
    final path =
        Uri(path: '/api/v1/playlists/', queryParameters: params).toString();
    final payload = await _getJson(
      path: path,
      accessToken: accessToken,
    );
    final rows = (payload['results'] as List?) ?? const [];
    final items = rows
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toPlaylist(row, baseUrl: baseUrl))
        .where((row) => row.id.isNotEmpty)
        .toList(growable: false);
    final totalCount = _toInt(payload['total_count'], fallback: items.length);
    final resultOffset = _toInt(payload['offset'], fallback: safeOffset);
    final resultLimit = _toInt(payload['limit'], fallback: safeLimit);
    final hasMore = payload['has_more'] == true;
    final nextOffsetRaw = payload['next_offset'];
    final nextOffset =
        nextOffsetRaw == null ? null : _toInt(nextOffsetRaw, fallback: 0);
    return LibraryPlaylistsPage(
      items: items,
      totalCount: totalCount < 0 ? 0 : totalCount,
      offset: resultOffset < 0 ? 0 : resultOffset,
      limit: resultLimit <= 0 ? safeLimit : resultLimit,
      hasMore: hasMore,
      nextOffset: nextOffset,
    );
  }

  Future<List<LibraryPlaylist>> getTopPlaylists({
    String? accessToken,
    int limit = 20,
    int windowDays = 30,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final safeLimit = limit.clamp(1, 100);
    final safeWindowDays = windowDays.clamp(1, 365);
    final payload = await _getJson(
      path:
          '/api/v1/playlists/top/?limit=$safeLimit&window_days=$safeWindowDays',
      accessToken: accessToken,
    );
    final rows = (payload['results'] as List?) ?? const [];
    return rows
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toPlaylist(row, baseUrl: baseUrl))
        .where((row) => row.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> trackPlaylistClick({
    required String playlistId,
    String? accessToken,
    String source = 'library',
    String devicePlatform = 'android',
  }) async {
    final trimmedId = playlistId.trim();
    if (trimmedId.isEmpty) {
      return;
    }

    await _postJson(
      path: '/api/v1/playlists/$trimmedId/click/',
      accessToken: accessToken,
      body: <String, dynamic>{
        'source': source.trim().isEmpty ? 'library' : source.trim(),
        'device_platform':
            devicePlatform.trim().isEmpty ? 'android' : devicePlatform.trim(),
      },
    );
  }

  Future<LibraryPlaylistTracksResult> getPlaylistTracks({
    required String playlistId,
    String? accessToken,
  }) async {
    final trimmedId = playlistId.trim();
    if (trimmedId.isEmpty) {
      throw const LibraryApiException('Missing playlist id.');
    }

    final baseUrl = await _resolveBaseUrl();
    final payload = await _getJson(
      path: '/api/v1/playlists/$trimmedId/tracks/',
      accessToken: accessToken,
    );

    final playlistRaw =
        (payload['playlist'] as Map?)?.cast<String, dynamic>() ?? const {};
    final playlist = _toPlaylist(playlistRaw, baseUrl: baseUrl);
    final rows = (payload['results'] as List?) ?? const [];
    final tracks = rows
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toPlaylistTrack(row, baseUrl: baseUrl))
        .where(
            (row) => row.id.isNotEmpty && (row.audioUrl?.isNotEmpty ?? false))
        .toList(growable: false);

    return LibraryPlaylistTracksResult(
      playlist: playlist,
      tracks: tracks,
    );
  }

  Future<LibraryTracksPage> _getLibraryTracksPage({
    required String path,
    String? accessToken,
    int limit = 30,
    int offset = 0,
  }) async {
    final baseUrl = await _resolveBaseUrl();
    final safeLimit = limit.clamp(1, 200);
    final safeOffset = offset < 0 ? 0 : offset;
    final payload = await _getJson(
      path: '$path?limit=$safeLimit&offset=$safeOffset',
      accessToken: accessToken,
    );
    final rows = (payload['results'] as List?) ?? const [];
    final items = rows
        .map((row) => (row as Map?)?.cast<String, dynamic>() ?? const {})
        .map((row) => _toLibraryTrack(row, baseUrl: baseUrl))
        .where(
            (row) => row.id.isNotEmpty && (row.audioUrl?.isNotEmpty ?? false))
        .toList(growable: false);
    final totalCount = _toInt(payload['total_count'], fallback: items.length);
    final resultOffset = _toInt(payload['offset'], fallback: safeOffset);
    final resultLimit = _toInt(payload['limit'], fallback: safeLimit);
    final hasMore = payload['has_more'] == true;
    final nextOffsetRaw = payload['next_offset'];
    final nextOffset =
        nextOffsetRaw == null ? null : _toInt(nextOffsetRaw, fallback: 0);

    return LibraryTracksPage(
      items: items,
      totalCount: totalCount < 0 ? 0 : totalCount,
      offset: resultOffset < 0 ? 0 : resultOffset,
      limit: resultLimit <= 0 ? safeLimit : resultLimit,
      hasMore: hasMore,
      nextOffset: nextOffset,
    );
  }

  Future<LibraryTracksPage> getPodcastTracksPage({
    String? accessToken,
    int limit = 30,
    int offset = 0,
  }) {
    return _getLibraryTracksPage(
      path: '/api/v1/library/podcasts/',
      accessToken: accessToken,
      limit: limit,
      offset: offset,
    );
  }

  Future<LibraryTracksPage> getSongsTracksPage({
    String? accessToken,
    int limit = 30,
    int offset = 0,
  }) {
    return _getLibraryTracksPage(
      path: '/api/v1/library/songs/',
      accessToken: accessToken,
      limit: limit,
      offset: offset,
    );
  }
}
