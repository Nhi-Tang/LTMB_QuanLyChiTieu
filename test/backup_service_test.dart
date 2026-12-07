import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanlychitieu/backend/database/db_helper.dart';
import 'package:quanlychitieu/backend/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _fakeDb() => Uint8List.fromList([...utf8.encode('SQLite format 3\u0000'), 1, 2, 3, 4]);

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  files.forEach((name, bytes) => archive.addFile(ArchiveFile(name, bytes.length, bytes)));
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

List<int> _manifest(Map<String, Object?> overrides) => utf8.encode(jsonEncode({
      'app': 'mousey',
      'format': BackupService.formatVersion,
      'schemaVersion': DatabaseHelper.schemaVersion,
      'createdAt': '2026-12-07T09:30:00.000',
      'preferences': {},
      ...overrides,
    }));

void main() {
  test('đóng gói rồi đọc lại giữ nguyên database, ngày tạo và cài đặt', () {
    final created = DateTime(2026, 12, 7, 9, 30);
    final prefs = BackupService.encodePreferences({'mousey_language': 'English (US)', 'budget_alerts_enabled': false});
    final bytes = BackupService.buildArchive(databaseBytes: _fakeDb(), preferences: prefs, createdAt: created);

    final contents = BackupService.parseArchive(bytes);
    expect(contents.databaseBytes, _fakeDb());
    expect(contents.createdAt, created);
    expect(contents.schemaVersion, DatabaseHelper.schemaVersion);
    expect(contents.preferences, prefs);
  });

  test('ảnh đại diện tự chọn được đóng gói kèm, giữ đúng đuôi file', () {
    final bytes = BackupService.buildArchive(
      databaseBytes: _fakeDb(),
      preferences: const {},
      createdAt: DateTime(2026, 12, 7),
      avatarBytes: [9, 8, 7],
      avatarExtension: '.png',
    );
    final contents = BackupService.parseArchive(bytes);
    expect(contents.avatarBytes, [9, 8, 7]);
    expect(contents.avatarExtension, '.png');
  });

  test('không có ảnh tự chọn thì avatarBytes là null', () {
    final bytes = BackupService.buildArchive(
      databaseBytes: _fakeDb(),
      preferences: const {},
      createdAt: DateTime(2026, 12, 7),
    );
    expect(BackupService.parseArchive(bytes).avatarBytes, isNull);
  });

  test('bản sao lưu từ phiên bản cũ hơn vẫn đọc được', () {
    final bytes = _zip({'manifest.json': _manifest({'schemaVersion': 15}), 'mousey.db': _fakeDb()});
    expect(BackupService.parseArchive(bytes).schemaVersion, 15);
  });

  group('từ chối file không dùng được', () {
    void expectRejected(List<int> bytes, String message) {
      expect(
        () => BackupService.parseArchive(bytes),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', message)),
      );
    }

    const notMousey = 'File này không phải bản sao lưu của Mousey.';

    test('không phải file zip', () {
      expectRejected(utf8.encode('hello'), notMousey);
    });

    test('zip thiếu manifest hoặc database', () {
      expectRejected(_zip({'mousey.db': _fakeDb()}), notMousey);
      expectRejected(_zip({'manifest.json': _manifest({})}), notMousey);
    });

    test('manifest của app khác', () {
      expectRejected(_zip({'manifest.json': _manifest({'app': 'other'}), 'mousey.db': _fakeDb()}), notMousey);
    });

    test('bản sao lưu từ phiên bản app mới hơn', () {
      expectRejected(
        _zip({'manifest.json': _manifest({'schemaVersion': DatabaseHelper.schemaVersion + 1}), 'mousey.db': _fakeDb()}),
        'Bản sao lưu được tạo từ phiên bản Mousey mới hơn. Bạn cập nhật app rồi thử lại nhé.',
      );
    });

    test('file database không phải SQLite', () {
      expectRejected(
        _zip({'manifest.json': _manifest({}), 'mousey.db': utf8.encode('not a database')}),
        'Bản sao lưu bị hỏng, không đọc được dữ liệu.',
      );
    });
  });

  test('cài đặt khôi phục đúng kiểu dữ liệu, giữ các khoá không có trong bản sao lưu', () async {
    SharedPreferences.setMockInitialValues({'device_only': 'keep', 'daily_reminder_hour': 8});
    final prefs = await SharedPreferences.getInstance();

    final encoded = BackupService.encodePreferences({
      'daily_reminder_enabled': false,
      'daily_reminder_hour': 21,
      'ratio': 0.5,
      'mousey_language': '日本語 (Japanese)',
      'tags': ['a', 'b'],
    });
    // Đi qua JSON như khi đọc từ file thật
    final roundTrip = jsonDecode(jsonEncode(encoded)) as Map<String, dynamic>;
    roundTrip['broken'] = 'not-a-map';
    await BackupService.applyPreferences(prefs, roundTrip);

    expect(prefs.getBool('daily_reminder_enabled'), false);
    expect(prefs.getInt('daily_reminder_hour'), 21);
    expect(prefs.getDouble('ratio'), 0.5);
    expect(prefs.getString('mousey_language'), '日本語 (Japanese)');
    expect(prefs.getStringList('tags'), ['a', 'b']);
    expect(prefs.getString('device_only'), 'keep');
    expect(prefs.containsKey('broken'), isFalse);
  });

  test('tên file sao lưu có ngày giờ', () {
    expect(BackupService.fileNameFor(DateTime(2026, 3, 4, 5, 6)), 'mousey_backup_20260304_0506.zip');
  });
}
