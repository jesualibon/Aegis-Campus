import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show VoidCallback, ValueChanged, kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:record/record.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../l10n/app_language.dart';
import 'voice_web_audio_stub.dart'
    if (dart.library.js_interop) 'voice_web_audio_web.dart' as web_audio;

/// Servicio singleton unificado para TTS (lectura en voz alta) y STT (dictado por voz)
/// compatible con Web (Chrome, Brave, Safari iOS/macOS) y Móvil (Android/iOS)
/// en los idiomas `'es'`, `'en'` y `'yua'`.
class VoiceService {
  VoiceService._();

  static final VoiceService instance = VoiceService._();

  static const Duration _networkTimeout = Duration(seconds: 45);

  final FlutterTts _tts = FlutterTts();
  final SpeechToText _speech = SpeechToText();
  AudioRecorder _recorder = AudioRecorder();

  bool _speechInitialized = false;
  bool _isRecordingFallback = false;
  bool _isFallbackStarting = false;
  int _speakGeneration = 0;

  // Callbacks de la sesión activa de dictado
  String _activeSttLang = 'es';
  String _activeSttBaseUrl = '';
  ValueChanged<String>? _activeOnResult;
  ValueChanged<bool>? _activeOnListeningChanged;
  ValueChanged<String>? _activeOnError;

  /// Desbloquea la reproducción de audio en navegadores Web (especialmente Safari iOS).
  /// Debe llamarse síncronamente al inicio de `onPressed` antes de cualquier `await`.
  void desbloquearAudioWeb() {
    web_audio.desbloquearAudioWeb();
  }

  /// Lee [texto] en voz alta en el idioma [idioma] (`'es'`, `'en'`, `'yua'`).
  /// En Web, si no hay voces locales disponibles o `FlutterTts` falla, usa
  /// automáticamente `POST $baseUrl/api/v1/tts` y reproduce el MP3 vía HTML5 Audio.
  Future<void> hablar({
    required String texto,
    required String idioma,
    required String baseUrl,
    VoidCallback? onStart,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) async {
    final trimmed = texto.trim();
    if (trimmed.isEmpty) {
      onComplete?.call();
      return;
    }

    await detener();
    final generation = ++_speakGeneration;

    final textoFinal = idioma == 'yua'
        ? AppStrings.normalizarFoneticaMaya(trimmed)
        : trimmed;

    if (kIsWeb && !web_audio.tieneVocesWebDisponibles()) {
      await _hablarConBackend(
        texto: textoFinal,
        idioma: idioma,
        baseUrl: baseUrl,
        generation: generation,
        onStart: onStart,
        onComplete: onComplete,
        onError: onError,
      );
      return;
    }

    var settled = false;
    var started = false;

    void finishComplete() {
      if (settled || generation != _speakGeneration) return;
      settled = true;
      onComplete?.call();
    }

    void fallbackOrError(String reason) {
      if (settled || generation != _speakGeneration) return;
      if (kIsWeb) {
        settled = true;
        unawaited(
          _hablarConBackend(
            texto: textoFinal,
            idioma: idioma,
            baseUrl: baseUrl,
            generation: generation,
            onStart: started ? null : onStart,
            onComplete: onComplete,
            onError: onError,
          ),
        );
      } else {
        settled = true;
        onError?.call(reason);
      }
    }

    _tts.setStartHandler(() {
      if (generation != _speakGeneration) return;
      if (!started) {
        started = true;
        onStart?.call();
      }
    });
    _tts.setCompletionHandler(finishComplete);
    _tts.setCancelHandler(finishComplete);
    _tts.setErrorHandler((dynamic msg) {
      fallbackOrError(
        msg?.toString() ?? AppStrings.t(idioma, 'voice_tts_error'),
      );
    });

    try {
      if (idioma == 'en') {
        await _tts.setLanguage('en-US');
        await _tts.setSpeechRate(0.48);
      } else if (idioma == 'yua') {
        await _tts.setLanguage('es-MX');
        await _tts.setSpeechRate(0.42);
      } else {
        await _tts.setLanguage('es-MX');
        await _tts.setSpeechRate(0.50);
      }
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);

      if (generation != _speakGeneration) return;

      if (!started) {
        started = true;
        onStart?.call();
      }

      final result = await _tts.speak(textoFinal);
      if (generation != _speakGeneration) return;

      if (result != 1 && !settled) {
        fallbackOrError(AppStrings.t(idioma, 'voice_tts_error'));
      }
    } catch (e) {
      fallbackOrError(e.toString());
    }
  }

