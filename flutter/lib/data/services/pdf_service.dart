import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sammy_jewellers/data/models/accounting_models.dart';
import 'package:sammy_jewellers/data/models/cart_item.dart';
import 'package:sammy_jewellers/data/models/store_order_model.dart';
import 'package:sammy_jewellers/features/admin/accounting/utils/accounting_history_filter.dart';

class _ReportTheme {
  static final dark = PdfColor.fromInt(0xFF4A3410);
  static final mid = PdfColor.fromInt(0xFF8A6A1F);
  static final line = PdfColor.fromInt(0xFFD6B65A);
  static final soft = PdfColor.fromInt(0xFFFBF5E6);
}

/// Generates the printable PDF report for filtered accounting history,
/// used by the accounting history screen's print actions.
class AccountingHistoryReportPdf {
  static Future<Uint8List> build({
    required List<FilteredAccountingDay> days,
    required AccountingHistoryFilters filters,
  }) async {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ');
    final dayFmt = DateFormat('dd MMM yyyy');
    final closedFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final generated = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());
    final totals = AccountingHistoryFilter.totals(days);

    final doc = pw.Document(
      title: 'Accounting History Report',
      author: 'Sammy Jewellers',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        theme: pw.ThemeData(
          defaultTextStyle: const pw.TextStyle(fontSize: 9),
        ),
        header: (context) => _simpleHeader(
          generated: generated,
          filters: filters,
          isFirstPage: context.pageNumber == 1,
        ),
        footer: (context) => _richFooter(context),
        build: (context) => [
          _summaryBox(totals, currency),
          pw.SizedBox(height: 14),
          ...days.expand((f) => _daySection(f, currency, dayFmt, closedFmt)),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _simpleHeader({
    required String generated,
    required AccountingHistoryFilters filters,
    required bool isFirstPage,
  }) {
    return pw.Column(
      children: [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: pw.BoxDecoration(
            color: _ReportTheme.soft,
            border: pw.Border.all(color: _ReportTheme.line, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'SJ | Sammy Jewellers',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: _ReportTheme.dark,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Accounting History Report',
                style: pw.TextStyle(fontSize: 10, color: _ReportTheme.mid),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Generated: $generated',
                style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
              ),
              pw.Text(
                'Filters: ${filters.describeFilters()}',
                style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: isFirstPage ? 8 : 10),
      ],
    );
  }

  static pw.Widget _richFooter(pw.Context context) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400, width: 0.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Sammy Jewellers - Confidential',
            style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryBox(ReportTotals t, NumberFormat currency) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _ReportTheme.line, width: 0.8),
        color: PdfColors.white,
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'REPORT SUMMARY',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: _ReportTheme.dark),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              _summaryCell('Days', '${t.days}'),
              _summaryCell('Opening (sum)', currency.format(t.opening)),
              _summaryCell('Sales (filtered)', currency.format(t.sales)),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              _summaryCell('Expenses (filtered)', currency.format(t.expenses)),
              _summaryCell('Expected (sum)', currency.format(t.expectedClosing)),
              _summaryCell('Actual (sum)', currency.format(t.actualClosing)),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              _summaryCell('Actual vs Expected', currency.format(t.actualVsExpectedDifference)),
              pw.Spacer(flex: 2),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryCell(String label, String value) {
    return pw.Expanded(
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 7.5, color: _ReportTheme.mid)),
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ReportTheme.dark),
            ),
          ],
        ),
      ),
    );
  }

  static List<pw.Widget> _daySection(
    FilteredAccountingDay f,
    NumberFormat currency,
    DateFormat dayFmt,
    DateFormat closedFmt,
  ) {
    final day = f.day;
    final dayLabel = dayFmt.format(AccountingModels.parseDayKey(day.businessDate));
    final varianceLabel = day.variance.abs() < 0.01
        ? 'Tally OK'
        : day.variance > 0
            ? 'Excess ${currency.format(day.variance)}'
            : 'Short ${currency.format(day.variance.abs())}';

    return [
      pw.SizedBox(height: 6),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: pw.BoxDecoration(
          color: _ReportTheme.soft,
          border: pw.Border.all(color: _ReportTheme.line, width: 0.8),
        ),
        child: pw.Text(
          'DAY: $dayLabel  |  Version v${day.closeVersion}  |  Closed ${closedFmt.format(day.closedAt)}',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: _ReportTheme.dark),
        ),
      ),
      pw.Table(
        border: pw.TableBorder.all(color: _ReportTheme.line, width: 0.5),
        columnWidths: {
          0: const pw.FlexColumnWidth(2),
          1: const pw.FlexColumnWidth(2),
          2: const pw.FlexColumnWidth(2),
          3: const pw.FlexColumnWidth(2),
        },
        children: [
          _tableHeaderRow(['Opening', 'Sales', 'Expenses', 'Expected']),
          _tableDataRow([
            currency.format(day.openingBalance),
            currency.format(day.totalSales),
            currency.format(day.totalExpenses),
            currency.format(day.expectedClosing),
          ]),
          _tableHeaderRow(['Actual counter', 'Variance', '', '']),
          _tableDataRow([currency.format(day.actualCounterBalance), varianceLabel, '', '']),
        ],
      ),
      pw.SizedBox(height: 8),
      _sectionTitle('SALES (${f.sales.length})'),
      pw.SizedBox(height: 4),
      if (f.sales.isEmpty)
        pw.Text('(none matching filters)', style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid))
      else
        pw.Table(
          border: pw.TableBorder.all(color: _ReportTheme.line, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(2.5),
            1: const pw.FlexColumnWidth(2.5),
            2: const pw.FlexColumnWidth(1),
            3: const pw.FlexColumnWidth(1.5),
          },
          children: [
            _tableHeaderRow(['Customer', 'Product', 'Weight (g)', 'Amount']),
            ...f.sales.map(
              (s) => _tableDataRow([
                s.customerName,
                s.productName,
                s.weightGrams.toStringAsFixed(2),
                currency.format(s.amount),
              ]),
            ),
            _tableSubtotalRow(['Subtotal', '', '', currency.format(f.filteredSalesTotal)]),
          ],
        ),
      pw.SizedBox(height: 8),
      _sectionTitle('EXPENSES (${f.expenses.length})'),
      pw.SizedBox(height: 4),
      if (f.expenses.isEmpty)
        pw.Text('(none matching filters)', style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid))
      else
        pw.Table(
          border: pw.TableBorder.all(color: _ReportTheme.line, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(4),
            1: const pw.FlexColumnWidth(1.5),
          },
          children: [
            _tableHeaderRow(['Description', 'Amount']),
            ...f.expenses.map((e) => _tableDataRow([e.description, currency.format(e.amount)])),
            _tableSubtotalRow(['Subtotal', currency.format(f.filteredExpensesTotal)]),
          ],
        ),
      pw.SizedBox(height: 12),
      pw.Divider(color: _ReportTheme.line, thickness: 0.6),
    ];
  }

  static pw.Widget _sectionTitle(String text) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.only(bottom: 2),
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _ReportTheme.line, width: 0.6)),
      ),
      child: pw.Text(text, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: _ReportTheme.dark)),
    );
  }

  static pw.TableRow _tableHeaderRow(List<String> cells) {
    return pw.TableRow(
      decoration: pw.BoxDecoration(color: _ReportTheme.soft),
      children: cells
          .map(
            (c) => pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(
                c,
                style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _ReportTheme.dark),
              ),
            ),
          )
          .toList(),
    );
  }

  static pw.TableRow _tableDataRow(List<String> cells) {
    return pw.TableRow(
      children: cells
          .map(
            (c) => pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(c, style: pw.TextStyle(fontSize: 8, color: _ReportTheme.dark)),
            ),
          )
          .toList(),
    );
  }

  static pw.TableRow _tableSubtotalRow(List<String> cells) {
    return pw.TableRow(
      decoration: pw.BoxDecoration(color: _ReportTheme.soft),
      children: cells
          .map(
            (c) => pw.Padding(
              padding: const pw.EdgeInsets.all(5),
              child: pw.Text(
                c,
                style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _ReportTheme.dark),
              ),
            ),
          )
          .toList(),
    );
  }
}

