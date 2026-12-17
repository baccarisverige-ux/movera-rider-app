import 'dart:io';

import 'package:movera_rider/core/logging/app_log.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Phones: one folder of invoice files in the temporary folder; older files
/// are deleted before the new one is written, then the share sheet opens.
Future<void> saveInvoiceFile(String fileName, List<int> bytes) async {
  final file = await writeInvoiceFile(
    await getTemporaryDirectory(),
    fileName,
    bytes,
  );
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf', name: fileName)],
    ),
  );
}

/// Writes [bytes] as `invoices/<fileName>` under [temp] (overwriting it)
/// after deleting the older invoice PDFs there.
Future<File> writeInvoiceFile(
  Directory temp,
  String fileName,
  List<int> bytes,
) async {
  final folder = Directory('${temp.path}/invoices');
  if (folder.existsSync()) {
    for (final old in folder.listSync()) {
      if (old is File && old.path.endsWith('.pdf')) {
        try {
          old.deleteSync();
        } catch (error) {
          // A file still open elsewhere stays; the new one is written anyway.
          AppLog.warning('invoice.old_file.kept', extra: {'error': '$error'});
        }
      }
    }
  } else {
    folder.createSync(recursive: true);
  }
  final file = File('${folder.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}
