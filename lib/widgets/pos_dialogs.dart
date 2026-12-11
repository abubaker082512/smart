import 'package:flutter/material.dart';
import 'package:sunmi_printer_plus/sunmi_printer_plus.dart';
import '../services/printer_service.dart';

Future<bool> promptManagerPin(
  BuildContext context, {
  required String expectedPin,
  String title = 'Manager PIN Required',
}) async {
  final controller = TextEditingController();
  String? error;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter 4-digit Manager PIN (default: 1234)'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'PIN',
                errorText: error,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) {
                if (controller.text.trim() == expectedPin) {
                  Navigator.of(ctx).pop(true);
                } else {
                  setState(() => error = 'Incorrect PIN');
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim() == expectedPin) {
                Navigator.of(ctx).pop(true);
              } else {
                setState(() => error = 'Incorrect PIN');
              }
            },
            child: const Text('Unlock'),
          ),
        ],
      ),
    ),
  );
  return result == true;
}

Future<void> handlePrintResult(
  BuildContext context,
  PrintResult result, {
  String title = '58mm Receipt Preview',
}) async {
  if (!context.mounted) return;
  if (result.printedToHardware) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Printed on Sunmi 58mm printer'),
        duration: Duration(seconds: 2),
      ),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 16)),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (result.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  result.errorMessage!,
                  style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
                ),
              ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: result.imageBytes != null
                    ? Colors.white
                    : Colors.grey.shade100,
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(6),
              ),
              child: result.imageBytes != null
                  ? Image.memory(result.imageBytes!, fit: BoxFit.contain)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: result.lines.map((line) {
                        final textAlign = switch (line.align) {
                          SunmiPrintAlign.CENTER => TextAlign.center,
                          SunmiPrintAlign.RIGHT => TextAlign.right,
                          _ => TextAlign.left,
                        };
                        return Text(
                          line.text,
                          textAlign: textAlign,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: line.fontSize >= 28 ? 14 : 11.5,
                            fontWeight:
                                line.bold ? FontWeight.bold : FontWeight.normal,
                          ),
                        );
                      }).toList(),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
