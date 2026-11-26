# Memoria Técnica, Diseño Conceptual y Manuales de Operación — Aegis Campus

> **Nota para Google Docs:** Este documento está estructurado para copiarse directamente en Google Docs conservando encabezados, listas, tablas y bloques de flujo.

---

## 1. Planteamiento del Problema y Objetivos

### 1.1 Problema Identificado
En los campus universitarios, la gestión de emergencias médicas, incidentes de seguridad y fallas de protección civil suele depender de llamadas telefónicas, mensajes informales o formularios web rígidos. Esta dinámica genera tres brechas críticas:
1. **Desigualdad en el acceso al auxilio (ODS 10):** Personas con discapacidad visual, movilidad reducida, baja alfabetización digital o en estado de crisis aguda enfrentan formularios con botones pequeños, bajo contraste y sin soporte de voz para reportar ni escuchar instrucciones.
2. **Invisibilidad de barreras físicas (ODS 11):** Rampas bloqueadas, elevadores fuera de servicio o rutas podotáctiles obstruidas rara vez se registran como incidentes prioritarios y no generan analítica preventiva.
3. **Saturación cognitiva en el monitoreo:** Los operadores reciben texto libre sin priorización estructurada ni síntesis inmediata de acciones tácticas.

### 1.2 Objetivo General y Específicos
- **Objetivo General:** Proveer un sistema de alerta temprana e inclusión universitaria en tiempo real para **UVM Campus Mérida**, impulsado por **Google Gemini (`gemini-3.8-flash`)**, **Flutter accesible** y **PWA instalable**.
- **Objetivos Específicos:**
  1. Reducir la fricción de reporte mediante dictado por voz (`es_MX`), Alto Contraste WCAG 2.1 AAA y objetivos táctiles $\ge 48\text{dp}$.
  2. Ejecutar triaje inteligente asíncrono con Gemini en $\le 6\text{s}$ sin exponer PII ni datos médicos, devolviendo instrucciones claras aptas para lectura por voz (TTS).
  3. Dotar al Centro de Mando de analítica predictiva sobre los últimos 20 incidentes para prevenir recurrencias y detectar patrones de accesibilidad.

---

## 2. Boceto Conceptual y Flujo de Pantallas

### 2.1 Flujo de Pantalla Móvil Accesible (Flutter — `aegis_campus_mobile`)

```text
+-------------------------------------------------------+
| [Escudo] Aegis Campus • UVM Mérida   [◐]  [🔔 Alertas] |  <- Botones >= 48x48dp
+-------------------------------------------------------+
| Reportar una emergencia                 (Header Sem.) |
| Envía una alerta directa al centro de monitoreo.      |
|                                                       |
| Ubicación en el campus *                              |
| [ Edificio E - Fisioterapia (PB)                  v ] |
|                                                       |
| Tipo de incidente *                                   |
| [ Barrera de Accesibilidad / Inclusión            v ] |
|                                                       |
| Prioridad *                                           |
| [ (•) Baja  ] [ (•) Media ] [ (•) Alta            ]   |  <- Riel >= 48dp + Semantics
|                                                       |
| Detalles de la situación Opcional                     |
| +---------------------------------------------------+ |
| | Rampa bloqueada por mobiliario...                 | |
| +---------------------------------------------------+ |
| [ 🎤 Dictar por voz (es-MX) / Detener dictado       ] |  <- >= 48dp (STT)
|                                                       |
| Teléfono de contacto Opcional                         |
| [ Ej. 999-123-4567                                  ] |
|                                                       |
| [                  Enviar reporte                   ] |  <- >= 52dp
+-------------------------------------------------------+
                         |
                         v (201 Created + Polling 2s x 3)
+-------------------------------------------------------+
| Reporte registrado                              [ X ] |
| [Folio: INC-XXXX] [Urgencia 3/5] [Accesibilidad ODS]  |
| +---------------------------------------------------+ |
| | Instrucciones de seguridad (Gemini IA)            | |  <- Semantics(liveRegion)
| | Permanezca en una zona segura en planta baja...   | |
| +---------------------------------------------------+ |
| [ 🔊 Repetir instrucciones / Detener lectura        ] |  <- TTS (flutter_tts)
| [                    Entendido                      ] |
+-------------------------------------------------------+
```

