import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'offline_models.dart';

class OfflineTracksDatabase {
  OfflineTracksDatabase._();

  static final OfflineTracksDatabase instance = OfflineTracksDatabase._();

  static const String _databaseName = 'seerahpod_offline.db';
  static const String _tracksTable = 'offline_tracks';

  Database? _database;

  Future<Database> get _db async {
    if (_database != null) {
      return _database!;
    }
    final path = p.join(await getDatabasesPath(), _databaseName);
    _database = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tracksTable (
            track_id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            remote_audio_url TEXT NOT NULL,
            local_file_path TEXT,
            cover_image_url TEXT,
            cover_image_urls_json TEXT NOT NULL DEFAULT '[]',
            video_url TEXT,
            duration_seconds INTEGER,
            source TEXT,
            status TEXT NOT NULL,
            download_progress REAL NOT NULL DEFAULT 0.0,
            retry_count INTEGER NOT NULL DEFAULT 0,
            file_size_bytes INTEGER,
            last_error TEXT,
            created_at_ms INTEGER NOT NULL,
            updated_at_ms INTEGER NOT NULL
          )
        ''');
      },
    );
    return _database!;
  }

  Future<List<OfflineTrack>> listTracks() async {
    final db = await _db;
    final rows = await db.query(
      _tracksTable,
      orderBy: 'updated_at_ms DESC',
    );
    return rows.map(OfflineTrack.fromMap).toList(growable: false);
  }

  Future<OfflineTrack?> getTrackById(String trackId) async {
    final key = trackId.trim();
    if (key.isEmpty) {
      return null;
    }
    final db = await _db;
    final rows = await db.query(
      _tracksTable,
      where: 'track_id = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return OfflineTrack.fromMap(rows.first);
  }

  Future<void> upsertTrack(OfflineTrack track) async {
    final db = await _db;
    await db.insert(
      _tracksTable,
      track.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateTrack(
    String trackId,
    Map<String, dynamic> values,
  ) async {
    final key = trackId.trim();
    if (key.isEmpty || values.isEmpty) {
      return;
    }
    final db = await _db;
    await db.update(
      _tracksTable,
      values,
      where: 'track_id = ?',
      whereArgs: [key],
    );
  }

  Future<void> deleteTrack(String trackId) async {
    final key = trackId.trim();
    if (key.isEmpty) {
      return;
    }
    final db = await _db;
    await db.delete(
      _tracksTable,
      where: 'track_id = ?',
      whereArgs: [key],
    );
  }

  Future<void> clearAll() async {
    final db = await _db;
    await db.delete(_tracksTable);
  }
}

class OfflineFileStore {
  OfflineFileStore._();

  static final OfflineFileStore instance = OfflineFileStore._();

  Future<Directory> offlineDirectory() async {
    final root = await getApplicationSupportDirectory();
    final directory = Directory(p.join(root.path, 'offline_audio'));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<String> buildLocalFilePath({
    required String trackId,
    required String remoteAudioUrl,
  }) async {
    final safeTrackId = _sanitizeTrackId(trackId);
    final extension = _resolveExtension(remoteAudioUrl);
    final directory = await offlineDirectory();
    return p.join(directory.path, '$safeTrackId.$extension');
  }

  String buildPartialFilePath(String localFilePath) {
    return '$localFilePath.part';
  }

  String _sanitizeTrackId(String trackId) {
    final value = trackId.trim();
    final safe = value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (safe.isNotEmpty) {
      return safe;
    }
    return DateTime.now().millisecondsSinceEpoch.toString();
  }

  String _resolveExtension(String remoteAudioUrl) {
    final uri = Uri.tryParse(remoteAudioUrl.trim());
    if (uri == null) {
      return 'mp3';
    }
    final extension = p.extension(uri.path).toLowerCase().replaceFirst('.', '');
    if (extension.isEmpty) {
      return 'mp3';
    }
    if (RegExp(r'^[a-z0-9]+$').hasMatch(extension)) {
      return extension;
    }
    return 'mp3';
  }
}