class OrderReceiptPdf {
  static Future<Uint8List> build({required OrderModel order}) async {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final generated = dateFmt.format(DateTime.now());
    final doc = pw.Document(title: 'Online Order ${order.id}', author: 'Sammy Jewellers');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        theme: pw.ThemeData(defaultTextStyle: const pw.TextStyle(fontSize: 9)),
        header: (context) => _receiptHeader(
          title: 'Online Order Receipt',
          subtitle: order.id,
          generated: generated,
        ),
        footer: (context) => AccountingHistoryReportPdf._richFooter(context),
        build: (_) => [
          _twoColInfo([
            ('Order ID', order.id),
            ('Placed at', dateFmt.format(order.placedAt)),
            ('Status', order.status),
            ('Payment', order.paymentMethodLabel),
            ('Payment status', order.paymentStatusLabel),
          ], [
            ('Customer', order.customerName.isEmpty ? order.username : order.customerName),
            ('Username', order.username),
            ('Mobile', order.mobileNumber),
            ('City', order.city),
            ('Pincode', order.pincode),
          ]),
          pw.SizedBox(height: 10),
          _fullWidthInfo('Delivery address', order.deliveryAddress.isEmpty ? '-' : order.deliveryAddress),
          pw.SizedBox(height: 12),
          _orderItemsCalcBlocks(order.items, currency),
          pw.SizedBox(height: 12),
          _summaryBoxSimple([
            ('Order total', currency.format(order.actualAmount)),
            if (order.actualAmount - order.paidAmount > 0.009)
              ('Discount', currency.format(order.actualAmount - order.paidAmount)),
            (
              order.paymentStatus == 'paid' ? 'Advance / amount paid' : 'Balance due',
              currency.format(order.paidAmount),
            ),
          ]),
        ],
      ),
    );
    return doc.save();
  }
}

