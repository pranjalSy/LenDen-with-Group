import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/db/db_providers.dart';
import '../../../core/security/security_providers.dart';
import '../data/backup_repository.dart';

/// Files in and out, behind an interface so tests can fake them.
abstract interface class BackupFiles {
  /// Writes [text] to a temporary file called [name] and opens Android's
  /// share sheet for it.
  Future<void> share(String name, String text, String mime);

  /// The same for binary files (PDF).
  Future<void> shareBytes(String name, List<int> bytes, String mime);

  /// Lets the user pick a CSV; returns its text, or null if they backed out.
  /// Throws [BackupFileError] when the file can't be used.
  Future<String?> pickCsv();
}

class BackupFileError implements Exception {
  const BackupFileError(this.message);
  final String message;
}

class DeviceBackupFiles implements BackupFiles {
  const DeviceBackupFiles();

  static const int maxBytes = 10 * 1024 * 1024;

  @override
  Future<void> share(String name, String text, String mime) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsString(text, flush: true);
    await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(file.path, mimeType: mime)], fileNameOverrides: <String>[name]));
  }

  @override
  Future<void> shareBytes(String name, List<int> bytes, String mime) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(file.path, mimeType: mime)], fileNameOverrides: <String>[name]));
  }

  @override
  Future<String?> pickCsv() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: <String>['csv']);
    if (f == null) return null;
    final size = await f.length();
    if (size != null && size > maxBytes) throw const BackupFileError('This file is bigger than 10 MB.');
    final bytes = await f.readAsBytes();
    if (bytes.length > maxBytes) throw const BackupFileError('This file is bigger than 10 MB.');
    return utf8.decode(bytes, allowMalformed: true);
  }
}

final backupFilesProvider = Provider<BackupFiles>((ref) => const DeviceBackupFiles());

final backupRepositoryProvider = Provider<BackupRepository>(
  (ref) => BackupRepository(ref.watch(databaseProvider), clock: ref.watch(clockProvider)),
);
