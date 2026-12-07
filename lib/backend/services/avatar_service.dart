import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/db_helper.dart';

/// Lưu ảnh đại diện của người dùng.
///
/// Khoá ảnh nằm ở cột `users.photoUrl`: tên avatar có sẵn ('mousey', 'cat'...)
/// hoặc đường dẫn ảnh do người dùng chọn. Ảnh chọn từ máy được chép vào thư mục
/// riêng của app, vì file image_picker trả về nằm trong cache và có thể bị xoá.
class AvatarService {
  AvatarService._();

  static const String defaultKey = 'mousey';
  static const String _dirName = 'avatar';

  static bool isFilePath(String key) => key.contains('/') || key.contains('\\');

  static Future<Directory> _avatarDir() async {
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, _dirName));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Khoá ảnh đang lưu; ảnh tự chọn mà file đã mất thì trả về ảnh mặc định.
  static Future<String> load() async {
    final user = await DatabaseHelper.instance.getOrCreateLocalUser();
    final key = user.photoUrl;
    if (key == null || key.isEmpty) return defaultKey;
    if (isFilePath(key) && !File(key).existsSync()) return defaultKey;
    return key;
  }

  /// Lưu lựa chọn mới và trả về khoá đã lưu (đường dẫn mới nếu là ảnh từ máy).
  static Future<String> save(String key) async {
    var stored = key;
    if (isFilePath(key)) {
      final bytes = await File(key).readAsBytes();
      stored = await saveImageBytes(bytes, extension: p.extension(key));
    } else {
      await _setPhotoUrl(stored);
      await _deleteImagesExcept(null);
    }
    return stored;
  }

  /// Ghi ảnh vào thư mục avatar, xoá ảnh cũ và lưu đường dẫn vào hồ sơ.
  static Future<String> saveImageBytes(List<int> bytes, {required String extension}) async {
    final dir = await _avatarDir();
    final ext = extension.isEmpty ? '.jpg' : extension.toLowerCase();
    // Tên mới mỗi lần để Image.file không hiện lại ảnh cũ trong bộ nhớ đệm
    final file = File(p.join(dir.path, 'avatar_${DateTime.now().millisecondsSinceEpoch}$ext'));
    await file.writeAsBytes(bytes, flush: true);
    await _setPhotoUrl(file.path);
    await _deleteImagesExcept(file.path);
    return file.path;
  }

  /// Đặt lại ảnh mặc định (dùng khi khôi phục bản sao lưu không có ảnh).
  static Future<void> resetToDefault() async {
    await _setPhotoUrl(defaultKey);
    await _deleteImagesExcept(null);
  }

  static Future<void> _setPhotoUrl(String key) async {
    final user = await DatabaseHelper.instance.getOrCreateLocalUser();
    await DatabaseHelper.instance.updateUser(user.copyWith(photoUrl: key));
  }

  static Future<void> _deleteImagesExcept(String? keepPath) async {
    try {
      final dir = await _avatarDir();
      await for (final entity in dir.list()) {
        if (entity is File && entity.path != keepPath) await entity.delete();
      }
    } catch (e) {
      debugPrint('[AvatarService] cleanup failed: $e');
    }
  }
}
