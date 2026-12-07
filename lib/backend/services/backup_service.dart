import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../database/db_helper.dart';
import 'avatar_service.dart';

/// Lỗi khi đọc hoặc khôi phục bản sao lưu. [message] là câu tiếng Việt gốc để giao diện dịch.
class BackupException implements Exception {
  final String message;
  const BackupException(this.message);

  @override
  String toString() => 'BackupException: $message';
}

/// Nội dung một file sao lưu đã giải nén và kiểm tra hợp lệ.
class BackupContents {
  final DateTime createdAt;
  final int schemaVersion;
  final Uint8List databaseBytes;

  /// Cài đặt trong SharedPreferences: key -> {"t": kiểu, "v": giá trị}
  final Map<String, dynamic> preferences;

  /// Ảnh đại diện người dùng tự chọn (null nếu dùng avatar có sẵn)
  final Uint8List? avatarBytes;

  /// Đuôi file ảnh đại diện, ví dụ ".jpg"
  final String avatarExtension;

  const BackupContents({
    required this.createdAt,
    required this.schemaVersion,
    required this.databaseBytes,
    required this.preferences,
    this.avatarBytes,
    this.avatarExtension = '.jpg',
  });
}

/// Thông tin cho người dùng xem trước khi xác nhận khôi phục.
class BackupPreview {
  final BackupContents contents;
  final int transactionCount;
  final int ledgerCount;
  final int savingsGoalCount;

  /// File database đã kiểm tra mở được, nằm trong thư mục tạm
  final String checkedDbPath;

  const BackupPreview({
    required this.contents,
    required this.transactionCount,
    required this.ledgerCount,
    required this.savingsGoalCount,
    required this.checkedDbPath,
  });
}

/// Sao lưu toàn bộ dữ liệu (file SQLite + cài đặt) thành một file .zip và khôi phục lại.
class BackupService {
  BackupService._();

  static const String appId = 'mousey';
  static const int formatVersion = 1;
  static const String manifestEntry = 'manifest.json';
  static const String databaseEntry = 'mousey.db';
  static const String filePrefix = 'mousey_backup_';

  /// Ảnh đại diện tự chọn lưu thành "avatar.<đuôi>"
  static const String avatarEntryPrefix = 'avatar';

  static final List<int> _sqliteHeader = utf8.encode('SQLite format 3\u0000');

  // ---------------------------------------------------------------------------
  // Đóng gói / giải nén (không đụng tới file hệ thống, dùng được trong unit test)
  // ---------------------------------------------------------------------------

  /// Gói database và cài đặt thành bytes của file .zip.
  static Uint8List buildArchive({
    required Uint8List databaseBytes,
    required Map<String, dynamic> preferences,
    required DateTime createdAt,
    int schemaVersion = DatabaseHelper.schemaVersion,
    List<int>? avatarBytes,
    String avatarExtension = '.jpg',
  }) {
    final manifest = utf8.encode(jsonEncode({
      'app': appId,
      'format': formatVersion,
      'schemaVersion': schemaVersion,
      'createdAt': createdAt.toIso8601String(),
      'preferences': preferences,
    }));
    final archive = Archive()
      ..addFile(ArchiveFile(manifestEntry, manifest.length, manifest))
      ..addFile(ArchiveFile(databaseEntry, databaseBytes.length, databaseBytes));
    if (avatarBytes != null) {
      final name = '$avatarEntryPrefix${avatarExtension.isEmpty ? '.jpg' : avatarExtension}';
      archive.addFile(ArchiveFile(name, avatarBytes.length, avatarBytes));
    }
    final zip = ZipEncoder().encode(archive);
    if (zip == null) throw const BackupException('Không tạo được file sao lưu.');
    return Uint8List.fromList(zip);
  }

