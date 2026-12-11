import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pinvault_plus/main.dart';

void main() {
  testWidgets('La pantalla de Pinterest se abre', (WidgetTester tester) async {
    await tester.pumpWidget(const PinvaultApp());
    await tester.pump();

    expect(find.text('Pinvault'), findsOneWidget);
    expect(find.text('Analizar enlace'), findsOneWidget);
    expect(find.byIcon(Icons.push_pin_rounded), findsWidgets);
  });
}