### 2.2 Flujo Web Pública PWA (`frontend/reportar.html`)
- **Estado Conectado:** Misma experiencia ágil en una columna (`max-w-[500px]`), instalable en Android/iOS desde el navegador gracias a `manifest.json` y meta tags `apple-mobile-web-app-*`.
- **Estado Sin Conexión:** Service Worker `sw.js` (`aegis-shell-v1`) entrega la interfaz base desde caché y activa automáticamente el banner accesible `#banner-offline` (`role="status"`, `aria-live="polite"`).

### 2.3 Flujo Centro de Mando (`frontend/dashboard.html`)
1. **Franja Superior (`lg:col-span-12`):** Panel **"Diagnóstico Preventivo con Gemini"** con botón *"Analizar campus con IA"* que despliega: Nivel de riesgo general, Resumen ejecutivo, Zonas críticas, Patrones de accesibilidad (ODS 10/11) y 3 Recomendaciones preventivas.
2. **Columna Izquierda (`lg:col-span-7`):** Mapa ortogonal interactivo del campus con pines sincronizados por zona.
3. **Columna Derecha (`lg:col-span-5`):** Tarjetas de incidentes en tiempo real con actualización en vivo al llegar `incidente_analizado` (Urgencia 1–5, badge ODS 10/11, resumen ejecutivo y lista desplegable de `acciones_operador`).

---

## 3. Historias de Usuario Enfocadas en Inclusión (ODS 10 y ODS 11)

| ID | Perfil de Usuario | Historia de Usuario | Criterio de Aceptación Técnico |
| :--- | :--- | :--- | :--- |
| **HU-01** | Estudiante con discapacidad visual | **Como** estudiante con ceguera o baja visión usando TalkBack, **quiero** navegar el formulario con etiquetas claras, activar Alto Contraste y dictar mi emergencia por voz, **para** pedir ayuda sin depender de terceros y sin que dos lectores de voz se superpongan. | Botones $\ge 48\text{dp}$, `Semantics(header/selected/liveRegion)`, paleta AAA `#000000/#FFFFFF/#FFCC00` y `FlutterTts` silenciado automáticamente si `accessibleNavigationOf(context) == true`. |
| **HU-02** | Estudiante usuario de silla de ruedas | **Como** estudiante con movilidad reducida, **quiero** reportar una rampa o elevador obstruido y recibir instrucciones de ruta segura en planta baja, **para** desplazarme con autonomía por el campus. | Opción `Accesibilidad` en catálogo, detección automática `es_barrera_accesibilidad: true` en Gemini y guía clara orientada a rutas niveladas. |
| **HU-03** | Persona en estado de crisis aguda | **Como** integrante de la comunidad en medio de una emergencia médica o de seguridad, **quiero** enviar la alerta en segundos dictando lo que ocurre y escuchar las indicaciones sin leer texto pequeño, **para** actuar de forma segura mientras llega el auxilio. | `POST /api/v1/incidentes` responde `201` al instante con `instrucciones_preliminares` y la hoja modal lee en voz alta (`speechRate: 0.47`) el folio y la guía de Gemini. |
| **HU-04** | Operador de Seguridad del Campus | **Como** operador del Centro de Mando, **quiero** ver la urgencia clasificada por IA y consultar el diagnóstico preventivo de los últimos 20 incidentes, **para** despachar primero los casos críticos y corregir puntos de riesgo recurrentes. | Evento `incidente_analizado` actualiza la tarjeta en vivo y `GET /api/v1/ia/diagnostico` entrega zonas críticas, barreras y 3 recomendaciones. |

---

## 4. Manual de Usuario (Estudiantes y Comunidad Universitaria)

### 4.1 Instalación en el Teléfono
- **Opción A — App Android (APK):**
  1. Desde el navegador de tu teléfono Android, entra a la dirección del sistema y descarga el paquete desde `/descargas/aegis-campus.apk` (o instálalo directamente si fue compartido por el campus).
  2. Permite la instalación desde tu navegador si Android lo solicita y abre **Aegis Campus**.
- **Opción B — Aplicación Web Progresiva (PWA en Android o iOS):**
  - **En Android (Chrome):** Abre la página principal de reporte y pulsa **"Instalar aplicación"** en el aviso inferior o en el menú `⋮`.
  - **En iPhone / iPad (Safari):** Abre la página principal, toca el ícono **Compartir** (cuadro con flecha hacia arriba) y elige **"Agregar a inicio"**. La app abrirá a pantalla completa (`standalone`).

