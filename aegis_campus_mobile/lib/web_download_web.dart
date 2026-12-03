import 'dart:js_interop';

@JS('window.open')
external JSAny? _jsWindowOpen(String url, String target);

/// Abre [url] en una nueva pestaña/descarga en Flutter Web.
void openExternalUrl(String url) {
  _jsWindowOpen(url, '_blank');
}
