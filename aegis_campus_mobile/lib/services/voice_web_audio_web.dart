import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show VoidCallback, ValueChanged;
import 'package:http/http.dart' as http;

const String _silentWavDataUri =
    'data:audio/wav;base64,UklGRigAAABXQVZFZm10IBIAAAABAAEARKwAAIhYAQACABAAAABkYXRhAgAAAAEA';

@JS('Audio')
extension type _JSWebAudio._(JSObject _) implements JSObject {
  external factory _JSWebAudio([String? src]);
  external JSPromise<JSAny?> play();
  external void pause();
  external set currentTime(num value);
  external set volume(num value);
  external set src(String value);
  external set onended(JSFunction? handler);
  external set onerror(JSFunction? handler);
}

@JS('AudioContext')
extension type _JSAudioContext._(JSObject _) implements JSObject {
  external factory _JSAudioContext();
  external String get state;
  external JSPromise<JSAny?> resume();
}

@JS('AudioContext')
external JSFunction? get _audioContextCtor;

@JS('speechSynthesis')
extension type _JSSpeechSynthesis._(JSObject _) implements JSObject {
  external JSArray<JSAny?> getVoices();
}

@JS('speechSynthesis')
external _JSSpeechSynthesis? get _speechSynthesis;

@JS('URL.revokeObjectURL')
external void _revokeObjectURL(String url);

_JSWebAudio? _activeAudio;
_JSAudioContext? _sharedAudioContext;
bool _audioUnlocked = false;

/// Desbloquea autoplay de audio en Safari iOS / navegadores Web.
/// Debe llamarse síncronamente dentro de un evento de usuario (`onPressed`).
void desbloquearAudioWeb() {
  try {
    if (_audioContextCtor != null) {
      _sharedAudioContext ??= _JSAudioContext();
      if (_sharedAudioContext!.state == 'suspended') {
        _sharedAudioContext!.resume().toDart.ignore();
      }
    }
  } catch (_) {}

  if (_audioUnlocked) return;
  try {
    final silentAudio = _JSWebAudio(_silentWavDataUri);
    silentAudio.volume = 0;
    silentAudio.play().toDart.then((_) {
      _audioUnlocked = true;
    }).catchError((_) {});
  } catch (_) {}
}

/// Verifica si `window.speechSynthesis.getVoices()` tiene voces cargadas.
bool tieneVocesWebDisponibles() {
  try {
    final synth = _speechSynthesis;
    if (synth == null) return false;
    return synth.getVoices().length > 0;
  } catch (_) {
    return false;
  }
}

/// Reproduce audio MP3 en base64 mediante HTML5 Audio (`data:audio/mpeg;base64,...`).
void reproducirAudioBase64Web(
  String base64Audio, {
  required VoidCallback onComplete,
  required ValueChanged<String> onError,
}) {
  detenerAudioWeb();

  var settled = false;
  void finishOk() {
    if (settled) return;
    settled = true;
    _activeAudio = null;
    onComplete();
  }

  void finishErr(String msg) {
    if (settled) return;
    settled = true;
    _activeAudio = null;
    onError(msg);
  }

  try {
    final audio = _JSWebAudio('data:audio/mpeg;base64,$base64Audio');
    _activeAudio = audio;

    audio.onended = ((JSAny? _) {
      finishOk();
    }).toJS;

    audio.onerror = ((JSAny? _) {
      finishErr('Error al reproducir audio HTML5.');
    }).toJS;

    audio.play().toDart.catchError((Object err) {
      finishErr('No se pudo iniciar la reproducción de audio: $err');
      return null;
    });
  } catch (e) {
    finishErr('Error inicializando audio Web: $e');
  }
}

/// Detiene cualquier reproducción HTML5 Audio en curso.
void detenerAudioWeb() {
  final current = _activeAudio;
  if (current == null) return;
  _activeAudio = null;
  try {
    current.onended = null;
    current.onerror = null;
    current.pause();
    current.currentTime = 0;
    current.src = '';
  } catch (_) {}
}

/// Lee los bytes y MIME type de una URL `blob:` generada por `record` en Web.
Future<({Uint8List bytes, String mimeType})?> leerAudioGrabado(
  String path,
) async {
  try {
    final response = await http.get(Uri.parse(path));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return null;
    }
    final rawContentType = response.headers['content-type'] ?? 'audio/webm';
    final mimeType = rawContentType.split(';').first.trim().isNotEmpty
        ? rawContentType.split(';').first.trim()
        : 'audio/webm';
    try {
      _revokeObjectURL(path);
    } catch (_) {}
    return (bytes: response.bodyBytes, mimeType: mimeType);
  } catch (_) {
    return null;
  }
}
