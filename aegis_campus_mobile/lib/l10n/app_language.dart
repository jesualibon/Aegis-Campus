import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Estado global ligero de idioma ('es' | 'en' | 'yua') sin generación de código.
class AppStrings {
  static const List<Map<String, String>> supportedLanguages = [
    {
      'code': 'es',
      'title': 'Español',
      'subtitle': 'Idioma principal',
    },
    {
      'code': 'en',
      'title': 'English',
      'subtitle': 'English language',
    },
    {
      'code': 'yua',
      'title': "Maaya T'aan",
      'subtitle': 'Maya yucateco',
    },
  ];

  static const Map<String, Map<String, String>> _strings = {
    'es': {
      'lang_screen_title': 'Elige tu idioma',
      'lang_screen_subtitle':
          'Selecciona el idioma en el que prefieres recibir orientación y reportar emergencias.',
      'lang_modal_title': 'Cambiar idioma',
      'language_tooltip': 'Cambiar idioma',
      'high_contrast_tooltip': 'Alto contraste',
      'header_alerts': 'Alertas',
      'tab_report': 'Reportar Emergencia',
      'tab_guide': 'Guía IA (Trámites y Salud)',
      'report_title': 'Reportar una emergencia',
      'report_subtitle':
          'Envía una alerta directa al centro de monitoreo del campus.',
      'field_zone': 'Ubicación en el campus',
      'field_zone_hint': 'Seleccionar área...',
      'field_type': 'Tipo de incidente',
      'field_type_hint': 'Seleccionar tipo...',
      'field_priority': 'Prioridad',
      'prio_low': 'Baja',
      'prio_med': 'Media',
      'prio_high': 'Alta',
      'field_details': 'Detalles de la situación',
      'field_details_hint':
          'Describa síntomas, barreras de acceso o referencias visuales...',
      'btn_voice_dictate': 'Dictar por voz',
      'btn_voice_stop': 'Detener dictado (escuchando...)',
      'field_phone': 'Teléfono de contacto',
      'field_phone_hint': 'Ej. 999-123-4567',
      'optional_label': 'Opcional',
      'required_semantics': 'campo obligatorio',
      'optional_semantics': 'opcional',
      'field_zone_error': 'Seleccione la ubicación en el campus',
      'field_type_error': 'Seleccione el tipo de incidente',
      'type_Medica': 'Emergencia Médica',
      'type_Seguridad': 'Seguridad / Vigilancia',
      'type_Incendio': 'Protección Civil / Incendio',
      'type_Accesibilidad': 'Barrera de Accesibilidad / Inclusión',
      'btn_send_report': 'Enviar reporte',
      'alerts_modal_title': 'Avisos por correo',
      'alerts_btn_subscribe': 'Suscribirme',
      'guide_title': 'Guía IA: Puentes de Oportunidad',
      'guide_subtitle':
          'Orientación empática y sencilla sobre salud, becas, accesibilidad y derechos universitarios.',
      'guide_level_label': 'Nivel de lectura',
      'guide_level_easy': 'Lectura fácil',
      'guide_level_steps': 'Paso a paso',
      'guide_lang_label': 'Idioma de respuesta',
      'guide_faq_label': 'Consultas frecuentes',
      'guide_question_label': '¿En qué te podemos orientar hoy?',
      'guide_question_hint':
          'Escribe o dicta tu duda sobre becas, seguro médico, accesibilidad o derechos...',
      'guide_btn_voice': 'Preguntar por voz',
      'guide_btn_submit': 'Obtener guía clara',
      'guide_btn_loading': 'Consultando guía...',
      'guide_btn_repeat': 'Repetir lectura',
      'guide_btn_stop_voice': 'Detener voz',
      'guide_card_explanation': 'Explicación clara',
      'guide_card_steps': 'Pasos sugeridos',
      'guide_card_office': 'Área de canalización institucional',
      'confirm_title': 'Reporte registrado',
      'confirm_polling': 'Consultando instrucciones personalizadas de Gemini...',
      'confirm_instructions_ia': 'Instrucciones de seguridad (Gemini IA)',
      'confirm_instructions': 'Instrucciones de seguridad',
      'confirm_repeat': 'Repetir instrucciones',
      'confirm_play_tts': 'Reproducir voz alta',
      'confirm_stop_tts': 'Detener lectura',
      'confirm_understood': 'Entendido',
      'close_tooltip': 'Cerrar',
      'lang_select_hint': 'Toca dos veces para continuar en {lang}',
      'guide_source_local': 'Guía local',
      'guide_source_ai': 'Gemini IA',
      'alerts_close_tooltip': 'Cerrar ventana',
      'alerts_email_label': 'Correo electrónico',
      'alerts_email_hint': 'ejemplo@uvmnet.edu',
      'alerts_email_invalid': 'Ingrese un correo electrónico válido.',
      'alerts_subscribe_success': 'Suscripción activada con éxito.',
      'alerts_subscribe_error': 'Error al suscribir',
      'alerts_error_timeout': 'Tiempo de espera agotado. Intenta de nuevo.',
      'alerts_error_network': 'Sin conexión con el servidor. Verifica tu red.',
      'alerts_error_generic': 'No se pudo completar la suscripción.',
      'confirm_polling_not_found':
          'Se muestran instrucciones preliminares (folio en sincronización).',
      'confirm_polling_rate_limit':
          'Servicio ocupado; se muestran instrucciones preliminares.',
      'confirm_polling_server_error':
          'No se pudo consultar la guía IA; se muestran instrucciones preliminares.',
      'confirm_polling_fallback':
          'La guía IA tardó más de lo esperado; se muestran instrucciones preliminares.',
      'web_apk_title': 'App Android disponible',
      'web_apk_subtitle':
          'Descarga el instalador APK para acceso rápido y dictado nativo.',
      'web_apk_btn': 'Descargar APK',
      'web_apk_qr_btn': 'Ver QR',
      'web_apk_qr_title': 'Escanea para descargar APK',
      'web_apk_qr_hint': 'Apunta la cámara de tu teléfono Android al código QR.',
    },
    'en': {
      'lang_screen_title': 'Choose your language',
      'lang_screen_subtitle':
          'Select the language you prefer for guidance and emergency reporting.',
      'lang_modal_title': 'Change language',
      'language_tooltip': 'Change language',
      'high_contrast_tooltip': 'High contrast',
      'header_alerts': 'Alerts',
      'tab_report': 'Report Emergency',
      'tab_guide': 'AI Guide (Health & Support)',
      'report_title': 'Report an emergency',
      'report_subtitle':
          'Send a direct alert to the campus monitoring center.',
      'field_zone': 'Campus location',
      'field_zone_hint': 'Select campus area...',
      'field_type': 'Incident type',
      'field_type_hint': 'Select type...',
      'field_priority': 'Priority',
      'prio_low': 'Low',
      'prio_med': 'Medium',
      'prio_high': 'High',
      'field_details': 'Situation details',
      'field_details_hint':
          'Describe symptoms, access barriers, or visual references...',
      'btn_voice_dictate': 'Dictate by voice',
      'btn_voice_stop': 'Stop dictation (listening...)',
      'field_phone': 'Contact phone',
      'field_phone_hint': 'e.g. 999-123-4567',
      'optional_label': 'Optional',
      'required_semantics': 'required field',
      'optional_semantics': 'optional',
      'field_zone_error': 'Please select the campus location',
      'field_type_error': 'Please select the incident type',
      'type_Medica': 'Medical Emergency',
      'type_Seguridad': 'Security / Patrol',
      'type_Incendio': 'Civil Protection / Fire',
      'type_Accesibilidad': 'Accessibility / Inclusion Barrier',
      'btn_send_report': 'Send report',
      'alerts_modal_title': 'Email alerts',
      'alerts_btn_subscribe': 'Subscribe',
      'guide_title': 'AI Guide: Bridges of Opportunity',
      'guide_subtitle':
          'Clear, empathetic guidance on health, scholarships, accessibility, and student rights.',
      'guide_level_label': 'Reading level',
      'guide_level_easy': 'Easy reading',
      'guide_level_steps': 'Step by step',
      'guide_lang_label': 'Response language',
      'guide_faq_label': 'Common questions',
      'guide_question_label': 'How can we help you today?',
      'guide_question_hint':
          'Type or dictate your question about scholarships, health insurance, accessibility, or rights...',
      'guide_btn_voice': 'Ask by voice',
      'guide_btn_submit': 'Get clear guide',
      'guide_btn_loading': 'Getting guide...',
      'guide_btn_repeat': 'Repeat audio',
      'guide_btn_stop_voice': 'Stop voice',
      'guide_card_explanation': 'Clear explanation',
      'guide_card_steps': 'Suggested steps',
      'guide_card_office': 'Institutional support office',
      'confirm_title': 'Report submitted',
      'confirm_polling': 'Fetching personalized Gemini instructions...',
      'confirm_instructions_ia': 'Safety instructions (Gemini AI)',
      'confirm_instructions': 'Safety instructions',
      'confirm_repeat': 'Repeat instructions',
      'confirm_play_tts': 'Play aloud',
      'confirm_stop_tts': 'Stop reading',
      'confirm_understood': 'Understood',
      'close_tooltip': 'Close',
      'lang_select_hint': 'Double tap to continue in {lang}',
      'guide_source_local': 'Local guide',
      'guide_source_ai': 'Gemini AI',
      'alerts_close_tooltip': 'Close window',
      'alerts_email_label': 'Email address',
      'alerts_email_hint': 'example@uvmnet.edu',
      'alerts_email_invalid': 'Please enter a valid email address.',
      'alerts_subscribe_success': 'Subscription activated successfully.',
      'alerts_subscribe_error': 'Subscription error',
      'alerts_error_timeout': 'Request timed out. Please try again.',
      'alerts_error_network': 'Unable to reach server. Check your connection.',
      'alerts_error_generic': 'Could not complete subscription.',
      'confirm_polling_not_found':
          'Showing preliminary instructions (folio syncing).',
      'confirm_polling_rate_limit':
          'Service busy; showing preliminary instructions.',
      'confirm_polling_server_error':
          'AI guide unavailable; showing preliminary instructions.',
      'confirm_polling_fallback':
          'AI guide took longer than expected; showing preliminary instructions.',
      'web_apk_title': 'Android App available',
      'web_apk_subtitle':
          'Download the APK installer for quick access and native voice.',
      'web_apk_btn': 'Download APK',
      'web_apk_qr_btn': 'View QR',
      'web_apk_qr_title': 'Scan to download APK',
      'web_apk_qr_hint': 'Point your Android phone camera at the QR code.',
    },
    'yua': {
      'lang_screen_title': "Yéey a t'aan",
      'lang_screen_subtitle':
          "Yéey le t'aan a k'áat utia'al a k'amik áantaj yéetel a túuxtik t'aanil sajbe'entsil.",
      'lang_modal_title': "K'ex t'aan",
      'language_tooltip': "K'ex t'aan",
      'high_contrast_tooltip': 'Sáasilil nojoch',
      'header_alerts': 'Péech',
      'tab_report': "Túuxt Sajbe'entsil",
      'tab_guide': 'Áantaj IA (Toj óolal)',
      'report_title': "Túuxt u t'aanil sajbe'entsil",
      'report_subtitle':
          "Túuxt jump'éel t'aan tu séeba'anil ti' u kúuchil kanan najil xook.",
      'field_zone': "Tu'ux yaan ichil najil xook",
      'field_zone_hint': "Yéey tu'ux yanech...",
      'field_type': "Ba'ax úuch",
      'field_type_hint': "Yéey ba'ax úuch...",
      'field_priority': 'Séeba\'anil',
      'prio_low': 'Chan',
      'prio_med': 'Chúumuk',
      'prio_high': 'Nojoch',
      'field_details': "U tsolil ba'ax úuch",
      'field_details_hint':
          "Tsol ba'ax ku yúuchul, talamil bej wa ba'ax ka wilik...",
      'btn_voice_dictate': "T'aan yéetel a chi'",
      'btn_voice_stop': "Je'els t'aan (táan u yu'ubik...)",
      'field_phone': 'Teléfono utia\'al t\'aan',
      'field_phone_hint': "Je'ex 999-123-4567",
      'optional_label': "Wa a k'áat",
      'required_semantics': "k'a'abéet",
      'optional_semantics': "wa a k'áat",
      'field_zone_error': "Yéey tu'ux yanech ichil najil xook",
      'field_type_error': "Yéey ba'ax úuch",
      'type_Medica': "K'oja'anil / Ts'aak",
      'type_Seguridad': 'Kanan / Seguridad',
      'type_Incendio': "K'áak' / Protección Civil",
      'type_Accesibilidad': 'Talamil bej / Accesibilidad',
      'btn_send_report': "Túuxt t'aan",
      'alerts_modal_title': "Péech ti' correo",
      'alerts_btn_subscribe': 'Ts\'íibtaba',
      'guide_title': 'Áantaj IA: Bejo\'ob Áantaj',
      'guide_subtitle':
          'Áantaj sáasil yéetel tsiikil yo\'olal toj óolal, becas, accesibilidad yéetel páajtalilo\'ob.',
      'guide_level_label': 'Bix a xookik',
      'guide_level_easy': 'Séeb u na\'atal',
      'guide_level_steps': 'Junp\'éelil',
      'guide_lang_label': 'U t\'aanil núukil',
      'guide_faq_label': 'K\'áatchi\'ob suuka\'an',
      'guide_question_label': 'Ba\'ax k\'áatchi\'il yaan tech bejla\'e\'?',
      'guide_question_hint':
          'Ts\'íibt wa t\'aan yo\'olal becas, seguro médico, accesibilidad wa páajtalilo\'ob...',
      'guide_btn_voice': "K'áat yéetel a t'aan",
      'guide_btn_submit': 'K\'am áantaj sáasil',
      'guide_btn_loading': 'Táan u kaxtik...',
      'guide_btn_repeat': 'Ka\'a xook',
      'guide_btn_stop_voice': 'Je\'els t\'aan',
      'guide_card_explanation': 'Tsolik tu beel',
      'guide_card_steps': "Ba'ax unaj a beetik",
      'guide_card_office': 'Tuux unaj a bin',
      'confirm_title': "Ts'o'ok u túuxta'al",
      'confirm_polling': 'Táan u kaxtik u tsolil áantaj...',
      'confirm_instructions_ia': 'U tsolil kanáanil (Gemini IA)',
      'confirm_instructions': 'U tsolil kanáanil',
      'confirm_repeat': "Ka'a a'al",
      'confirm_play_tts': "U'uy yéetel t'aan",
      'confirm_stop_tts': "Je'els xook",
      'confirm_understood': "Na'ata'an",
      'close_tooltip': "K'al",
      'lang_select_hint': "Péets' ka'atéen utia'al a máan ich {lang}",
      'guide_source_local': 'Áantaj local',
      'guide_source_ai': 'Gemini IA',
      'alerts_close_tooltip': "K'al",
      'alerts_email_label': 'Correo electrónico',
      'alerts_email_hint': 'ejemplo@uvmnet.edu',
      'alerts_email_invalid': "Ts'íibt jump'éel correo ma'alob.",
      'alerts_subscribe_success': "Ts'o'ok u ts'íibta'al a correo.",
      'alerts_subscribe_error': "Talamil ti' ts'íib",
      'alerts_error_timeout': "Xáanchaj u núukik. Ka'a beetik.",
      'alerts_error_network': "Mina'an conexión yéetel servidor.",
      'alerts_error_generic': "Ma' páajchaj u ts'íibta'ali'.",
      'confirm_polling_not_found':
          "Táan u ye'esik u tsolil áantaj (folio táan u kaxta'al).",
      'confirm_polling_rate_limit':
          "Servicio ya'ab u meyaj; táan u ye'esik áantaj.",
      'confirm_polling_server_error':
          "Ma' páajchaj u kaxta'al áantaj IA; táan u ye'esik áantaj.",
      'confirm_polling_fallback':
          "Áantaj IA xáanchaj; táan u ye'esik u tsolil áantaj.",
      'web_apk_title': "Yaan App utia'al Android",
      'web_apk_subtitle':
          "Éems le instalador APK utia'al u séeb meyaj yéetel t'aan.",
      'web_apk_btn': 'Éems APK',
      'web_apk_qr_btn': 'Il QR',
      'web_apk_qr_title': "Escaneart utia'al a éemsik APK",
      'web_apk_qr_hint': "Ts'áa u cámara a celular Android ti' le código QR.",
    },
  };

