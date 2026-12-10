import 'package:flutter/services.dart';
import 'package:sunmi_printer_plus/sunmi_printer_plus.dart';
import '../models/pos_models.dart';
import '../utils/pkr_format.dart';

class PrintLine {
  final String text;
  final bool bold;
  final SunmiPrintAlign align;
  final int fontSize;

  const PrintLine(
    this.text, {
    this.bold = false,
    this.align = SunmiPrintAlign.LEFT,
    this.fontSize = 24,
  });
}

class PrintResult {
  final bool printedToHardware;
  final List<PrintLine> lines;
  final String? errorMessage;

  const PrintResult({
    required this.printedToHardware,
    required this.lines,
    this.errorMessage,
  });
}

class PrinterService {
  static const int lineWidth = 32;
  static const String divider = '--------------------------------';

  List<PrintLine> buildCustomerReceiptLines(
    OrderDetails order,
    AppSettings settings,
  ) {
    final lines = <PrintLine>[
      PrintLine(
        settings.shopName,
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 28,
      ),
    ];

    if (settings.shopAddress.trim().isNotEmpty) {
      for (final l in wrapLine(settings.shopAddress, width: lineWidth)) {
        lines.add(PrintLine(l, align: SunmiPrintAlign.CENTER, fontSize: 20));
      }
    }
    if (settings.shopPhone.trim().isNotEmpty) {
      lines.add(PrintLine(
        'Tel: ${settings.shopPhone}',
        align: SunmiPrintAlign.CENTER,
        fontSize: 20,
      ));
    }

    lines.add(const PrintLine(divider));
    lines.add(PrintLine(
      formatTwoColLine(
        'Order ${order.formattedOrderNo}',
        order.orderType.label.toUpperCase(),
      ),
      bold: true,
    ));
    lines.add(PrintLine(formatReceiptTime(order.createdAt), fontSize: 20));
    if (order.customerName != null && order.customerName!.isNotEmpty) {
      lines.add(PrintLine('Customer: ${order.customerName}', fontSize: 20));
    }
    if (order.status == OrderStatus.voided) {
      lines.add(const PrintLine(
        '*** VOIDED ORDER ***',
        bold: true,
        align: SunmiPrintAlign.CENTER,
      ));
    }
    lines.add(const PrintLine(divider));

    for (final item in order.items) {
      final qtyName = '${item.qty}x ${item.displayName}';
      final priceStr = formatPkr(item.lineTotalPkr, withPrefix: false);
      if (qtyName.length + priceStr.length + 1 <= lineWidth) {
        lines.add(PrintLine(formatTwoColLine(qtyName, priceStr)));
      } else {
        for (final wrapped in wrapLine(qtyName, width: lineWidth)) {
          lines.add(PrintLine(wrapped));
        }
        lines.add(PrintLine(
          formatTwoColLine('  @ ${item.unitPricePkr}', priceStr),
          fontSize: 22,
        ));
      }
    }

    lines.add(const PrintLine(divider));
    lines.add(PrintLine(
      formatTwoColLine('Subtotal', formatPkr(order.subtotalPkr)),
    ));
    if (order.discountPkr > 0) {
      lines.add(PrintLine(
        formatTwoColLine('Discount', '-${formatPkr(order.discountPkr)}'),
      ));
    }
    if (order.taxPkr > 0) {
      lines.add(PrintLine(
        formatTwoColLine('Tax', formatPkr(order.taxPkr)),
      ));
    }
    lines.add(PrintLine(
      formatTwoColLine('TOTAL', formatPkr(order.totalPkr)),
      bold: true,
      fontSize: 26,
    ));

    if (order.payments.isNotEmpty) {
      lines.add(const PrintLine(divider));
      for (final p in order.payments) {
        final label = p.digitalChannel != null
            ? '${p.method.label} (${p.digitalChannel!.label})'
            : p.method.label;
        lines.add(PrintLine(
          formatTwoColLine(label, formatPkr(p.amountPkr)),
          fontSize: 22,
        ));
      }
    }

    lines.add(const PrintLine(divider));
    if (settings.receiptFooter.trim().isNotEmpty) {
      for (final l in wrapLine(settings.receiptFooter, width: lineWidth)) {
        lines.add(PrintLine(l, align: SunmiPrintAlign.CENTER, fontSize: 20));
      }
    }
    return lines;
  }

  List<PrintLine> buildKitchenTicketLines(OrderDetails order) {
    final lines = <PrintLine>[
      const PrintLine(
        'KITCHEN ORDER (KOT)',
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 26,
      ),
      PrintLine(
        '${order.formattedOrderNo} - ${order.orderType.label.toUpperCase()}',
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 30,
      ),
      PrintLine(
        formatReceiptTime(order.createdAt),
        align: SunmiPrintAlign.CENTER,
        fontSize: 20,
      ),
      const PrintLine(divider),
    ];

    for (final item in order.items) {
      final text = '${item.qty}x ${item.displayName}';
      for (final wrapped in wrapLine(text, width: 26)) {
        lines.add(PrintLine(wrapped, bold: true, fontSize: 26));
      }
    }
    lines.add(const PrintLine(divider));
    return lines;
  }

