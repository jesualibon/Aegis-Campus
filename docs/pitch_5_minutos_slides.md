# Guion Cronometrado (5:00 min) y Estructura de Diapositivas — Hackatón Nacional UVM 2026

**Proyecto:** Aegis Campus (UVM Campus Mérida)  
**Formato:** 8 Diapositivas en Google Slides + Demostración en Vivo (90 segundos)

---

## Estructura de Diapositivas (Google Slides)

| # | Título de la Diapositiva | Contenido Visual Clave (Bullets / Recursos) | Tiempo |
| :--- | :--- | :--- | :--- |
| **1** | **Portada: Aegis Campus** | Logo del escudo institucional, subtítulo *"Alerta temprana, triaje con Google Gemini e inclusión universal (ODS 10 y ODS 11)"*, equipo y sede UVM Mérida. | `0:00 – 0:25` (25s) |
| **2** | **El Problema Real en el Campus** | Tres brechas: (1) formularios inaccesibles en crisis o discapacidad, (2) barreras físicas invisibles (rampas/elevadores), (3) operadores saturados sin priorización. | `0:25 – 0:55` (30s) |
| **3** | **La Solución: Ecosistema Aegis Campus** | Diagrama simple de 3 nodos: App Flutter accesible + PWA instalable $\rightarrow$ Backend resiliente + Google Gemini $\rightarrow$ Centro de Mando en tiempo real. | `0:55 – 1:25` (30s) |
| **4** | **Demostración en Vivo (90 segundos)** | Pantalla dividida: teléfono Android (APK) en **Alto Contraste AAA** a la izquierda y **Centro de Mando** proyectado a la derecha. | `1:25 – 2:55` (90s) |
| **5** | **IA Esencial: Triaje y Analítica con Gemini 2.5 Flash** | Esquema `analisis_ia` (`nivel_urgencia` 1–5, `es_barrera_accesibilidad`, `instrucciones_usuario`, `acciones_operador`) + Panel de **Diagnóstico Preventivo** sobre últimos 20 incidentes. | `2:55 – 3:35` (40s) |
| **6** | **Inclusión y Accesibilidad Universal (ODS 10 y 11)** | Capturas reales: Modo Alto Contraste AAA (`#000000/#FFCC00`), botones $\ge 48\text{dp}$, STT `es_MX`, TTS con coexistencia TalkBack/VoiceOver y PWA offline. | `3:35 – 4:10` (35s) |
| **7** | **Arquitectura, Seguridad Zero-PII y Resiliencia** | Regla *Privacy by Design* (`redactarPII()`, cero teléfonos/expedientes SOAP hacia Gemini), `zod`, timeout 6s con fallback `<1 ms`, JWT HttpOnly y `sw.js`. | `4:10 – 4:40` (30s) |
| **8** | **Cierre e Impacto Escalable** | Código abierto listo en producción (Render + Neon PostgreSQL + APK compilado), escalable a todos los campus UVM y llamado a la acción. | `4:40 – 5:00` (20s) |

---

## Guion Hablado Cronometrado (Exactamente 5:00 Minutos)

### Slide 1 — Portada (`0:00 – 0:25` | 25s)
> "Buenos días, jurado. Somos el equipo de **Aegis Campus** de UVM Mérida. Hoy presentamos una plataforma de alerta temprana e inclusión universitaria diseñada para que **ninguna persona en el campus quede fuera del auxilio por una barrera física o digital**, alineada directamente con los **ODS 10 y 11**."

### Slide 2 — El Problema (`0:25 – 0:55` | 30s)
> "Cuando ocurre una emergencia médica, de seguridad o un bloqueo en una rampa, cada segundo cuenta. Sin embargo, los canales tradicionales fallan en tres frentes: primero, obligan a una persona en crisis —o con discapacidad visual o motriz— a llenar formularios pequeños e inaccesibles; segundo, invisibilizan las barreras de accesibilidad física; y tercero, entregan texto sin filtrar a los guardias de seguridad."

### Slide 3 — La Solución (`0:55 – 1:25` | 30s)
> "Para resolverlo construimos un ecosistema completo: una app nativa en Flutter y una PWA web instalable sin fricción para el estudiante, conectadas en tiempo real con un Centro de Mando táctico y potenciadas por **Google Gemini (`gemini-3.8-flash`)** como copiloto de triaje y analítica preventiva."

---

### Slide 4 — DEMOSTRACIÓN EN VIVO (`1:25 – 2:55` | 90 segundos)

