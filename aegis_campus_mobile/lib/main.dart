import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'accessibility_theme.dart';
import 'guia_asistente_screen.dart';
import 'l10n/app_language.dart';
import 'language_selection_screen.dart';
import 'web_download_stub.dart'
    if (dart.library.js_interop) 'web_download_web.dart';

/// URL base del servidor Aegis Campus Web (configurable vía --dart-define=API_BASE_URL=...)
const String kBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://aegis-campus-producci-n.onrender.com',
);

void main() {
  runApp(const AegisCampusApp());
}

class AegisCampusApp extends StatefulWidget {
  const AegisCampusApp({super.key});

  @override
  State<AegisCampusApp> createState() => _AegisCampusAppState();
}

class _AegisCampusAppState extends State<AegisCampusApp> {
  final ValueNotifier<bool> _highContrastNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> _languageNotifier = ValueNotifier<String>('es');

  @override
  void dispose() {
    _highContrastNotifier.dispose();
    _languageNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _highContrastNotifier,
      builder: (context, manualHighContrast, _) {
        return MaterialApp(
          title: 'Aegis Campus',
          debugShowCheckedModeBanner: false,
          theme: manualHighContrast
              ? AegisThemes.highContrast
              : AegisThemes.standard,
          highContrastTheme: AegisThemes.highContrast,
          home: LanguageSelectionScreen(
            languageNotifier: _languageNotifier,
            highContrastNotifier: _highContrastNotifier,
            onLanguageSelectedBuilder: (_) => ReportarEmergenciaScreen(
              highContrastNotifier: _highContrastNotifier,
              languageNotifier: _languageNotifier,
            ),
          ),
        );
      },
    );
  }
}

class ReportarEmergenciaScreen extends StatefulWidget {
  const ReportarEmergenciaScreen({
    super.key,
    required this.highContrastNotifier,
    required this.languageNotifier,
  });

  final ValueNotifier<bool> highContrastNotifier;
  final ValueNotifier<String> languageNotifier;

  @override
  State<ReportarEmergenciaScreen> createState() =>
      _ReportarEmergenciaScreenState();
}