  static const Map<String, Map<String, String>> _zonasLabels = {
    'en': {
      'Edificio E - Fisioterapia (PB)': 'Building E - Physiotherapy (Ground Floor)',
      'Edificio E - Centro de Cómputo (PA)': 'Building E - Computer Center (Upper Floor)',
      'Edificio D - Lab. Gastronomía': 'Building D - Gastronomy Lab',
      'Edificio B - Biblioteca / CAE': 'Building B - Library / Student Center (CAE)',
      'Edificio I - Taller de Diseño': 'Building I - Design Workshop',
      'Edificio H - Aulas y Cubículos': 'Building H - Classrooms & Offices',
      'Zona 1 - Alberca (PB)': 'Zone 1 - Swimming Pool (Ground Floor)',
      'Zona 1 - Gimnasio (PA)': 'Zone 1 - Gym (Upper Floor)',
      'Zona 2 - Campo Deportivo': 'Zone 2 - Sports Field',
      'Zona 3 - Cancha de Usos Múltiples': 'Zone 3 - Multi-Use Court',
      'Estacionamiento Norte (Círculo - Campo)': 'North Parking (Circle - Field)',
      'Estacionamiento Central (Triángulo - Edificios)': 'Central Parking (Triangle - Buildings)',
      'Estacionamiento Sur-Oeste (Cuadrado - Diseño)': 'South-West Parking (Square - Design)',
    },
    'yua': {
      'Edificio E - Fisioterapia (PB)': 'Najil E - Fisioterapia (Kab)',
      'Edificio E - Centro de Cómputo (PA)': 'Najil E - Computadoras (Ka\'anal)',
      'Edificio D - Lab. Gastronomía': 'Najil D - Lab. Gastronomía',
      'Edificio B - Biblioteca / CAE': 'Najil B - Biblioteca / CAE',
      'Edificio I - Taller de Diseño': 'Najil I - Taller Diseño',
      'Edificio H - Aulas y Cubículos': 'Najil H - Najilo\'ob xook',
      'Zona 1 - Alberca (PB)': 'Kúuchil 1 - Alberca (Kab)',
      'Zona 1 - Gimnasio (PA)': 'Kúuchil 1 - Gimnasio (Ka\'anal)',
      'Zona 2 - Campo Deportivo': 'Kúuchil 2 - Campo Deportivo',
      'Zona 3 - Cancha de Usos Múltiples': 'Kúuchil 3 - Cancha',
      'Estacionamiento Norte (Círculo - Campo)': 'Estacionamiento Xaman (Campo)',
      'Estacionamiento Central (Triángulo - Edificios)': 'Estacionamiento Chúumuk',
      'Estacionamiento Sur-Oeste (Cuadrado - Diseño)': 'Estacionamiento Nojol-Chik\'in (Diseño)',
    },
  };