class StoreOrderReceiptPdf {
  static Future<Uint8List> build({required StoreOrderModel order}) async {
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs ');
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    final generated = dateFmt.format(DateTime.now());
    final doc = pw.Document(title: 'Store Order ${order.id}', author: 'Sammy Jewellers');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 28),
        theme: pw.ThemeData(defaultTextStyle: const pw.TextStyle(fontSize: 9)),
        header: (context) => _receiptHeader(
          title: 'Store Order Receipt',
          subtitle: order.id,
          generated: generated,
        ),
        footer: (context) => AccountingHistoryReportPdf._richFooter(context),
        build: (_) => [
          _twoColInfo([
            ('Order ID', order.id),
            ('Created at', dateFmt.format(order.createdAt)),
            ('Status', StoreOrderStatus.label(order.status)),
            ('Advance', currency.format(order.advanceReceived)),
            ('Balance', currency.format(order.balanceAmount)),
          ], [
            ('Customer', order.customerName),
            ('Mobile', order.mobileNumber),
            ('Items', '${order.items.length}'),
            ('Total weight', '${order.totalWeightGrams.toStringAsFixed(2)} g'),
            ('Email to shop', order.emailNotified ? 'Sent' : 'Not sent / failed'),
          ]),
          if (order.notes.trim().isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _fullWidthInfo('Notes', order.notes.trim()),
          ],
          pw.SizedBox(height: 12),
          _storeOrderItemsCalcBlocks(order.items, currency),
          pw.SizedBox(height: 12),
          _summaryBoxSimple([
            ('Order total', currency.format(order.totalAmount)),
            ('Advance received', currency.format(order.advanceReceived)),
            if (order.status == StoreOrderStatus.delivered) ...[
              ('Actual paid at close', currency.format(order.actualPaid)),
              if (order.discount > 0) ('Discount', currency.format(order.discount)),
              if (order.paymentMode.isNotEmpty) ('Payment mode', order.paymentMode),
              ('Balance', currency.format(order.balanceAmount)),
            ] else
              ('Balance to pay', currency.format(order.balanceAmount)),
          ]),
        ],
      ),
    );
    return doc.save();
  }
}

pw.Widget _receiptHeader({
  required String title,
  required String subtitle,
  required String generated,
}) {
  return pw.Column(
    children: [
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: pw.BoxDecoration(
          color: _ReportTheme.soft,
          border: pw.Border.all(color: _ReportTheme.line, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'SJ | Sammy Jewellers',
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: _ReportTheme.dark,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 10, color: _ReportTheme.mid),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Ref: $subtitle',
              style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
            ),
            pw.Text(
              'Generated: $generated',
              style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 10),
    ],
  );
}

pw.Widget _twoColInfo(List<(String, String)> left, List<(String, String)> right) {
  pw.Widget buildCol(List<(String, String)> items) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _ReportTheme.line, width: 0.7),
          color: PdfColors.white,
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (final item in items) ...[
              pw.Text(
                item.$1,
                style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
              ),
              pw.Text(
                item.$2.isEmpty ? '-' : item.$2,
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _ReportTheme.dark,
                ),
              ),
              pw.SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }

  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      buildCol(left),
      pw.SizedBox(width: 10),
      buildCol(right),
    ],
  );
}

pw.Widget _fullWidthInfo(String label, String value) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _ReportTheme.line, width: 0.7),
      color: PdfColors.white,
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid)),
        pw.SizedBox(height: 3),
        pw.Text(
          value.isEmpty ? '-' : value,
          style: pw.TextStyle(fontSize: 9.5, color: _ReportTheme.dark),
        ),
      ],
    ),
  );
}

