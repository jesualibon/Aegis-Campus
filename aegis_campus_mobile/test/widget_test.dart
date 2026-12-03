import 'package:flutter_test/flutter_test.dart';
import 'package:aegis_campus_mobile/main.dart';

void main() {
  testWidgets(
      'Formulario minimalista: rol en una línea, caja principal con voz/foto, detalles colapsados y envío',
      (WidgetTester tester) async {
    await tester.pumpWidget(const AegisCampusApp());

    expect(find.text('Español'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text("Maaya T'aan"), findsOneWidget);

    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();

    // Identidad y pestañas institucionales
    expect(find.text('Aegis Campus • UVM Mérida'), findsOneWidget);
    expect(find.text('Reportar Incidente'), findsNWidgets(2));
    expect(find.text('Orientación Rápida'), findsOneWidget);

    // Selector compacto de rol en una sola línea (y coordenadas verticales alineadas)
    final estudianteFinder = find.text('Estudiante');
    final docenteFinder = find.text('Docente');
    final adminFinder = find.text('Administrativo');
    expect(estudianteFinder, findsOneWidget);
    expect(docenteFinder, findsOneWidget);
    expect(adminFinder, findsOneWidget);

    final yEst = tester.getCenter(estudianteFinder).dy;
    final yDoc = tester.getCenter(docenteFinder).dy;
    final yAdm = tester.getCenter(adminFinder).dy;
    expect((yEst - yDoc).abs(), lessThan(4.0));
    expect((yEst - yAdm).abs(), lessThan(4.0));

    await tester.tap(docenteFinder);
    await tester.pumpAndSettle();

    // Sin botón manual "Autocompletar con IA" ni tarjeta larga previa
    expect(find.text('Autocompletar con IA'), findsNothing);
    expect(find.text('Acciones inmediatas recomendadas'), findsNothing);
    expect(find.text('Datos útiles por confirmar'), findsNothing);

    // Caja principal "¿Qué pasó?" con botones integrados de micrófono y foto
    final semanticsHandle = tester.ensureSemantics();
    expect(find.textContaining('¿Qué pasó?', findRichText: true), findsOneWidget);
    expect(
      find.text('Describe qué ocurrió y dónde (edificio o área)...'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp(r'¿Qué pasó\?')), findsOneWidget);
    semanticsHandle.dispose();
    expect(find.byTooltip('Dictar por voz'), findsOneWidget);
    expect(find.byTooltip('Adjuntar foto'), findsOneWidget);

    // Sección colapsable cerrada por defecto (oculta dropdowns y teléfono hasta expandirla)
    expect(find.text('Ajustar detalles (opcional)'), findsOneWidget);
    expect(find.text('Seleccionar área...'), findsNothing);
    expect(find.text('Seleccionar tipo...'), findsNothing);
    expect(find.text('Reporte Anónimo'), findsNothing);
    expect(find.text('Ej. 999-123-4567'), findsNothing);

    // Botón principal visible directamente y validación limpia en entrada vacía
    expect(find.text('Enviar reporte'), findsOneWidget);
    await tester.ensureVisible(find.text('Enviar reporte'));
    await tester.tap(find.text('Enviar reporte'));
    await tester.pumpAndSettle();
    expect(
      find.text('Describe qué ocurrió o adjunta una foto para continuar.'),
      findsOneWidget,
    );

    // Al expandir "Ajustar detalles (opcional)" se muestran los dropdowns y la modalidad
    await tester.ensureVisible(find.text('Ajustar detalles (opcional)'));
    await tester.tap(find.text('Ajustar detalles (opcional)'));
    await tester.pumpAndSettle();

    expect(find.text('Seleccionar área...'), findsOneWidget);
    expect(find.text('Seleccionar tipo...'), findsOneWidget);
    expect(find.text('Reporte Anónimo'), findsOneWidget);
    expect(find.text('Con seguimiento'), findsAtLeastNWidgets(1));
    expect(find.text('Ej. 999-123-4567'), findsOneWidget);

    // Modalidad anónima oculta el teléfono de contacto
    await tester.ensureVisible(find.text('Reporte Anónimo'));
    await tester.tap(find.text('Reporte Anónimo'));
    await tester.pumpAndSettle();
    expect(find.text('Ej. 999-123-4567'), findsNothing);

    await tester.ensureVisible(find.text('Con seguimiento').last);
    await tester.tap(find.text('Con seguimiento').last);
    await tester.pumpAndSettle();
    expect(find.text('Ej. 999-123-4567'), findsOneWidget);
  });
}