  static String t(String langCode, String key) {
    final langMap = _strings[langCode] ?? _strings['es']!;
    return langMap[key] ?? _strings['es']![key] ?? key;
  }

  static String zoneLabel(String langCode, String canonicalZone) {
    return _zonasLabels[langCode]?[canonicalZone] ?? canonicalZone;
  }

  /// Mapea el metadato técnico `fuente` del backend a una etiqueta amigable
  /// localizada, ocultando identificadores crudos desconocidos.
  static String guideSourceLabel(String langCode, String rawSource) {
    final normalized = rawSource.trim().toLowerCase();
    if (normalized.isEmpty) return '';
    if (normalized.contains('gemini')) {
      return t(langCode, 'guide_source_ai');
    }
    if (normalized.contains('heuristica') ||
        normalized.contains('local') ||
        normalized.contains('base_sin_incidentes')) {
      return t(langCode, 'guide_source_local');
    }
    if (normalized.contains('_')) {
      return '';
    }
    return rawSource.trim();
  }

  static List<String> quickExamples(String langCode) {
    if (langCode == 'en') {
      return const [
        'How do I request medical care without insurance?',
        'Where do I report a blocked wheelchair ramp?',
        'Steps if someone faints in the classroom',
      ];
    }
    if (langCode == 'yua') {
      return const [
        "Bix in k'áatik ts'aak wa mina'an seguro?",
        "Tu'ux kin wa'alik k'ala'an jump'éel rampa?",
        "Ba'ax unaj in beetik wa ku lúubul máak?",
      ];
    }
    return const [
      '¿Cómo pido atención médica sin seguro?',
      '¿Dónde reporto una rampa bloqueada?',
      'Pasos ante un desmayo en el aula',
    ];
  }
}

