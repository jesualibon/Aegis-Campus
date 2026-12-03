import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show VoidCallback, ValueChanged;

/// Desbloquea la reproducción de audio en navegadores Web (no-op fuera de Web).
void desbloquearAudioWeb() {}

/// Indica si Web Speech API tiene voces disponibles (siempre true fuera de Web).
bool tieneVocesWebDisponibles() => true;

/// Reproduce audio MP3 en base64 usando HTML5 Audio en Web (no disponible fuera de Web).
void reproducirAudioBase64Web(
  String base64Audio, {
  required VoidCallback onComplete,
  required ValueChanged<String> onError,
}) {
  onError('Reproducción Web no disponible en esta plataforma.');
}

/// Detiene la reproducción HTML5 Audio en curso (no-op fuera de Web).
void detenerAudioWeb() {}

/// Lee los bytes y el tipo MIME de un archivo de audio grabado localmente.
Future<({Uint8List bytes, String mimeType})?> leerAudioGrabado(
  String path,
) async {
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final lower = path.toLowerCase();
    String mimeType = 'audio/mp4';
    if (lower.endsWith('.wav')) {
      mimeType = 'audio/wav';
    } else if (lower.endsWith('.webm')) {
      mimeType = 'audio/webm';
    } else if (lower.endsWith('.ogg') || lower.endsWith('.opus')) {
      mimeType = 'audio/ogg';
    } else if (lower.endsWith('.mp3')) {
      mimeType = 'audio/mpeg';
    }
    try {
      await file.delete();
    } catch (_) {}
    return (bytes: bytes, mimeType: mimeType);
  } catch (_) {
    return null;
  }
}
