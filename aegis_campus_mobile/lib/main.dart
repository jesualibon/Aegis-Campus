import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'accessibility_theme.dart';
import 'guia_asistente_screen.dart';
import 'l10n/app_language.dart';
import 'language_selection_screen.dart';
import 'services/voice_service.dart';
import 'web_download_stub.dart'
    if (dart.library.js_interop) 'web_download_web.dart';

/// URL base del servidor Aegis Campus Web (configurable vía --dart-define=API_BASE_URL=...)
const String _kEnvBaseUrl = String.fromEnvironment('API_BASE_URL');
const String _kDefaultProductionUrl =
    'https://aegis-campus.onrender.com';

String get kBaseUrl {
  if (_kEnvBaseUrl.isNotEmpty) return _kEnvBaseUrl;
  if (kIsWeb &&
      (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') &&
      Uri.base.host.isNotEmpty) {
    return Uri.base.origin;
  }
  return _kDefaultProductionUrl;
}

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
          title: 'Aegis Campus · Accesibilidad y Respuesta UVM',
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
  final _zonaFieldKey = GlobalKey<FormFieldState<String>>();
  final _tipoFieldKey = GlobalKey<FormFieldState<String>>();
  final _relatoLibreController = TextEditingController();
  final _descripcionController = TextEditingController();
  final _telefonoController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  String? _listeningTarget;
  String _textoBasePrevio = '';

  int _tabIndex = 0;
  String _rolSeleccionado = 'estudiante';
  String? _zonaSeleccionada;
  String? _tipoSeleccionado;
  String _severidadSeleccionada = 'MEDIA';
  bool _esAnonimo = false;
  bool _isLoading = false;

  // Estado de foto opcional y autocompletado inteligente
  Uint8List? _imagenBytes;
  String? _imagenMimeType;
  String? _imagenNombre;
  bool _isAutocompleting = false;
  bool _tieneResultadoIA = false;
  String? _tituloIA;
  String? _areaSugerida;
  int? _nivelUrgenciaIA;
  String? _instruccionesIA;
  List<String> _camposFaltantes = const [];
  String? _fuenteIA;
  String? _altTextImagen;
  String? _justificacionModalidad;
  bool _esBarreraAccesibilidadIA = false;
  bool _piiSanitizada = false;
  bool _anonimatoForzado = false;
  String? _errorAutocompletar;

  bool get _isListening => _listeningTarget != null;

  static const String _zonaPorConfirmar = 'Por confirmar';

  static const List<String> _rolesCampus = [
    'estudiante',
    'docente',
    'administrativo',
  ];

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
    _zonaPorConfirmar,
  ];

  static const List<String> _tiposIncidente = [
    'accesibilidad',
    'infraestructura_aula',
    'emergencia_medica',
    'seguridad',
    'acoso_convivencia',
    'otro',
  ];

  @override
  void dispose() {
    VoiceService.instance.dispose();
    _relatoLibreController.dispose();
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

  String? _normalizarCategoria(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final norm = _normalizarTexto(raw.trim())
        .replaceAll(' ', '_')
        .replaceAll('-', '_');
    if (_tiposIncidente.contains(norm)) return norm;
    if (norm.contains('accesibilidad') || norm.contains('barrera')) {
      return 'accesibilidad';
    }
    if (norm.contains('infraestructura') ||
        norm.contains('aula') ||
        norm.contains('proyector') ||
        norm.contains('soporte')) {
      return 'infraestructura_aula';
    }
    if (norm.contains('medic') || norm.contains('salud')) {
      return 'emergencia_medica';
    }
    if (norm.contains('acoso') ||
        norm.contains('convivencia') ||
        norm.contains('genero')) {
      return 'acoso_convivencia';
    }
    if (norm.contains('seguridad') ||
        norm.contains('incendio') ||
        norm.contains('proteccion')) {
      return 'seguridad';
    }
    return 'otro';
  }

  String? _resolverZonaCampus(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final norm = _normalizarTexto(raw.trim());
    if (norm.contains('por confirmar') || norm == 'sin confirmar') {
      return _zonaPorConfirmar;
    }

    for (final zona in _zonasCampus) {
      if (_normalizarTexto(zona) == norm) {
        return zona;
      }
    }

    for (final zona in _zonasCampus) {
      if (zona == _zonaPorConfirmar) continue;
      final normZona = _normalizarTexto(zona);
      if (normZona.contains(norm) || norm.contains(normZona)) {
        return zona;
      }
    }

    // Coincidencia parcial por edificio / palabras clave
    const pistas = <String, String>{
      'fisioterapia': 'Edificio E - Fisioterapia (PB)',
      'computo': 'Edificio E - Centro de Cómputo (PA)',
      'edificio e': 'Edificio E - Fisioterapia (PB)',
      'gastronomia': 'Edificio D - Lab. Gastronomía',
      'edificio d': 'Edificio D - Lab. Gastronomía',
      'biblioteca': 'Edificio B - Biblioteca / CAE',
      'cae': 'Edificio B - Biblioteca / CAE',
      'edificio b': 'Edificio B - Biblioteca / CAE',
      'diseno': 'Edificio I - Taller de Diseño',
      'edificio i': 'Edificio I - Taller de Diseño',
      'cubiculo': 'Edificio H - Aulas y Cubículos',
      'edificio h': 'Edificio H - Aulas y Cubículos',
      'alberca': 'Zona 1 - Alberca (PB)',
      'gimnasio': 'Zona 1 - Gimnasio (PA)',
      'campo deportivo': 'Zona 2 - Campo Deportivo',
      'cancha': 'Zona 3 - Cancha de Usos Múltiples',
      'estacionamiento norte': 'Estacionamiento Norte (Círculo - Campo)',
      'estacionamiento central': 'Estacionamiento Central (Triángulo - Edificios)',
      'estacionamiento sur': 'Estacionamiento Sur-Oeste (Cuadrado - Diseño)',
    };
    for (final entry in pistas.entries) {
      if (norm.contains(entry.key)) {
        return entry.value;
      }
    }

    return _zonaPorConfirmar;
  }

  String _mapearNivelUrgencia(int? nivel) {
    if (nivel == null) return _severidadSeleccionada;
    if (nivel <= 2) return 'BAJA';
    if (nivel == 3) return 'MEDIA';
    return 'ALTA';
  }

  String _inferirMimeType(XFile xFile) {
    final declared = xFile.mimeType?.toLowerCase().trim() ?? '';
    if (declared == 'image/png' ||
        declared == 'image/webp' ||
        declared == 'image/jpeg') {
      return declared;
    }
    final name = xFile.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _seleccionarFoto() async {
    final lang = widget.languageNotifier.value;
    try {
      final xFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 70,
      );
      if (!mounted || xFile == null) return;

      final bytes = await xFile.readAsBytes();
      if (!mounted) return;

      HapticFeedback.selectionClick();
      setState(() {
        _imagenBytes = bytes;
        _imagenMimeType = _inferirMimeType(xFile);
        _imagenNombre = xFile.name;
        _altTextImagen = null;
        _errorAutocompletar = null;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.t(lang, 'ai_assist_error')),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _quitarFoto() {
    HapticFeedback.selectionClick();
    setState(() {
      _imagenBytes = null;
      _imagenMimeType = null;
      _imagenNombre = null;
      _altTextImagen = null;
    });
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
    const kwInfraestructura = [
      'proyector',
      'canon',
      'pantalla',
      'wifi',
      'internet',
      'aire acondicionado',
      'aula',
      'salon',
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
    const kwAcoso = [
      'acoso',
      'hostigamiento',
      'violencia',
      'amenaza',
      'discriminacion',
    ];
    const kwSeguridad = ['humo', 'fuego', 'incendio', 'flama', 'gas', 'robo'];

    if (kwAccesibilidad.any(norm.contains)) {
      sugerido = 'accesibilidad';
    } else if (kwAcoso.any(norm.contains)) {
      sugerido = 'acoso_convivencia';
    } else if (kwMedica.any(norm.contains)) {
      sugerido = 'emergencia_medica';
    } else if (kwInfraestructura.any(norm.contains)) {
      sugerido = 'infraestructura_aula';
    } else if (kwSeguridad.any(norm.contains)) {
      sugerido = 'seguridad';
    }

    if (sugerido != null && mounted) {
      setState(() {
        _tipoSeleccionado = sugerido;
      });
      _tipoFieldKey.currentState?.didChange(sugerido);
    }
  }

  Future<void> _alternarDictadoPorVoz({required String target}) async {
    final controller =
        target == 'relato' ? _relatoLibreController : _descripcionController;
    final maxLen = target == 'relato' ? 500 : 500;

    if (_listeningTarget == target) {
      await VoiceService.instance.detenerDictado();
      if (!mounted) return;
      setState(() {
        _listeningTarget = null;
      });
      if (target == 'descripcion') {
        _sugerirTipoDesdeDictado(_descripcionController.text);
      }
      return;
    }

    if (_isListening) {
      await VoiceService.instance.detenerDictado();
      if (!mounted) return;
      setState(() {
        _listeningTarget = null;
      });
    }

    _textoBasePrevio = controller.text.trim();
    HapticFeedback.mediumImpact();

    await VoiceService.instance.iniciarDictado(
      idioma: widget.languageNotifier.value,
      baseUrl: kBaseUrl,
      onResult: (recognized) {
        if (!mounted) return;
        final combinado = _textoBasePrevio.isEmpty
            ? recognized.trim()
            : '$_textoBasePrevio ${recognized.trim()}'.trim();
        final truncado = combinado.length > maxLen
            ? combinado.substring(0, maxLen)
            : combinado;

        controller.value = TextEditingValue(
          text: truncado,
          selection: TextSelection.collapsed(offset: truncado.length),
        );
        if (target == 'descripcion') {
          _sugerirTipoDesdeDictado(truncado);
        }
      },
      onListeningChanged: (listening) {
        if (!mounted) return;
        setState(() {
          _listeningTarget = listening ? target : null;
        });
        if (!listening && target == 'descripcion') {
          _sugerirTipoDesdeDictado(_descripcionController.text);
        }
      },
      onError: (errorMsg) {
        if (!mounted) return;
        setState(() {
          _listeningTarget = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  Future<void> _autocompletarConIA() async {
    VoiceService.instance.desbloquearAudioWeb();

    final lang = widget.languageNotifier.value;
    final textoRelato = _relatoLibreController.text.trim();

    if (textoRelato.isEmpty && _imagenBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.t(lang, 'ai_assist_empty_input')),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_isListening) {
      await VoiceService.instance.detenerDictado();
      if (!mounted) return;
      setState(() {
        _listeningTarget = null;
      });
    }

    setState(() {
      _isAutocompleting = true;
      _errorAutocompletar = null;
    });

    final body = <String, dynamic>{
      'texto': textoRelato,
      'idioma': lang,
      'rol': _rolSeleccionado,
      if (_imagenBytes != null) 'imagenBase64': base64Encode(_imagenBytes!),
      if (_imagenBytes != null)
        'imagenMimeType': _imagenMimeType ?? 'image/jpeg',
    };

    try {
      final response = await http
          .post(
            Uri.parse('$kBaseUrl/api/v1/incidentes/autocompletar'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;

        final categoria = _normalizarCategoria(data['categoria']?.toString());
        final zona = _resolverZonaCampus(data['edificio_zona']?.toString());
        final nivelUrgencia = (data['nivel_urgencia'] as num?)?.toInt();
        final severidad = _mapearNivelUrgencia(nivelUrgencia);
        final descripcionLimpia =
            data['descripcion_limpia']?.toString().trim() ?? '';
        final areaResponsable =
            data['area_responsable']?.toString().trim() ?? '';
        final instrucciones =
            data['instrucciones_inmediatas']?.toString().trim() ?? '';
        final camposFaltantes = (data['campos_faltantes'] as List<dynamic>? ??
                const [])
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList();
        final fuente = data['fuente']?.toString().trim() ?? '';
        final altText = data['alt_text_imagen']?.toString().trim() ?? '';
        final justificacion =
            data['justificacion_modalidad']?.toString().trim() ?? '';
        final modalidadRec =
            data['modalidad_recomendada']?.toString().trim().toLowerCase() ??
                '';
        final esBarrera = data['es_barrera_accesibilidad'] == true;
        final piiSanitizada = data['pii_sanitizada'] == true;
        final anonimatoForzado = data['anonimato_forzado'] == true;
        final activarAnonimo =
            modalidadRec == 'anonimo' || anonimatoForzado;

        if (descripcionLimpia.isNotEmpty) {
          final descTruncada = descripcionLimpia.length > 500
              ? descripcionLimpia.substring(0, 500)
              : descripcionLimpia;
          _descripcionController.text = descTruncada;
        }
        if (activarAnonimo) {
          _telefonoController.clear();
        }

        setState(() {
          if (categoria != null) {
            _tipoSeleccionado = categoria;
          }
          if (zona != null) {
            _zonaSeleccionada = zona;
          }
          _severidadSeleccionada = severidad;
          _esAnonimo = activarAnonimo;

          _tieneResultadoIA = true;
          _tituloIA = data['titulo']?.toString().trim();
          _areaSugerida = areaResponsable.isEmpty ? null : areaResponsable;
          _nivelUrgenciaIA = nivelUrgencia;
          _instruccionesIA = instrucciones.isEmpty ? null : instrucciones;
          _camposFaltantes = camposFaltantes;
          _fuenteIA = fuente.isEmpty ? null : fuente;
          _altTextImagen = altText.isEmpty ? null : altText;
          _justificacionModalidad =
              justificacion.isEmpty ? null : justificacion;
          _esBarreraAccesibilidadIA = esBarrera;
          _piiSanitizada = piiSanitizada;
          _anonimatoForzado = anonimatoForzado;
          _errorAutocompletar = null;
        });

        if (zona != null) {
          _zonaFieldKey.currentState?.didChange(zona);
        }
        if (categoria != null) {
          _tipoFieldKey.currentState?.didChange(categoria);
        }

        HapticFeedback.mediumImpact();
      } else {
        String errorMsg = AppStrings.t(lang, 'ai_assist_error');
        try {
          final errJson = jsonDecode(response.body);
          if (errJson is Map && errJson['error'] != null) {
            errorMsg = errJson['error'].toString();
          }
        } catch (_) {}
        setState(() {
          _errorAutocompletar = errorMsg;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorAutocompletar = AppStrings.t(lang, 'ai_assist_error');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isAutocompleting = false;
        });
      }
    }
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
          isHighContrast: isHighContrast,
          lang: widget.languageNotifier.value,
        );
      },
    );
  }

  Future<void> _enviarReporte() async {
    VoiceService.instance.desbloquearAudioWeb();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_isListening) {
      await VoiceService.instance.detenerDictado();
      if (!mounted) return;
      setState(() {
        _listeningTarget = null;
      });
    }

    setState(() {
      _isLoading = true;
    });

    final telefonoInput = _esAnonimo ? '' : _telefonoController.text.trim();
    final modalidad = _esAnonimo ? 'anonimo' : 'con_seguimiento';
    final payload = <String, dynamic>{
      'nombre_reportante': 'Anónimo',
      'telefono': telefonoInput.isEmpty ? 'Anónimo' : telefonoInput,
      'tipo_emergencia': _tipoSeleccionado,
      'severidad': _severidadSeleccionada,
      'zona_id': _zonaSeleccionada,
      'descripcion': _descripcionController.text.trim(),
      'idioma': widget.languageNotifier.value,
      'nivel_lectura': 'sencillo',
      'rol': _rolSeleccionado,
      'modalidad': modalidad,
      if (_areaSugerida != null && _areaSugerida!.isNotEmpty)
        'area_responsable': _areaSugerida,
      if (_esBarreraAccesibilidadIA || _tipoSeleccionado == 'accesibilidad')
        'es_barrera_accesibilidad': true,
      if (_altTextImagen != null && _altTextImagen!.isNotEmpty)
        'alt_text_imagen': _altTextImagen,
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

        _relatoLibreController.clear();
        _descripcionController.clear();
        _telefonoController.clear();
        setState(() {
          _zonaSeleccionada = null;
          _tipoSeleccionado = null;
          _severidadSeleccionada = 'MEDIA';
          _esAnonimo = false;
          _imagenBytes = null;
          _imagenMimeType = null;
          _imagenNombre = null;
          _tieneResultadoIA = false;
          _tituloIA = null;
          _areaSugerida = null;
          _nivelUrgenciaIA = null;
          _instruccionesIA = null;
          _camposFaltantes = const [];
          _fuenteIA = null;
          _altTextImagen = null;
          _justificacionModalidad = null;
          _esBarreraAccesibilidadIA = false;
          _piiSanitizada = false;
          _anonimatoForzado = false;
          _errorAutocompletar = null;
        });
        _zonaFieldKey.currentState?.didChange(null);
        _tipoFieldKey.currentState?.didChange(null);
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

  Widget _buildRolSelector(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;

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
        children: _rolesCampus.map((rol) {
          final label = AppStrings.t(lang, 'role_$rol');
          final isSelected = _rolSeleccionado == rol;

          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: '${AppStrings.t(lang, 'role_label')}: $label',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _rolSeleccionado = rol;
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
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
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

  Widget _buildModalidadSelector(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    final opciones = [
      {
        'anonimo': true,
        'label': AppStrings.t(lang, 'mode_anonimo'),
        'icon': Icons.visibility_off_outlined,
      },
      {
        'anonimo': false,
        'label': AppStrings.t(lang, 'mode_con_seguimiento'),
        'icon': Icons.verified_user_outlined,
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
          final anonimo = opcion['anonimo'] as bool;
          final label = opcion['label'] as String;
          final icon = opcion['icon'] as IconData;
          final isSelected = _esAnonimo == anonimo;

          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: '${AppStrings.t(lang, 'mode_label')}: $label',
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _esAnonimo = anonimo;
                      if (_esAnonimo) {
                        _telefonoController.clear();
                      }
                    });
                  },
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
                            child: Icon(
                              icon,
                              size: 16,
                              color: isSelected
                                  ? (isHighContrast
                                      ? Colors.black
                                      : cs.primary)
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

  Widget _buildSmartAssistNotice({
    required BuildContext context,
    required bool isHighContrast,
    required IconData icon,
    required Color accentColor,
    required String text,
    String? detail,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isHighContrast
            ? AegisThemes.hcSurface
            : accentColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isHighContrast ? AegisThemes.hcFocus : accentColor,
          width: isHighContrast ? 2.0 : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              size: 18,
              color: isHighContrast ? AegisThemes.hcFocus : accentColor,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
                if (detail != null && detail.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmartAssistBlock(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    final isListeningRelato = _listeningTarget == 'relato';
    final fuenteLabel = _fuenteIA != null
        ? AppStrings.guideSourceLabel(lang, _fuenteIA!)
        : '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isHighContrast
            ? AegisThemes.hcSurface
            : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighContrast ? cs.outline : cs.primary.withValues(alpha: 0.45),
          width: isHighContrast ? 2.0 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    AppStrings.t(lang, 'ai_assist_title'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.t(lang, 'ai_assist_subtitle'),
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),

          Semantics(
            label: AppStrings.t(lang, 'ai_assist_title'),
            hint: AppStrings.t(lang, 'ai_assist_hint'),
            child: TextField(
              controller: _relatoLibreController,
              maxLines: 3,
              maxLength: 500,
              style: TextStyle(fontSize: 14, color: cs.onSurface),
              decoration: AegisThemes.inputDecoration(
                context,
                isHighContrast: isHighContrast,
                hintText: AppStrings.t(lang, 'ai_assist_hint'),
              ).copyWith(counterText: ''),
            ),
          ),
          const SizedBox(height: 10),

          // Controles de voz y foto opcional (>=48dp)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _alternarDictadoPorVoz(target: 'relato'),
                icon: ExcludeSemantics(
                  child: Icon(
                    isListeningRelato
                        ? Icons.stop_circle_outlined
                        : Icons.mic_none_rounded,
                    size: 18,
                    color: isListeningRelato ? cs.error : cs.primary,
                  ),
                ),
                label: Text(
                  isListeningRelato
                      ? AppStrings.t(lang, 'btn_voice_stop')
                      : AppStrings.t(lang, 'btn_voice_dictate'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isListeningRelato ? cs.error : cs.onSurface,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  side: BorderSide(
                    color: isListeningRelato ? cs.error : cs.outline,
                    width: isHighContrast || isListeningRelato ? 2.0 : 1.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isAutocompleting ? null : _seleccionarFoto,
                icon: ExcludeSemantics(
                  child: Icon(
                    Icons.add_a_photo_outlined,
                    size: 18,
                    color: cs.primary,
                  ),
                ),
                label: Text(
                  _imagenBytes != null
                      ? AppStrings.t(lang, 'ai_assist_photo_change')
                      : AppStrings.t(lang, 'ai_assist_photo_add'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  side: BorderSide(
                    color: cs.outline,
                    width: isHighContrast ? 2.0 : 1.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ],
          ),

          if (_imagenBytes != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: cs.outline,
                  width: isHighContrast ? 2.0 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(
                      _imagenBytes!,
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                      semanticLabel: (_altTextImagen?.isNotEmpty ?? false)
                          ? _altTextImagen
                          : AppStrings.t(lang, 'ai_assist_photo_attached'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.t(lang, 'ai_assist_photo_attached'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        if (_imagenNombre != null && _imagenNombre!.isNotEmpty)
                          Text(
                            _imagenNombre!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _isAutocompleting ? null : _quitarFoto,
                    icon: ExcludeSemantics(
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: cs.error,
                      ),
                    ),
                    label: Text(
                      AppStrings.t(lang, 'ai_assist_photo_remove'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.error,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 48,
            ),
            child: FilledButton.icon(
              onPressed: _isAutocompleting ? null : _autocompletarConIA,
              icon: _isAutocompleting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: cs.onPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : const ExcludeSemantics(
                      child: Icon(Icons.auto_awesome_rounded, size: 18),
                    ),
              label: Text(
                _isAutocompleting
                    ? AppStrings.t(lang, 'ai_assist_loading')
                    : AppStrings.t(lang, 'ai_assist_btn'),
                style: const TextStyle(
                  fontSize: 14,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                elevation: 0,
              ),
            ),
          ),

          if (_errorAutocompletar != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: _buildSmartAssistNotice(
                context: context,
                isHighContrast: isHighContrast,
                icon: Icons.error_outline_rounded,
                accentColor: cs.error,
                text: _errorAutocompletar!,
              ),
            ),
          ],

          if (_tieneResultadoIA) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: cs.outline,
                    width: isHighContrast ? 2.0 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (fuenteLabel.isNotEmpty)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              fuenteLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
                            ),
                            backgroundColor: cs.surfaceContainerHighest,
                            side: BorderSide(
                              color: cs.outline,
                              width: isHighContrast ? 1.8 : 1.0,
                            ),
                          ),
                        if (_nivelUrgenciaIA != null)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              '${AppStrings.t(lang, 'ai_assist_urgency_label')}: $_nivelUrgenciaIA/5',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isHighContrast
                                    ? Colors.black
                                    : cs.onPrimaryContainer,
                              ),
                            ),
                            backgroundColor: isHighContrast
                                ? AegisThemes.hcAccent
                                : cs.primaryContainer,
                          ),
                        if (_esBarreraAccesibilidadIA)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              AppStrings.t(lang, 'ai_assist_barrier_badge'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isHighContrast
                                    ? Colors.black
                                    : cs.onSecondaryContainer,
                              ),
                            ),
                            backgroundColor: isHighContrast
                                ? AegisThemes.hcFocus
                                : cs.secondaryContainer,
                          ),
                      ],
                    ),
                    if (_tituloIA != null && _tituloIA!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _tituloIA!,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                    if (_areaSugerida != null && _areaSugerida!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.t(lang, 'ai_assist_area_label'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _areaSugerida!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                    if (_instruccionesIA != null &&
                        _instruccionesIA!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.t(lang, 'ai_assist_instructions_label'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _instruccionesIA!,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                    if (_camposFaltantes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        AppStrings.t(lang, 'ai_assist_missing_label'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ..._camposFaltantes.map(
                        (campo) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• $campo',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_imagenBytes != null &&
                        _altTextImagen != null &&
                        _altTextImagen!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildSmartAssistNotice(
                        context: context,
                        isHighContrast: isHighContrast,
                        icon: Icons.accessibility_new_rounded,
                        accentColor: cs.primary,
                        text: AppStrings.t(lang, 'ai_assist_alt_text_label'),
                        detail: _altTextImagen,
                      ),
                    ],
                    if (_piiSanitizada) ...[
                      const SizedBox(height: 8),
                      _buildSmartAssistNotice(
                        context: context,
                        isHighContrast: isHighContrast,
                        icon: Icons.privacy_tip_outlined,
                        accentColor: cs.primary,
                        text: AppStrings.t(lang, 'ai_assist_pii_notice'),
                      ),
                    ],
                    if (_anonimatoForzado) ...[
                      const SizedBox(height: 8),
                      _buildSmartAssistNotice(
                        context: context,
                        isHighContrast: isHighContrast,
                        icon: Icons.shield_outlined,
                        accentColor: cs.secondary,
                        text: AppStrings.t(
                          lang,
                          'ai_assist_anon_forced_notice',
                        ),
                        detail: _justificacionModalidad,
                      ),
                    ] else if (_justificacionModalidad != null &&
                        _justificacionModalidad!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _justificacionModalidad!,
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
          ],
        ],
      ),
    );
  }

  Future<void> _cambiarTab(int nuevoIndice) async {
    if (_tabIndex == nuevoIndice) return;
    await VoiceService.instance.detenerDictado();
    await VoiceService.instance.detener();
    HapticFeedback.selectionClick();
    if (mounted) {
      setState(() {
        _listeningTarget = null;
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
                                const SizedBox(height: 20),

                                // Selector simple de rol (>=48dp)
                                _buildFieldLabel(
                                  context,
                                  AppStrings.t(lang, 'role_label'),
                                  lang: lang,
                                  isRequired: true,
                                ),
                                _buildRolSelector(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),
                                const SizedBox(height: 16),

                                // Bloque superior: Reporte Inteligente asistido por IA (voz, texto o foto)
                                _buildSmartAssistBlock(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),
                                const SizedBox(height: 20),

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
                                    key: _zonaFieldKey,
                                    initialValue: _zonaSeleccionada,
                                    isExpanded: true,
                                    menuMaxHeight: 350.0,
                                    dropdownColor: cs.surface,
                                    decoration: AegisThemes.inputDecoration(
                                      context,
                                      isHighContrast: isHighContrast,
                                      hintText: AppStrings.t(
                                        lang,
                                        'field_zone_hint',
                                      ),
                                    ),
                                    items: _zonasCampus.map((zona) {
                                      final zonaText = zona == _zonaPorConfirmar
                                          ? AppStrings.t(
                                              lang,
                                              'zone_por_confirmar',
                                            )
                                          : AppStrings.zoneLabel(lang, zona);
                                      return DropdownMenuItem<String>(
                                        value: zona,
                                        child: Text(
                                          zonaText,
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
                                        return AppStrings.t(
                                          lang,
                                          'field_zone_error',
                                        );
                                      }
                                      return null;
                                    },
                                  ),
                                ),
                                const SizedBox(height: 16),

                                // Campo: Tipo de incidente (6 categorías)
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
                                    key: _tipoFieldKey,
                                    initialValue: _tipoSeleccionado,
                                    isExpanded: true,
                                    menuMaxHeight: 280.0,
                                    dropdownColor: cs.surface,
                                    decoration: AegisThemes.inputDecoration(
                                      context,
                                      isHighContrast: isHighContrast,
                                      hintText: AppStrings.t(
                                        lang,
                                        'field_type_hint',
                                      ),
                                    ),
                                    items: _tiposIncidente.map((val) {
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
                                        return AppStrings.t(
                                          lang,
                                          'field_type_error',
                                        );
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
                                _buildPrioridadRail(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),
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
                                  hint: AppStrings.t(
                                    lang,
                                    'field_details_hint',
                                  ),
                                  child: TextFormField(
                                    controller: _descripcionController,
                                    maxLines: 3,
                                    maxLength: 500,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: cs.onSurface,
                                    ),
                                    decoration: AegisThemes.inputDecoration(
                                      context,
                                      isHighContrast: isHighContrast,
                                      hintText: AppStrings.t(
                                        lang,
                                        'field_details_hint',
                                      ),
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
                                    onPressed: () => _alternarDictadoPorVoz(
                                      target: 'descripcion',
                                    ),
                                    icon: ExcludeSemantics(
                                      child: Icon(
                                        _listeningTarget == 'descripcion'
                                            ? Icons.stop_circle_outlined
                                            : Icons.mic_none_rounded,
                                        size: 20,
                                        color: _listeningTarget == 'descripcion'
                                            ? cs.error
                                            : cs.primary,
                                      ),
                                    ),
                                    label: Text(
                                      _listeningTarget == 'descripcion'
                                          ? AppStrings.t(lang, 'btn_voice_stop')
                                          : AppStrings.t(
                                              lang,
                                              'btn_voice_dictate',
                                            ),
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _listeningTarget == 'descripcion'
                                            ? cs.error
                                            : cs.onSurface,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(
                                        double.infinity,
                                        48,
                                      ),
                                      side: BorderSide(
                                        color: _listeningTarget == 'descripcion'
                                            ? cs.error
                                            : cs.outline,
                                        width: isHighContrast ||
                                                _listeningTarget ==
                                                    'descripcion'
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

                                // Modalidad: Reporte Anónimo vs Con seguimiento (>=48dp)
                                _buildFieldLabel(
                                  context,
                                  AppStrings.t(lang, 'mode_label'),
                                  lang: lang,
                                  isRequired: true,
                                ),
                                _buildModalidadSelector(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),
                                const SizedBox(height: 16),

                                // Campo: Teléfono de contacto (oculto en modo anónimo para proteger identidad)
                                if (!_esAnonimo) ...[
                                  _buildFieldLabel(
                                    context,
                                    AppStrings.t(lang, 'field_phone'),
                                    lang: lang,
                                  ),
                                  Semantics(
                                    label:
                                        '${AppStrings.t(lang, 'field_phone')}, ${AppStrings.t(lang, 'optional_semantics')}',
                                    hint: AppStrings.t(
                                      lang,
                                      'field_phone_hint',
                                    ),
                                    child: TextFormField(
                                      controller: _telefonoController,
                                      keyboardType: TextInputType.phone,
                                      maxLength: 30,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: cs.onSurface,
                                      ),
                                      decoration: AegisThemes.inputDecoration(
                                        context,
                                        isHighContrast: isHighContrast,
                                        hintText: AppStrings.t(
                                          lang,
                                          'field_phone_hint',
                                        ),
                                      ).copyWith(counterText: ''),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                ] else
                                  const SizedBox(height: 8),

                                // Botón de Envío (>=52dp sin techo fijo para escalado de fuente 200%)
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: double.infinity,
                                    minHeight: 52,
                                  ),
                                  child: FilledButton(
                                    onPressed:
                                        _isLoading ? null : _enviarReporte,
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
                                            AppStrings.t(
                                              lang,
                                              'btn_send_report',
                                            ),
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
    final apkUrl = '$kBaseUrl/downloads/aegis-campus.apk';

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
    required this.isHighContrast,
    required this.lang,
  });

  final String incidenteId;
  final String instruccionesPreliminares;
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

  @override
  void initState() {
    super.initState();
    _instruccionesActuales = widget.instruccionesPreliminares;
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
    unawaited(VoiceService.instance.detener());
    super.dispose();
  }

  Future<void> _hablarTexto(String texto) async {
    if (!mounted) return;
    await VoiceService.instance.hablar(
      texto: texto,
      idioma: widget.lang,
      baseUrl: kBaseUrl,
      onStart: () {
        if (mounted) {
          setState(() {
            _isSpeaking = true;
          });
        }
      },
      onComplete: () {
        if (mounted) {
          setState(() {
            _isSpeaking = false;
          });
        }
      },
      onError: (_) {
        if (mounted) {
          setState(() {
            _isSpeaking = false;
          });
        }
      },
    );
  }

  Future<void> _detenerLectura() async {
    await VoiceService.instance.detener();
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
                    unawaited(VoiceService.instance.detener());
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
                      '${AppStrings.t(lang, 'ai_assist_urgency_label')} $_nivelUrgencia/5${_categoriaSugerida != null ? ' • ${AppStrings.t(lang, 'type_${_categoriaSugerida!}') != 'type_${_categoriaSugerida!}' ? AppStrings.t(lang, 'type_${_categoriaSugerida!}') : _categoriaSugerida}' : ''}',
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
                      AppStrings.t(lang, 'ai_assist_barrier_badge'),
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
                    : () {
                        VoiceService.instance.desbloquearAudioWeb();
                        _hablarTexto(_instruccionesActuales);
                      },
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
                  unawaited(VoiceService.instance.detener());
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
