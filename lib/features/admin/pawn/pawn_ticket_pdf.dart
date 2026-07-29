import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sj_app/data/models/pawn_ticket.dart';

/// Printable PDF for a pawn / pledge ticket.
class PawnTicketPdf {
  static Future<Uint8List> build({required PawnTicket ticket}) async {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ');
    final dateFmt = DateFormat('dd MMM yyyy');
    final generated = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final doc = pw.Document(
      title: 'Pawn Ticket ${ticket.ticketNo}',
      author: 'Sammy Jewellers',
    );
    final items = ticket.effectiveItems;
    final dark = PdfColor.fromInt(0xFF4A3410);
    final mid = PdfColor.fromInt(0xFF8A6A1F);
    final line = PdfColor.fromInt(0xFFD6B65A);
    final soft = PdfColor.fromInt(0xFFFBF5E6);

    pw.Widget th(String text) => pw.Padding(
          padding: const pw.EdgeInsets.all(5),
          child: pw.Text(
            text,
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
          ),
        );
    pw.Widget td(String text) => pw.Padding(
          padding: const pw.EdgeInsets.all(5),
          child: pw.Text(text, style: const pw.TextStyle(fontSize: 8.5)),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        theme: pw.ThemeData(defaultTextStyle: const pw.TextStyle(fontSize: 9)),
        header: (context) => pw.Column(
          children: [
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: pw.BoxDecoration(
                color: soft,
                border: pw.Border.all(color: line, width: 0.8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'SJ | Sammy Jewellers',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: dark,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Pawn / Pledge Ticket',
                    style: pw.TextStyle(fontSize: 10, color: mid),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Ref: ${ticket.ticketNo.isEmpty ? ticket.id : ticket.ticketNo}',
                    style: pw.TextStyle(fontSize: 8, color: mid),
                  ),
                  pw.Text(
                    'Generated: $generated',
                    style: pw.TextStyle(fontSize: 8, color: mid),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey400, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Sammy Jewellers - Confidential',
                style: pw.TextStyle(fontSize: 8, color: mid),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: pw.TextStyle(
                  fontSize: 8,
                  color: mid,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        build: (_) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _infoBox(dark, mid, line, [
                  ('Ticket no', ticket.ticketNo),
                  ('Status', ticket.status),
                  ('Open date', dateFmt.format(ticket.openDate)),
                  (
                    'Next review',
                    ticket.nextReviewDate == null
                        ? '-'
                        : dateFmt.format(ticket.nextReviewDate!),
                  ),
                  ('Items', '${items.length}'),
                ]),
              ),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: _infoBox(dark, mid, line, [
                  ('Customer', ticket.customerName),
                  ('Mobile', ticket.mobileNumber),
                  ('Loan amount', currency.format(ticket.loanAmount)),
                  ('Interest', '${ticket.interestPercent}% / 30-day month'),
                  (
                    'Total weight',
                    '${ticket.totalWeightGrams.toStringAsFixed(2)} g',
                  ),
                ]),
              ),
            ],
          ),
          if (ticket.notes.trim().isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: line, width: 0.7),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Notes', style: pw.TextStyle(fontSize: 8, color: mid)),
                  pw.Text(
                    ticket.notes.trim(),
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: dark,
                    ),
                  ),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Text(
            'PLEDGED ITEMS',
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 11,
              color: dark,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: line, width: 0.6),
            columnWidths: {
              0: const pw.FlexColumnWidth(0.7),
              1: const pw.FlexColumnWidth(2.4),
              2: const pw.FlexColumnWidth(1.2),
              3: const pw.FlexColumnWidth(1.6),
              4: const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: soft),
                children: [
                  th('#'),
                  th('Item'),
                  th('Weight'),
                  th('Purity'),
                  th('Note'),
                ],
              ),
              for (var i = 0; i < items.length; i++)
                pw.TableRow(
                  children: [
                    td('${i + 1}'),
                    td(items[i].itemType),
                    td('${items[i].weightGrams.toStringAsFixed(2)} g'),
                    td(items[i].purity),
                    td(items[i].note.isEmpty ? '-' : items[i].note),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: line, width: 0.8),
            ),
            child: pw.Column(
              children: [
                for (final row in [
                  ('Loan amount', currency.format(ticket.loanAmount)),
                  ('Months so far', '${ticket.monthsAsOf()}'),
                  ('Interest due', currency.format(ticket.interestAsOf())),
                  ('Paid', currency.format(ticket.totalPaid)),
                  ('Balance now', currency.format(ticket.balanceAsOf())),
                ])
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 4),
                    child: pw.Row(
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            row.$1,
                            style: pw.TextStyle(fontSize: 8.5, color: mid),
                          ),
                        ),
                        pw.Text(
                          row.$2,
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: dark,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (ticket.payments.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'PAYMENTS',
              style: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 11,
                color: dark,
              ),
            ),
            pw.SizedBox(height: 6),
            for (final p in ticket.payments)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Text(
                  '${dateFmt.format(p.paidAt)}  ·  ${currency.format(p.amount)}'
                  '${p.note.isEmpty ? '' : '  ·  ${p.note}'}',
                ),
              ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _infoBox(
    PdfColor dark,
    PdfColor mid,
    PdfColor line,
    List<(String, String)> rows,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: line, width: 0.7),
        color: PdfColors.white,
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final item in rows) ...[
            pw.Text(item.$1, style: pw.TextStyle(fontSize: 8, color: mid)),
            pw.Text(
              item.$2.isEmpty ? '-' : item.$2,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: dark,
              ),
            ),
            pw.SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}
