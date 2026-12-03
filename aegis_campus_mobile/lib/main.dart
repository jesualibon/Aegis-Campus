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
  final _descripcionController = TextEditingController();
  final _telefonoController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  bool _isListening = false;
  String _textoBasePrevio = '';

  int _tabIndex = 0;
  String _rolSeleccionado = 'estudiante';
  String? _zonaSeleccionada;
  String? _tipoSeleccionado;
  String _severidadSeleccionada = 'MEDIA';
  bool _esAnonimo = false;
  bool _isLoading = false;
  bool _detallesExpandidos = false;
  String? _inputErrorText;

  // Banderas de edición manual para evitar sobrescribir ajustes del usuario
  bool _categoriaEditadaManualmente = false;
  bool _zonaEditadaManualmente = false;
  bool _severidadEditadaManualmente = false;
  bool _modalidadEditadaManualmente = false;

  // Estado de foto opcional y autocompletado automático silencioso
  Uint8List? _imagenBytes;
  String? _imagenMimeType;
  String? _imagenNombre;
  int _imagenVersion = 0;

  Timer? _debounceAutoIA;
  int _autoRequestSeq = 0;
  String? _ultimoFirmaAnalizada;
  String? _firmaBorradorIA;
  String? _firmaEnCurso;
  Future<void>? _autoCompleteInFlight;

  bool _isAutocompleting = false;
  bool _tieneResultadoIA = false;
  String? _categoriaIA;
  String? _areaSugerida;
  int? _nivelUrgenciaIA;
  String? _instruccionesIA;
  String? _descripcionLimpiaIA;
  List<String> _camposFaltantes = const [];
  String? _fuenteIA;
  String? _altTextImagen;
  bool _esBarreraAccesibilidadIA = false;
  bool _piiSanitizada = false;
  bool _anonimatoForzado = false;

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
    _debounceAutoIA?.cancel();
    VoiceService.instance.dispose();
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
    final lang = widget.languageNotifier.value;
    widget.highContrastNotifier.value = nuevoEstado;
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppStrings.t(lang, nuevoEstado ? 'hc_enabled' : 'hc_disabled'),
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

  int _resolverUrgenciaFinal() {
    if (!_severidadEditadaManualmente && _nivelUrgenciaIA != null) {
      return _nivelUrgenciaIA!;
    }
    if (_severidadSeleccionada == 'BAJA') return 2;
    if (_severidadSeleccionada == 'ALTA') return 5;
    return 3;
  }

  String _firmaActualAutoIA() {
    final lang = widget.languageNotifier.value;
    final texto = _descripcionController.text.trim();
    return '$lang|$_imagenVersion|$texto';
  }

  void _limpiarEstadoIA({bool limpiarAltText = false}) {
    _ultimoFirmaAnalizada = null;
    _firmaBorradorIA = null;
    _tieneResultadoIA = false;
    _categoriaIA = null;
    _areaSugerida = null;
    _nivelUrgenciaIA = null;
    _instruccionesIA = null;
    _descripcionLimpiaIA = null;
    _camposFaltantes = const [];
    _fuenteIA = null;
    _esBarreraAccesibilidadIA = false;
    _piiSanitizada = false;
    _anonimatoForzado = false;
    if (limpiarAltText) {
      _altTextImagen = null;
    }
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

  void _onDescripcionChanged(String value) {
    _debounceAutoIA?.cancel();
    final trimmed = value.trim();
    if (_inputErrorText != null && (trimmed.isNotEmpty || _imagenBytes != null)) {
      setState(() {
        _inputErrorText = null;
      });
    }

    if (trimmed.isEmpty && _imagenBytes == null) {
      if (_tieneResultadoIA || _isAutocompleting) {
        _autoRequestSeq++;
        setState(() {
          _isAutocompleting = false;
          _firmaEnCurso = null;
          _limpiarEstadoIA(limpiarAltText: true);
        });
      }
      return;
    }

    if (trimmed.length >= 15 || (_imagenBytes != null && trimmed.isNotEmpty)) {
      _debounceAutoIA = Timer(const Duration(milliseconds: 1200), () {
        if (!mounted) return;
        unawaited(_dispararAutocompletarSilencioso());
      });
    }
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
      _debounceAutoIA?.cancel();
      setState(() {
        _imagenBytes = bytes;
        _imagenMimeType = _inferirMimeType(xFile);
        _imagenNombre = xFile.name;
        _imagenVersion++;
        _altTextImagen = null;
        _inputErrorText = null;
      });
      unawaited(_dispararAutocompletarSilencioso());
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
    _debounceAutoIA?.cancel();
    final textoVacio = _descripcionController.text.trim().isEmpty;
    setState(() {
      _imagenBytes = null;
      _imagenMimeType = null;
      _imagenNombre = null;
      _imagenVersion++;
      _altTextImagen = null;
      if (textoVacio) {
        _autoRequestSeq++;
        _isAutocompleting = false;
        _firmaEnCurso = null;
        _limpiarEstadoIA(limpiarAltText: true);
      }
    });
    if (!textoVacio && _descripcionController.text.trim().length >= 15) {
      unawaited(_dispararAutocompletarSilencioso());
    }
  }

  /// Pre-selección asistida no intrusiva si el usuario aún no eligió tipo de incidente.
  void _sugerirTipoDesdeDictado(String texto) {
    if (_categoriaEditadaManualmente ||
        _tipoSeleccionado != null ||
        texto.trim().isEmpty) {
      return;
    }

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

  Future<void> _alternarDictadoPorVoz() async {
    const maxLen = 500;

    if (_isListening) {
      await VoiceService.instance.detenerDictado();
      if (!mounted) return;
      setState(() {
        _isListening = false;
      });
      _sugerirTipoDesdeDictado(_descripcionController.text);
      if (_descripcionController.text.trim().isNotEmpty ||
          _imagenBytes != null) {
        _debounceAutoIA?.cancel();
        unawaited(_dispararAutocompletarSilencioso());
      }
      return;
    }

    _textoBasePrevio = _descripcionController.text.trim();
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

        _descripcionController.value = TextEditingValue(
          text: truncado,
          selection: TextSelection.collapsed(offset: truncado.length),
        );
        if (_inputErrorText != null && truncado.trim().isNotEmpty) {
          setState(() {
            _inputErrorText = null;
          });
        }
        _sugerirTipoDesdeDictado(truncado);
      },
      onListeningChanged: (listening) {
        if (!mounted) return;
        final wasListening = _isListening;
        setState(() {
          _isListening = listening;
        });
        if (!listening && wasListening) {
          _sugerirTipoDesdeDictado(_descripcionController.text);
          if (_descripcionController.text.trim().isNotEmpty ||
              _imagenBytes != null) {
            _debounceAutoIA?.cancel();
            unawaited(_dispararAutocompletarSilencioso());
          }
        }
      },
      onError: (errorMsg) {
        if (!mounted) return;
        setState(() {
          _isListening = false;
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

  Future<bool> _dispararAutocompletarSilencioso({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final texto = _descripcionController.text.trim();
    if (texto.isEmpty && _imagenBytes == null) return false;

    final firma = _firmaActualAutoIA();
    if (firma == _ultimoFirmaAnalizada && _tieneResultadoIA) {
      return true;
    }
    if (_isAutocompleting &&
        firma == _firmaEnCurso &&
        _autoCompleteInFlight != null) {
      await _autoCompleteInFlight;
      return _firmaBorradorIA == firma;
    }

    final seq = ++_autoRequestSeq;
    _firmaEnCurso = firma;
    final completer = Completer<void>();
    _autoCompleteInFlight = completer.future;

    if (mounted) {
      setState(() {
        _isAutocompleting = true;
      });
    }

    final lang = widget.languageNotifier.value;
    final body = <String, dynamic>{
      'texto': texto,
      'idioma': lang,
      'rol': _rolSeleccionado,
      if (_imagenBytes != null) 'imagenBase64': base64Encode(_imagenBytes!),
      if (_imagenBytes != null)
        'imagenMimeType': _imagenMimeType ?? 'image/jpeg',
    };

    var ok = false;
    try {
      final response = await http
          .post(
            Uri.parse('$kBaseUrl/api/v1/incidentes/autocompletar'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(timeout);

      if (!mounted || seq != _autoRequestSeq) return false;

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
            .take(2)
            .toList();
        final fuente = data['fuente']?.toString().trim() ?? '';
        final altText = data['alt_text_imagen']?.toString().trim() ?? '';
        final modalidadRec =
            data['modalidad_recomendada']?.toString().trim().toLowerCase() ??
                '';
        final esBarrera = data['es_barrera_accesibilidad'] == true;
        final piiSanitizada = data['pii_sanitizada'] == true;
        final anonimatoForzado = data['anonimato_forzado'] == true;
        final activarAnonimo =
            modalidadRec == 'anonimo' || anonimatoForzado;

        if (!_modalidadEditadaManualmente && activarAnonimo) {
          _telefonoController.clear();
        }

        setState(() {
          if (!_categoriaEditadaManualmente && categoria != null) {
            _tipoSeleccionado = categoria;
          }
          if (!_zonaEditadaManualmente && zona != null) {
            _zonaSeleccionada = zona;
          }
          if (!_severidadEditadaManualmente) {
            _severidadSeleccionada = severidad;
          }
          if (!_modalidadEditadaManualmente) {
            _esAnonimo = activarAnonimo;
          }

          _tieneResultadoIA = true;
          _ultimoFirmaAnalizada = firma;
          _firmaBorradorIA = firma;
          _categoriaIA = categoria;
          _areaSugerida = areaResponsable.isEmpty ? null : areaResponsable;
          _nivelUrgenciaIA = nivelUrgencia;
          _instruccionesIA = instrucciones.isEmpty ? null : instrucciones;
          _descripcionLimpiaIA =
              descripcionLimpia.isEmpty ? null : descripcionLimpia;
          _camposFaltantes = camposFaltantes;
          _fuenteIA = fuente.isEmpty ? null : fuente;
          _altTextImagen = altText.isEmpty ? null : altText;
          _esBarreraAccesibilidadIA = esBarrera;
          _piiSanitizada = piiSanitizada;
          _anonimatoForzado = anonimatoForzado;
        });

        if (!_zonaEditadaManualmente && zona != null) {
          _zonaFieldKey.currentState?.didChange(zona);
        }
        if (!_categoriaEditadaManualmente && categoria != null) {
          _tipoFieldKey.currentState?.didChange(categoria);
        }
        ok = true;
      }
    } catch (_) {
      // Silencioso: no interrumpir al usuario mientras redacta su reporte
    } finally {
      if (!completer.isCompleted) {
        completer.complete();
      }
      if (mounted && seq == _autoRequestSeq) {
        setState(() {
          _isAutocompleting = false;
          _firmaEnCurso = null;
        });
      }
    }

    return ok;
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
    required bool analisisListo,
    String? areaResponsable,
    int? nivelUrgenciaInicial,
    String? categoriaInicial,
    bool esBarreraInicial = false,
    bool piiSanitizada = false,
    bool esAnonimo = false,
    List<String> camposFaltantes = const [],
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
          analisisListo: analisisListo,
          areaResponsable: areaResponsable,
          nivelUrgenciaInicial: nivelUrgenciaInicial,
          categoriaInicial: categoriaInicial,
          esBarreraInicial: esBarreraInicial,
          piiSanitizada: piiSanitizada,
          esAnonimo: esAnonimo,
          camposFaltantes: camposFaltantes,
        );
      },
    );
  }

  Future<void> _enviarReporte() async {
    VoiceService.instance.desbloquearAudioWeb();

    final lang = widget.languageNotifier.value;
    final textoUsuario = _descripcionController.text.trim();

    if (textoUsuario.isEmpty && _imagenBytes == null) {
      setState(() {
        _inputErrorText = AppStrings.t(lang, 'report_empty_error');
      });
      return;
    }

    _debounceAutoIA?.cancel();
    if (_inputErrorText != null) {
      setState(() {
        _inputErrorText = null;
      });
    }

    if (_isListening) {
      await VoiceService.instance.detenerDictado();
      if (!mounted) return;
      setState(() {
        _isListening = false;
      });
    }

    setState(() {
      _isLoading = true;
    });

    try {
      if (_isAutocompleting && _autoCompleteInFlight != null) {
        await _autoCompleteInFlight!.timeout(
          const Duration(seconds: 12),
          onTimeout: () {},
        );
      }
      if (!mounted) return;

      final firmaActual = _firmaActualAutoIA();
      if (_firmaBorradorIA != firmaActual &&
          (_tipoSeleccionado == null || _zonaSeleccionada == null)) {
        await _dispararAutocompletarSilencioso(
          timeout: const Duration(seconds: 12),
        );
        if (!mounted) return;
      }

      final categoriaFinal = _tipoSeleccionado ?? 'otro';
      final zonaFinal = _zonaSeleccionada ?? _zonaPorConfirmar;
      final urgenciaFinal = _resolverUrgenciaFinal();
      final telefonoInput = _esAnonimo ? '' : _telefonoController.text.trim();
      final modalidad = _esAnonimo ? 'anonimo' : 'con_seguimiento';

      final borradorCoincide =
          _tieneResultadoIA &&
          _firmaBorradorIA == _firmaActualAutoIA() &&
          (_categoriaIA == null || categoriaFinal == _categoriaIA);
      final areaFinal =
          (!_categoriaEditadaManualmente &&
                  _areaSugerida != null &&
                  _areaSugerida!.isNotEmpty)
              ? _areaSugerida
              : null;
      final camposFaltantesFinal =
          (_zonaEditadaManualmente && zonaFinal != _zonaPorConfirmar)
              ? const <String>[]
              : _camposFaltantes;

      final descripcionEnvio = textoUsuario.isNotEmpty
          ? ((_piiSanitizada &&
                  borradorCoincide &&
                  (_descripcionLimpiaIA?.isNotEmpty ?? false))
              ? _descripcionLimpiaIA!
              : textoUsuario)
          : (_descripcionLimpiaIA ??
              _altTextImagen ??
              'Reporte con fotografía adjunta.');

      final borradorPayload = borradorCoincide
          ? <String, dynamic>{
              'categoria': categoriaFinal,
              'edificio_zona': zonaFinal,
              'nivel_urgencia': urgenciaFinal,
              'area_responsable': ?areaFinal,
              if (_instruccionesIA != null && _instruccionesIA!.isNotEmpty)
                'instrucciones_inmediatas': _instruccionesIA,
              'campos_faltantes': camposFaltantesFinal,
              'pii_sanitizada': _piiSanitizada,
              'anonimato_forzado': _anonimatoForzado,
              'es_barrera_accesibilidad':
                  _esBarreraAccesibilidadIA || categoriaFinal == 'accesibilidad',
              if (_fuenteIA != null && _fuenteIA!.isNotEmpty)
                'fuente': _fuenteIA,
            }
          : null;

      final payload = <String, dynamic>{
        'nombre_reportante': 'Anónimo',
        'telefono': telefonoInput.isEmpty ? 'Anónimo' : telefonoInput,
        'tipo_emergencia': categoriaFinal,
        'severidad': _severidadSeleccionada,
        'zona_id': zonaFinal,
        'descripcion': descripcionEnvio,
        'idioma': lang,
        'nivel_lectura': 'sencillo',
        'rol': _rolSeleccionado,
        'modalidad': modalidad,
        'area_responsable': ?areaFinal,
        if (_esBarreraAccesibilidadIA || categoriaFinal == 'accesibilidad')
          'es_barrera_accesibilidad': true,
        if (_altTextImagen != null && _altTextImagen!.isNotEmpty)
          'alt_text_imagen': _altTextImagen,
        'borrador_ia': ?borradorPayload,
        'coordenadas': {
          'lat': 21.0475,
          'lng': -89.6322,
        },
        // Aliases de compatibilidad directa
        'zona': zonaFinal,
        'prioridad': _severidadSeleccionada,
        'detalles': descripcionEnvio,
      };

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
        final incidenteMap = data['incidente'] as Map<String, dynamic>?;
        final incidenteId = incidenteMap?['id']?.toString() ?? 'Registrado';
        final analisisIa = data['analisis_ia'] as Map<String, dynamic>?;
        final analisisListo = data['analisis_listo'] == true ||
            (analisisIa != null &&
                (analisisIa['instrucciones_usuario']?.toString().trim().isNotEmpty ??
                    false));

        final instruccionesModal =
            analisisIa?['instrucciones_usuario']?.toString().trim() ??
                data['instrucciones_preliminares']?.toString().trim() ??
                _instruccionesIA ??
                'Mantenga la calma en una zona segura. El centro de monitoreo fue notificado.';

        final areaModal =
            analisisIa?['area_responsable']?.toString().trim() ??
                incidenteMap?['area_responsable']?.toString().trim() ??
                areaFinal;
        final urgenciaModal =
            (analisisIa?['nivel_urgencia'] as num?)?.toInt() ?? urgenciaFinal;
        final categoriaModal =
            analisisIa?['categoria_sugerida']?.toString().trim() ??
                categoriaFinal;
        final esBarreraModal = analisisIa?['es_barrera_accesibilidad'] == true ||
            _esBarreraAccesibilidadIA ||
            categoriaModal == 'accesibilidad';
        final piiModal =
            analisisIa?['pii_sanitizada'] == true || _piiSanitizada;
        final esAnonimoModal =
            incidenteMap?['modalidad']?.toString() == 'anonimo' || _esAnonimo;
        final camposFaltantesModal = (analisisIa?['campos_faltantes']
                    as List<dynamic>?)
                ?.map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .take(2)
                .toList() ??
            camposFaltantesFinal;

        _autoRequestSeq++;
        _descripcionController.clear();
        _telefonoController.clear();
        setState(() {
          _zonaSeleccionada = null;
          _tipoSeleccionado = null;
          _severidadSeleccionada = 'MEDIA';
          _esAnonimo = false;
          _detallesExpandidos = false;
          _inputErrorText = null;
          _categoriaEditadaManualmente = false;
          _zonaEditadaManualmente = false;
          _severidadEditadaManualmente = false;
          _modalidadEditadaManualmente = false;
          _imagenBytes = null;
          _imagenMimeType = null;
          _imagenNombre = null;
          _imagenVersion++;
          _isAutocompleting = false;
          _firmaEnCurso = null;
          _limpiarEstadoIA(limpiarAltText: true);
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
          instruccionesPreliminares: instruccionesModal,
          analisisListo: analisisListo,
          areaResponsable: areaModal,
          nivelUrgenciaInicial: urgenciaModal,
          categoriaInicial: categoriaModal,
          esBarreraInicial: esBarreraModal,
          piiSanitizada: piiModal,
          esAnonimo: esAnonimoModal,
          camposFaltantes: camposFaltantesModal,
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
                      _severidadEditadaManualmente = true;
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
                      _modalidadEditadaManualmente = true;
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

  Widget _buildDescripcionPrincipal(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;
    final hasError = _inputErrorText != null && _inputErrorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel(
          context,
          AppStrings.t(lang, 'report_describe_label'),
          lang: lang,
          isRequired: true,
        ),
        Container(
          decoration: BoxDecoration(
            color: isHighContrast ? AegisThemes.hcSurface : cs.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasError
                  ? cs.error
                  : (isHighContrast ? cs.outline : cs.outlineVariant),
              width: (isHighContrast || hasError) ? 2.0 : 1.2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: AppStrings.t(lang, 'report_describe_label'),
                hint: AppStrings.t(lang, 'report_describe_hint'),
                child: TextField(
                  controller: _descripcionController,
                  maxLines: 4,
                  minLines: 3,
                  maxLength: 500,
                  onChanged: _onDescripcionChanged,
                  style: TextStyle(fontSize: 14, color: cs.onSurface),
                  decoration: InputDecoration(
                    hintText: AppStrings.t(lang, 'report_describe_hint'),
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: isHighContrast
                          ? AegisThemes.hcSecondaryText
                          : AegisThemes.standardMuted,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                    counterText: '',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 6, 4),
                child: Row(
                  children: [
                    if (_isAutocompleting)
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: cs.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  AppStrings.t(lang, 'report_analyzing'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (_isListening)
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Row(
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 16,
                                  color: cs.error,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  AppStrings.t(lang, 'btn_voice_stop'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: cs.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    IconButton(
                      onPressed: _alternarDictadoPorVoz,
                      tooltip: _isListening
                          ? AppStrings.t(lang, 'btn_voice_stop')
                          : AppStrings.t(lang, 'report_mic_tooltip'),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(
                        _isListening
                            ? Icons.stop_circle_outlined
                            : Icons.mic_none_rounded,
                        color: _isListening ? cs.error : cs.primary,
                      ),
                    ),
                    IconButton(
                      onPressed: _seleccionarFoto,
                      tooltip: AppStrings.t(lang, 'report_photo_tooltip'),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(
                        Icons.add_a_photo_outlined,
                        color: _imagenBytes != null ? cs.secondary : cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              _inputErrorText!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isHighContrast ? AegisThemes.hcError : cs.error,
              ),
            ),
          ),
        ],
        if (_imagenBytes != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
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
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _imagenBytes!,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        semanticLabel: (_altTextImagen?.isNotEmpty ?? false)
                            ? _altTextImagen
                            : AppStrings.t(lang, 'ai_assist_photo_attached'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        (_imagenNombre != null && _imagenNombre!.isNotEmpty)
                            ? _imagenNombre!
                            : AppStrings.t(lang, 'ai_assist_photo_attached'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _quitarFoto,
                      tooltip: AppStrings.t(lang, 'ai_assist_photo_remove'),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: cs.error,
                      ),
                    ),
                  ],
                ),
                if (_altTextImagen != null && _altTextImagen!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      '${AppStrings.t(lang, 'ai_assist_alt_text_label')}: $_altTextImagen',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCompactInfoChip(
    BuildContext context, {
    required bool isHighContrast,
    required String label,
    bool highlight = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final bgColor = highlight
        ? (isHighContrast ? AegisThemes.hcAccent : cs.primaryContainer)
        : (isHighContrast ? AegisThemes.hcSurface : cs.surfaceContainerHighest);
    final textColor = highlight
        ? (isHighContrast ? Colors.black : cs.onPrimaryContainer)
        : cs.onSurface;
    final borderColor = highlight && !isHighContrast
        ? cs.primary.withValues(alpha: 0.35)
        : cs.outline;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor,
          width: isHighContrast ? 1.8 : 1.0,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildAutoChipsWrap(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final mostrarChips = _tieneResultadoIA ||
        _categoriaEditadaManualmente ||
        _zonaEditadaManualmente ||
        _severidadEditadaManualmente ||
        _modalidadEditadaManualmente;

    if (!mostrarChips) {
      return const SizedBox.shrink();
    }

    final areaOCategoria =
        (!_categoriaEditadaManualmente &&
                _areaSugerida != null &&
                _areaSugerida!.isNotEmpty)
            ? _areaSugerida!
            : (_tipoSeleccionado != null
                ? AppStrings.t(lang, 'type_${_tipoSeleccionado!}')
                : null);

    final zonaLabel = _zonaSeleccionada != null
        ? (_zonaSeleccionada == _zonaPorConfirmar
            ? AppStrings.t(lang, 'zone_por_confirmar')
            : AppStrings.zoneLabel(lang, _zonaSeleccionada!))
        : null;

    final urgencia = _resolverUrgenciaFinal();
    final modoLabel = AppStrings.t(
      lang,
      _esAnonimo ? 'report_anon_chip' : 'report_followup_chip',
    );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        liveRegion: true,
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (areaOCategoria != null)
              _buildCompactInfoChip(
                context,
                isHighContrast: isHighContrast,
                label: areaOCategoria,
              ),
            _buildCompactInfoChip(
              context,
              isHighContrast: isHighContrast,
              label:
                  '${AppStrings.t(lang, 'ai_assist_urgency_label')} $urgencia/5',
              highlight: urgencia >= 4,
            ),
            if (zonaLabel != null)
              _buildCompactInfoChip(
                context,
                isHighContrast: isHighContrast,
                label: zonaLabel,
              ),
            _buildCompactInfoChip(
              context,
              isHighContrast: isHighContrast,
              label: modoLabel,
            ),
            if (_piiSanitizada)
              _buildCompactInfoChip(
                context,
                isHighContrast: isHighContrast,
                label: AppStrings.t(lang, 'report_pii_chip'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAjustarDetallesSection(
    BuildContext context,
    bool isHighContrast,
    String lang,
  ) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _detallesExpandidos,
          label: AppStrings.t(lang, 'report_adjust_details'),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _detallesExpandidos = !_detallesExpandidos;
                });
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.outline,
                      width: isHighContrast ? 2.0 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppStrings.t(lang, 'report_adjust_details'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      ExcludeSemantics(
                        child: Icon(
                          _detallesExpandidos
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 20,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_detallesExpandidos) ...[
          const SizedBox(height: 16),
          // Categoría (6 categorías)
          _buildFieldLabel(
            context,
            AppStrings.t(lang, 'field_type'),
            lang: lang,
          ),
          Semantics(
            label:
                '${AppStrings.t(lang, 'field_type')}, ${AppStrings.t(lang, 'optional_semantics')}',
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
                hintText: AppStrings.t(lang, 'field_type_hint'),
              ),
              items: _tiposIncidente.map((val) {
                return DropdownMenuItem<String>(
                  value: val,
                  child: Text(
                    AppStrings.t(lang, 'type_$val'),
                    style: TextStyle(fontSize: 13, color: cs.onSurface),
                  ),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  _tipoSeleccionado = val;
                  _categoriaEditadaManualmente = true;
                });
              },
            ),
          ),
          const SizedBox(height: 16),

          // Edificio / Zona
          _buildFieldLabel(
            context,
            AppStrings.t(lang, 'field_zone'),
            lang: lang,
          ),
          Semantics(
            label:
                '${AppStrings.t(lang, 'field_zone')}, ${AppStrings.t(lang, 'optional_semantics')}',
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
                hintText: AppStrings.t(lang, 'field_zone_hint'),
              ),
              items: _zonasCampus.map((zona) {
                final zonaText = zona == _zonaPorConfirmar
                    ? AppStrings.t(lang, 'zone_por_confirmar')
                    : AppStrings.zoneLabel(lang, zona);
                return DropdownMenuItem<String>(
                  value: zona,
                  child: Text(
                    zonaText,
                    style: TextStyle(fontSize: 13, color: cs.onSurface),
                  ),
                );
              }).toList(),
              onChanged: (val) {
                setState(() {
                  _zonaSeleccionada = val;
                  _zonaEditadaManualmente = true;
                });
              },
            ),
          ),
          const SizedBox(height: 16),

          // Urgencia
          _buildFieldLabel(
            context,
            AppStrings.t(lang, 'field_priority'),
            lang: lang,
          ),
          _buildPrioridadRail(context, isHighContrast, lang),
          const SizedBox(height: 16),

          // Modalidad: Reporte Anónimo vs Con seguimiento
          _buildFieldLabel(
            context,
            AppStrings.t(lang, 'mode_label'),
            lang: lang,
          ),
          _buildModalidadSelector(context, isHighContrast, lang),
          if (!_esAnonimo) ...[
            const SizedBox(height: 16),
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
          ],
        ],
      ],
    );
  }

  Future<void> _cambiarTab(int nuevoIndice) async {
    if (_tabIndex == nuevoIndice) return;
    await VoiceService.instance.detenerDictado();
    await VoiceService.instance.detener();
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
                                const SizedBox(height: 14),

                                // a) Selector compacto de rol en una sola línea (>=48dp)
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

                                // b) Caja principal "¿Qué pasó?" con micrófono, foto y miniatura
                                _buildDescripcionPrincipal(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),

                                // c) Fila compacta de chips informativos
                                _buildAutoChipsWrap(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),
                                const SizedBox(height: 16),

                                // d) Sección colapsable "Ajustar detalles (opcional)"
                                _buildAjustarDetallesSection(
                                  context,
                                  isHighContrast,
                                  lang,
                                ),
                                const SizedBox(height: 20),

                                // e) Botón principal de Envío (>=52dp)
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

/// Hoja modal consolidada y accesible que muestra la confirmación de folio,
/// estado del análisis, orientación inmediata ("Qué hacer ahora")
/// y lectura automática en voz alta únicamente sobre instrucciones definitivas.
class _ConfirmacionGuiaSheet extends StatefulWidget {
  const _ConfirmacionGuiaSheet({
    required this.incidenteId,
    required this.instruccionesPreliminares,
    required this.isHighContrast,
    required this.lang,
    required this.analisisListo,
    this.areaResponsable,
    this.nivelUrgenciaInicial,
    this.categoriaInicial,
    this.esBarreraInicial = false,
    this.piiSanitizada = false,
    this.esAnonimo = false,
    this.camposFaltantes = const [],
  });

  final String incidenteId;
  final String instruccionesPreliminares;
  final bool isHighContrast;
  final String lang;
  final bool analisisListo;
  final String? areaResponsable;
  final int? nivelUrgenciaInicial;
  final String? categoriaInicial;
  final bool esBarreraInicial;
  final bool piiSanitizada;
  final bool esAnonimo;
  final List<String> camposFaltantes;

  @override
  State<_ConfirmacionGuiaSheet> createState() => _ConfirmacionGuiaSheetState();
}

class _ConfirmacionGuiaSheetState extends State<_ConfirmacionGuiaSheet> {
  late String _instruccionesActuales;
  int? _nivelUrgencia;
  String? _categoriaSugerida;
  String? _areaResponsable;
  bool _esBarreraAccesibilidad = false;
  bool _piiSanitizada = false;
  List<String> _camposFaltantes = const [];
  bool _consultandoGuia = false;
  bool _isSpeaking = false;
  bool _inicioEjecutado = false;

  @override
  void initState() {
    super.initState();
    _instruccionesActuales = widget.instruccionesPreliminares;
    _nivelUrgencia = widget.nivelUrgenciaInicial;
    _categoriaSugerida = widget.categoriaInicial;
    _areaResponsable = widget.areaResponsable;
    _esBarreraAccesibilidad = widget.esBarreraInicial;
    _piiSanitizada = widget.piiSanitizada;
    _camposFaltantes = widget.camposFaltantes.take(2).toList();
    _consultandoGuia = !widget.analisisListo;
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
    if (widget.analisisListo) {
      if (!lectorSistemaActivo && mounted) {
        await _hablarTexto(_instruccionesActuales);
      }
      return;
    }

    // Polling progresivo hacia GET /api/v1/incidentes/:id/instrucciones
    // SIN reproducir TTS sobre textos placeholder mientras consulta.
    const delaysSeconds = [2, 2, 3, 3, 4, 4];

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
            final nuevaArea = ia['area_responsable']?.toString().trim();
            final nuevosFaltantes =
                (ia['campos_faltantes'] as List<dynamic>?)
                    ?.map((e) => e.toString().trim())
                    .where((e) => e.isNotEmpty)
                    .take(2)
                    .toList();

            if (mounted) {
              setState(() {
                if (nuevasInstrucciones != null &&
                    nuevasInstrucciones.isNotEmpty) {
                  _instruccionesActuales = nuevasInstrucciones;
                }
                _nivelUrgencia =
                    (ia['nivel_urgencia'] as num?)?.toInt() ?? _nivelUrgencia;
                _categoriaSugerida =
                    ia['categoria_sugerida']?.toString().trim() ??
                        _categoriaSugerida;
                if (nuevaArea != null && nuevaArea.isNotEmpty) {
                  _areaResponsable = nuevaArea;
                }
                _esBarreraAccesibilidad =
                    ia['es_barrera_accesibilidad'] == true ||
                        _esBarreraAccesibilidad;
                if (ia['pii_sanitizada'] == true) {
                  _piiSanitizada = true;
                }
                if (nuevosFaltantes != null) {
                  _camposFaltantes = nuevosFaltantes;
                }
                _consultandoGuia = false;
              });
            }
            if (!lectorSistemaActivo && mounted) {
              await _hablarTexto(_instruccionesActuales);
            }
            return;
          }
        } else if (res.statusCode == 404) {
          break;
        }
      } catch (_) {
        // Continúa reintentando hasta agotar el backoff
      }
    }

    if (mounted) {
      setState(() {
        _consultandoGuia = false;
      });
      if (!lectorSistemaActivo) {
        await _hablarTexto(_instruccionesActuales);
      }
    }
  }

  Widget _buildModalChip(
    BuildContext context, {
    required String label,
    Color? backgroundColor,
    Color? textColor,
    bool bordered = true,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor ?? cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: bordered
            ? Border.all(
                color: cs.outline,
                width: widget.isHighContrast ? 2 : 1,
              )
            : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: textColor ?? cs.onSurface,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final lang = widget.lang;

    final areaMostrada = (_areaResponsable != null &&
            _areaResponsable!.isNotEmpty)
        ? _areaResponsable!
        : (_categoriaSugerida != null &&
                _categoriaSugerida!.isNotEmpty &&
                AppStrings.t(lang, 'type_${_categoriaSugerida!}') !=
                    'type_${_categoriaSugerida!}'
            ? AppStrings.t(lang, 'type_${_categoriaSugerida!}')
            : null);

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

            // Fila compacta de chips: Folio, Urgencia, Área y badges discretos
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _buildModalChip(
                  context,
                  label: 'Folio: ${widget.incidenteId}',
                ),
                if (_nivelUrgencia != null)
                  _buildModalChip(
                    context,
                    label:
                        '${AppStrings.t(lang, 'ai_assist_urgency_label')} $_nivelUrgencia/5',
                    backgroundColor: widget.isHighContrast
                        ? AegisThemes.hcAccent
                        : cs.primaryContainer,
                    textColor: widget.isHighContrast
                        ? Colors.black
                        : cs.onPrimaryContainer,
                    bordered: widget.isHighContrast,
                  ),
                if (areaMostrada != null)
                  _buildModalChip(
                    context,
                    label:
                        '${AppStrings.t(lang, 'confirm_area_label')}: $areaMostrada',
                  ),
                if (widget.esAnonimo)
                  _buildModalChip(
                    context,
                    label: AppStrings.t(lang, 'report_anon_chip'),
                  ),
                if (_piiSanitizada)
                  _buildModalChip(
                    context,
                    label: AppStrings.t(lang, 'report_pii_chip'),
                  ),
                if (_esBarreraAccesibilidad)
                  _buildModalChip(
                    context,
                    label: AppStrings.t(lang, 'ai_assist_barrier_badge'),
                    backgroundColor: widget.isHighContrast
                        ? AegisThemes.hcFocus
                        : cs.secondaryContainer,
                    textColor: widget.isHighContrast
                        ? Colors.black
                        : cs.onSecondaryContainer,
                    bordered: widget.isHighContrast,
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // Bloque "Qué hacer ahora" con liveRegion para TalkBack / VoiceOver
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
                            AppStrings.t(lang, 'guide_explanation_title'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_consultandoGuia)
                      Row(
                        children: [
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
                              AppStrings.t(lang, 'confirm_loading_guide'),
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      )
                    else ...[
                      Text(
                        _instruccionesActuales,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.45,
                          color: cs.onSurface,
                        ),
                      ),
                      if (_camposFaltantes.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${AppStrings.t(lang, 'confirm_pending_prefix')}: ${_camposFaltantes.take(2).join(' · ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Botón alternable "Detener lectura" / "Repetir lectura" (>=48dp)
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: 48,
              ),
              child: OutlinedButton.icon(
                onPressed: _consultandoGuia
                    ? null
                    : (_isSpeaking
                        ? _detenerLectura
                        : () {
                            VoiceService.instance.desbloquearAudioWeb();
                            _hablarTexto(_instruccionesActuales);
                          }),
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
                      : AppStrings.t(lang, 'guide_btn_repeat'),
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