/// Adapta grafías del maya yucateco ('x' -> 'sh', saltillos "'") para que
/// un motor TTS en español mexicano (es-MX) lo pronuncie con fluidez sin deletrear.
String normalizarFoneticaMaya(String texto) {
  return texto
      .replaceAll('X', 'Sh')
      .replaceAll('x', 'sh')
      .replaceAllMapped(
        RegExp(r"([aeiouáéíóúAEIOUÁÉÍÓÚ])['’ʼ]([aeiouáéíóúAEIOUÁÉÍÓÚ])"),
        (m) => '${m[1]} ${m[2]}',
      )
      .replaceAll(RegExp(r"['’ʼ]"), '');
}

/// Función centralizada de lectura en voz alta según el idioma activo ('es' | 'en' | 'yua').
Future<void> hablarSegunIdioma(
  FlutterTts tts,
  String texto,
  String idioma,
) async {
  await tts.stop();
  String textoFinal = texto;

  if (idioma == 'en') {
    await tts.setLanguage('en-US');
    await tts.setSpeechRate(0.48);
  } else if (idioma == 'yua') {
    await tts.setLanguage('es-MX');
    await tts.setSpeechRate(0.42);
    textoFinal = normalizarFoneticaMaya(texto);
  } else {
    await tts.setLanguage('es-MX');
    await tts.setSpeechRate(0.50);
  }

  await tts.setPitch(1.0);
  await tts.awaitSpeakCompletion(true);
  await tts.speak(textoFinal);
}

