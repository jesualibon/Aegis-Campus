import 'package:flutter_test/flutter_test.dart';
import 'package:aegis_campus_mobile/main.dart';

void main() {
  testWidgets('Selección inicial de idioma y navegación a pantalla de reporte',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AegisCampusApp());

    expect(find.text('Español'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text("Maaya T'aan"), findsOneWidget);

    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();

    expect(find.text('Reportar una emergencia'), findsOneWidget);
    expect(find.text('Aegis Campus • UVM Mérida'), findsOneWidget);
    expect(find.text('Enviar reporte'), findsOneWidget);
  });
}
