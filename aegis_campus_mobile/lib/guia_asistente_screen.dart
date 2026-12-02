import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'accessibility_theme.dart';
import 'l10n/app_language.dart';

/// Pantalla de Asistente Guía (ODS 10 - Puentes de Oportunidad).
/// Orienta en lenguaje claro sobre derechos universitarios, salud y trámites,
/// con soporte completo de Alto Contraste AAA, dictado STT y lectura TTS.
class GuiaAsistenteScreen extends StatefulWidget {
  const GuiaAsistenteScreen({
    super.key,
    required this.baseUrl,
    required this.isHighContrast,
    required this.languageNotifier,
    required this.speech,
    required this.tts,
    required this.onEnsureTtsConfigured,
  });

  final String baseUrl;
  final bool isHighContrast;
  final ValueNotifier<String> languageNotifier;
  final SpeechToText speech;
  final FlutterTts tts;
  final Future<void> Function() onEnsureTtsConfigured;

  @override
  State<GuiaAsistenteScreen> createState() => _GuiaAsistenteScreenState();
}

class _GuiaAsistenteScreenState extends State<GuiaAsistenteScreen> {
  final TextEditingController _preguntaController = TextEditingController();

  String _nivelSeleccionado = 'sencillo';
  bool _isLoading = false;
  bool _isListening = false;
  bool _speechInitialized = false;
  String _speechLocaleId = 'es_MX';
  String _textoBasePrevio = '';
  bool _isSpeaking = false;

  Map<String, dynamic>? _respuestaGuia;
  String? _errorMsg;

