import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

enum ExportOutcome {
  /// Paylaşım penceresi açıldı ve kullanıcı bir yer seçti (ya da platform
  /// sonucu bildirmiyor).
  shared,

  /// Kullanıcı paylaşım penceresini kapattı.
  dismissed,

  /// Paylaşım yapılamadı; içerik panoya kopyalandı.
  copiedToClipboard,
}

/// Dışa aktarılan dosyayı kullanıcıya verir.
abstract class ExportService {
  Future<ExportOutcome> export({
    required String fileName,
    required String mimeType,
    required String content,
  });
}

/// Sistem paylaşım penceresi: kullanıcı dosyayı "Dosyalar"a kaydedebilir,
/// e-postayla ya da Drive ile gönderebilir. Paylaşım desteklenmiyorsa
/// (ör. masaüstü test ortamı) içerik panoya kopyalanır.
class ShareExportService implements ExportService {
  @override
  Future<ExportOutcome> export({
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    try {
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(utf8.encode(content), mimeType: mimeType)],
          fileNameOverrides: [fileName],
          subject: fileName,
        ),
      );
      return result.status == ShareResultStatus.dismissed
          ? ExportOutcome.dismissed
          : ExportOutcome.shared;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: content));
      return ExportOutcome.copiedToClipboard;
    }
  }
}

final exportServiceProvider = Provider<ExportService>(
  (ref) => ShareExportService(),
);