  List<PrintLine> buildCreditPaymentReceiptLines({
    required Customer customer,
    required CreditLedgerEntry entry,
    required int previousBalancePkr,
    required AppSettings settings,
  }) {
    return [
      PrintLine(
        settings.shopName,
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 28,
      ),
      const PrintLine(
        'KHATA PAYMENT RECEIPT',
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 22,
      ),
      const PrintLine(divider),
      PrintLine('Customer: ${customer.name}', bold: true),
      if (customer.phone.isNotEmpty) PrintLine('Phone: ${customer.phone}'),
      PrintLine(formatReceiptTime(entry.createdAt), fontSize: 20),
      const PrintLine(divider),
      PrintLine(formatTwoColLine('Prev Balance', formatPkr(previousBalancePkr))),
      PrintLine(
        formatTwoColLine('Paid (${entry.note})', formatPkr(entry.amountPkr)),
        bold: true,
      ),
      const PrintLine(divider),
      PrintLine(
        formatTwoColLine('Remaining Bal', formatPkr(entry.balanceAfterPkr)),
        bold: true,
        fontSize: 26,
      ),
      const PrintLine(divider),
      const PrintLine('Thank you!', align: SunmiPrintAlign.CENTER),
    ];
  }

  List<PrintLine> buildZReportLines(
    DailySummary summary,
    AppSettings settings,
  ) {
    return [
      PrintLine(
        settings.shopName,
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 28,
      ),
      const PrintLine(
        'DAY-END Z-REPORT',
        bold: true,
        align: SunmiPrintAlign.CENTER,
        fontSize: 24,
      ),
      PrintLine(
        formatDateOnly(summary.date),
        align: SunmiPrintAlign.CENTER,
      ),
      const PrintLine(divider),
      PrintLine(
        formatTwoColLine('Completed Orders', '${summary.completedOrders}'),
      ),
      PrintLine(
        formatTwoColLine('Voided Orders', '${summary.voidedOrders}'),
      ),
      const PrintLine(divider),
      PrintLine(formatTwoColLine('Gross Sales', formatPkr(summary.grossSalesPkr))),
      PrintLine(formatTwoColLine('Discounts', '-${formatPkr(summary.totalDiscountPkr)}')),
      PrintLine(formatTwoColLine('Tax', formatPkr(summary.totalTaxPkr))),
      PrintLine(
        formatTwoColLine('NET SALES', formatPkr(summary.netSalesPkr)),
        bold: true,
        fontSize: 26,
      ),
      const PrintLine(divider),
      PrintLine(formatTwoColLine('Cash Sales', formatPkr(summary.cashSalesPkr))),
      PrintLine(formatTwoColLine('Digital Sales', formatPkr(summary.digitalSalesPkr))),
      PrintLine(formatTwoColLine('Credit Issued', formatPkr(summary.creditIssuedPkr))),
      const PrintLine(divider),
      PrintLine(formatTwoColLine(
        'Khata Coll (Cash)',
        formatPkr(summary.creditCollectedCashPkr),
      )),
      PrintLine(formatTwoColLine(
        'Khata Coll (Dig)',
        formatPkr(summary.creditCollectedDigitalPkr),
      )),
      if (summary.ownerCashInPkr > 0)
        PrintLine(formatTwoColLine(
          'Owner Extra Cash',
          '+${formatPkr(summary.ownerCashInPkr)}',
        )),
      if (summary.expensesPkr > 0)
        PrintLine(formatTwoColLine(
          'Expenses',
          '-${formatPkr(summary.expensesPkr)}',
        )),
      if (summary.cashoutsPkr > 0)
        PrintLine(formatTwoColLine(
          'Cashouts',
          '-${formatPkr(summary.cashoutsPkr)}',
        )),
      if (summary.staffPayoutsPkr > 0)
        PrintLine(formatTwoColLine(
          'Staff Payouts',
          '-${formatPkr(summary.staffPayoutsPkr)}',
        )),
      const PrintLine(divider),
      PrintLine(
        formatTwoColLine(
          'NET CASH DRAWER',
          formatPkr(summary.expectedCashInDrawerPkr),
        ),
        bold: true,
      ),
      const PrintLine(divider),
    ];
  }

  Future<PrintResult> printLines(List<PrintLine> lines) async {
    try {
      for (final line in lines) {
        await SunmiPrinter.printText(
          line.text,
          style: SunmiTextStyle(
            fontSize: line.fontSize,
            align: line.align,
            bold: line.bold,
          ),
        );
      }
      await SunmiPrinter.lineWrap(3);
      return PrintResult(printedToHardware: true, lines: lines);
    } on MissingPluginException {
      return PrintResult(
        printedToHardware: false,
        lines: lines,
        errorMessage: 'Sunmi printer service not detected (preview mode).',
      );
    } catch (e) {
      return PrintResult(
        printedToHardware: false,
        lines: lines,
        errorMessage: 'Printer unavailable: $e',
      );
    }
  }
}
