# Aegis Campus — Sistema Accesible de Alerta Temprana, Triaje IA e Inclusión Universitaria

**UVM Campus Mérida • Hackatón Nacional UVM 2026**

**Aegis Campus** es una plataforma integral de seguridad, protección civil e inclusión universitaria diseñada para reducir los tiempos de respuesta ante emergencias y eliminar barreras físicas y digitales dentro del campus. Combina una **app móvil nativa en Flutter**, una **Aplicación Web Progresiva (PWA)** instalable sin fricción, un **Centro de Mando en tiempo real** con Socket.io y un **motor de triaje y analítica predictiva con Google Gemini (`gemini-3.8-flash`)** bajo un estricto modelo de privacidad *Zero-PII*.

---

## 1. Alineación con los Objetivos de Desarrollo Sostenible (ODS)

| Objetivo de Desarrollo Sostenible | Cómo lo materializa Aegis Campus en código real |
| :--- | :--- |
| **ODS 10 — Reducción de las desigualdades** | • **Reporte por Voz (STT):** Dictado en español (`es_MX`) para personas con discapacidad visual, motriz o en estado de crisis.<br>• **Lectura en Voz Alta (TTS) y Coexistencia:** Lectura automática de folio e instrucciones de Gemini (`flutter_tts`), coordinada con `MediaQuery.accessibleNavigationOf(context)` y `Semantics(liveRegion: true)` para no colisionar con TalkBack/VoiceOver.<br>• **Modo Alto Contraste WCAG 2.1 AAA:** Paleta `#000000` / `#FFFFFF` / `#FFCC00` / `#00FFFF` (`lib/accessibility_theme.dart`) y objetivos táctiles $\ge 48\text{dp}$.<br>• **Reporte de Barreras Físicas:** Categoría dedicada `Accesibilidad` y detección transversal automática (`es_barrera_accesibilidad`) por IA. |
| **ODS 11 — Ciudades y comunidades sostenibles** | • **Triaje Inteligente No Bloqueante:** `gemini-3.8-flash` clasifica urgencia (`1–5`), genera pasos seguros para el usuario y checklist táctico para el operador.<br>• **Analítica Preventiva del Campus:** `GET /api/v1/ia/diagnostico` identifica zonas críticas, patrones recurrentes de barreras de movilidad y genera 3 recomendaciones preventivas accionables.<br>• **PWA Resiliente:** Caché del App Shell (`frontend/sw.js`) con indicador accesible offline para operar en zonas de baja conectividad. |

---

## 2. Arquitectura del Sistema

```mermaid
flowchart TD
    subgraph Clientes["Capa de Clientes Inclusivos"]
        FL["Flutter App (aegis_campus_mobile)<br/>STT + TTS + Alto Contraste AAA + Semantics"]
        PWA["PWA Pública (frontend/reportar.html)<br/>manifest.json + sw.js (aegis-shell-v1)"]
        DASH["Centro de Mando (frontend/dashboard.html)<br/>Mapa Ortogonal + Diagnóstico IA + Socket.io"]
    end

    subgraph Backend["Backend Node.js / Express 5 (backend/)"]
        API_POST["POST /api/v1/incidentes<br/>201 Inmediato + instrucciones_preliminares"]
        API_TTS["GET /api/v1/incidentes/:id/instrucciones<br/>Consulta Zero-PII para TTS"]
        API_DIAG["GET /api/v1/ia/diagnostico<br/>JWT + Rate Limit + Caché 120s"]
        GEMINI_SVC["services/gemini.js<br/>gemini-3.8-flash + Zod + Timeout 6s/8s"]
        FALLBACK["Fallback Heurístico Determinista (<1ms)"]
        SOCK["Socket.io (Sala autenticada 'operadores')<br/>nueva_alerta / incidente_analizado"]
    end

    subgraph Datos["Persistencia e IA"]
        PG[("Neon PostgreSQL<br/>incidentes.analisis_ia (JSONB)<br/>Índice parcial ODS 10/11")]
        GEM["Google Gemini API<br/>gemini-3.8-flash (JSON estricto)"]
    end

    FL -->|"HTTPS JSON"| API_POST
    PWA -->|"HTTPS JSON"| API_POST
    API_POST -->|"INSERT + Guía preliminar"| PG
    API_POST -->|"Emit nueva_alerta"| SOCK
    API_POST -.->|"setImmediate() asíncrono"| GEMINI_SVC
    GEMINI_SVC -->|"Payload Zero-PII (<=6s)"| GEM
    GEMINI_SVC -.->|"Error / Timeout / Sin API Key"| FALLBACK
    GEMINI_SVC -->|"UPDATE analisis_ia JSONB"| PG
    FALLBACK -->|"UPDATE analisis_ia JSONB"| PG
    GEMINI_SVC -->|"Emit incidente_analizado"| SOCK
    SOCK -->|"Tiempo Real"| DASH
    FL -->|"Polling 2s x 3 para TTS"| API_TTS
    API_TTS --> PG
    DASH -->|"Últimos 20 incidentes"| API_DIAG
    API_DIAG --> PG
    API_DIAG --> GEMINI_SVC
```

