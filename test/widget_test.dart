import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sunmi_pos/features/pos/pos_screen.dart';
import 'package:sunmi_pos/models/pos_models.dart';
import 'package:sunmi_pos/providers/pos_providers.dart';

void main() {
  testWidgets('POS counter screen displays categories, items, and cart bar',
      (WidgetTester tester) async {
    final now = DateTime(2026, 11, 17);
    final categories = [
      Category(id: 'c1', name: 'Burgers', sortOrder: 1, updatedAt: now),
    ];
    final items = [
      MenuItem(
        id: 'm1',
        categoryId: 'c1',
        name: 'Zinger Burger',
        basePricePkr: 450,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith((ref) async => const AppSettings()),
          categoriesProvider.overrideWith((ref) async => categories),
          menuItemsProvider.overrideWith((ref) async => items),
        ],
        child: const MaterialApp(home: Scaffold(body: PosScreen())),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Burgers'), findsOneWidget);
    expect(find.text('Zinger Burger'), findsOneWidget);
    expect(find.text('Rs. 450'), findsOneWidget);

    await tester.tap(find.text('Zinger Burger'));
    await tester.pumpAndSettle();

    expect(find.text('Checkout'), findsOneWidget);
    expect(find.text('1 items  •  Tap to edit'), findsOneWidget);
  });
}
