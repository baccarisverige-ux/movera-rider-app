import 'package:movera_rider/features/history/application/invoice_download_io.dart'
    if (dart.library.js_interop) 'package:movera_rider/features/history/application/invoice_download_web.dart';

/// Saves an invoice PDF where the rider can keep it.
typedef InvoiceSaver = Future<void> Function(String number, List<int> bytes);

/// P1b (Fable rider ruling Q1): phones write `<number>.pdf` in the app's
/// temporary folder (older invoice files there are deleted first) and open
/// the share sheet; the web starts a browser download of the same name.
Future<void> saveInvoicePdf(String number, List<int> bytes) =>
    saveInvoiceFile(safeInvoiceName(number), bytes);

/// The file name: the invoice number with anything but letters, digits,
/// '-' and '_' replaced, then ".pdf".
String safeInvoiceName(String number) =>
    '${number.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.pdf';
