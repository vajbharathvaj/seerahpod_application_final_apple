import '../config/app_config.dart';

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

String _resolveAgainstBase(String baseUrl, String rawPath) {
  final baseUri = Uri.tryParse(baseUrl);
  if (baseUri == null || !baseUri.hasScheme || baseUri.host.isEmpty) {
    return rawPath;
  }
  final normalizedBasePath =
      baseUri.path.endsWith('/') ? baseUri.path : '${baseUri.path}/';
  final normalizedBase =
      baseUri.replace(path: normalizedBasePath, query: null, fragment: null);
  return normalizedBase.resolve(rawPath).toString();
}

bool _isLoopbackHost(String host) {
  final normalized = host.toLowerCase();
  return normalized == 'localhost' ||
      normalized == '127.0.0.1' ||
      normalized == '10.0.2.2';
}

List<String> resolveMediaUrlCandidates(String? rawUrl) {
  final raw = (rawUrl ?? '').trim();
  if (raw.isEmpty) {
    return const [];
  }

  final candidates = <String>[];
  void add(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty && !candidates.contains(trimmed)) {
      candidates.add(trimmed);
    }
  }

  if (raw.startsWith('//')) {
    add('https:$raw');
    return candidates;
  }

  final parsedRaw = Uri.tryParse(raw);
  final isAbsolute =
      parsedRaw != null && parsedRaw.hasScheme && parsedRaw.host.isNotEmpty;
  if (isAbsolute) {
    if (_isLoopbackHost(parsedRaw.host)) {
      for (final base in _candidateBaseUrls()) {
        final baseUri = Uri.tryParse(base);
        if (baseUri == null || !baseUri.hasScheme || baseUri.host.isEmpty) {
          continue;
        }
        final rewritten = parsedRaw.replace(
          scheme: baseUri.scheme,
          host: baseUri.host,
          port: baseUri.hasPort ? baseUri.port : null,
        );
        add(rewritten.toString());
      }
      add(raw);
      return candidates;
    }
    add(raw);
    return candidates;
  }

  for (final baseUrl in _candidateBaseUrls()) {
    add(_resolveAgainstBase(baseUrl, raw));
  }
  return candidates;
}

String? resolveMediaUrl(String? rawUrl) {
  final candidates = resolveMediaUrlCandidates(rawUrl);
  return candidates.isEmpty ? null : candidates.first;
}

List<String> resolveMediaUrls(Iterable<String?> rawUrls) {
  final resolved = <String>[];
  void add(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty && !resolved.contains(trimmed)) {
      resolved.add(trimmed);
    }
  }

  for (final raw in rawUrls) {
    final url = resolveMediaUrl(raw);
    if (url == null || url.trim().isEmpty) {
      continue;
    }
    add(url);
  }
  return resolved;
}

List<String> resolveArtworkImageUrls({
  required List<String> imageUrls,
  String? fallbackImageUrl,
}) {
  final resolvedImages = resolveMediaUrls(imageUrls);
  if (resolvedImages.isNotEmpty) {
    return resolvedImages;
  }
  return resolveMediaUrlCandidates(fallbackImageUrl);
}