  /// Giải nén và kiểm tra file sao lưu. Ném [BackupException] nếu file không dùng được.
  static BackupContents parseArchive(List<int> bytes) {
    const invalid = BackupException('File này không phải bản sao lưu của Mousey.');

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (_) {
      throw invalid;
    }

    final manifestFile = archive.findFile(manifestEntry);
    final dbFile = archive.findFile(databaseEntry);
    if (manifestFile == null || dbFile == null) throw invalid;

    final Map<String, dynamic> manifest;
    try {
      manifest = jsonDecode(utf8.decode(manifestFile.content as List<int>)) as Map<String, dynamic>;
    } catch (_) {
      throw invalid;
    }
    if (manifest['app'] != appId) throw invalid;

    final format = manifest['format'];
    final schema = manifest['schemaVersion'];
    if (format is! int || schema is! int) throw invalid;
    if (format > formatVersion || schema > DatabaseHelper.schemaVersion) {
      throw const BackupException(
          'Bản sao lưu được tạo từ phiên bản Mousey mới hơn. Bạn cập nhật app rồi thử lại nhé.');
    }

    final dbBytes = Uint8List.fromList(dbFile.content as List<int>);
    if (!_hasSqliteHeader(dbBytes)) {
      throw const BackupException('Bản sao lưu bị hỏng, không đọc được dữ liệu.');
    }

    ArchiveFile? avatarFile;
    for (final f in archive.files) {
      if (f.isFile && p.basenameWithoutExtension(f.name) == avatarEntryPrefix && !f.name.contains('/')) {
        avatarFile = f;
        break;
      }
    }

    final prefs = manifest['preferences'];
    return BackupContents(
      createdAt: DateTime.tryParse(manifest['createdAt']?.toString() ?? '') ?? DateTime.now(),
      schemaVersion: schema,
      databaseBytes: dbBytes,
      preferences: prefs is Map<String, dynamic> ? prefs : const {},
      avatarBytes: avatarFile == null ? null : Uint8List.fromList(avatarFile.content as List<int>),
      avatarExtension: avatarFile == null ? '.jpg' : p.extension(avatarFile.name),
    );
  }

  static bool _hasSqliteHeader(Uint8List bytes) {
    if (bytes.length < _sqliteHeader.length) return false;
    for (var i = 0; i < _sqliteHeader.length; i++) {
      if (bytes[i] != _sqliteHeader[i]) return false;
    }
    return true;
  }

  /// Chuyển cài đặt sang dạng JSON giữ được kiểu dữ liệu.
  static Map<String, dynamic> encodePreferences(Map<String, Object?> values) {
    final out = <String, dynamic>{};
    values.forEach((key, value) {
      if (value is bool) {
        out[key] = {'t': 'bool', 'v': value};
      } else if (value is int) {
        out[key] = {'t': 'int', 'v': value};
      } else if (value is double) {
        out[key] = {'t': 'double', 'v': value};
      } else if (value is String) {
        out[key] = {'t': 'string', 'v': value};
      } else if (value is List) {
        out[key] = {'t': 'list', 'v': value.map((e) => e.toString()).toList()};
      }
    });
    return out;
  }

  /// Ghi các cài đặt đã sao lưu vào SharedPreferences. Bỏ qua mục sai định dạng.
  static Future<void> applyPreferences(SharedPreferences prefs, Map<String, dynamic> encoded) async {
    for (final entry in encoded.entries) {
      final item = entry.value;
      if (item is! Map) continue;
      final v = item['v'];
      switch (item['t']) {
        case 'bool':
          if (v is bool) await prefs.setBool(entry.key, v);
        case 'int':
          if (v is int) await prefs.setInt(entry.key, v);
        case 'double':
          if (v is num) await prefs.setDouble(entry.key, v.toDouble());
        case 'string':
          if (v is String) await prefs.setString(entry.key, v);
        case 'list':
          if (v is List) await prefs.setStringList(entry.key, v.map((e) => e.toString()).toList());
      }
    }
  }