### Componentes del Monorepo

- **`backend/` (Node.js >= 20, Express 5, Socket.io, `pg`, `@google/genai`, `zod`):**
  - `server.js`: API REST, autenticación JWT por cookie `HttpOnly`, RBAC (`OPERADOR` / `SUPERADMIN`), WebSockets en sala `operadores`, puente XML/SOAP (`POST /soap/ExpedienteMedicoService`), despacho de correo asíncrono y cabeceras CSP con Helmet.
  - `services/gemini.js`: Contrato estricto con `gemini-3.8-flash` (`responseMimeType: 'application/json'`, `responseSchema`, `temperature: 0.15`), validación en runtime con `zod` (`AnalisisIaSchema`, `DiagnosticoCampusSchema`), timeouts duros (`6000 ms` triaje / `8000 ms` diagnóstico) mediante `AbortController` + `Promise.race`, y motores de fallback heurístico/estadístico local.
  - `database/db.js`: Pool SSL hacia Neon PostgreSQL, inicialización idempotente (`initDB()`) con columna `analisis_ia JSONB` e índice parcial `idx_incidentes_barrera_accesibilidad`.
- **`frontend/` (HTML5, Tailwind CSS, Vanilla JS, PWA):**
  - `reportar.html`: Formulario público optimizado para móvil con banner offline accesible (`role="status"`).
  - `dashboard.html` & `js/app.js`: Monitor táctico en tiempo real con mapa ortogonal, actualización en vivo vía `incidente_analizado`, panel **"Diagnóstico Preventivo con Gemini"** y renderizado estricto vía `textContent` (cero XSS).
  - `manifest.json` & `sw.js`: PWA instalable (`display: "standalone"`) con exclusión estricta *Network Only* para `/api/*`, `/socket.io/*`, `/soap/*`, `/centro-mando` y `/dashboard.html`.
- **`aegis_campus_mobile/` (Flutter / Dart):**
  - `lib/accessibility_theme.dart`: Temas `AegisThemes.standard` y `AegisThemes.highContrast` (WCAG 2.1 AAA).
  - `lib/main.dart`: Dictado por voz (`speech_to_text`), confirmación persistente con lectura en voz alta (`flutter_tts`), conmutador de alto contraste, objetivos táctiles $\ge 48\text{dp}$ y árbol `Semantics`.

---

## 3. Seguridad y Privacidad (*Privacy by Design*)

1. **Regla Zero-PII hacia Google Gemini:**
   - La función `analizarIncidente({ tipo_emergencia, severidad, zona_id, descripcion })` desestructura únicamente esos 4 campos operativos.
   - **Nunca** se envían `telefono`, `nombre_reportante`, `correo` ni `expediente_json` (`expediente_soap`: tipo de sangre, alergias, póliza).
   - Todo texto libre atraviesa `redactarPII(texto)` para enmascarar correos, teléfonos y matrículas antes de construir el prompt.
2. **Aislamiento de Respuestas y Salas Tiempo Real:**
   - `POST /api/v1/incidentes` responde `201 Created` únicamente con `{ id, zona_id, tipo_emergencia, severidad, estado, timestamp }` e `instrucciones_preliminares`.
   - `GET /api/v1/incidentes/:id/instrucciones` expone únicamente `{ id, listo, analisis_ia: { categoria_sugerida, nivel_urgencia, es_barrera_accesibilidad, instrucciones_usuario } }`.
   - Las rutas operativas (`GET /api/v1/incidentes/activos`, `PATCH /api/v1/incidentes/:id`, `GET /api/v1/ia/diagnostico`) requieren cookie JWT válida (`verificarToken`).
   - Socket.io solo une a la sala `operadores` a clientes con JWT verificado en el handshake.
3. **Prevención XSS y Endurecimiento HTTP:**
   - Toda salida generada por IA se inserta en el DOM exclusivamente con `textContent`.
   - Helmet aplica CSP restrictiva (`manifestSrc: ["'self'"]`, `workerSrc: ["'self'"]`) y `express-rate-limit` protege login, reportes, suscripciones y analítica IA.

---

## 4. Guía Rápida de Instalación y Ejecución Local

### Requisitos Previos
- **Node.js** `>= 20.0.0` y **npm**
- Base de datos **PostgreSQL** (Neon Serverless o local)
- **Flutter SDK** (para compilar la app móvil)

