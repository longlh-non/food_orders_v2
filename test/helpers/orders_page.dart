// ignore: deprecated_member_use (material_ui migration: follow-up, needs owner approval for the new package)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_orders/restaurant/pages/orders_page.dart';

/// The number [n] on the app bar's bell, not the one in the red circle of the
/// waiting list (the same digits can be in both).
Finder bellCount(int n) =>
    find.descendant(of: find.byType(Badge), matching: find.text('$n'));

/// The number [text] in the red circle of the waiting list.
Finder waitingCount(String text) => find.descendant(
  of: find.byType(WaitingCountCircle),
  matching: find.text(text),
);

/// Below `kTwoColumnMinWidth` the orders waiting for payment confirmation
/// are on the second tab: opens it (Vietnamese texts).
Future<void> openWaitingTab(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(TabBar),
      matching: find.text('Chờ xác nhận thanh toán'),
    ),
  );
  await tester.pumpAndSettle();
}
