# Aegis Campus — Inclusión, Accesibilidad y Respuesta Inteligente (ODS 10 y 11)

**Prototipo funcional (MVP)** desarrollado para el **Hackatón Nacional Ingenio Incluyente 2026** (UVM Campus Mérida).

Aegis Campus es una plataforma híbrida (Web/PWA + App Móvil Android) impulsada por Inteligencia Artificial que elimina barreras de comunicación, accesibilidad física y orientación institucional dentro del campus universitario, con soporte nativo trilingüe (**Español, Inglés y Maya Yucateco**) y estándares de accesibilidad **WCAG AAA**.

---

## Enlaces de Demostración en Vivo

* **Aplicación Web / PWA (Render):** [https://aegis-campus-producci-n.onrender.com](https://aegis-campus-producci-n.onrender.com)
* **Descarga directa de App Android (APK Release):** [Descargar `aegis-campus.apk`](https://aegis-campus-producci-n.onrender.com/downloads/aegis-campus.apk)
  *(También disponible escaneando el código QR directamente en la página principal de la web).*

---

## Características Principales del MVP

1. **Soporte Trilingüe Real (ES / EN / Maaya T'aan `yua`):**
   * Selector de idioma al iniciar la aplicación y cambio dinámico en tiempo real en toda la interfaz.
   * **Guía IA (`POST /api/v1/asistente`):** Orientación institucional paso a paso en lenguaje claro, inglés o maya yucateco.
   * **Voz Dinámica (TTS / STT):** Lectura en voz alta y dictado adaptados por idioma (`es-MX`, `en-US` y normalización fonética para `yua`).
2. **Accesibilidad Universal (WCAG AAA):**
   * Modo **Alto Contraste** en un toque, botones táctiles amplios y etiquetas semánticas para lectores de pantalla.
3. **Reporte Inteligente de Incidentes y Barreras (`POST /api/v1/incidentes`):**
   * Triaje automatizado con IA, detección de barreras de accesibilidad, sanitización de datos personales (PII) y generación de instrucciones de seguridad inmediatas.
4. **Resiliencia en Producción:**
   * Failover automático de modelos Gemini con validación estricta de esquemas (`Zod`) y respuestas de respaldo deterministas en los 3 idiomas.

---

## Arquitectura Tecnológica

| Capa | Tecnología |
| :--- | :--- |
| **App Móvil** | Flutter (Android APK Release) con `flutter_tts`, `speech_to_text` y `ValueNotifier` |
| **Web / PWA** | HTML5, CSS3 (WCAG AAA), Service Worker (`sw.js`) y descarga de APK vía QR |
| **Backend API** | Node.js + Express, Helmet (CSP), Zod, JWT y sanitización PII |
| **Inteligencia Artificial** | Google Gemini API con failover de modelos |
| **Base de Datos e Infraestructura** | PostgreSQL (Neon) + Despliegue continuo en Render |

---

## Propiedad Intelectual y Licencia

**Copyright © 2026 Jesua Emmanuel Gómez Libonatti. Todos los derechos reservados.**

Este proyecto es **software propietario**. El acceso a este repositorio y a los enlaces de demostración se concede exclusivamente a los organizadores y jueces oficiales del Hackatón Nacional **Ingenio Incluyente 2026** con fines de evaluación. Queda estrictamente prohibida su copia, modificación, distribución o uso comercial sin autorización previa por escrito del titular. Consulta el archivo [LICENSE](./LICENSE) para los términos completos.