* **[1:25 – 1:45 | 20s — Preparación y Alto Contraste + STT]**  
  *(En el teléfono Android, toca el ícono `◐` de Alto Contraste y selecciona `Edificio E - Fisioterapia (PB)`).*  
  > "Veámoslo funcionando en vivo. Aquí tengo la app móvil compilada en producción. Con un toque activamos el **Modo Alto Contraste WCAG AAA** —negro puro y amarillo táctico— con botones mínimos de 48dp. Ahora usaré el **reporte por voz**:"  
  *(Pulsa **"Dictar por voz"** y habla claro):*  
  > *"Hay una rampa bloqueada por mesas en la entrada de Fisioterapia, un compañero en silla de ruedas no puede pasar."*

* **[1:45 – 2:10 | 25s — Envío No Bloqueante y Triaje en Tiempo Real]**  
  *(Muestra que la app pre-seleccionó `Accesibilidad` automáticamente y pulsa **"Enviar reporte"**; señala la pantalla del Centro de Mando).*  
  > "Noten que la app detectó la palabra *rampa* y pre-seleccionó *Accesibilidad*. Al enviar, la API responde `201` al instante sin bloquearse, el mapa del Centro de Mando enciende la alerta en vivo por Socket.io y, en menos de 6 segundos en segundo plano, **Gemini 2.5 Flash** devuelve el evento `incidente_analizado` con urgencia 3 de 5, etiqueta **Barrera de Accesibilidad ODS 10/11** y las acciones exactas para el guardia."

* **[2:10 – 2:35 | 25s — Lectura en Voz Alta TTS al Estudiante]**  
  *(Acerca el micrófono de la sala al altavoz del teléfono mientras la hoja de confirmación lee las instrucciones de Gemini).*  
  > "Al mismo tiempo, el teléfono recibe la guía personalizada de Gemini y la **lee en voz alta** con `flutter_tts` en español, indicándole al estudiante que permanezca en zona segura en planta baja mientras liberan el acceso. Y si el usuario ya tiene TalkBack activo, la app lo detecta y evita superponer dos voces."

* **[2:35 – 2:55 | 20s — Analítica Predictiva del Campus]**  
  *(En el Centro de Mando, haz clic en **"Analizar campus con IA"**).*  
  > "Finalmente, el operador pulsa **Analizar campus con IA**: Gemini evalúa los últimos 20 incidentes anonimizados y entrega el riesgo general del campus, las zonas críticas, los patrones de barreras detectadas y 3 recomendaciones preventivas."

---

### Slide 5 — IA Esencial con Gemini 2.5 Flash (`2:55 – 3:35` | 40s)
> "En Aegis Campus la IA no es un adorno: es el núcleo operativo. Usamos `gemini-3.8-flash` con salida JSON estricta validada por `zod`. Clasifica cada evento en `Médica`, `Seguridad`, `Infraestructura` o `Accesibilidad`, asigna urgencia de 1 a 5, redacta instrucciones claras aptas para voz y genera un checklist táctico para el operador. Todo queda persistido en una columna `JSONB` de Neon PostgreSQL."

### Slide 6 — Inclusión y Accesibilidad Universal (`3:35 – 4:10` | 35s)
> "Cumplimos el **ODS 10** llevando la accesibilidad al código: soporte completo de `Semantics` para lectores de pantalla, objetivos táctiles de al menos 48dp, dictado por voz en español mexicano, lectura TTS y un tema AAA con contraste mayor a 7:1. Y para quienes no instalen el APK, nuestra **PWA** funciona tanto en Android como en iOS con Service Worker offline para pasillos con baja señal."

### Slide 7 — Arquitectura, Seguridad Zero-PII y Resiliencia (`4:10 – 4:40` | 30s)
> "En seguridad aplicamos *Privacy by Design* estricto: **ningún teléfono, correo ni expediente médico SOAP sale jamás hacia Gemini**. Nuestra función `redactarPII` limpia cualquier dato personal del texto libre antes de salir del servidor. Además, si la API de Gemini tarda más de 6 segundos o falla la red, un motor heurístico determinista toma el relevo en menos de un milisegundo."

### Slide 8 — Cierre (`4:40 – 5:00` | 20s)
> "Aegis Campus está desplegado, auditado y compilado con datos reales en Neon PostgreSQL, Node.js, PWA y APK nativo. Es una solución lista para replicarse en cualquier campus UVM del país, haciendo de nuestras universidades espacios más seguros, preventivos e inclusivos. Muchas gracias."
