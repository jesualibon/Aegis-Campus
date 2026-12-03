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
      'tab_report': 'Reportar Incidente',
      'tab_guide': 'Orientación Rápida',
      'report_title': 'Reportar Incidente',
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
      'type_accesibilidad': 'Accesibilidad / Inclusión',
      'type_infraestructura_aula': 'Infraestructura / Aula',
      'type_emergencia_medica': 'Emergencia Médica',
      'type_seguridad': 'Seguridad Campus',
      'type_acoso_convivencia': 'Acoso / Convivencia',
      'type_otro': 'Otro incidente',
      'role_label': 'Tu rol en el campus',
      'role_estudiante': 'Estudiante',
      'role_docente': 'Docente',
      'role_administrativo': 'Administrativo',
      'ai_assist_title': 'Describir con voz, texto o foto para autocompletar',
      'ai_assist_subtitle':
          'Cuenta brevemente qué ocurrió; llenaremos los campos por ti y podrás editarlos antes de enviar.',
      'ai_assist_hint':
          'Ej. La rampa del Edificio B está bloqueada por mobiliario...',
      'ai_assist_btn': 'Autocompletar con IA',
      'ai_assist_loading': 'Analizando tu reporte...',
      'ai_assist_photo_add': 'Adjuntar foto (opcional)',
      'ai_assist_photo_change': 'Cambiar foto',
      'ai_assist_photo_remove': 'Quitar foto',
      'ai_assist_photo_attached': 'Foto adjunta lista para análisis',
      'ai_assist_alt_text_label': 'Descripción accesible de la foto',
      'ai_assist_area_label': 'Área sugerida',
      'ai_assist_urgency_label': 'Nivel de urgencia',
      'ai_assist_instructions_label': 'Acciones inmediatas recomendadas',
      'ai_assist_missing_label': 'Datos útiles por confirmar',
      'ai_assist_barrier_badge': 'Barrera de accesibilidad detectada',
      'ai_assist_pii_notice':
          'Por tu seguridad, protegimos automáticamente datos personales detectados en el texto.',
      'ai_assist_anon_forced_notice':
          'Activamos el modo anónimo automáticamente para proteger tu identidad y seguridad.',
      'ai_assist_empty_input':
          'Escribe, dicta por voz o adjunta una foto antes de autocompletar.',
      'ai_assist_error':
          'No pudimos autocompletar ahora. Puedes llenar el formulario manualmente.',
      'mode_label': 'Modalidad del reporte',
      'mode_anonimo': 'Reporte Anónimo',
      'mode_con_seguimiento': 'Con seguimiento',
      'zone_por_confirmar': 'Por confirmar',
      'btn_send_report': 'Enviar reporte',
      'alerts_modal_title': 'Avisos por correo',
      'alerts_btn_subscribe': 'Suscribirme',
      'guide_title': 'Protocolos y Servicios del Campus',
      'guide_subtitle':
          'Consulta protocolos de salud, accesibilidad y trámites de UVM Campus Mérida en lenguaje claro.',
      'guide_level_label': 'Nivel de lectura',
      'guide_level_easy': 'Lectura fácil',
      'guide_level_steps': 'Paso a paso',
      'guide_lang_label': 'Idioma de respuesta',
      'guide_faq_label': 'Consultas frecuentes',
      'guide_question_label': '¿En qué te podemos orientar hoy?',
      'guide_question_hint':
          'Escribe o dicta tu duda sobre protocolos de salud, accesibilidad o trámites...',
      'guide_btn_voice': 'Preguntar por voz',
      'guide_btn_submit': 'Consultar protocolo',
      'guide_btn_loading': 'Consultando protocolo...',
      'guide_btn_repeat': 'Repetir lectura',
      'guide_btn_stop_voice': 'Detener voz',
      'guide_explanation_title': 'Qué hacer ahora',
      'guide_card_explanation': 'Qué hacer ahora',
      'guide_card_steps': 'Pasos sugeridos',
      'guide_card_office': 'Área de canalización institucional',
      'guide_empty_question': 'Escribe o dicta tu consulta primero.',
      'confirm_title': 'Reporte registrado',
      'confirm_polling': 'Consultando instrucciones de apoyo...',
      'confirm_instructions_ia': 'Instrucciones de seguridad (Asistencia activa)',
      'confirm_instructions': 'Instrucciones de seguridad',
      'confirm_repeat': 'Repetir instrucciones',
      'confirm_play_tts': 'Reproducir voz alta',
      'confirm_stop_tts': 'Detener lectura',
      'confirm_understood': 'Entendido',
      'close_tooltip': 'Cerrar',
      'lang_select_hint': 'Toca dos veces para continuar en {lang}',
      'guide_source_local': 'Respaldo local',
      'guide_source_ai': 'Asistencia activa',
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
          'No se pudo consultar la orientación activa; se muestran instrucciones preliminares.',
      'confirm_polling_fallback':
          'La orientación tardó más de lo esperado; se muestran instrucciones preliminares.',
      'web_apk_title': 'App Android disponible',
      'web_apk_subtitle':
          'Descarga el instalador APK para acceso rápido y dictado nativo.',
      'web_apk_btn': 'Descargar APK',
      'web_apk_qr_btn': 'Ver QR',
      'web_apk_qr_title': 'Escanea para descargar APK',
      'web_apk_qr_hint': 'Apunta la cámara de tu teléfono Android al código QR.',
      'voice_mic_permission_error':
          'Permiso de micrófono denegado. Habilítalo para dictar por voz.',
      'voice_stt_error':
          'No se pudo reconocer el dictado de voz. Intenta de nuevo.',
      'voice_recording_error': 'No se pudo grabar o transcribir el audio.',
      'voice_tts_error': 'No se pudo reproducir la lectura en voz alta.',
      'voice_transcribing': 'Transcribiendo audio...',
      'report_describe_label': '¿Qué pasó?',
      'report_describe_hint':
          'Describe qué ocurrió y dónde (edificio o área)...',
      'report_analyzing': 'Analizando...',
      'report_adjust_details': 'Ajustar detalles (opcional)',
      'report_pii_chip': 'Datos protegidos',
      'report_anon_chip': 'Anónimo',
      'report_followup_chip': 'Con seguimiento',
      'report_photo_tooltip': 'Adjuntar foto',
      'report_mic_tooltip': 'Dictar por voz',
      'report_empty_error':
          'Describe qué ocurrió o adjunta una foto para continuar.',
      'confirm_pending_prefix': 'Por confirmar',
      'confirm_area_label': 'Área',
      'confirm_loading_guide': 'Preparando recomendaciones...',
      'hc_enabled': 'Modo de alto contraste activado.',
      'hc_disabled': 'Modo estándar activado.',
    },
    'en': {
      'lang_screen_title': 'Choose your language',
      'lang_screen_subtitle':
          'Select the language you prefer for guidance and emergency reporting.',
      'lang_modal_title': 'Change language',
      'language_tooltip': 'Change language',
      'high_contrast_tooltip': 'High contrast',
      'header_alerts': 'Alerts',
      'tab_report': 'Report Incident',
      'tab_guide': 'Quick Guidance',
      'report_title': 'Report Incident',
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
      'type_accesibilidad': 'Accessibility / Inclusion',
      'type_infraestructura_aula': 'Infrastructure / Classroom',
      'type_emergencia_medica': 'Medical Emergency',
      'type_seguridad': 'Campus Security',
      'type_acoso_convivencia': 'Harassment / Well-being',
      'type_otro': 'Other incident',
      'role_label': 'Your campus role',
      'role_estudiante': 'Student',
      'role_docente': 'Faculty',
      'role_administrativo': 'Staff',
      'ai_assist_title': 'Describe by voice, text, or photo to autofill',
      'ai_assist_subtitle':
          'Briefly explain what happened; we will fill in the fields for you to review and edit before sending.',
      'ai_assist_hint':
          'e.g. The ramp at Building B is blocked by furniture...',
      'ai_assist_btn': 'Autofill with AI',
      'ai_assist_loading': 'Analyzing your report...',
      'ai_assist_photo_add': 'Attach photo (optional)',
      'ai_assist_photo_change': 'Change photo',
      'ai_assist_photo_remove': 'Remove photo',
      'ai_assist_photo_attached': 'Photo attached and ready',
      'ai_assist_alt_text_label': 'Accessible photo description',
      'ai_assist_area_label': 'Suggested office',
      'ai_assist_urgency_label': 'Urgency level',
      'ai_assist_instructions_label': 'Recommended immediate actions',
      'ai_assist_missing_label': 'Helpful details to confirm',
      'ai_assist_barrier_badge': 'Accessibility barrier detected',
      'ai_assist_pii_notice':
          'For your safety, personal details detected in your text were automatically protected.',
      'ai_assist_anon_forced_notice':
          'Anonymous mode was automatically enabled to protect your identity and safety.',
      'ai_assist_empty_input':
          'Type, dictate by voice, or attach a photo before autofilling.',
      'ai_assist_error':
          'We could not autofill right now. You can still fill out the form manually.',
      'mode_label': 'Report mode',
      'mode_anonimo': 'Anonymous Report',
      'mode_con_seguimiento': 'With follow-up',
      'zone_por_confirmar': 'To be confirmed',
      'btn_send_report': 'Send report',
      'alerts_modal_title': 'Email alerts',
      'alerts_btn_subscribe': 'Subscribe',
      'guide_title': 'Campus Protocols & Services',
      'guide_subtitle':
          'Check health, accessibility, and campus service protocols for UVM Campus Mérida in plain language.',
      'guide_level_label': 'Reading level',
      'guide_level_easy': 'Easy reading',
      'guide_level_steps': 'Step by step',
      'guide_lang_label': 'Response language',
      'guide_faq_label': 'Common questions',
      'guide_question_label': 'How can we help you today?',
      'guide_question_hint':
          'Type or dictate your question about health protocols, accessibility, or campus services...',
      'guide_btn_voice': 'Ask by voice',
      'guide_btn_submit': 'Check protocol',
      'guide_btn_loading': 'Checking protocol...',
      'guide_btn_repeat': 'Repeat audio',
      'guide_btn_stop_voice': 'Stop voice',
      'guide_explanation_title': 'What to do now',
      'guide_card_explanation': 'What to do now',
      'guide_card_steps': 'Suggested steps',
      'guide_card_office': 'Institutional support office',
      'guide_empty_question': 'Please type or dictate your question first.',
      'confirm_title': 'Report submitted',
      'confirm_polling': 'Fetching personalized safety instructions...',
      'confirm_instructions_ia': 'Safety instructions (Active assistance)',
      'confirm_instructions': 'Safety instructions',
      'confirm_repeat': 'Repeat instructions',
      'confirm_play_tts': 'Play aloud',
      'confirm_stop_tts': 'Stop reading',
      'confirm_understood': 'Understood',
      'close_tooltip': 'Close',
      'lang_select_hint': 'Double tap to continue in {lang}',
      'guide_source_local': 'Local fallback',
      'guide_source_ai': 'Active assistance',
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
          'Active guidance unavailable; showing preliminary instructions.',
      'confirm_polling_fallback':
          'Guidance took longer than expected; showing preliminary instructions.',
      'web_apk_title': 'Android App available',
      'web_apk_subtitle':
          'Download the APK installer for quick access and native voice.',
      'web_apk_btn': 'Download APK',
      'web_apk_qr_btn': 'View QR',
      'web_apk_qr_title': 'Scan to download APK',
      'web_apk_qr_hint': 'Point your Android phone camera at the QR code.',
      'voice_mic_permission_error':
          'Microphone permission denied. Please enable it for voice dictation.',
      'voice_stt_error':
          'Could not recognize voice dictation. Please try again.',
      'voice_recording_error': 'Could not record or transcribe audio.',
      'voice_tts_error': 'Could not play audio aloud.',
      'voice_transcribing': 'Transcribing audio...',
      'report_describe_label': 'What happened?',
      'report_describe_hint':
          'Describe what happened and where (building or area)...',
      'report_analyzing': 'Analyzing...',
      'report_adjust_details': 'Adjust details (optional)',
      'report_pii_chip': 'Data protected',
      'report_anon_chip': 'Anonymous',
      'report_followup_chip': 'Follow-up',
      'report_photo_tooltip': 'Attach photo',
      'report_mic_tooltip': 'Voice dictation',
      'report_empty_error':
          'Describe what happened or attach a photo to continue.',
      'confirm_pending_prefix': 'To confirm',
      'confirm_area_label': 'Area',
      'confirm_loading_guide': 'Preparing guidance...',
      'hc_enabled': 'High contrast mode enabled.',
      'hc_disabled': 'Standard mode enabled.',
    },
    'yua': {
      'lang_screen_title': "Yéey a t'aan",
      'lang_screen_subtitle':
          "Yéey le t'aan a k'áat utia'al a k'amik áantaj yéetel a túuxtik t'aanil sajbe'entsil.",
      'lang_modal_title': "K'ex t'aan",
      'language_tooltip': "K'ex t'aan",
      'high_contrast_tooltip': 'Sáasilil nojoch',
      'header_alerts': 'Péech',
      'tab_report': 'Túuxt Talamil',
      'tab_guide': 'Séeb Áantaj',
      'report_title': 'Túuxt Talamil',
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
      'type_accesibilidad': 'Páajtalil yéetel Ookol',
      'type_infraestructura_aula': "Najil xook / Nu'ukul",
      'type_emergencia_medica': "K'oja'anil séeb",
      'type_seguridad': 'Kanáanil najil xook',
      'type_acoso_convivencia': 'Loob / Kuxtal múul',
      'type_otro': "Uláak' talamil",
      'role_label': 'A meyaj ichil najil xook',
      'role_estudiante': 'J-xook',
      'role_docente': "J-ka'ansaj",
      'role_administrativo': 'J-meyaj',
      'ai_assist_title': "Tsol yéetel t'aan, ts'íib wa oochel utia'al u chu'upul",
      'ai_assist_subtitle':
          "Tsol tu séeba'anil ba'ax úuch; yaan k chupik le k'áatchi'obo' utia'al a wilik táanil.",
      'ai_assist_hint':
          "Je'ex: K'ala'an u rampail Najil B yéetel nu'ukulo'ob...",
      'ai_assist_btn': 'Chup yéetel áantaj IA',
      'ai_assist_loading': "Táan u xak'alta'al a t'aan...",
      'ai_assist_photo_add': "Ts'áa oochel (wa a k'áat)",
      'ai_assist_photo_change': "K'ex oochel",
      'ai_assist_photo_remove': "Lu'us oochel",
      'ai_assist_photo_attached': "Ts'o'ok u ts'a'abal oochel",
      'ai_assist_alt_text_label': "U tsolil le oochelo'",
      'ai_assist_area_label': 'Kúuchil kun áantik',
      'ai_assist_urgency_label': "U séeba'anil",
      'ai_assist_instructions_label': "Ba'ax unaj a beetik beora",
      'ai_assist_missing_label': "Ba'ax uláak' ma'alob ka a ts'áa",
      'ai_assist_barrier_badge': "Ila'ab jump'éel talamil bej",
      'ai_assist_pii_notice':
          "Utia'al a kanáanta'al, ts'o'ok u ta'aka'al a k'aaba' wa a nu'ukulil t'aan.",
      'ai_assist_anon_forced_notice':
          "Ts'o'ok u t'a'abal u modoil ma' u chíikpajal a k'aaba' utia'al a kanáanta'al.",
      'ai_assist_empty_input':
          "Ts'íibt, t'aan wa ts'áa jump'éel oochel táanil.",
      'ai_assist_error':
          "Ma' páajchaj u chu'upul beora. Je'el u páajtal a ts'íibtik ta juunale'.",
      'mode_label': "Bix a k'áat u túuxta'al",
      'mode_anonimo': "Ma' u chíikpajal k'aaba'",
      'mode_con_seguimiento': "Yéetel u ts'a'abal u tsolil",
      'zone_por_confirmar': "K'a'abéet u je'ets'el",
      'btn_send_report': "Túuxt t'aan",
      'alerts_modal_title': "Péech ti' correo",
      'alerts_btn_subscribe': 'Ts\'íibtaba',
      'guide_title': 'U Tsolil yéetel Áantaj Najil Xook',
      'guide_subtitle':
          "K'áat tsolil yo'olal toj óolal, accesibilidad yéetel meyajo'ob ti' UVM Campus Mérida ich t'aan sáasil.",
      'guide_level_label': 'Bix a xookik',
      'guide_level_easy': 'Séeb u na\'atal',
      'guide_level_steps': 'Junp\'éelil',
      'guide_lang_label': 'U t\'aanil núukil',
      'guide_faq_label': 'K\'áatchi\'ob suuka\'an',
      'guide_question_label': 'Ba\'ax k\'áatchi\'il yaan tech bejla\'e\'?',
      'guide_question_hint':
          'Ts\'íibt wa t\'aan yo\'olal toj óolal, accesibilidad wa meyajo\'ob ichil najil xook...',
      'guide_btn_voice': "K'áat yéetel a t'aan",
      'guide_btn_submit': "K'áat u tsolil",
      'guide_btn_loading': 'Táan u kaxtik u tsolil...',
      'guide_btn_repeat': 'Ka\'a xook',
      'guide_btn_stop_voice': 'Je\'els t\'aan',
      'guide_explanation_title': "Ba'ax unaj a beetik beora",
      'guide_card_explanation': "Ba'ax unaj a beetik beora",
      'guide_card_steps': "Ba'ax unaj a beetik",
      'guide_card_office': 'Tuux unaj a bin',
      'guide_empty_question': "Ts'íibt wa t'aan a k'áatchi' táanil.",
      'confirm_title': "Ts'o'ok u túuxta'al",
      'confirm_polling': 'Táan u kaxtik u tsolil áantaj...',
      'confirm_instructions_ia': 'U tsolil kanáanil (Áantaj táan u meyaj)',
      'confirm_instructions': 'U tsolil kanáanil',
      'confirm_repeat': "Ka'a a'al",
      'confirm_play_tts': "U'uy yéetel t'aan",
      'confirm_stop_tts': "Je'els xook",
      'confirm_understood': "Na'ata'an",
      'close_tooltip': "K'al",
      'lang_select_hint': "Péets' ka'atéen utia'al a máan ich {lang}",
      'guide_source_local': 'Áantaj local',
      'guide_source_ai': 'Áantaj táan u meyaj',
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
          "Ma' páajchaj u kaxta'al le áantajo'; táan u ye'esik yáax tsolil.",
      'confirm_polling_fallback':
          "Le áantajo' xáanchaj; táan u ye'esik yáax tsolil.",
      'web_apk_title': "Yaan App utia'al Android",
      'web_apk_subtitle':
          "Éems le instalador APK utia'al u séeb meyaj yéetel t'aan.",
      'web_apk_btn': 'Éems APK',
      'web_apk_qr_btn': 'Il QR',
      'web_apk_qr_title': "Escaneart utia'al a éemsik APK",
      'web_apk_qr_hint': "Ts'áa u cámara a celular Android ti' le código QR.",
      'voice_mic_permission_error':
          "Ma' ts'a'ab u páajtalil micrófono. Ts'áa permiso utia'al a t'aan.",
      'voice_stt_error': "Ma' páajchaj u na'ata'al a t'aan. Ka'a beetik.",
      'voice_recording_error':
          "Ma' páajchaj u grabar wa u ts'íibta'al le t'aano'.",
      'voice_tts_error': "Ma' páajchaj u yu'ubal le xooko'.",
      'voice_transcribing': "Táan u ts'íibta'al a t'aan...",
      'report_describe_label': "Ba'ax úuch?",
      'report_describe_hint': "Ts'íibt wa a'al ba'ax úuch yéetel tu'ux...",
      'report_analyzing': "Táan u xak'alta'al...",
      'report_adjust_details': "K'ex tsolil (wa a k'áat)",
      'report_pii_chip': "Kanáanta'an datos",
      'report_anon_chip': "Anónimo",
      'report_followup_chip': "Yéetel ts'ookil",
      'report_photo_tooltip': "Ts'áa foto",
      'report_mic_tooltip': "A'al yéetel t'aan",
      'report_empty_error': "Ts'íibt ba'ax úuch wa ts'áa jump'éel foto.",
      'confirm_pending_prefix': "K'a'abéet u je'ets'el",
      'confirm_area_label': "Kúuchil",
      'confirm_loading_guide': "Táan u beeta'al u tsolil...",
      'hc_enabled': "Sáasilil nojoch táan u meyaj.",
      'hc_disabled': "Normal sáasilil táan u meyaj.",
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
      'Por confirmar': 'To be confirmed',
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
      'Por confirmar': "K'a'abéet u je'ets'el",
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
  /// localizada, ocultando siempre nombres de modelos y cadenas internas.
  static String guideSourceLabel(String langCode, String rawSource) {
    final normalized = rawSource.trim().toLowerCase();
    if (normalized.isEmpty) return '';
    if (normalized.contains('heuristica') ||
        normalized.contains('local') ||
        normalized.contains('respaldo') ||
        normalized.contains('fallback') ||
        normalized.contains('regla') ||
        normalized.contains('base_sin_incidentes')) {
      return t(langCode, 'guide_source_local');
    }
    if (normalized == 'ia' ||
        normalized == 'ai' ||
        normalized.contains('gemini') ||
        normalized.contains('vertex') ||
        normalized.contains('llm') ||
        RegExp(r'(^|[^a-z])(ia|ai)([^a-z]|$)').hasMatch(normalized)) {
      return t(langCode, 'guide_source_ai');
    }
    return t(langCode, 'guide_source_local');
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

  /// Adapta grafías del maya yucateco ('x' -> 'sh', saltillos "'") para que
  /// un motor TTS en español mexicano (es-MX) lo pronuncie con fluidez sin deletrear.
  static String normalizarFoneticaMaya(String texto) =>
      _normalizarFoneticaMayaImpl(texto);
}

/// Adapta grafías del maya yucateco ('x' -> 'sh', saltillos "'") para que
/// un motor TTS en español mexicano (es-MX) lo pronuncie con fluidez sin deletrear.
String normalizarFoneticaMaya(String texto) =>
    _normalizarFoneticaMayaImpl(texto);

String _normalizarFoneticaMayaImpl(String texto) {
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
