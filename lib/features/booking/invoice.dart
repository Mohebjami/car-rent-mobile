import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/api.dart';
import '../../core/app_colors.dart';
import '../../core/brand.dart';
import '../fleet/domain.dart';

const _accent = PdfColor.fromInt(AppArgb.mainColor);
const _ink = PdfColor.fromInt(AppArgb.textColor);
const _muted = PdfColor.fromInt(AppArgb.mutedColor);
const _paper = PdfColor.fromInt(AppArgb.panelColor);

String _title(String value) => value
    .replaceAll('_', ' ')
    .split(' ')
    .map(
      (word) => word.isEmpty ? word : word[0].toUpperCase() + word.substring(1),
    )
    .join(' ');

String _date(DateTime value) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${value.day.toString().padLeft(2, '0')} '
      '${months[value.month - 1]} ${value.year}';
}

pw.TextDirection _direction(String value) =>
    RegExp(r'[\u0600-\u06ff]').hasMatch(value)
    ? pw.TextDirection.rtl
    : pw.TextDirection.ltr;

Future<Uint8List> invoiceBytes(Json b, List<Json> transactions) async {
  final pdf = pw.Document(
    author: appName,
    title: "$appName · Invoice #${b['id']}",
  );
  final logo = pw.MemoryImage(
    (await rootBundle.load(appLogo)).buffer.asUint8List(),
  );
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn.ttf'));
  final car = b['vehicle'] as Json;
  final q = b['quote'] as Json;
  final extras = (q['extras'] as Map?) ?? const {};
  final extension = (b['extension_due'] as num?) ?? 0;
  final total = ((q['total'] as num?) ?? 0) + extension;
  final netPaid = transactions.fold<num>(
    0,
    (sum, tx) => sum + ((tx['amount'] as num?) ?? 0),
  );
  String amount(num cents) => 'AFN ${(cents / 100).toStringAsFixed(2)}';

  final itemRows = <pw.TableRow>[];
  void item(String label, num cents) => itemRows.add(
    pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          child: pw.Text(
            label,
            textDirection: _direction(label),
            style: const pw.TextStyle(fontSize: 10, color: _ink),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          child: pw.Text(
            amount(cents),
            textAlign: pw.TextAlign.right,
            style: const pw.TextStyle(fontSize: 10, color: _ink),
          ),
        ),
      ],
    ),
  );

  item('Rental · ${q['days']} days', (q['rental'] as num?) ?? 0);
  for (final extra in extras.entries) {
    item(
      extra.key == 'delivery' && q['delivery'] != null
          ? "Delivery · ${q['delivery']['km']} km × 20 AFN"
          : _title(extra.key.toString()),
      (extra.value as num?) ?? 0,
    );
  }
  if (((q['discount'] as num?) ?? 0) > 0) {
    final code = (q['code'] as String?) ?? '';
    item(
      code.isEmpty ? 'Discount' : 'Discount · $code',
      -((q['discount'] as num?) ?? 0),
    );
  }
  item('Refundable deposit', (q['deposit'] as num?) ?? 0);
  if (extension > 0) item('Extension · cash', extension);

  pw.Widget detail(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 58,
          child: pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 9, color: _muted),
          ),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            textDirection: _direction(value),
            style: const pw.TextStyle(fontSize: 10, color: _ink),
          ),
        ),
      ],
    ),
  );

  pw.Widget card(String title, List<pw.Widget> children) => pw.Container(
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      color: _paper,
      borderRadius: pw.BorderRadius.circular(8),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title.toUpperCase(),
          style: const pw.TextStyle(
            fontSize: 8,
            color: _muted,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        pw.SizedBox(height: 8),
        ...children,
      ],
    ),
  );

  pw.Widget pill(String label, String value) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: pw.BoxDecoration(
      color: PdfColor.fromInt(AppArgb.backgroundColor),
      border: pw.Border.all(
        color: PdfColor.fromInt(AppArgb.lineColor),
        width: .5,
      ),
      borderRadius: pw.BorderRadius.circular(20),
    ),
    child: pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(
          '$label  ',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
        pw.Text(
          _title(value),
          style: const pw.TextStyle(
            fontSize: 9,
            color: _ink,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    ),
  );

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(34),
      theme: pw.ThemeData.withFont(base: font, bold: font),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '$appName · Thank you for choosing us',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
            pw.Text(
              'Page ${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ],
        ),
      ),
      build: (context) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Image(logo, width: 48, height: 48),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    appName,
                    style: const pw.TextStyle(
                      fontSize: 20,
                      color: _accent,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Premium car rentals',
                    style: const pw.TextStyle(fontSize: 9, color: _muted),
                  ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'INVOICE',
                  style: const pw.TextStyle(
                    fontSize: 15,
                    color: _ink,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 2.5,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  '#${b['id']}',
                  style: const pw.TextStyle(
                    fontSize: 11,
                    color: _accent,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Issued ${_date(DateTime.now())}',
                  style: const pw.TextStyle(fontSize: 8, color: _muted),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Container(
          height: 3,
          decoration: const pw.BoxDecoration(color: _accent),
        ),
        pw.SizedBox(height: 16),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 2,
              child: card('Billed to', [
                detail('Customer', (b['customer'] ?? '').toString()),
                detail('Status', (b['status'] ?? '').toString()),
                detail('Payment', (b['payment'] ?? '').toString()),
              ]),
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              flex: 3,
              child: card('Rental details', [
                detail(
                  'Vehicle',
                  '${car.title}${car['year'] != null ? ' · ${car['year']}' : ''}',
                ),
                detail('Pickup', (b['pickup'] ?? '').toString()),
                detail('Return', (b['dropoff'] ?? '').toString()),
                detail('Start', (b['start'] ?? '').toString()),
                detail('End', (b['end'] ?? '').toString()),
              ]),
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Text(
          'CHARGES',
          style: const pw.TextStyle(
            fontSize: 8,
            color: _muted,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(1.2),
          },
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(
              color: PdfColor.fromInt(AppArgb.lineColor),
              width: .4,
            ),
          ),
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _accent),
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 8,
                  ),
                  child: pw.Text(
                    'Description',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColor.fromInt(AppArgb.onMainColor),
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 8,
                  ),
                  child: pw.Text(
                    'Amount',
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColor.fromInt(AppArgb.onMainColor),
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            ...itemRows,
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _paper),
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 8,
                  ),
                  child: pw.Text(
                    'Booking total including deposit',
                    style: const pw.TextStyle(
                      fontSize: 11,
                      color: _ink,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 8,
                  ),
                  child: pw.Text(
                    amount(total),
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(
                      fontSize: 11,
                      color: _accent,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            pill('Method', (b['method'] ?? '').toString()),
            pill('Deposit', (b['deposit_status'] ?? '').toString()),
            pill('Net paid', amount(netPaid)),
          ],
        ),
        if (transactions.isNotEmpty) ...[
          pw.SizedBox(height: 18),
          pw.Text(
            'TRANSACTIONS',
            style: const pw.TextStyle(
              fontSize: 8,
              color: _muted,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(.7),
              1: pw.FlexColumnWidth(2),
              2: pw.FlexColumnWidth(1),
              3: pw.FlexColumnWidth(1.3),
            },
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(
                color: PdfColor.fromInt(AppArgb.lineColor),
                width: .4,
              ),
            ),
            children: [
              for (final tx in transactions)
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 5),
                      child: pw.Text(
                        '#${tx['id']}',
                        style: const pw.TextStyle(fontSize: 9, color: _muted),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 5),
                      child: pw.Text(
                        _title((tx['kind'] ?? '').toString()),
                        style: const pw.TextStyle(fontSize: 9, color: _ink),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 5),
                      child: pw.Text(
                        (tx['method'] ?? '').toString(),
                        style: const pw.TextStyle(fontSize: 9, color: _ink),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 5),
                      child: pw.Text(
                        amount((tx['amount'] as num?) ?? 0),
                        textAlign: pw.TextAlign.right,
                        style: const pw.TextStyle(fontSize: 9, color: _ink),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        pw.SizedBox(height: 18),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(
              color: PdfColor.fromInt(AppArgb.lineColor),
              width: .5,
            ),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Text(
            'This invoice reflects the rental charges and transactions recorded '
            'for your booking. Keep it for your records. Questions? Contact '
            '$appName support from the app.',
            style: const pw.TextStyle(
              fontSize: 8,
              color: _muted,
              lineSpacing: 2,
            ),
          ),
        ),
      ],
    ),
  );
  return pdf.save();
}

Future<void> invoice(Json b, List<Json> transactions) async {
  await Printing.sharePdf(
    bytes: await invoiceBytes(b, transactions),
    filename: "$appName - ${b['id']}.pdf",
  );
}