### 4.1 Backend y Frontend Web
1. Clona el repositorio e instala dependencias del backend:
   ```bash
   cd backend
   npm install
   ```
2. Crea `backend/.env` a partir de la plantilla `backend/.env.example` y configura tus variables reales (nunca subas `.env` al repositorio):
   - Obligatorias: `DATABASE_URL`, `JWT_SECRET`
   - Recomendadas: `GEMINI_API_KEY` (si se omite, el servidor arranca y opera en modo fallback heurístico local), `ADMIN_EMAIL`, `ADMIN_PASSWORD`, `ALLOWED_ORIGIN`
   - Notificaciones (opcionales): `GOOGLE_SCRIPT_URL`, `SMTP_HOST`, `SMTP_USER`, `SMTP_PASS`, `EMAIL_DESTINOS`
3. Inicia el servidor:
   ```bash
   npm start
   ```
4. Vistas disponibles:
   - Reporte público (PWA): `http://localhost:3000/`
   - Login operadores: `http://localhost:3000/login`
   - Centro de Mando (requiere sesión): `http://localhost:3000/centro-mando`

### 4.2 Aplicación Móvil (Flutter) y PWA
- **Descarga directa del APK:** Disponible en `/descargas/aegis-campus.apk` (`frontend/descargas/aegis-campus.apk`).
- **Compilación desde código fuente:**
  ```bash
  cd aegis_campus_mobile
  flutter pub get
  flutter analyze
  flutter build apk --release
  ```
- **Instalación como PWA:**
  - **Android / Chrome:** Abre la URL pública y selecciona *"Instalar aplicación"* o *"Agregar a la pantalla principal"*.
  - **iOS / Safari:** Abre la URL pública, pulsa el botón **Compartir** y selecciona **"Agregar a inicio"**.

---

## 5. Declaración Explícita de Uso de Inteligencia Artificial

En cumplimiento con los lineamientos de transparencia académica y tecnológica del **Hackatón Nacional UVM 2026**, se declara explícitamente el uso de herramientas de Inteligencia Artificial tanto en tiempo de ejecución del producto como durante su ciclo de ingeniería:

| Ámbito / Artefacto | Propósito Específico | Herramienta / Modelo Utilizado | Supervisión y Validación Humana |
| :--- | :--- | :--- | :--- |
| **Motor de Triaje en Tiempo de Ejecución (`backend/services/gemini.js`)** | Clasificación automática de incidentes (`categoria_sugerida`, `nivel_urgencia` 1–5), detección transversal de barreras (`es_barrera_accesibilidad`), instrucciones claras para el usuario y acciones para operadores. | **Google Gemini API** — Modelo `gemini-3.8-flash` (vía `@google/genai`, salida JSON estricta). | Validación determinista con `zod` (`AnalisisIaSchema`), filtro `redactarPII()`, timeout duro de `6000 ms` y motor de fallback heurístico local. |
| **Analítica Predictiva del Campus (`GET /api/v1/ia/diagnostico`)** | Evaluación de los últimos 20 incidentes anonimizados para determinar nivel de riesgo general, zonas críticas, patrones ODS 10/11 y 3 recomendaciones preventivas. | **Google Gemini API** — Modelo `gemini-3.8-flash`. | Validación estricta con `DiagnosticoCampusSchema` (`zod`), caché TTL `120 s`, rate limiting y fallback estadístico determinista. |
| **Arquitectura y Diseño Técnico (`docs/arquitectura_ia_inclusion.md`)** | Redacción del plano técnico de integración de Gemini, contratos JSON, flujos STT/TTS, WCAG AAA y arquitectura PWA. | **Google Antigravity** (asistido por **Gemini 4 Carbon**). | Revisión y aprobación arquitectónica del equipo antes de iniciar la codificación. |
| **Implementación Backend, Frontend PWA y Flutter (`backend/`, `frontend/`, `aegis_campus_mobile/`)** | Programación asistida de `services/gemini.js`, Service Worker `sw.js`, panel de diagnóstico XSS-safe, tema Alto Contraste AAA y flujos STT/TTS. | **Google Antigravity** (asistido por **Gemini 4 Neon** y **Gemini 4 Hydrogen**). | Pruebas funcionales locales, validación `node --check`, `flutter analyze`, `flutter test` y compilación de APK `--release`. |
| **Auditoría de Seguridad y Documentación Final (`README.md`, `docs/*.md`)** | Auditoría de solo lectura (Zero-PII, XSS, CSP, secretos, accesibilidad $\ge 48\text{dp}$) y elaboración de memoria técnica, matriz QA/ODS y guion de pitch. | **Google Antigravity** (asistido por **Claude Opus 5.5** y **Gemini 4 Carbon**). | Verificación manual de ausencia de credenciales reales y comprobación directa contra archivos del repositorio. |