  Future<void> _hablarConBackend({
    required String texto,
    required String idioma,
    required String baseUrl,
    required int generation,
    VoidCallback? onStart,
    VoidCallback? onComplete,
    ValueChanged<String>? onError,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/v1/tts'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'texto': texto, 'idioma': idioma}),
          )
          .timeout(_networkTimeout);

      if (generation != _speakGeneration) return;

      if (response.statusCode < 200 || response.statusCode >= 300) {
        onError?.call(AppStrings.t(idioma, 'voice_tts_error'));
        return;
      }

      final data = jsonDecode(response.body);
      final audioBase64 =
          data is Map ? (data['audioBase64'] as String? ?? '') : '';
      if (audioBase64.isEmpty) {
        onError?.call(AppStrings.t(idioma, 'voice_tts_error'));
        return;
      }

      onStart?.call();
      web_audio.reproducirAudioBase64Web(
        audioBase64,
        onComplete: () {
          if (generation == _speakGeneration) {
            onComplete?.call();
          }
        },
        onError: (err) {
          if (generation == _speakGeneration) {
            onError?.call(err);
          }
        },
      );
    } catch (_) {
      if (generation == _speakGeneration) {
        onError?.call(AppStrings.t(idioma, 'voice_tts_error'));
      }
    }
  }

  /// Detiene cualquier lectura en voz alta en curso (nativa o Web HTML5 Audio).
  Future<void> detener() async {
    _speakGeneration++;
    web_audio.detenerAudioWeb();
    _tts.setStartHandler(() {});
    _tts.setCompletionHandler(() {});
    _tts.setCancelHandler(() {});
    _tts.setErrorHandler((_) {});
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Inicia el dictado por voz en [idioma] (`'es'`, `'en'`, `'yua'`).
  /// En Web, si `speech_to_text` no está disponible o falla con error de red/permiso
  /// (Brave/Safari), cambia automáticamente a grabación con `AudioRecorder` (`MediaRecorder`)
  /// y transcribe al detener mediante `POST $baseUrl/api/v1/transcribir`.
  Future<void> iniciarDictado({
    required String idioma,
    required String baseUrl,
    required ValueChanged<String> onResult,
    required ValueChanged<bool> onListeningChanged,
    ValueChanged<String>? onError,
  }) async {
    await detener();
    await _limpiarDictadoPrevio();

    _activeSttLang = idioma;
    _activeSttBaseUrl = baseUrl;
    _activeOnResult = onResult;
    _activeOnListeningChanged = onListeningChanged;
    _activeOnError = onError;

    final targetLocale = idioma == 'en' ? 'en-US' : 'es-MX';

    if (!_speechInitialized) {
      try {
        _speechInitialized = await _speech.initialize(
          onStatus: _onSpeechStatus,
          onError: _onSpeechError,
        );
      } catch (_) {
        _speechInitialized = false;
      }
    }

    if (!_speechInitialized) {
      if (kIsWeb) {
        await _iniciarGrabacionFallback();
      } else {
        onListeningChanged(false);
        onError?.call(AppStrings.t(idioma, 'voice_mic_permission_error'));
      }
      return;
    }

    final resolvedLocale = await _resolverLocale(targetLocale);
    _speech.statusListener = _onSpeechStatus;
    _speech.errorListener = _onSpeechError;

    onListeningChanged(true);

    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: resolvedLocale,
          listenMode: ListenMode.dictation,
          partialResults: true,
        ),
        onResult: (SpeechRecognitionResult result) {
          final text = result.recognizedWords.trim();
          if (text.isNotEmpty) {
            _activeOnResult?.call(text);
          }
          if (result.finalResult && !_isRecordingFallback) {
            _activeOnListeningChanged?.call(false);
          }
        },
      );
    } catch (_) {
      if (kIsWeb) {
        await _iniciarGrabacionFallback();
      } else {
        onListeningChanged(false);
        onError?.call(AppStrings.t(idioma, 'voice_stt_error'));
      }
    }
  }

  Future<String> _resolverLocale(String targetLocale) async {
    try {
      final locales = await _speech.locales();
      if (locales.isEmpty) return targetLocale;

      final normalizedTarget = targetLocale.replaceAll('-', '_').toLowerCase();
      for (final loc in locales) {
        if (loc.localeId.replaceAll('-', '_').toLowerCase() ==
            normalizedTarget) {
          return loc.localeId;
        }
      }

      final prefix = normalizedTarget.split('_').first;
      for (final loc in locales) {
        if (loc.localeId.toLowerCase().startsWith(prefix)) {
          return loc.localeId;
        }
      }
    } catch (_) {}
    return targetLocale;
  }

  void _onSpeechStatus(String status) {
    if (_isRecordingFallback || _isFallbackStarting) return;
    if (status == 'done' || status == 'notListening') {
      _activeOnListeningChanged?.call(false);
    } else if (status == 'listening') {
      _activeOnListeningChanged?.call(true);
    }
  }

  void _onSpeechError(SpeechRecognitionError error) {
    if (_isRecordingFallback || _isFallbackStarting) return;

    final msg = error.errorMsg.toLowerCase();
    final shouldFallbackOnWeb = kIsWeb &&
        (msg.contains('network') ||
            msg.contains('not-allowed') ||
            msg.contains('service-not-allowed') ||
            msg.contains('language-not-supported') ||
            msg.contains('timeout') ||
            msg.contains('no-speech'));

    if (shouldFallbackOnWeb) {
      unawaited(_cambiarAGrabacionFallback());
      return;
    }

    _activeOnListeningChanged?.call(false);
    final errorText = msg.contains('permission') || msg.contains('not-allowed')
        ? AppStrings.t(_activeSttLang, 'voice_mic_permission_error')
        : AppStrings.t(_activeSttLang, 'voice_stt_error');
    _activeOnError?.call(errorText);
  }

  Future<void> _cambiarAGrabacionFallback() async {
    if (_isRecordingFallback || _isFallbackStarting) return;
    _isFallbackStarting = true;
    try {
      await _speech.cancel();
    } catch (_) {}
    await _iniciarGrabacionFallback();
    _isFallbackStarting = false;
  }

  Future<void> _iniciarGrabacionFallback() async {
    try {
      final hasPermission = await _recorder.hasPermission();
      if (!hasPermission) {
        _activeOnListeningChanged?.call(false);
        _activeOnError?.call(
          AppStrings.t(_activeSttLang, 'voice_mic_permission_error'),
        );
        return;
      }

      final encoder = await _seleccionarEncoderWeb();
      await _recorder.start(RecordConfig(encoder: encoder), path: '');
      _isRecordingFallback = true;
      _activeOnListeningChanged?.call(true);
    } catch (_) {
      _isRecordingFallback = false;
      _activeOnListeningChanged?.call(false);
      _activeOnError?.call(
        AppStrings.t(_activeSttLang, 'voice_recording_error'),
      );
    }
  }

  Future<AudioEncoder> _seleccionarEncoderWeb() async {
    const candidates = [
      AudioEncoder.opus,
      AudioEncoder.aacLc,
      AudioEncoder.wav,
    ];
    for (final encoder in candidates) {
      try {
        if (await _recorder.isEncoderSupported(encoder)) {
          return encoder;
        }
      } catch (_) {}
    }
    return AudioEncoder.wav;
  }

  /// Detiene el dictado activo. Si está usando grabación de respaldo (`AudioRecorder`),
  /// envía el audio grabado a `POST $baseUrl/api/v1/transcribir` y entrega el texto
  /// mediante `onResult`.
  Future<void> detenerDictado() async {
    if (_isRecordingFallback) {
      _isRecordingFallback = false;
      _activeOnListeningChanged?.call(false);
      try {
        final path = await _recorder.stop();
        if (path == null || path.isEmpty) {
          _activeOnError?.call(
            AppStrings.t(_activeSttLang, 'voice_recording_error'),
          );
          return;
        }

        final audioData = await web_audio.leerAudioGrabado(path);
        if (audioData == null || audioData.bytes.isEmpty) {
          _activeOnError?.call(
            AppStrings.t(_activeSttLang, 'voice_recording_error'),
          );
          return;
        }

        final response = await http
            .post(
              Uri.parse('$_activeSttBaseUrl/api/v1/transcribir'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'audioBase64': base64Encode(audioData.bytes),
                'mimeType': audioData.mimeType,
                'idioma': _activeSttLang,
              }),
            )
            .timeout(_networkTimeout);

        if (response.statusCode < 200 || response.statusCode >= 300) {
          _activeOnError?.call(
            AppStrings.t(_activeSttLang, 'voice_recording_error'),
          );
          return;
        }

        final decoded = jsonDecode(response.body);
        final texto =
            decoded is Map ? (decoded['texto'] as String? ?? '').trim() : '';
        if (texto.isNotEmpty) {
          _activeOnResult?.call(texto);
        } else {
          _activeOnError?.call(
            AppStrings.t(_activeSttLang, 'voice_stt_error'),
          );
        }
      } catch (_) {
        _activeOnError?.call(
          AppStrings.t(_activeSttLang, 'voice_recording_error'),
        );
      }
      return;
    }

    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {}
    _activeOnListeningChanged?.call(false);
  }

  Future<void> _limpiarDictadoPrevio() async {
    if (_isRecordingFallback) {
      _isRecordingFallback = false;
      try {
        await _recorder.stop();
      } catch (_) {}
    }
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {}
    _speech.statusListener = null;
    _speech.errorListener = null;
  }

  /// Libera recursos activos de voz cuando la vista principal se desmonta.
  void dispose() {
    unawaited(detener());
    _speech.statusListener = null;
    _speech.errorListener = null;
    try {
      if (_speech.isListening) {
        unawaited(_speech.stop());
      }
    } catch (_) {}
    if (_isRecordingFallback) {
      _isRecordingFallback = false;
      try {
        unawaited(_recorder.stop());
      } catch (_) {}
    }
    try {
      unawaited(_recorder.dispose());
    } catch (_) {}
    _recorder = AudioRecorder();
    _activeOnResult = null;
    _activeOnListeningChanged = null;
    _activeOnError = null;
  }
}