class _ReportarEmergenciaScreenState extends State<ReportarEmergenciaScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descripcionController = TextEditingController();
  final _telefonoController = TextEditingController();

  // Motores de accesibilidad por voz (STT / TTS)
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechInitialized = false;
  bool _isListening = false;
  String _speechLocaleId = 'es_MX';
  String _textoBasePrevio = '';
  bool _ttsConfigured = false;

  int _tabIndex = 0;
  String? _zonaSeleccionada;
  String? _tipoSeleccionado;
  String _severidadSeleccionada = 'MEDIA';
  bool _isLoading = false;

  static const List<String> _zonasCampus = [
    'Edificio E - Fisioterapia (PB)',
    'Edificio E - Centro de Cómputo (PA)',
    'Edificio D - Lab. Gastronomía',
    'Edificio B - Biblioteca / CAE',
    'Edificio I - Taller de Diseño',
    'Edificio H - Aulas y Cubículos',
    'Zona 1 - Alberca (PB)',
    'Zona 1 - Gimnasio (PA)',
    'Zona 2 - Campo Deportivo',
    'Zona 3 - Cancha de Usos Múltiples',
    'Estacionamiento Norte (Círculo - Campo)',
    'Estacionamiento Central (Triángulo - Edificios)',
    'Estacionamiento Sur-Oeste (Cuadrado - Diseño)',
  ];

  static const List<Map<String, String>> _tiposIncidente = [
    {'value': 'Medica', 'label': 'Emergencia Médica'},
    {'value': 'Seguridad', 'label': 'Seguridad / Vigilancia'},
    {'value': 'Incendio', 'label': 'Protección Civil / Incendio'},
    {'value': 'Accesibilidad', 'label': 'Barrera de Accesibilidad / Inclusión'},
  ];

  @override
  void dispose() {
    _speech.statusListener = null;
    _speech.errorListener = null;
    _tts.setCompletionHandler(() {});
    _tts.setCancelHandler(() {});
    _speech.stop();
    _tts.stop();
    _descripcionController.dispose();
    _telefonoController.dispose();
    super.dispose();
  }

  bool _esAltoContraste(BuildContext context) {
    return widget.highContrastNotifier.value ||
        MediaQuery.highContrastOf(context);
  }

  void _toggleHighContrast() {
    final nuevoEstado = !widget.highContrastNotifier.value;
    widget.highContrastNotifier.value = nuevoEstado;
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nuevoEstado
              ? 'Modo de alto contraste activado.'
              : 'Modo de alto contraste desactivado.',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _asegurarTtsConfigurado() async {
    if (_ttsConfigured) return;
    try {
      final isEsMxAvailable = await _tts.isLanguageAvailable('es-MX');
      if (isEsMxAvailable == true) {
        await _tts.setLanguage('es-MX');
      } else {
        await _tts.setLanguage('es-ES');
      }
      await _tts.setSpeechRate(0.47);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
      _ttsConfigured = true;
    } catch (_) {
      // Continuar de forma segura si la plataforma no expone TTS nativo
    }
  }

  String _normalizarTexto(String texto) {
    const mapa = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ü': 'u',
      'ñ': 'n',
    };
    final lower = texto.toLowerCase();
    final buffer = StringBuffer();
    for (int i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buffer.write(mapa[ch] ?? ch);
    }
    return buffer.toString();
  }

  /// Pre-selección asistida no intrusiva si el usuario aún no eligió tipo de incidente.
  void _sugerirTipoDesdeDictado(String texto) {
    if (_tipoSeleccionado != null || texto.trim().isEmpty) return;

    final norm = _normalizarTexto(texto);
    String? sugerido;

    const kwAccesibilidad = [
      'rampa',
      'silla de ruedas',
      'elevador',
      'ascensor',
      'muletas',
      'baston',
      'discapacidad',
      'accesibilidad',
    ];
    const kwMedica = [
      'desmayo',
      'inconsciente',
      'sangre',
      'sangrado',
      'herido',
      'alergia',
      'convulsion',
      'fractura',
    ];
    const kwIncendio = ['humo', 'fuego', 'incendio', 'flama', 'gas'];

    if (kwAccesibilidad.any(norm.contains)) {
      sugerido = 'Accesibilidad';
    } else if (kwMedica.any(norm.contains)) {
      sugerido = 'Medica';
    } else if (kwIncendio.any(norm.contains)) {
      sugerido = 'Incendio';
    }

    if (sugerido != null && mounted) {
      setState(() {
        _tipoSeleccionado = sugerido;
      });
    }
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'done' || status == 'notListening') {
      if (_isListening) {
        setState(() {
          _isListening = false;
        });
        _sugerirTipoDesdeDictado(_descripcionController.text);
      }
    }
  }

  void _onSpeechError(SpeechRecognitionError error) {
    if (!mounted) return;
    setState(() {
      _isListening = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'No se pudo continuar el dictado por voz (${error.errorMsg}). Puedes escribir los detalles manualmente.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _alternarDictadoPorVoz() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) {
        setState(() {
          _isListening = false;
        });
        _sugerirTipoDesdeDictado(_descripcionController.text);
      }
      return;
    }

    // Evitar colisión de audio entre TTS y micrófono
    await _tts.stop();

    if (!_speechInitialized) {
      try {
        final disponible = await _speech.initialize(
          onStatus: _onSpeechStatus,
          onError: _onSpeechError,
        );

        if (!disponible) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El reconocimiento de voz no está disponible o el permiso de micrófono fue denegado.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        _speechInitialized = true;
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No fue posible inicializar el micrófono en este dispositivo.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    // Seleccionar locale STT según idioma activo ('en' -> en_US, 'es'/'yua' -> es_MX)
    final langActivo = widget.languageNotifier.value;
    final targetPrefix = langActivo == 'en' ? 'en' : 'es';
    final preferredId = langActivo == 'en' ? 'en_us' : 'es_mx';
    final locales = await _speech.locales();
    final exactMatch = locales.where(
      (l) => l.localeId.toLowerCase().replaceAll('-', '_') == preferredId,
    );
    if (exactMatch.isNotEmpty) {
      _speechLocaleId = exactMatch.first.localeId;
    } else {
      final fallback = locales.where(
        (l) => l.localeId.toLowerCase().startsWith(targetPrefix),
      );
      _speechLocaleId = fallback.isNotEmpty
          ? fallback.first.localeId
          : (langActivo == 'en' ? 'en_US' : 'es_MX');
    }

    _textoBasePrevio = _descripcionController.text.trim();
    HapticFeedback.mediumImpact();

    if (mounted) {
      setState(() {
        _isListening = true;
      });
    }

    _speech.statusListener = _onSpeechStatus;
    _speech.errorListener = _onSpeechError;

    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: _speechLocaleId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
      onResult: (result) {
        if (!mounted) return;
        final combinado = _textoBasePrevio.isEmpty
            ? result.recognizedWords.trim()
            : '$_textoBasePrevio ${result.recognizedWords.trim()}'.trim();
        final truncado =
            combinado.length > 300 ? combinado.substring(0, 300) : combinado;

        _descripcionController.value = TextEditingValue(
          text: truncado,
          selection: TextSelection.collapsed(offset: truncado.length),
        );

        if (result.finalResult) {
          setState(() {
            _isListening = false;
          });
          _sugerirTipoDesdeDictado(truncado);
        }
      },
    );
  }

  void _mostrarModalSuscripcion() {
    final isHighContrast = _esAltoContraste(context);
    final lang = widget.languageNotifier.value;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: isHighContrast
            ? const BorderSide(color: AegisThemes.hcText, width: 2)
            : BorderSide.none,
      ),
      builder: (_) => _SuscripcionAlertasSheet(
        isHighContrast: isHighContrast,
        lang: lang,
      ),
    );
  }

  Future<void> _mostrarModalConfirmacionGuia({
    required String incidenteId,
    required String instruccionesPreliminares,
  }) async {
    await _asegurarTtsConfigurado();
    if (!mounted) return;

    final isHighContrast = _esAltoContraste(context);
    final cs = Theme.of(context).colorScheme;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: isHighContrast
            ? const BorderSide(color: AegisThemes.hcText, width: 2)
            : BorderSide.none,
      ),
      builder: (sheetContext) {
        return _ConfirmacionGuiaSheet(
          incidenteId: incidenteId,
          instruccionesPreliminares: instruccionesPreliminares,
          tts: _tts,
          isHighContrast: isHighContrast,
          lang: widget.languageNotifier.value,
        );
      },
    );
  }

  Future<void> _enviarReporte() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_isListening) {
      await _speech.stop();
      if (!mounted) return;
      setState(() {
        _isListening = false;
      });
    }

    setState(() {
      _isLoading = true;
    });

    final telefonoInput = _telefonoController.text.trim();
    final payload = {
      'nombre_reportante': 'Anónimo',
      'telefono': telefonoInput.isEmpty ? 'Anónimo' : telefonoInput,
      'tipo_emergencia': _tipoSeleccionado,
      'severidad': _severidadSeleccionada,
      'zona_id': _zonaSeleccionada,
      'descripcion': _descripcionController.text.trim(),
      'idioma': widget.languageNotifier.value,
      'nivel_lectura': 'sencillo',
      'coordenadas': {
        'lat': 21.0475,
        'lng': -89.6322,
      },
      // Aliases de compatibilidad directa
      'zona': _zonaSeleccionada,
      'prioridad': _severidadSeleccionada,
      'detalles': _descripcionController.text.trim(),
    };

    try {
      final response = await http
          .post(
            Uri.parse('$kBaseUrl/api/v1/incidentes'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 60));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final incidenteId =
            (data['incidente'] as Map<String, dynamic>?)?['id']?.toString() ??
                'Registrado';
        final instruccionesPreliminares =
            data['instrucciones_preliminares']?.toString() ??
                'Mantenga la calma en una zona segura. El centro de monitoreo fue notificado y personal del campus va en camino.';

        _descripcionController.clear();
        _telefonoController.clear();
        setState(() {
          _zonaSeleccionada = null;
          _tipoSeleccionado = null;
          _severidadSeleccionada = 'MEDIA';
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _formKey.currentState?.reset();
          }
        });

        await _mostrarModalConfirmacionGuia(
          incidenteId: incidenteId,
          instruccionesPreliminares: instruccionesPreliminares,
        );
      } else {
        String errorMsg = 'Error al enviar reporte (${response.statusCode})';
        try {
          final errJson = jsonDecode(response.body);
          if (errJson['error'] != null) {
            errorMsg = errJson['error'].toString();
          }
        } catch (_) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de conexión con el servidor: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildFieldLabel(
    BuildContext context,
    String label, {
    required String lang,
    bool isRequired = false,
  }) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ExcludeSemantics(
        child: RichText(
          text: TextSpan(
            text: label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
            children: isRequired
                ? [
                    TextSpan(
                      text: ' *',
                      style: TextStyle(
                        color: cs.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ]
                : [
                    TextSpan(
                      text: ' ${AppStrings.t(lang, 'optional_label')}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.normal,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrioridadRail(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    final opciones = [
      {
        'val': 'BAJA',
        'label': AppStrings.t(lang, 'prio_low'),
        'color': isHighContrast
            ? AegisThemes.hcFocus
            : const Color(0xFF1A73E8),
      },
      {
        'val': 'MEDIA',
        'label': AppStrings.t(lang, 'prio_med'),
        'color': isHighContrast
            ? AegisThemes.hcAccent
            : const Color(0xFFE37400),
      },
      {
        'val': 'ALTA',
        'label': AppStrings.t(lang, 'prio_high'),
        'color': isHighContrast
            ? AegisThemes.hcError
            : const Color(0xFFC5221F),
      },
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: isHighContrast
            ? Border.all(color: cs.outline, width: 2)
            : null,
      ),
      child: Row(
        children: opciones.map((opcion) {
          final val = opcion['val'] as String;
          final label = opcion['label'] as String;
          final dotColor = opcion['color'] as Color;
          final isSelected = _severidadSeleccionada == val;

          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: '${AppStrings.t(lang, 'field_priority')} $label',
              hint: isSelected
                  ? 'Seleccionada actualmente'
                  : 'Toca dos veces para seleccionar prioridad $label',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _severidadSeleccionada = val;
                    });
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isHighContrast
                                ? AegisThemes.hcAccent
                                : cs.surface)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: isSelected && isHighContrast
                            ? Border.all(
                                color: AegisThemes.hcFocus,
                                width: 2.5,
                              )
                            : null,
                        boxShadow: isSelected && !isHighContrast
                            ? const [
                                BoxShadow(
                                  color: Color(0x0A000000),
                                  blurRadius: 2,
                                  offset: Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ExcludeSemantics(
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected && isHighContrast
                                    ? Colors.black
                                    : dotColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? (isHighContrast
                                        ? Colors.black
                                        : cs.onSurface)
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Future<void> _cambiarTab(int nuevoIndice) async {
    if (_tabIndex == nuevoIndice) return;
    await _speech.stop();
    await _tts.stop();
    HapticFeedback.selectionClick();
    if (mounted) {
      setState(() {
        _isListening = false;
        _tabIndex = nuevoIndice;
      });
    }
  }

  Widget _buildNavigationTabs(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tabs = [
      {
        'index': 0,
        'label': AppStrings.t(lang, 'tab_report'),
        'icon': Icons.emergency_outlined,
      },
      {
        'index': 1,
        'label': AppStrings.t(lang, 'tab_guide'),
        'icon': Icons.support_agent_rounded,
      },
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: isHighContrast ? Border.all(color: cs.outline, width: 2) : null,
      ),
      child: Row(
        children: tabs.map((tab) {
          final idx = tab['index'] as int;
          final label = tab['label'] as String;
          final icon = tab['icon'] as IconData;
          final isSelected = _tabIndex == idx;

          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: label,
              hint: isSelected
                  ? 'Pestaña activa'
                  : 'Toca dos veces para cambiar a $label',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _cambiarTab(idx),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isHighContrast
                                ? AegisThemes.hcAccent
                                : cs.primary)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: isSelected && isHighContrast
                            ? Border.all(
                                color: AegisThemes.hcFocus,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              icon,
                              size: 16,
                              color: isSelected
                                  ? (isHighContrast
                                      ? Colors.black
                                      : cs.onPrimary)
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: isSelected
                                    ? (isHighContrast
                                        ? Colors.black
                                        : cs.onPrimary)
                                    : cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isHighContrast = _esAltoContraste(context);
    final cs = Theme.of(context).colorScheme;

    return ValueListenableBuilder<String>(
      valueListenable: widget.languageNotifier,
      builder: (context, lang, _) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: cs.outline,
                        width: isHighContrast ? 2.0 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Cabecera Integrada: Identidad + Idioma + Alto Contraste + Alertas (>=48dp)
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  ExcludeSemantics(
                                    child: Icon(
                                      Icons.shield_outlined,
                                      color: cs.primary,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        MediaQuery.sizeOf(context).width < 420
                                            ? 'Aegis Campus'
                                            : 'Aegis Campus • UVM Mérida',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => showLanguagePickerModal(
                                context,
                                languageNotifier: widget.languageNotifier,
                                isHighContrast: isHighContrast,
                              ),
                              tooltip: AppStrings.t(lang, 'language_tooltip'),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: Icon(
                                Icons.language,
                                color: cs.primary,
                              ),
                            ),
                            IconButton(
                              onPressed: _toggleHighContrast,
                              tooltip: AppStrings.t(
                                lang,
                                'high_contrast_tooltip',
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: Icon(
                                Icons.contrast,
                                color: cs.primary,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _mostrarModalSuscripcion,
                              icon: ExcludeSemantics(
                                child: Icon(
                                  Icons.notifications_none_rounded,
                                  size: 18,
                                  color: cs.primary,
                                ),
                              ),
                              label: Text(
                                AppStrings.t(lang, 'header_alerts'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: cs.primary,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                tapTargetSize: MaterialTapTargetSize.padded,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Navegación accesible por pestañas (>=48dp)
                        _buildNavigationTabs(context, isHighContrast, lang),
                        const SizedBox(height: 20),

                        if (_tabIndex == 1)
                          GuiaAsistenteScreen(
                            baseUrl: kBaseUrl,
                            isHighContrast: isHighContrast,
                            languageNotifier: widget.languageNotifier,
                            speech: _speech,
                            tts: _tts,
                            onEnsureTtsConfigured: _asegurarTtsConfigurado,
                          )
                        else
                          Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Título Principal con semántica de encabezado
                                Semantics(
                                  header: true,
                                  child: Text(
                                    AppStrings.t(lang, 'report_title'),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurface,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),

                      // Subtítulo
                      Text(
                        AppStrings.t(lang, 'report_subtitle'),
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Campo: Ubicación en el campus
                      _buildFieldLabel(
                        context,
                        AppStrings.t(lang, 'field_zone'),
                        lang: lang,
                        isRequired: true,
                      ),
                      Semantics(
                        label:
                            '${AppStrings.t(lang, 'field_zone')}, ${AppStrings.t(lang, 'required_semantics')}',
                        hint: AppStrings.t(lang, 'field_zone_hint'),
                        child: DropdownButtonFormField<String>(
                          initialValue: _zonaSeleccionada,
                          isExpanded: true,
                          menuMaxHeight: 350.0,
                          dropdownColor: cs.surface,
                          decoration: AegisThemes.inputDecoration(
                            context,
                            isHighContrast: isHighContrast,
                            hintText: AppStrings.t(lang, 'field_zone_hint'),
                          ),
                          items: _zonasCampus.map((zona) {
                            return DropdownMenuItem<String>(
                              value: zona,
                              child: Text(
                                AppStrings.zoneLabel(lang, zona),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurface,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              _zonaSeleccionada = val;
                            });
                          },
                          validator: (val) {
                            if (val == null || val.isEmpty) {
                              return AppStrings.t(lang, 'field_zone_error');
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Campo: Tipo de incidente
                      _buildFieldLabel(
                        context,
                        AppStrings.t(lang, 'field_type'),
                        lang: lang,
                        isRequired: true,
                      ),
                      Semantics(
                        label:
                            '${AppStrings.t(lang, 'field_type')}, ${AppStrings.t(lang, 'required_semantics')}',
                        hint: AppStrings.t(lang, 'field_type_hint'),
                        child: DropdownButtonFormField<String>(
                          initialValue: _tipoSeleccionado,
                          isExpanded: true,
                          menuMaxHeight: 250.0,
                          dropdownColor: cs.surface,
                          decoration: AegisThemes.inputDecoration(
                            context,
                            isHighContrast: isHighContrast,
                            hintText: AppStrings.t(lang, 'field_type_hint'),
                          ),
                          items: _tiposIncidente.map((tipo) {
                            final val = tipo['value']!;
                            return DropdownMenuItem<String>(
                              value: val,
                              child: Text(
                                AppStrings.t(lang, 'type_$val'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurface,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() {
                              _tipoSeleccionado = val;
                            });
                          },
                          validator: (val) {
                            if (val == null || val.isEmpty) {
                              return AppStrings.t(lang, 'field_type_error');
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Campo: Prioridad (Segmented Control accesible >=48dp)
                      _buildFieldLabel(
                        context,
                        AppStrings.t(lang, 'field_priority'),
                        lang: lang,
                        isRequired: true,
                      ),
                      _buildPrioridadRail(context, isHighContrast, lang),
                      const SizedBox(height: 16),

                      // Campo: Detalles de la situación + Botón Dictar por voz (STT)
                      _buildFieldLabel(
                        context,
                        AppStrings.t(lang, 'field_details'),
                        lang: lang,
                      ),
                      Semantics(
                        label:
                            '${AppStrings.t(lang, 'field_details')}, ${AppStrings.t(lang, 'optional_semantics')}',
                        hint: AppStrings.t(lang, 'field_details_hint'),
                        child: TextFormField(
                          controller: _descripcionController,
                          maxLines: 3,
                          maxLength: 300,
                          style: TextStyle(fontSize: 14, color: cs.onSurface),
                          decoration: AegisThemes.inputDecoration(
                            context,
                            isHighContrast: isHighContrast,
                            hintText: AppStrings.t(lang, 'field_details_hint'),
                          ).copyWith(counterText: ''),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: double.infinity,
                          minHeight: 48,
                        ),
                        child: OutlinedButton.icon(
                          onPressed: _alternarDictadoPorVoz,
                          icon: ExcludeSemantics(
                            child: Icon(
                              _isListening
                                  ? Icons.stop_circle_outlined
                                  : Icons.mic_none_rounded,
                              size: 20,
                              color: _isListening ? cs.error : cs.primary,
                            ),
                          ),
                          label: Text(
                            _isListening
                                ? AppStrings.t(lang, 'btn_voice_stop')
                                : AppStrings.t(lang, 'btn_voice_dictate'),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _isListening ? cs.error : cs.onSurface,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),
                            side: BorderSide(
                              color: _isListening ? cs.error : cs.outline,
                              width: isHighContrast || _isListening
                                  ? 2.0
                                  : 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Campo: Teléfono de contacto
                      _buildFieldLabel(
                        context,
                        AppStrings.t(lang, 'field_phone'),
                        lang: lang,
                      ),
                      Semantics(
                        label:
                            '${AppStrings.t(lang, 'field_phone')}, ${AppStrings.t(lang, 'optional_semantics')}',
                        hint: AppStrings.t(lang, 'field_phone_hint'),
                        child: TextFormField(
                          controller: _telefonoController,
                          keyboardType: TextInputType.phone,
                          maxLength: 30,
                          style: TextStyle(fontSize: 14, color: cs.onSurface),
                          decoration: AegisThemes.inputDecoration(
                            context,
                            isHighContrast: isHighContrast,
                            hintText: AppStrings.t(lang, 'field_phone_hint'),
                          ).copyWith(counterText: ''),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Botón de Envío (>=52dp sin techo fijo para escalado de fuente 200%)
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: double.infinity,
                          minHeight: 52,
                        ),
                        child: FilledButton(
                          onPressed: _isLoading ? null : _enviarReporte,
                          style: FilledButton.styleFrom(
                            backgroundColor: cs.primary,
                            foregroundColor: cs.onPrimary,
                            disabledBackgroundColor:
                                cs.primary.withValues(alpha: 0.55),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            elevation: 0,
                          ),
                          child: _isLoading
                              ? SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: cs.onPrimary,
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : Text(
                                  AppStrings.t(lang, 'btn_send_report'),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                          ],
                        ),
                      ),
                  if (kIsWeb) ...[
                    const SizedBox(height: 24),
                    _buildWebApkBanner(context, isHighContrast, lang),
                  ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
      },
    );
  }

  Widget _buildWebApkBanner(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    const apkUrl = '$kBaseUrl/downloads/aegis-campus.apk';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isHighContrast
            ? AegisThemes.hcSurface
            : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: cs.outline,
          width: isHighContrast ? 2.0 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.android_rounded,
                  color: cs.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppStrings.t(lang, 'web_apk_title'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            AppStrings.t(lang, 'web_apk_subtitle'),
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => openExternalUrl(apkUrl),
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.download_rounded, size: 18),
                  ),
                  label: Text(
                    AppStrings.t(lang, 'web_apk_btn'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: cs.onPrimary,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => _mostrarDialogoQrApk(context, apkUrl, lang),
                icon: ExcludeSemantics(
                  child: Icon(
                    Icons.qr_code_2_rounded,
                    size: 18,
                    color: cs.primary,
                  ),
                ),
                label: Text(
                  AppStrings.t(lang, 'web_apk_qr_btn'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  side: BorderSide(
                    color: cs.outline,
                    width: isHighContrast ? 2.0 : 1.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _mostrarDialogoQrApk(
    BuildContext context,
    String apkUrl,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    final qrUrl =
        'https://api.qrserver.com/v1/create-qr-code/?size=220x220&data=${Uri.encodeComponent(apkUrl)}';

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cs.surface,
        title: Text(
          AppStrings.t(lang, 'web_apk_qr_title'),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Image.network(
                qrUrl,
                width: 200,
                height: 200,
                fit: BoxFit.contain,
                semanticLabel: AppStrings.t(lang, 'web_apk_qr_title'),
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 200,
                  height: 200,
                  child: Center(
                    child: Icon(Icons.qr_code_2_rounded, size: 64),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppStrings.t(lang, 'web_apk_qr_hint'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppStrings.t(lang, 'close_tooltip')),
          ),
        ],
      ),
    );
  }
}

/// Hoja modal persistente y accesible que muestra la confirmación de folio,
/// consulta las instrucciones personalizadas de Gemini (polling 2s x 3)
/// y gestiona la lectura en voz alta respetando TalkBack/VoiceOver.
class _ConfirmacionGuiaSheet extends StatefulWidget {
  const _ConfirmacionGuiaSheet({
    required this.incidenteId,
    required this.instruccionesPreliminares,
    required this.tts,
    required this.isHighContrast,
    required this.lang,
  });

  final String incidenteId;
  final String instruccionesPreliminares;
  final FlutterTts tts;
  final bool isHighContrast;
  final String lang;

  @override
  State<_ConfirmacionGuiaSheet> createState() => _ConfirmacionGuiaSheetState();
}

class _ConfirmacionGuiaSheetState extends State<_ConfirmacionGuiaSheet> {
  late String _instruccionesActuales;
  int? _nivelUrgencia;
  String? _categoriaSugerida;
  bool _esBarreraAccesibilidad = false;
  bool _consultandoGemini = true;
  bool _guiaGeminiLista = false;
  bool _isSpeaking = false;
  bool _inicioEjecutado = false;
  String? _pollingErrorKey;

  void _configurarTtsHandlers() {
    widget.tts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
      }
    });
    widget.tts.setCancelHandler(() {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _instruccionesActuales = widget.instruccionesPreliminares;
    _configurarTtsHandlers();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_inicioEjecutado) {
      _inicioEjecutado = true;
      final lectorSistemaActivo = MediaQuery.accessibleNavigationOf(context);
      _ejecutarFlujoGuia(lectorSistemaActivo: lectorSistemaActivo);
    }
  }

  @override
  void dispose() {
    widget.tts.setCompletionHandler(() {});
    widget.tts.setCancelHandler(() {});
    widget.tts.stop();
    super.dispose();
  }

  Future<void> _hablarTexto(String texto) async {
    try {
      if (!mounted) return;
      _configurarTtsHandlers();
      setState(() {
        _isSpeaking = true;
      });
      await hablarSegunIdioma(widget.tts, texto, widget.lang);
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
      }
    }
  }

  Future<void> _detenerLectura() async {
    await widget.tts.stop();
    if (mounted) {
      setState(() {
        _isSpeaking = false;
      });
    }
  }

  Future<void> _ejecutarFlujoGuia({required bool lectorSistemaActivo}) async {
    // Regla de coexistencia: si TalkBack/VoiceOver NO está activo, inicia confirmación Fase 1
    // y espera su finalización antes de reproducir la Fase 2.
    Future<void>? fase1TtsFuture;
    if (!lectorSistemaActivo) {
      final msgConfirm = widget.lang == 'en'
          ? 'Report submitted. Folio ${widget.incidenteId}. Checking safety instructions.'
          : '${AppStrings.t(widget.lang, 'confirm_title')}. Folio ${widget.incidenteId}.';
      fase1TtsFuture = _hablarTexto(msgConfirm);
    }

    // Polling máximo 6 intentos con backoff progresivo hacia GET /api/v1/incidentes/:id/instrucciones
    const delaysSeconds = [2, 2, 3, 3, 4, 4];
    String? errorKey;

    for (final delaySeconds in delaysSeconds) {
      if (!mounted) return;
      await Future<void>.delayed(Duration(seconds: delaySeconds));
      if (!mounted) return;

      try {
        final uri = Uri.parse(
          '$kBaseUrl/api/v1/incidentes/${Uri.encodeComponent(widget.incidenteId)}/instrucciones',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final jsonMap = jsonDecode(res.body) as Map<String, dynamic>;
          if (jsonMap['listo'] == true && jsonMap['analisis_ia'] is Map) {
            final ia = jsonMap['analisis_ia'] as Map<String, dynamic>;
            final nuevasInstrucciones =
                ia['instrucciones_usuario']?.toString().trim();
            if (mounted) {
              setState(() {
                if (nuevasInstrucciones != null &&
                    nuevasInstrucciones.isNotEmpty) {
                  _instruccionesActuales = nuevasInstrucciones;
                }
                _nivelUrgencia = (ia['nivel_urgencia'] as num?)?.toInt();
                _categoriaSugerida = ia['categoria_sugerida']?.toString();
                _esBarreraAccesibilidad =
                    ia['es_barrera_accesibilidad'] == true;
                _guiaGeminiLista = true;
                _consultandoGemini = false;
                _pollingErrorKey = null;
              });
            }
            if (!lectorSistemaActivo && mounted) {
              if (fase1TtsFuture != null) {
                await fase1TtsFuture;
              }
              if (mounted) {
                await _hablarTexto(_instruccionesActuales);
              }
            }
            return;
          }
        } else if (res.statusCode == 404) {
          errorKey = 'confirm_polling_not_found';
          break;
        } else if (res.statusCode == 429) {
          errorKey = 'confirm_polling_rate_limit';
        } else if (res.statusCode >= 500) {
          errorKey = 'confirm_polling_server_error';
        }
      } catch (_) {
        errorKey = 'confirm_polling_server_error';
      }
    }

    // Fallback local si Gemini aún no terminó o falló tras los 6 intentos
    if (mounted) {
      setState(() {
        _consultandoGemini = false;
        _pollingErrorKey = errorKey ?? 'confirm_polling_fallback';
      });
      if (!lectorSistemaActivo) {
        if (fase1TtsFuture != null) {
          await fase1TtsFuture;
        }
        if (mounted) {
          await _hablarTexto(_instruccionesActuales);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lectorSistemaActivo = MediaQuery.accessibleNavigationOf(context);
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final lang = widget.lang;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: 24 + bottomPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      AppStrings.t(lang, 'confirm_title'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    widget.tts.stop();
                    Navigator.of(context).pop();
                  },
                  tooltip: AppStrings.t(lang, 'close_tooltip'),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(Icons.close, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Folio y badges de triaje IA
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  label: Text(
                    'Folio: ${widget.incidenteId}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  backgroundColor: cs.surfaceContainerHighest,
                  side: BorderSide(
                    color: cs.outline,
                    width: widget.isHighContrast ? 2 : 1,
                  ),
                ),
                if (_nivelUrgencia != null)
                  Chip(
                    label: Text(
                      'Urgencia $_nivelUrgencia/5${_categoriaSugerida != null ? ' • $_categoriaSugerida' : ''}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: widget.isHighContrast
                            ? Colors.black
                            : cs.onPrimaryContainer,
                      ),
                    ),
                    backgroundColor: widget.isHighContrast
                        ? AegisThemes.hcAccent
                        : cs.primaryContainer,
                  ),
                if (_esBarreraAccesibilidad)
                  Chip(
                    label: Text(
                      'Accesibilidad ODS 10/11',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: widget.isHighContrast
                            ? Colors.black
                            : cs.onSecondaryContainer,
                      ),
                    ),
                    backgroundColor: widget.isHighContrast
                        ? AegisThemes.hcFocus
                        : cs.secondaryContainer,
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // Contenedor con liveRegion para TalkBack / VoiceOver
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: cs.outline,
                    width: widget.isHighContrast ? 2.0 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (_consultandoGemini) ...[
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              AppStrings.t(lang, 'confirm_polling'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ] else ...[
                          ExcludeSemantics(
                            child: Icon(
                              Icons.health_and_safety_outlined,
                              size: 18,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _guiaGeminiLista
                                  ? AppStrings.t(lang, 'confirm_instructions_ia')
                                  : AppStrings.t(lang, 'confirm_instructions'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _instruccionesActuales,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.45,
                        color: cs.onSurface,
                      ),
                    ),
                    if (!_consultandoGemini &&
                        !_guiaGeminiLista &&
                        _pollingErrorKey != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.t(lang, _pollingErrorKey!),
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Controles grandes (>=48dp) de Lectura en Voz Alta (TTS)
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: 48,
              ),
              child: OutlinedButton.icon(
                onPressed: _isSpeaking
                    ? _detenerLectura
                    : () => _hablarTexto(_instruccionesActuales),
                icon: ExcludeSemantics(
                  child: Icon(
                    _isSpeaking
                        ? Icons.stop_rounded
                        : Icons.volume_up_rounded,
                    color: cs.primary,
                  ),
                ),
                label: Text(
                  _isSpeaking
                      ? AppStrings.t(lang, 'confirm_stop_tts')
                      : (lectorSistemaActivo
                          ? AppStrings.t(lang, 'confirm_play_tts')
                          : AppStrings.t(lang, 'confirm_repeat')),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 48),
                  side: BorderSide(
                    color: cs.outline,
                    width: widget.isHighContrast ? 2 : 1.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: 52,
              ),
              child: FilledButton(
                onPressed: () {
                  widget.tts.stop();
                  Navigator.of(context).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  AppStrings.t(lang, 'confirm_understood'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hoja modal con ciclo de vida propio para suscribirse a alertas de seguridad.
/// Gestiona el [TextEditingController] en initState/dispose para evitar fugas o
/// uso tras la liberación durante la animación de cierre.
class _SuscripcionAlertasSheet extends StatefulWidget {
  const _SuscripcionAlertasSheet({
    required this.isHighContrast,
    required this.lang,
  });

  final bool isHighContrast;
  final String lang;

  @override
  State<_SuscripcionAlertasSheet> createState() =>
      _SuscripcionAlertasSheetState();
}

class _SuscripcionAlertasSheetState extends State<_SuscripcionAlertasSheet> {
  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  late final TextEditingController _emailSubController;
  bool _isSubscribing = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _emailSubController = TextEditingController();
  }

  @override
  void dispose() {
    _emailSubController.dispose();
    super.dispose();
  }

  Future<void> _suscribirse() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final email = _emailSubController.text.trim();

    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      setState(() {
        _errorMsg = AppStrings.t(widget.lang, 'alerts_email_invalid');
      });
      return;
    }

    setState(() {
      _isSubscribing = true;
      _errorMsg = null;
    });

    try {
      final response = await http
          .post(
            Uri.parse('$kBaseUrl/api/v1/suscriptores'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 60));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.t(widget.lang, 'alerts_subscribe_success'),
              style: TextStyle(
                color: widget.isHighContrast ? Colors.black : Colors.white,
                fontWeight:
                    widget.isHighContrast ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            backgroundColor: widget.isHighContrast
                ? AegisThemes.hcSuccess
                : const Color(0xFF137333),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        String errorMsg =
            '${AppStrings.t(widget.lang, 'alerts_subscribe_error')} (${response.statusCode})';
        try {
          final data = jsonDecode(response.body);
          if (data is Map && data['error'] != null) {
            errorMsg = data['error'].toString();
          }
        } catch (_) {}
        setState(() {
          _isSubscribing = false;
          _errorMsg = errorMsg;
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _isSubscribing = false;
        _errorMsg = AppStrings.t(widget.lang, 'alerts_error_timeout');
      });
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      final isNetwork = e is http.ClientException ||
          raw.contains('SocketException') ||
          raw.contains('Failed host lookup') ||
          raw.contains('Connection refused');
      setState(() {
        _isSubscribing = false;
        _errorMsg = AppStrings.t(
          widget.lang,
          isNetwork ? 'alerts_error_network' : 'alerts_error_generic',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: 20 + bottomPadding,
      ),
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
                  AppStrings.t(widget.lang, 'alerts_modal_title'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: AppStrings.t(widget.lang, 'alerts_close_tooltip'),
                constraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
                icon: Icon(
                  Icons.close,
                  size: 22,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            label: AppStrings.t(widget.lang, 'alerts_email_label'),
            hint: AppStrings.t(widget.lang, 'alerts_email_hint'),
            child: TextField(
              controller: _emailSubController,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              onChanged: (_) {
                if (_errorMsg != null) {
                  setState(() {
                    _errorMsg = null;
                  });
                }
              },
              style: TextStyle(fontSize: 14, color: cs.onSurface),
              decoration: AegisThemes.inputDecoration(
                context,
                isHighContrast: widget.isHighContrast,
                hintText: AppStrings.t(widget.lang, 'alerts_email_hint'),
              ),
            ),
          ),
          if (_errorMsg != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.error.withValues(
                    alpha: widget.isHighContrast ? 0.2 : 0.1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: cs.error,
                    width: widget.isHighContrast ? 2 : 1,
                  ),
                ),
                child: Text(
                  _errorMsg!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: widget.isHighContrast ? AegisThemes.hcText : cs.error,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: FilledButton(
              onPressed: _isSubscribing ? null : _suscribirse,
              style: FilledButton.styleFrom(
                backgroundColor: cs.primary,
                foregroundColor: cs.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
                elevation: 0,
              ),
              child: _isSubscribing
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: cs.onPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      AppStrings.t(widget.lang, 'alerts_btn_subscribe'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
