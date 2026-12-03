import 'package:flutter_test/flutter_test.dart';
import 'package:aegis_campus_mobile/main.dart';

void main() {
  testWidgets(
      'Selección inicial de idioma, selector de rol, bloque de reporte inteligente y modalidad anónima',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AegisCampusApp());

    expect(find.text('Español'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text("Maaya T'aan"), findsOneWidget);

    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();

    // Identidad y pestañas institucionales actualizadas
    expect(find.text('Aegis Campus • UVM Mérida'), findsOneWidget);
    expect(find.text('Reportar Incidente'), findsNWidgets(2));
    expect(find.text('Orientación Rápida'), findsOneWidget);

    // Selector de rol
    expect(find.text('Estudiante'), findsOneWidget);
    expect(find.text('Docente'), findsOneWidget);
    expect(find.text('Administrativo'), findsOneWidget);
    await tester.tap(find.text('Docente'));
    await tester.pumpAndSettle();

    // Bloque de Reporte Inteligente asistido por IA + foto opcional
    expect(
      find.text('Describir con voz, texto o foto para autocompletar'),
      findsOneWidget,
    );
    expect(find.text('Adjuntar foto (opcional)'), findsOneWidget);
    expect(find.text('Autocompletar con IA'), findsOneWidget);

    // Modalidad anónima oculta el teléfono de contacto
    expect(find.text('Reporte Anónimo'), findsOneWidget);
    expect(find.text('Con seguimiento'), findsOneWidget);
    expect(find.text('Ej. 999-123-4567'), findsOneWidget);

    await tester.ensureVisible(find.text('Reporte Anónimo'));
    await tester.tap(find.text('Reporte Anónimo'));
    await tester.pumpAndSettle();
    expect(find.text('Ej. 999-123-4567'), findsNothing);

    await tester.ensureVisible(find.text('Con seguimiento'));
    await tester.tap(find.text('Con seguimiento'));
    await tester.pumpAndSettle();
    expect(find.text('Ej. 999-123-4567'), findsOneWidget);

    // Campos editables y botón principal de envío
    expect(find.text('Seleccionar área...'), findsOneWidget);
    expect(find.text('Seleccionar tipo...'), findsOneWidget);
    expect(find.text('Enviar reporte'), findsOneWidget);
  });
}