  static const List<Map<String, String>> _idiomas = [
    {'value': 'es', 'label': 'Español'},
    {'value': 'en', 'label': 'English'},
    {'value': 'yua', 'label': "Maaya T'aan"},
  ];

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
    _configurarTtsHandlers();
  }

  @override
  void dispose() {
    widget.speech.statusListener = null;
    widget.speech.errorListener = null;
    widget.tts.setCompletionHandler(() {});
    widget.tts.setCancelHandler(() {});
    widget.speech.stop();
    widget.tts.stop();
    _preguntaController.dispose();
    super.dispose();
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'done' || status == 'notListening') {
      if (_isListening) {
        setState(() {
          _isListening = false;
        });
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
          'No se pudo continuar el dictado por voz (${error.errorMsg}).',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _alternarDictadoPorVoz() async {
    if (_isListening) {
      await widget.speech.stop();
      if (mounted) {
        setState(() {
          _isListening = false;
        });
      }
      return;
    }

    await widget.tts.stop();
    if (mounted) {
      setState(() {
        _isSpeaking = false;
      });
    }

    if (!_speechInitialized) {
      try {
        final disponible = await widget.speech.initialize(
          onStatus: _onSpeechStatus,
          onError: _onSpeechError,
        );

        if (!disponible) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El reconocimiento de voz no está disponible o el permiso fue denegado.',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        final locales = await widget.speech.locales();
        final tieneEsMx = locales.any(
          (l) => l.localeId.toLowerCase().replaceAll('-', '_') == 'es_mx',
        );
        if (tieneEsMx) {
          _speechLocaleId = 'es_MX';
        } else {
          final fallbackEs = locales.where(
            (l) => l.localeId.toLowerCase().startsWith('es'),
          );
          if (fallbackEs.isNotEmpty) {
            _speechLocaleId = fallbackEs.first.localeId;
          }
        }
        _speechInitialized = true;
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No fue posible inicializar el micrófono.'),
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
    final locales = await widget.speech.locales();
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

    _textoBasePrevio = _preguntaController.text.trim();
    HapticFeedback.mediumImpact();

    if (mounted) {
      setState(() {
        _isListening = true;
      });
    }

    widget.speech.statusListener = _onSpeechStatus;
    widget.speech.errorListener = _onSpeechError;

    await widget.speech.listen(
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

        _preguntaController.value = TextEditingValue(
          text: truncado,
          selection: TextSelection.collapsed(offset: truncado.length),
        );

        if (result.finalResult) {
          setState(() {
            _isListening = false;
          });
        }
      },
    );
  }

  String _construirTextoLectura(Map<String, dynamic> data) {
    final explicacion = data['explicacion_clara']?.toString() ?? '';
    final pasos = (data['pasos'] as List<dynamic>? ?? const [])
        .asMap()
        .entries
        .map((e) => '${e.key + 1}. ${e.value}')
        .join('. ');
    final recurso = data['recurso_canalizacion']?.toString() ?? '';
    return '$explicacion. $pasos. $recurso.';
  }

  Future<void> _hablarTexto(String texto) async {
    await widget.onEnsureTtsConfigured();
    try {
      if (!mounted) return;
      _configurarTtsHandlers();
      setState(() {
        _isSpeaking = true;
      });
      await hablarSegunIdioma(
        widget.tts,
        texto,
        widget.languageNotifier.value,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
        });
      }
    }
  }

  Future<void> _detenerVoz() async {
    await widget.tts.stop();
    if (mounted) {
      setState(() {
        _isSpeaking = false;
      });
    }
  }

  Future<void> _obtenerGuiaClara() async {
    final pregunta = _preguntaController.text.trim();
    if (pregunta.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Escribe o dicta tu consulta primero.'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_isListening) {
      await widget.speech.stop();
      if (!mounted) return;
      setState(() {
        _isListening = false;
      });
    }

    await _detenerVoz();
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      final response = await http
          .post(
            Uri.parse('${widget.baseUrl}/api/v1/asistente'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'pregunta': pregunta,
              'perfil': {
                'idioma': widget.languageNotifier.value,
                'nivel': _nivelSeleccionado,
              },
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        setState(() {
          _respuestaGuia = data;
          _isLoading = false;
        });

        final textoCompleto = _construirTextoLectura(data);
        final lectorSistemaActivo = MediaQuery.accessibleNavigationOf(context);
        if (lectorSistemaActivo) {
          SemanticsService.sendAnnouncement(
            View.of(context),
            textoCompleto,
            TextDirection.ltr,
          );
        } else {
          await _hablarTexto(textoCompleto);
        }
      } else {
        String err = 'No se pudo obtener la guía (${response.statusCode}).';
        try {
          final errJson = jsonDecode(response.body) as Map<String, dynamic>;
          if (errJson['error'] != null) {
            err = errJson['error'].toString();
          }
        } catch (_) {}
        setState(() {
          _errorMsg = err;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMsg = 'Error de conexión con el servidor: $e';
        _isLoading = false;
      });
    }
  }

  Widget _buildSectionTitle(String text, {bool excludeSemantics = false}) {
    final cs = Theme.of(context).colorScheme;
    final label = Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: cs.onSurface,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: excludeSemantics ? ExcludeSemantics(child: label) : label,
    );
  }

  Widget _buildLargeChoiceChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final cs = Theme.of(context).colorScheme;
    final hc = widget.isHighContrast;

    return ChoiceChip(
      label: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? (hc ? Colors.black : cs.onPrimary)
                : cs.onSurface,
          ),
        ),
      ),
      selected: selected,
      onSelected: (_) {
        HapticFeedback.selectionClick();
        onSelected();
      },
      selectedColor: hc ? AegisThemes.hcAccent : cs.primary,
      backgroundColor: hc ? AegisThemes.hcSurface : cs.surfaceContainerHighest,
      checkmarkColor: hc ? Colors.black : cs.onPrimary,
      side: BorderSide(
        color: selected
            ? (hc ? AegisThemes.hcFocus : cs.primary)
            : cs.outline,
        width: hc ? 2.0 : 1.2,
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hc = widget.isHighContrast;
    final lang = widget.languageNotifier.value;
    final nivelesLectura = [
      {'value': 'sencillo', 'label': AppStrings.t(lang, 'guide_level_easy')},
      {'value': 'paso_a_paso', 'label': AppStrings.t(lang, 'guide_level_steps')},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            AppStrings.t(lang, 'guide_title'),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: cs.onSurface,
              letterSpacing: -0.3,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          AppStrings.t(lang, 'guide_subtitle'),
          style: TextStyle(
            fontSize: 13,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),

        // Grupo 1: Nivel de lectura
        _buildSectionTitle(AppStrings.t(lang, 'guide_level_label')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: nivelesLectura.map((nivel) {
            return _buildLargeChoiceChip(
              label: nivel['label']!,
              selected: _nivelSeleccionado == nivel['value'],
              onSelected: () {
                setState(() {
                  _nivelSeleccionado = nivel['value']!;
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Grupo 2: Idioma (sincronizado con languageNotifier)
        _buildSectionTitle(AppStrings.t(lang, 'guide_lang_label')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _idiomas.map((idioma) {
            return _buildLargeChoiceChip(
              label: idioma['label']!,
              selected: lang == idioma['value'],
              onSelected: () {
                widget.languageNotifier.value = idioma['value']!;
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 18),

        // Ejemplos rápidos tocables
        _buildSectionTitle(AppStrings.t(lang, 'guide_faq_label')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: AppStrings.quickExamples(lang).map((ejemplo) {
            return Material(
              color: hc ? AegisThemes.hcSurface : cs.surfaceContainerHighest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: cs.outline,
                  width: hc ? 1.8 : 1.0,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _preguntaController.text = ejemplo;
                  });
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Text(
                      ejemplo,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),

        // Campo de consulta
        _buildSectionTitle(
          AppStrings.t(lang, 'guide_question_label'),
          excludeSemantics: true,
        ),
        Semantics(
          label: AppStrings.t(lang, 'guide_question_label'),
          hint: AppStrings.t(lang, 'guide_question_hint'),
          child: TextField(
            controller: _preguntaController,
            maxLines: 3,
            maxLength: 300,
            style: TextStyle(fontSize: 14, color: cs.onSurface),
            decoration: AegisThemes.inputDecoration(
              context,
              isHighContrast: hc,
              hintText: AppStrings.t(lang, 'guide_question_hint'),
            ).copyWith(counterText: ''),
          ),
        ),
        const SizedBox(height: 10),

        // Botón Preguntar por voz (STT >= 48dp)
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
                  : AppStrings.t(lang, 'guide_btn_voice'),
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
                width: hc || _isListening ? 2.0 : 1.2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Botón principal Obtener guía clara (>= 52dp)
        ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: double.infinity,
            minHeight: 52,
          ),
          child: FilledButton.icon(
            onPressed: _isLoading ? null : _obtenerGuiaClara,
            icon: _isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: cs.onPrimary,
                      strokeWidth: 2.2,
                    ),
                  )
                : ExcludeSemantics(
                    child: Icon(Icons.auto_awesome, color: cs.onPrimary),
                  ),
            label: Text(
              _isLoading
                  ? AppStrings.t(lang, 'guide_btn_loading')
                  : AppStrings.t(lang, 'guide_btn_submit'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: cs.primary,
              foregroundColor: cs.onPrimary,
              disabledBackgroundColor: cs.primary.withValues(alpha: 0.55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              elevation: 0,
            ),
          ),
        ),

        if (_errorMsg != null) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.error.withValues(alpha: hc ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cs.error, width: hc ? 2 : 1),
              ),
              child: Text(
                _errorMsg!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: hc ? AegisThemes.hcText : cs.error,
                ),
              ),
            ),
          ),
        ],

        // Tarjetas de respuesta guiada + Controles TTS
        if (_respuestaGuia != null) ...[
          const SizedBox(height: 20),
          _buildRespuestaCards(context, _respuestaGuia!),
        ],
      ],
    );
  }

  Widget _buildRespuestaCards(BuildContext context, Map<String, dynamic> data) {
    final cs = Theme.of(context).colorScheme;
    final hc = widget.isHighContrast;
    final lang = widget.languageNotifier.value;
    final explicacion = data['explicacion_clara']?.toString() ?? '';
    final pasos = data['pasos'] as List<dynamic>? ?? const [];
    final recurso = data['recurso_canalizacion']?.toString() ?? '';
    final fuenteLabel = AppStrings.guideSourceLabel(
      lang,
      data['fuente']?.toString() ?? '',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tarjeta 1: Explicación clara
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.outline, width: hc ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.t(lang, 'guide_card_explanation'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  if (fuenteLabel.isNotEmpty)
                    Text(
                      fuenteLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  explicacion,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
          const SizedBox(height: 12),

          // Tarjeta 2: Lista numerada de pasos
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outline, width: hc ? 2 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.t(lang, 'guide_card_steps'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                ...pasos.asMap().entries.map((entry) {
                  final idx = entry.key + 1;
                  final paso = entry.value.toString();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: hc ? AegisThemes.hcAccent : cs.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '$idx',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: hc ? Colors.black : cs.onPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            paso,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Tarjeta 3: Área de canalización institucional
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hc ? AegisThemes.hcSurface : cs.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: hc ? AegisThemes.hcFocus : cs.outline,
                width: hc ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.support_agent_rounded,
                    color: hc ? AegisThemes.hcFocus : cs.onSecondaryContainer,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.t(lang, 'guide_card_office'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: hc
                              ? AegisThemes.hcFocus
                              : cs.onSecondaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        recurso,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: hc ? AegisThemes.hcText : cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Botones TTS (>= 48dp): Repetir lectura y Detener voz
          Row(
            children: [
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _hablarTexto(_construirTextoLectura(data)),
                    icon: ExcludeSemantics(
                      child: Icon(Icons.volume_up_rounded, color: cs.primary),
                    ),
                    label: Text(
                      AppStrings.t(lang, 'guide_btn_repeat'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      side: BorderSide(
                        color: cs.outline,
                        width: hc ? 2 : 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: OutlinedButton.icon(
                    onPressed: _isSpeaking ? _detenerVoz : null,
                    icon: ExcludeSemantics(
                      child: Icon(
                        Icons.stop_rounded,
                        color: _isSpeaking ? cs.error : cs.onSurfaceVariant,
                      ),
                    ),
                    label: Text(
                      AppStrings.t(lang, 'guide_btn_stop_voice'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _isSpeaking ? cs.error : cs.onSurfaceVariant,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      side: BorderSide(
                        color: _isSpeaking ? cs.error : cs.outline,
                        width: hc ? 2 : 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
    );
  }
}