  static String fileNameFor(DateTime time) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '$filePrefix${time.year}${two(time.month)}${two(time.day)}_${two(time.hour)}${two(time.minute)}.zip';
  }

  // ---------------------------------------------------------------------------
  // Tạo bản sao lưu
  // ---------------------------------------------------------------------------

  /// Tạo file sao lưu trong thư mục tạm, trả về đường dẫn file.
  static Future<String> createBackupFile() async {
    final now = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final prefValues = {for (final k in prefs.getKeys()) k: prefs.get(k)};

    final avatarKey = await AvatarService.load();
    final avatarBytes = AvatarService.isFilePath(avatarKey) ? await File(avatarKey).readAsBytes() : null;

    // Đóng database rồi mới đọc file để bản sao không bị dở dang
    final dbBytes = await DatabaseHelper.instance.runWithDatabaseClosed((path) async {
      final file = File(path);
      if (!await file.exists()) throw const BackupException('Chưa có dữ liệu để sao lưu.');
      return file.readAsBytes();
    });

    final zip = buildArchive(
      databaseBytes: dbBytes,
      preferences: encodePreferences(prefValues),
      createdAt: now,
      avatarBytes: avatarBytes,
      avatarExtension: p.extension(avatarKey),
    );

    final dir = await _workDir();
    final out = File(p.join(dir.path, fileNameFor(now)));
    await out.writeAsBytes(zip, flush: true);
    return out.path;
  }

  /// Mở bảng chia sẻ của hệ thống (Google Drive, Zalo, email...).
  static Future<void> shareBackupFile(String path) async {
    await Share.shareXFiles([XFile(path, mimeType: 'application/zip')], subject: p.basename(path));
  }

  // ---------------------------------------------------------------------------
  // Khôi phục
  // ---------------------------------------------------------------------------

  /// Đọc file sao lưu, mở thử database bên trong và đếm dữ liệu để người dùng xác nhận.
  static Future<BackupPreview> inspectBackupFile(String path) async {
    final List<int> bytes;
    try {
      bytes = await File(path).readAsBytes();
    } catch (_) {
      throw const BackupException('Không đọc được file đã chọn.');
    }
    final contents = parseArchive(bytes);

    final dir = await _workDir();
    final checkPath = p.join(dir.path, 'restore_check.db');
    await _deleteDbFiles(checkPath);
    await File(checkPath).writeAsBytes(contents.databaseBytes, flush: true);

    Database? db;
    try {
      db = await openDatabase(checkPath, readOnly: true, singleInstance: false);
      final tables = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((r) => r['name'])
          .toSet();
      if (!tables.contains('transactions') || !tables.contains('ledgers')) {
        throw const BackupException('Bản sao lưu bị hỏng, không đọc được dữ liệu.');
      }
      Future<int> count(String sql) async => Sqflite.firstIntValue(await db!.rawQuery(sql)) ?? 0;
      final preview = BackupPreview(
        contents: contents,
        transactionCount: await count('SELECT COUNT(*) FROM transactions WHERE isDeleted = 0'),
        // Chỉ đếm sổ người dùng thấy (bỏ sổ đã xoá và sổ mặc định cũ của dữ liệu không có uid)
        ledgerCount: await count(
            "SELECT COUNT(*) FROM ledgers WHERE isDeleted = 0 AND uid = '${DatabaseHelper.localUid}'"),
        savingsGoalCount: tables.contains('savings_goals')
            ? await count('SELECT COUNT(*) FROM savings_goals')
            : 0,
        checkedDbPath: checkPath,
      );
      return preview;
    } on BackupException {
      rethrow;
    } catch (e) {
      debugPrint('[BackupService] inspect failed: $e');
      throw const BackupException('Bản sao lưu bị hỏng, không đọc được dữ liệu.');
    } finally {
      await db?.close();
    }
  }

  /// Thay toàn bộ dữ liệu hiện tại bằng bản sao lưu đã kiểm tra.
  /// Nếu có lỗi giữa chừng thì trả lại dữ liệu cũ.
  static Future<void> restore(BackupPreview preview) async {
    await DatabaseHelper.instance.runWithDatabaseClosed((path) async {
      final current = File(path);
      final safetyPath = '$path.before_restore';
      final hadData = await current.exists();
      if (hadData) await current.copy(safetyPath);

      try {
        await _deleteDbFiles(path);
        await File(preview.checkedDbPath).copy(path);
      } catch (e) {
        debugPrint('[BackupService] restore failed, rolling back: $e');
        await _deleteDbFiles(path);
        if (hadData) await File(safetyPath).copy(path);
        throw const BackupException('Khôi phục thất bại. Dữ liệu cũ vẫn được giữ nguyên.');
      } finally {
        final safety = File(safetyPath);
        if (await safety.exists()) await safety.delete();
      }
    });

    // Mở lại ngay để chạy migration nếu bản sao lưu từ phiên bản cũ hơn
    await DatabaseHelper.instance.database;

    final prefs = await SharedPreferences.getInstance();
    await applyPreferences(prefs, preview.contents.preferences);

    // Đường dẫn ảnh trong database là của máy cũ: ghi lại ảnh vào máy này
    final avatar = preview.contents.avatarBytes;
    try {
      if (avatar != null) {
        await AvatarService.saveImageBytes(avatar, extension: preview.contents.avatarExtension);
      } else {
        final user = await DatabaseHelper.instance.getOrCreateLocalUser();
        if (AvatarService.isFilePath(user.photoUrl ?? '')) await AvatarService.resetToDefault();
      }
    } catch (e) {
      // Ảnh lỗi thì dùng ảnh mặc định, dữ liệu đã khôi phục vẫn giữ
      debugPrint('[BackupService] restore avatar failed: $e');
    }

    await _deleteDbFiles(preview.checkedDbPath);
  }

  static Future<Directory> _workDir() async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'backup'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<void> _deleteDbFiles(String path) async {
    for (final suffix in ['', '-journal', '-wal', '-shm']) {
      final f = File('$path$suffix');
      if (await f.exists()) await f.delete();
    }
  }
}