/// Muestra el selector modal accesible (>=48dp) para cambiar el idioma en cualquier momento.
Future<void> showLanguagePickerModal(
  BuildContext context, {
  required ValueNotifier<String> languageNotifier,
  required bool isHighContrast,
}) async {
  final cs = Theme.of(context).colorScheme;
  final currentLang = languageNotifier.value;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: cs.surface,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: isHighContrast
          ? BorderSide(color: cs.outline, width: 2)
          : BorderSide.none,
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      AppStrings.t(currentLang, 'lang_modal_title'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    tooltip: AppStrings.t(currentLang, 'close_tooltip'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: Icon(Icons.close, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...AppStrings.supportedLanguages.map((lang) {
                final code = lang['code']!;
                final title = lang['title']!;
                final subtitle = lang['subtitle']!;
                final selected = currentLang == code;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: MergeSemantics(
                    child: Semantics(
                      selected: selected,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: OutlinedButton(
                          onPressed: () {
                            languageNotifier.value = code;
                            Navigator.of(sheetContext).pop();
                          },
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 56),
                            backgroundColor: selected
                                ? cs.primary
                                : cs.surfaceContainerHighest,
                            foregroundColor:
                                selected ? cs.onPrimary : cs.onSurface,
                            side: BorderSide(
                              color: selected ? cs.secondary : cs.outline,
                              width: isHighContrast || selected ? 2.0 : 1.0,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    subtitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: selected
                                          ? cs.onPrimary.withValues(alpha: 0.9)
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              if (selected)
                                ExcludeSemantics(
                                  child: Icon(
                                    Icons.check_circle,
                                    color: cs.onPrimary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      );
    },
  );
}
