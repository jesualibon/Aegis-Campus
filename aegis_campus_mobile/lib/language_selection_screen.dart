import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'accessibility_theme.dart';
import 'l10n/app_language.dart';

/// Pantalla inicial accesible de selección de idioma (Español, English, Maaya T'aan).
class LanguageSelectionScreen extends StatelessWidget {
  const LanguageSelectionScreen({
    super.key,
    required this.languageNotifier,
    required this.highContrastNotifier,
    required this.onLanguageSelectedBuilder,
  });

  final ValueNotifier<String> languageNotifier;
  final ValueNotifier<bool> highContrastNotifier;
  final WidgetBuilder onLanguageSelectedBuilder;

  bool _esAltoContraste(BuildContext context) {
    return highContrastNotifier.value || MediaQuery.highContrastOf(context);
  }

  void _seleccionarIdioma(BuildContext context, String code) {
    HapticFeedback.selectionClick();
    languageNotifier.value = code;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: onLanguageSelectedBuilder),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hc = _esAltoContraste(context);
    final currentLang = languageNotifier.value;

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
                    width: hc ? 2.0 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Fila superior con identidad y toggle de Alto Contraste (>=48dp)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              ExcludeSemantics(
                                child: Icon(
                                  Icons.shield_outlined,
                                  color: cs.primary,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Aegis Campus • UVM Mérida',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        MergeSemantics(
                          child: Semantics(
                            toggled: hc,
                            child: IconButton(
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                highContrastNotifier.value =
                                    !highContrastNotifier.value;
                              },
                              tooltip: AppStrings.t(
                                currentLang,
                                'high_contrast_tooltip',
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: Icon(Icons.contrast, color: cs.primary),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Logo / Ícono central
                    Center(
                      child: ExcludeSemantics(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: hc
                                ? AegisThemes.hcAccent
                                : cs.primaryContainer,
                            shape: BoxShape.circle,
                            border: hc
                                ? Border.all(
                                    color: AegisThemes.hcFocus,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                          child: Icon(
                            Icons.language_rounded,
                            size: 36,
                            color: hc ? Colors.black : cs.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    Semantics(
                      header: true,
                      child: Text(
                        'Aegis Campus',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Elige tu idioma • Choose your language • Yéey a t\'aan',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // 3 Botones grandes (>= 56dp de alto)
                    ...AppStrings.supportedLanguages.map((lang) {
                      final code = lang['code']!;
                      final title = lang['title']!;
                      final subtitle = lang['subtitle']!;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: MergeSemantics(
                          child: Semantics(
                            hint: AppStrings.t(currentLang, 'lang_select_hint')
                                .replaceAll('{lang}', title),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 60),
                              child: FilledButton(
                                onPressed: () =>
                                    _seleccionarIdioma(context, code),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(double.infinity, 60),
                                  backgroundColor: hc
                                      ? AegisThemes.hcSurface
                                      : cs.surfaceContainerHighest,
                                  foregroundColor: cs.onSurface,
                                  side: BorderSide(
                                    color: hc ? AegisThemes.hcAccent : cs.outline,
                                    width: hc ? 2.5 : 1.2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  elevation: 0,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                    ExcludeSemantics(
                                      child: Icon(
                                        Icons.arrow_forward_rounded,
                                        color: hc
                                            ? AegisThemes.hcAccent
                                            : cs.primary,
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
            ),
          ),
        ),
      ),
    );
  }
}