### 4.2 Uso de Funciones de Accesibilidad y Reporte (App Flutter)
1. **Activar Modo Alto Contraste (WCAG AAA):**
   - Toca el ícono de contraste (`◐`) en la esquina superior derecha de la tarjeta. El fondo cambiará a negro puro (`#000000`) con textos blancos y botones amarillo táctico (`#FFCC00`). Si tu teléfono ya tiene activado el alto contraste del sistema, la app lo detectará automáticamente.
2. **Completar Ubicación, Tipo y Prioridad:**
   - Selecciona el edificio o zona del campus.
   - Si reportas un elevador dañado, rampa obstruida o falta de acceso seguro, selecciona **"Barrera de Accesibilidad / Inclusión"**.
   - Elige la prioridad (**Baja**, **Media** o **Alta**).
3. **Dictar por Voz (Speech-to-Text):**
   - Toca el botón **"Dictar por voz"** debajo del campo *Detalles de la situación*.
   - Al primer uso, acepta el permiso de micrófono. Habla de forma natural en español (hasta 30 segundos).
   - Al finalizar, si no habías elegido tipo de incidente, la app puede pre-seleccionar automáticamente *Accesibilidad*, *Médica* o *Incendio* según lo que dictaste.
4. **Enviar y Escuchar Instrucciones (Text-to-Speech):**
   - Pulsa **"Enviar reporte"**. Se abrirá la pantalla de confirmación con tu **Folio** (ej. `INC-XXXX`) e instrucciones preliminares inmediatas.
   - En pocos segundos se actualizará con las **Instrucciones de seguridad (Gemini IA)**.
   - Si no usas TalkBack/VoiceOver, la app leerá en voz alta tu folio y las instrucciones; puedes usar **"Detener lectura"** o **"Repetir instrucciones"** en cualquier momento. Si usas lector de pantalla del sistema, toca **"Reproducir voz alta"** solo si deseas escucharlo con el motor adicional.

---

## 5. Manual de Operador (Centro de Mando)

### 5.1 Acceso al Centro de Mando
1. Ingresa a `/login` con tu correo institucional y contraseña de operador (`OPERADOR` o `SUPERADMIN`).
2. El sistema asigna una cookie de sesión segura `HttpOnly` (vigencia 8 horas) y conecta tu navegador por Socket.io a la sala autenticada `operadores`.

### 5.2 Interpretación del Triaje en Vivo de Gemini
Al llegar un nuevo reporte (`nueva_alerta`), la tarjeta aparece inmediatamente con el indicador *"Analizando triaje con Gemini IA..."*. En $\le 6$ segundos, al recibirse `incidente_analizado`, la tarjeta se actualiza en vivo mostrando:
- **Badge `IA Urgencia X/5`:** Escala del `1` (informativo) al `5` (crítico vital), con código de color progresivo.
- **Categoría sugerida:** Reclasificación operativa (`Médica`, `Seguridad`, `Infraestructura` o `Accesibilidad`).
- **Badge `Barrera de Accesibilidad (ODS 10/11)`:** Aparece en índigo cuando la IA detecta obstáculos de movilidad, rampas o accesos, incluso si el usuario lo reportó en otra categoría.
- **Resumen ejecutivo:** Síntesis de máximo 2 líneas para lectura rápida de despacho.
- **Acciones sugeridas para operador:** Desplegable con 2 a 5 pasos tácticos concretos para seguridad, brigadistas o servicio médico.
- **Botones de ciclo de vida:** Usa **Atender** (`EN ATENCIÓN`) y **Resolver** (`RESUELTO`) para sincronizar el estado con todos los operadores conectados.

### 5.3 Uso del Panel "Diagnóstico Preventivo con Gemini"
1. En la parte superior del Centro de Mando, haz clic en **"Analizar campus con IA"**.
2. El sistema consulta `GET /api/v1/ia/diagnostico` (analizando de forma anonimizada los últimos 20 incidentes en Neon PostgreSQL, con caché de 120 segundos).
3. Interpreta los 4 bloques resultantes:
   - **Nivel de Riesgo General y Resumen Ejecutivo:** Estado situacional global (`BAJO`, `MODERADO`, `ALTO` o `CRÍTICO`).
   - **Zonas Críticas:** Edificios o áreas con mayor recurrencia y causa predominante.
   - **Accesibilidad (ODS 10/11):** Conteo de barreras detectadas, zonas afectadas y diagnóstico de inclusión.
   - **3 Recomendaciones Preventivas:** Acciones concretas asignadas a *Seguridad Campus*, *Mantenimiento e Infraestructura*, *Servicio Médico* o *Inclusión y Accesibilidad*.