pw.Widget _summaryBoxSimple(List<(String, String)> rows) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _ReportTheme.line, width: 0.8),
      color: PdfColors.white,
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'SUMMARY',
          style: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 11,
            color: _ReportTheme.dark,
          ),
        ),
        pw.SizedBox(height: 8),
        for (final row in rows)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    row.$1,
                    style: pw.TextStyle(fontSize: 8.5, color: _ReportTheme.mid),
                  ),
                ),
                pw.Text(
                  row.$2,
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: _ReportTheme.dark,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

pw.Widget _orderItemsCalcBlocks(List<OrderItem> items, NumberFormat currency) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) pw.SizedBox(height: 10),
        _itemCalcBox(
          title: items[i].productCode.isNotEmpty
              ? '${items[i].productCode} — ${items[i].description}'
              : items[i].description,
          subtitle: [
            if (items[i].metal.isNotEmpty) items[i].metal,
            if (items[i].purity.isNotEmpty) items[i].purity,
            if (items[i].quantity > 1) 'Qty ${items[i].quantity}',
          ].where((e) => e.trim().isNotEmpty).join(' · '),
          rows: _onlineItemCalcRows(items[i], currency),
        ),
      ],
    ],
  );
}

List<(String, String)> _onlineItemCalcRows(OrderItem item, NumberFormat currency) {
  final qty = item.quantity < 1 ? 1 : item.quantity;
  final actualW = item.weightGrams;
  final wasteW = item.wastageWeightGrams;
  final totalW = item.totalWeightGrams;
  final rate = item.effectiveRatePerGram;
  final gold = item.goldPrice;
  final making = item.makingCharges;
  final unitTotal = gold + making;
  final lineTotal = item.lineActualAmount > 0 ? item.lineActualAmount : unitTotal * qty;

  return [
    ('Actual weight', '${actualW.toStringAsFixed(3)} g'),
    (
      'Wastage weight (${item.wastagePercent.toStringAsFixed(2)}% of actual)',
      '${wasteW.toStringAsFixed(3)} g',
    ),
    ('Total weight (actual + wastage)', '${totalW.toStringAsFixed(3)} g'),
    (item.rateLabel, '${currency.format(rate)} / g'),
    ('Gold price (total weight × rate)', currency.format(gold)),
    ('Making charge', currency.format(making)),
    ('Item price (gold + making)', currency.format(unitTotal)),
    if (qty > 1) ('Quantity', '$qty'),
    if (qty > 1) ('Line total', currency.format(lineTotal)),
    if (item.discountPercent > 0) ...[
      ('Discount ${item.discountPercent.toStringAsFixed(1)}%', currency.format(item.lineActualAmount - item.linePaidAmount)),
      ('Net line total', currency.format(item.linePaidAmount)),
    ],
  ];
}

pw.Widget _storeOrderItemsCalcBlocks(List<StoreOrderItem> items, NumberFormat currency) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) pw.SizedBox(height: 10),
        _itemCalcBox(
          title: items[i].itemName,
          subtitle: items[i].isGold
              ? '${items[i].metal} ${items[i].purityLabel}'
              : items[i].metal,
          rows: _storeItemCalcRows(items[i], currency),
        ),
      ],
    ],
  );
}

List<(String, String)> _storeItemCalcRows(StoreOrderItem item, NumberFormat currency) {
  return [
    ('Actual weight', '${item.weightGrams.toStringAsFixed(3)} g'),
    (
      'Wastage weight (${item.wastagePercent.toStringAsFixed(2)}% of actual)',
      '${item.wastageWeightGrams.toStringAsFixed(3)} g',
    ),
    ('Total weight (actual + wastage)', '${item.billedWeightGrams.toStringAsFixed(3)} g'),
    (item.rateLabel, '${currency.format(item.ratePerGram)} / g'),
    ('Gold price (total weight × rate)', currency.format(item.goldPrice)),
    ('Making charge', currency.format(item.makingCharge)),
    ('Total price (gold + making)', currency.format(item.lineTotal)),
  ];
}

pw.Widget _itemCalcBox({
  required String title,
  required String subtitle,
  required List<(String, String)> rows,
}) {
  return pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _ReportTheme.line, width: 0.8),
      color: PdfColors.white,
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 10,
            color: _ReportTheme.dark,
          ),
        ),
        if (subtitle.trim().isNotEmpty) ...[
          pw.SizedBox(height: 2),
          pw.Text(
            subtitle,
            style: pw.TextStyle(fontSize: 8, color: _ReportTheme.mid),
          ),
        ],
        pw.SizedBox(height: 8),
        for (final row in rows)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    row.$1,
                    style: pw.TextStyle(fontSize: 8.5, color: _ReportTheme.mid),
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    row.$2,
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _ReportTheme.dark,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
