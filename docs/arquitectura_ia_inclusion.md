# Arquitectura Técnica: Integración de Google Gemini, Inclusión y Accesibilidad Universal (ODS 10 y ODS 11)

**Proyecto:** Aegis Campus — UVM Campus Mérida  
**Estado del Documento:** Plano Técnico Aprobado para Implementación (RFC-001)  
**Componentes Impactados:** `backend/`, `frontend/`, `aegis_campus_mobile/`  
**Base de Datos:** Neon Serverless PostgreSQL (`pg`)

---

## 0. Visión Arquitectónica y Alineación con los ODS

Esta arquitectura extiende el ecosistema **Aegis Campus** bajo dos principios rectores de impacto social e ingeniería resiliente:

1. **ODS 10 (Reducción de las Desigualdades):** Garantizar que cualquier integrante de la comunidad universitaria —incluyendo personas con discapacidad visual, motriz, auditiva, neurodivergencia o en estado de crisis aguda— pueda emitir un reporte de emergencia y recibir instrucciones vitales mediante **entrada por voz (STT)**, **lectura automática en voz alta (TTS)**, **Modo Alto Contraste (WCAG 2.1 AAA)**, **objetivos táctiles $\ge 48\text{dp}$** y **etiquetado semántico completo (`Semantics`)** para TalkBack y VoiceOver.
2. **ODS 11 (Ciudades y Comunidades Sostenibles):** Evolucionar el campus hacia un entorno seguro, inclusivo y preventivo mediante **triaje asistido por IA (`gemini-3.8-flash`)** que detecta automáticamente barreras de accesibilidad (`es_barrera_accesibilidad`), prioriza la respuesta táctica sin bloquear el canal de emergencia y habilita **analítica predictiva** sobre patrones de riesgo en tiempo real.

### Diagrama General de Arquitectura e Integración

```mermaid
flowchart TD
    subgraph Clientes["Capa de Clientes Accesibles"]
        FL["Flutter App (aegis_campus_mobile)<br/>STT + TTS + Alto Contraste + Semantics"]
        PWA["Web Pública PWA (frontend/reportar.html)<br/>manifest.json + sw.js (App Shell)"]
        DASH["Centro de Mando (frontend/dashboard.html)<br/>Socket.io Sala 'operadores' + JWT"]
    end

    subgraph Backend["Backend Node.js / Express 5 (backend/)"]
        POST_INC["POST /api/v1/incidentes<br/>Respuesta 201 no bloqueante (<150ms)"]
        GET_GUIA["GET /api/v1/incidentes/:id/instrucciones<br/>Consulta ligera Zero-PII para TTS"]
        GET_DIAG["GET /api/v1/ia/diagnostico<br/>Protegido con verificarToken + Caché TTL"]
        ASYNC["setImmediate() Orquestador Asíncrono"]
        SVC_IA["services/gemini.js<br/>Timeout 6s + Validación Zod + Sanitización PII"]
        FALLBACK["Motor Heurístico Determinista<br/>Fallback <1ms por Palabras Clave"]
        SOCK["Servidor Socket.io<br/>Eventos: nueva_alerta / incidente_analizado"]
    end

    subgraph Externos["Persistencia e IA Generativa"]
        NEON[("Neon PostgreSQL<br/>incidentes.analisis_ia (JSONB)")]
        GEMINI["Google Gemini API<br/>Modelo: gemini-3.8-flash (JSON estricto)"]
    end

    FL -->|"1. Reporte HTTP JSON"| POST_INC
    PWA -->|"1. Reporte HTTP JSON"| POST_INC
    POST_INC -->|"2. INSERT inicial"| NEON
    POST_INC -->|"3. Emite nueva_alerta"| SOCK
    POST_INC -.->|"4. Dispara en background"| ASYNC

    ASYNC --> SVC_IA
    SVC_IA -->|"Payload Anonimizado (<=6s)"| GEMINI
    SVC_IA -.->|"Error / Timeout >6s / Zod inválido"| FALLBACK
    SVC_IA -->|"5. UPDATE analisis_ia JSONB"| NEON
    FALLBACK -->|"5b. UPDATE analisis_ia JSONB"| NEON
    ASYNC -->|"6. Emite incidente_analizado"| SOCK

    SOCK -->|"Push Tiempo Real"| DASH
    FL -->|"Polling corto (2s x 3) para TTS"| GET_GUIA
    GET_GUIA --> NEON
    DASH -->|"Analítica últimos 20 incidentes"| GET_DIAG
    GET_DIAG --> NEON
    GET_DIAG --> SVC_IA
```

---

## 1. Contrato de Triaje con Google Gemini (`backend/services/gemini.js`)

### 1.1 Dependencias y Variables de Entorno

En `backend/package.json` se incorporarán únicamente dos dependencias de producción ligeras y oficiales:

| Paquete | Versión Objetivo | Propósito |
| :--- | :--- | :--- |
| `@google/genai` | `^1.x` | SDK oficial unificado de Google Gen AI para Node.js (`>=20.0.0`). |
| `zod` | `^3.24.x` | Validación estricta en tiempo de ejecución del contrato JSON devuelto por el LLM. |

**Variables de Entorno (`backend/.env` y Render):**
- `GEMINI_API_KEY`: Clave de API de Google AI Studio.
  - **Regla de Resiliencia Operativa:** A diferencia de `JWT_SECRET` y `DATABASE_URL` (que detienen el arranque en `backend/server.js` líneas 17-21), la ausencia de `GEMINI_API_KEY` **NO debe abortar el inicio del servidor**. Si no está definida, `services/gemini.js` registrará un `console.warn` al arrancar y operará automáticamente con el **motor heurístico por palabras clave**, garantizando disponibilidad del 100% para reportes de emergencia.

### 1.2 Configuración del Modelo `gemini-3.8-flash`

El módulo `backend/services/gemini.js` encapsulará toda comunicación con Google Gemini bajo las siguientes especificaciones:

- **Modelo:** `gemini-3.8-flash`
- **Formato de Salida:** `responseMimeType: 'application/json'` combinado con `responseSchema` declarativo y temperatura baja (`temperature: 0.15`) para maximizar determinismo táctico y eliminar alucinaciones de formato.
- **Instrucción de Sistema (`systemInstruction`):** Contextualizada para protección civil, seguridad universitaria, primeros auxilios básicos y accesibilidad universal (ODS 10 y 11) en el campus **UVM Mérida**, exigiendo español neutro/mexicano claro, empático, sin tecnicismos médicos invasivos ni diagnósticos clínicos.

### 1.3 Esquema Exacto `analisis_ia` (`JSONB` en Neon PostgreSQL + `zod`)

> **Estado actual de Base de Datos:** En `backend/database/db.js` (línea 72) ya existe la sentencia idempotente `ALTER TABLE incidentes ADD COLUMN IF NOT EXISTS analisis_ia JSONB;`. En la fase de implementación únicamente se agregará un índice parcial opcional para acelerar consultas de accesibilidad y se incluirá `analisis_ia` en el `SELECT` de `GET /api/v1/incidentes/activos` (`backend/server.js` líneas 818-844).

```sql
-- Índice parcial recomendado en initDB() (backend/database/db.js) para analítica ODS 10/11
CREATE INDEX IF NOT EXISTS idx_incidentes_barrera_accesibilidad
ON incidentes ((analisis_ia->>'es_barrera_accesibilidad'))
WHERE analisis_ia IS NOT NULL;
```

#### Definición Estricta con `zod` (`AnalisisIaSchema`)

```javascript
// backend/services/gemini.js (Especificación de Contrato)
const { z } = require('zod');

const CATEGORIAS_IA = ['Médica', 'Seguridad', 'Infraestructura', 'Accesibilidad'];

const AnalisisIaSchema = z.object({
  categoria_sugerida: z.enum(CATEGORIAS_IA),
  nivel_urgencia: z.number().int().min(1).max(5),
  es_barrera_accesibilidad: z.boolean(),
  resumen_ejecutivo: z
    .string()
    .trim()
    .min(10)
    .max(240), // Máximo 2 líneas concisas para dashboard y notificación por correo
  instrucciones_usuario: z
    .string()
    .trim()
    .min(15)
    .max(450), // Lenguaje claro, directo y apto para lectura por voz (TTS)
  acciones_operador: z
    .array(z.string().trim().min(5).max(180))
    .min(2)
    .max(5) // Checklist táctico accionable para personal del Centro de Mando
}).strict();
```

#### Diccionario de Campos de `analisis_ia`

| Propiedad | Tipo JSON / Zod | Restricciones | Uso en el Ecosistema |
| :--- | :--- | :--- | :--- |
| `categoria_sugerida` | `string` (Enum) | `'Médica' \| 'Seguridad' \| 'Infraestructura' \| 'Accesibilidad'` | Reclasificación inteligente en tarjeta del Centro de Mando (ej. un reporte enviado como `Seguridad` que en realidad describe una rampa bloqueada o fuga estructural). |
| `nivel_urgencia` | `integer` | `1` (Informativa) a `5` (Crítica vital) | Ordenamiento visual y priorización sonora/cromática en `dashboard.html`. |
| `es_barrera_accesibilidad` | `boolean` | `true` o `false` | Indicador transversal ODS 10/11 (se activa incluso si la categoría principal es `Infraestructura` o `Médica`, p. ej. caída por escalón sin señalización podotáctil). |
| `resumen_ejecutivo` | `string` | Máx. 2 líneas ($\le 240$ caracteres) | Vista rápida en marcador/tarjeta del Centro de Mando e inclusión en correo de alerta comunitaria/operativa. |
| `instrucciones_usuario` | `string` | Máx. 450 caracteres, oraciones breves | Mostrado al reportante tras enviar la alerta y leído en voz alta mediante `flutter_tts` (primeros auxilios básicos no invasivos o ruta alterna segura/accesible). |
| `acciones_operador` | `string[]` | De `2` a `5` pasos concretos | Lista de verificación operativa para guardias, brigadistas o personal médico del campus. |

#### Ejemplo de Objeto `analisis_ia` Persistido en `JSONB`

```json
{
  "categoria_sugerida": "Accesibilidad",
  "nivel_urgencia": 3,
  "es_barrera_accesibilidad": true,
  "resumen_ejecutivo": "Rampa de acceso bloqueada por mobiliario en Edificio E (Fisioterapia PB), impidiendo el paso a estudiante en silla de ruedas.",
  "instrucciones_usuario": "Permanezca en una zona segura y visible en planta baja. Personal del campus va en camino para liberar el acceso o asistirle por el ingreso nivelado lateral de Fisioterapia.",
  "acciones_operador": [
    "Enviar guardia de sector al acceso principal de Edificio E - Fisioterapia (PB) para retirar el mobiliario obstructivo.",
    "Asistir de inmediato a la persona afectada verificando que la ruta lateral nivelada esté despejada.",
    "Notificar a Mantenimiento para señalizar la prohibición de colocar objetos sobre rampas peatonales."
  ]
}
```

---

### 1.4 Regla de Privacidad Estricta (Privacy by Design / Minimización de Datos)

Bajo ninguna circunstancia se enviarán Datos Personales Identificables (PII) ni Datos Clínicos Sensibles (PHI del expediente SOAP) hacia los servidores externos de Google Gemini.

#### Matriz de Control de Campos hacia `services/gemini.js`

| Campo en `POST /api/v1/incidentes` / BD | Estado hacia Gemini | Justificación Arquitectónica |
| :--- | :--- | :--- |
| `zona_id` | **PERMITIDO** | Contexto espacial indispensable para sugerir rutas alternas o despacho por edificio. |
| `tipo_emergencia` | **PERMITIDO** | Categoría inicial seleccionada por el reportante. |
| `severidad` | **PERMITIDO** | Prioridad percibida inicialmente (`BAJA`, `MEDIA`, `ALTA`). |
| `descripcion` (pre-redactada) | **PERMITIDO CON FILTRO** | Contexto del suceso tras pasar por `redactarPII()` para limpiar teléfonos, correos o matrículas incrustadas en texto libre. |
| `telefono` | **PROHIBIDO (NUNCA ENVIAR)** | Identificador personal directo del reportante. |
| `nombre_reportante` | **PROHIBIDO (NUNCA ENVIAR)** | Identidad personal del reportante. |
| `correo` / `recibe_alertas` | **PROHIBIDO (NUNCA ENVIAR)** | Dato de contacto institucional o privado. |
| `expediente_json` / `expediente_soap` | **PROHIBIDO (NUNCA ENVIAR)** | Contiene `tipo_sangre`, `alergias`, `poliza`, `titular` y `contacto` (información médica confidencial de uso exclusivo interno en el Centro de Mando). |

#### Función Obligatoria de Redacción en Texto Libre (`redactarPII`)

Incluso excluyendo las propiedades del objeto, un estudiante podría dictar por voz: *"Soy Juan, mi número es 9991234567 y me caí en la rampa"*. Antes de construir el prompt para Gemini, `services/gemini.js` aplicará una función pura de limpieza:

```javascript
function redactarPII(texto = '') {
  return String(texto)
    // Enmascara correos electrónicos
    .replace(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/g, '[CORREO_RESERVADO]')
    // Enmascara números telefónicos de 7 a 15 dígitos (con o sin guiones/espacios)
    .replace(/(?:\+?\d{1,3}[\s-]?)?(?:\(?\d{2,4}\)?[\s-]?)?\d{3,4}[\s-]?\d{4}/g, '[TEL_RESERVADO]')
    // Enmascara posibles matrículas alfanuméricas largas (8-12 dígitos continuos)
    .replace(/\b\d{8,12}\b/g, '[ID_RESERVADO]')
    .trim()
    .slice(0, 500);
}
```

Además, la firma de `analizarIncidente({ tipo_emergencia, severidad, zona_id, descripcion })` desestructurará **únicamente** esas 4 llaves primitivas; nunca recibirá el objeto `nuevoIncidente` completo ni `expedienteSoap`.

---

### 1.5 Estrategia de Ejecución Asíncrona, Timeout de 6s y Comunicación en Tiempo Real

#### Diagrama de Secuencia del Ciclo de Triaje Asíncrono

```mermaid
sequenceDiagram
    autonumber
    participant App as Flutter / Web Pública
    participant API as Express (server.js)
    participant DB as Neon PostgreSQL
    participant WS as Socket.io ('operadores')
    participant IA as services/gemini.js

    App->>API: POST /api/v1/incidentes
    API->>DB: INSERT INTO incidentes (..., analisis_ia = NULL)
    API->>WS: emit('nueva_alerta', nuevoIncidente)
    API-->>App: 201 Created { incidente, guia_preliminar }
    Note over API,IA: Ejecución desacoplada vía setImmediate()
    API->>IA: analizarIncidente({ tipo_emergencia, severidad, zona_id, descripcion })
    alt Respuesta válida <= 6000ms
        IA->>IA: gemini-3.8-flash + AnalisisIaSchema.parse()
    else Timeout > 6000ms / Error API / Fallo Zod
        IA->>IA: generarAnalisisFallback() (<1ms)
    end
    IA-->>API: objeto analisis_ia garantizado
    API->>DB: UPDATE incidentes SET analisis_ia = $1 WHERE id = $2
    API->>WS: emit('incidente_analizado', { id, analisis_ia })
    API->>API: enviarNotificacionIncidente(nuevoIncidente, analisis_ia)
    App->>API: GET /api/v1/incidentes/:id/instrucciones
    API-->>App: 200 OK { id, listo: true, analisis_ia (vista pública segura) }
```

#### Reglas Exactas de Orquestación

1. **Cero Bloqueo en `POST /api/v1/incidentes`:**
   - La ruta HTTP inserta el registro, emite `nueva_alerta` a la sala `operadores` y responde `201 Created` inmediatamente.
   - En la respuesta `201` se incluye un campo `instrucciones_preliminares` generado síncronamente (<1 ms) por el motor heurístico para que el cliente tenga respaldo inmediato aun si pierde conexión un segundo después.
2. **Timeout Estricto de `6000 ms` (`AbortController` + `Promise.race`):**
   - `services/gemini.js` creará un `AbortController` con `setTimeout(() => controller.abort(), 6000)` pasado mediante `httpOptions: { signal: controller.signal }` (y respaldado con un `Promise.race` de rechazo a los `6000 ms` para cubrir bloqueos de resolución DNS/TLS).
3. **Evento WebSocket `incidente_analizado`:**
   - Emitido exclusivamente a la sala autenticada `io.to('operadores').emit('incidente_analizado', payload)`.
   - Estructura exacta del evento Socket.io:
     ```json
     {
       "id": "INC-8F3A21B9",
       "analisis_ia": {
         "categoria_sugerida": "Médica",
         "nivel_urgencia": 4,
         "es_barrera_accesibilidad": false,
         "resumen_ejecutivo": "...",
         "instrucciones_usuario": "...",
         "acciones_operador": ["...", "..."]
       },
       "fuente_ia": "gemini-3.8-flash"
     }
     ```
   - En `frontend/js/app.js`, el listener `socket.on('incidente_analizado', ...)` actualizará en caliente la tarjeta del incidente correspondiente en el DOM y en el mapa sin recargar la página, cambiando el indicador *"Analizando con IA..."* por el badge de urgencia (`1-5`), etiqueta de barrera de accesibilidad (si `es_barrera_accesibilidad === true`), `resumen_ejecutivo` y lista desplegable de `acciones_operador`.
4. **Puente Seguro para Lectura TTS del Reportante (`GET /api/v1/incidentes/:id/instrucciones`):**
   - Dado que el reportante en `aegis_campus_mobile` o `reportar.html` es un usuario público (sin JWT de operador y fuera de la sala `operadores`), se expondrá un endpoint ligero de solo lectura protegido con `reportLimiter`:
   - **Respuesta estrictamente filtrada (Zero-PII):**
     ```json
     {
       "id": "INC-8F3A21B9",
       "listo": true,
       "analisis_ia": {
         "categoria_sugerida": "Accesibilidad",
         "nivel_urgencia": 3,
         "es_barrera_accesibilidad": true,
         "instrucciones_usuario": "..."
       }
     }
     ```
   - Nunca expone `telefono`, `correo`, `expediente_json` ni `acciones_operador` tácticas internas.

---

### 1.6 Motor de Fallback Heurístico por Palabras Clave (`generarAnalisisFallback`)

Si `GEMINI_API_KEY` no existe, la API responde con error (`429`, `500`, `503`), la petición supera los `6000 ms`, o `AnalisisIaSchema.safeParse()` rechaza el JSON devuelto, `services/gemini.js` ejecutará `generarAnalisisFallback({ tipo_emergencia, severidad, zona_id, descripcion })`, el cual **siempre retorna un objeto validado por el mismo `AnalisisIaSchema`**.

#### Reglas de Clasificación Determinista (Texto Normalizado sin Acentos)

1. **Detección Transversal de Barrera de Accesibilidad (`es_barrera_accesibilidad`):**
   - Se marca `true` si `tipo_emergencia === 'Accesibilidad'` **o** si la descripción contiene alguno de los términos:
     `['rampa', 'silla de ruedas', 'elevador', 'ascensor', 'muletas', 'baston', 'discapacidad', 'accesibilidad', 'podotactil', 'braille', 'auditiva', 'visual', 'ciego', 'sordo', 'escalon', 'escalera bloqueada', 'bano adaptado', 'obstaculo']`.
2. **Determinación de `categoria_sugerida` y `nivel_urgencia` (1 a 5):**
   - Base por `severidad`: `BAJA` $\rightarrow 2$, `MEDIA` $\rightarrow 3$, `ALTA` $\rightarrow 4$.
   - **Escalamiento Crítico (`nivel_urgencia = 5`):** Coincidencia con palabras de riesgo vital inminente:
     - *Médica crítica:* `['inconsciente', 'desmayo', 'no respira', 'asfixia', 'convulsion', 'hemorragia', 'sangrado abundante', 'infarto', 'pecho', 'ahogamiento', 'alergia grave', 'anafilaxia']` $\rightarrow$ `categoria_sugerida = 'Médica'`, `nivel_urgencia = 5`.
     - *Incendio / Riesgo estructural crítico:* `['fuego', 'incendio', 'humo', 'explosion', 'fuga de gas', 'corto circuito', 'cables caidos', 'derrumbe']` $\rightarrow$ `categoria_sugerida = 'Infraestructura'` (o `'Seguridad'` si involucra amenaza humana), `nivel_urgencia = 5`.
     - *Amenaza de seguridad crítica:* `['arma', 'agresion', 'violencia', 'intruso', 'amenaza', 'pelea', 'secuestro', 'acoso']` $\rightarrow$ `categoria_sugerida = 'Seguridad'`, `nivel_urgencia = Math.max(base, 4)`.
   - **Infraestructura / Mantenimiento (`categoria_sugerida = 'Infraestructura'`):** `['fuga de agua', 'inundacion', 'cristal roto', 'vidrio', 'piso mojado', 'apagon', 'sin luz', 'puerta trabada', 'techo']`.
   - Si no hay coincidencias específicas en texto libre, mapea directamente desde `tipo_emergencia`:
     - `'Medica'` $\rightarrow$ `'Médica'`
     - `'Seguridad'` $\rightarrow$ `'Seguridad'`
     - `'Incendio'` $\rightarrow$ `'Infraestructura'` (`nivel_urgencia = Math.max(base, 4)`)
     - `'Accesibilidad'` $\rightarrow$ `'Accesibilidad'` (`es_barrera_accesibilidad = true`)
3. **Plantillas Claras de `instrucciones_usuario` y `acciones_operador` por Categoría:**
   - **Accesibilidad:** Indica permanecer en un punto seguro de planta baja o pasillo principal de `${zona_id}`, evitar forzar el paso por escaleras o desniveles y esperar apoyo de personal de campus para habilitar la ruta accesible alterna.
   - **Médica:** Indica mantener la calma, no mover bruscamente a la persona lesionada salvo peligro ambiental inmediato, despejar el entorno para ventilación y aguardar la llegada de Servicio Médico UVM a `${zona_id}`.
   - **Infraestructura / Incendio:** Indica alejarse al menos 15 metros del punto de riesgo, evacuar por salidas señalizadas sin utilizar elevadores y seguir indicaciones de brigadistas rumbo al punto de reunión.
   - **Seguridad:** Indica resguardarse en el aula u oficina iluminada más cercana con personal institucional, evitar confrontaciones directas y mantener línea disponible.

---

## 2. Endpoint de Analítica Predictiva (`GET /api/v1/ia/diagnostico`)

### 2.1 Seguridad, Rate Limiting y Caché Operativa

- **Ruta:** `GET /api/v1/ia/diagnostico` en `backend/server.js`.
- **Autenticación:** Protegida obligatoriamente con el middleware existente `verificarToken` (`OPERADOR` y `SUPERADMIN`). Si no existe cookie JWT válida, retorna `401 Unauthorized` (comportamiento estándar ya definido en `backend/server.js` líneas 232-252).
- **Protección de Cuota y Latencia:**
  1. **Rate Limiter Dedicado (`iaDiagnosticoLimiter`):** Máximo `6` solicitudes por ventana de `15 minutos` por IP (`express-rate-limit`), con soporte de parámetro opcional `?refresh=true` restringido por un enfriamiento mínimo de `30 segundos`.
  2. **Caché en Memoria con TTL de `120 segundos`:** Almacena el último diagnóstico válido en memoria del proceso Node.js. Se invalida automáticamente cuando ocurre un `POST /api/v1/incidentes`, un `PATCH /api/v1/incidentes/:id` o un `POST /api/v1/expo/reset`, evitando llamadas redundantes a Gemini si varios operadores abren el Centro de Mando simultáneamente.

### 2.2 Consulta SQL Anonimizada a Neon PostgreSQL

Lee exclusivamente los últimos **20 incidentes** registrados sin exponer jamás `telefono`, `correo` ni `expediente_json`:

```sql
SELECT
    id,
    tipo_emergencia,
    severidad,
    zona_id,
    descripcion,
    estado,
    timestamp,
    analisis_ia
FROM incidentes
ORDER BY timestamp DESC
LIMIT 20;
```

- Antes de serializar las filas para el prompt de Gemini, cada `descripcion` pasa por `redactarPII(row.descripcion)`.
- **Caso Borde (`rows.length === 0`):** Si la tabla `incidentes` está vacía, el endpoint responde `200 OK` en $<5\text{ms}$ con un diagnóstico base (`nivel_riesgo_general: 'BAJO'`, `zonas_criticas: []`, sin barreras activas y 3 recomendaciones preventivas institucionales base) sin invocar a Gemini.

### 2.3 Contrato JSON de Respuesta (`DiagnosticoCampusSchema` con `zod`)

```javascript
const DiagnosticoCampusSchema = z.object({
  nivel_riesgo_general: z.enum(['BAJO', 'MODERADO', 'ALTO', 'CRÍTICO']),
  resumen_ejecutivo_campus: z.string().trim().min(20).max(400),
  zonas_criticas: z.array(
    z.object({
      zona_id: z.string().trim(),
      incidentes_recientes: z.number().int().min(1),
      nivel_alerta: z.enum(['MODERADO', 'ALTO', 'CRÍTICO']),
      causa_predominante: z.string().trim().max(180)
    })
  ).max(5),
  patrones_accesibilidad: z.object({
    total_barreras_detectadas: z.number().int().min(0),
    zonas_con_barreras: z.array(z.string().trim()),
    diagnostico_inclusion_ods: z.string().trim().min(15).max(350)
  }),
  recomendaciones_preventivas: z.array(
    z.object({
      orden: z.number().int().min(1).max(3),
      area_responsable: z.enum([
        'Seguridad Campus',
        'Mantenimiento e Infraestructura',
        'Servicio Médico',
        'Inclusión y Accesibilidad'
      ]),
      accion_preventiva: z.string().trim().min(15).max(240),
      impacto_esperado: z.string().trim().min(10).max(180)
    })
  ).length(3) // Exactamente 3 recomendaciones preventivas estructuradas
}).strict();
```

#### Estructura de Respuesta HTTP `200 OK`

```json
{
  "generado_en": "2026-11-25T20:45:00.000Z",
  "muestra_analizada": 20,
  "fuente": "gemini-3.8-flash",
  "cache_hit": false,
  "diagnostico": {
    "nivel_riesgo_general": "MODERADO",
    "resumen_ejecutivo_campus": "Concentración reciente de incidentes médicos leves y dos barreras de movilidad en accesos de planta baja de Edificio E y Zona Deportiva.",
    "zonas_criticas": [
      {
        "zona_id": "Edificio E - Fisioterapia (PB)",
        "incidentes_recientes": 5,
        "nivel_alerta": "ALTO",
        "causa_predominante": "Obstrucción recurrente de rampa peatonal y caídas en pasillo de acceso."
      }
    ],
    "patrones_accesibilidad": {
      "total_barreras_detectadas": 3,
      "zonas_con_barreras": [
        "Edificio E - Fisioterapia (PB)",
        "Estacionamiento Central (Triángulo - Edificios)"
      ],
      "diagnostico_inclusion_ods": "Se observa obstrucción temporal de rampas en horarios de cambio de clase, afectando el desplazamiento autónomo conforme a metas ODS 10 y ODS 11."
    },
    "recomendaciones_preventivas": [
      {
        "orden": 1,
        "area_responsable": "Inclusión y Accesibilidad",
        "accion_preventiva": "Despejar y delimitar con franja amarilla de alto contraste las rampas de Edificio E y Estacionamiento Central.",
        "impacto_esperado": "Eliminación inmediata de barreras físicas para usuarios de silla de ruedas y muletas."
      },
      {
        "orden": 2,
        "area_responsable": "Seguridad Campus",
        "accion_preventiva": "Asignar rondín preventivo cada 45 minutos en el corredor Edificio E - Estacionamiento Central en horas pico.",
        "impacto_esperado": "Reducción del tiempo de arribo ante emergencias a menos de 2 minutos."
      },
      {
        "orden": 3,
        "area_responsable": "Servicio Médico",
        "accion_preventiva": "Pre-posicionar botiquín móvil e hidratación cerca de Zona 1 (Alberca/Gimnasio) durante actividades vespertinas.",
        "impacto_esperado": "Atención temprana de lipotimias y lesiones deportivas."
      }
    ]
  }
}
```

### 2.4 Fallback Estadístico Determinista (`generarDiagnosticoFallback`)

Si `gemini-3.8-flash` excede el timeout (`8000 ms` para este endpoint analítico) o falla la validación `zod`, `services/gemini.js` calculará agregaciones exactas en Node.js sobre las 20 filas consultadas:
- Puntaje ponderado por incidente activo (`ALTA = 3`, `MEDIA = 2`, `BAJA = 1`) para clasificar `nivel_riesgo_general`.
- Agrupación `GROUP BY` en memoria por `zona_id` ordenando las zonas con $\ge 2$ reportes como `zonas_criticas`.
- Conteo exacto de registros donde `tipo_emergencia === 'Accesibilidad'` o `analisis_ia?.es_barrera_accesibilidad === true` para poblar `patrones_accesibilidad`.
- Generación determinista de las **3 recomendaciones preventivas** priorizadas según las 2 categorías más frecuentes y las barreras detectadas, retornando `fuente: 'analitica_heuristica_local'`.

---

## 3. Diseño de Inclusión y Accesibilidad en Flutter (`aegis_campus_mobile`)

### 3.1 Diagnóstico de Brechas Actuales en `aegis_campus_mobile/lib/main.dart`

Tras auditar el código actual de `lib/main.dart` (696 líneas), se identificaron los puntos exactos que requieren intervención quirúrgica:

| Ubicación Actual (`lib/main.dart`) | Hallazgo de Accesibilidad | Corrección Requerida |
| :--- | :--- | :--- |
| Línea `510-530` (`TextButton.icon` "Alertas") | Usa `minimumSize: Size.zero` y `tapTargetSize: MaterialTapTargetSize.shrinkWrap` ($\approx 24\text{dp}$ de alto). | Configurar `minimumSize: const Size(48, 48)` y `tapTargetSize: MaterialTapTargetSize.padded`. |
| Línea `114-119` (`IconButton` cerrar modal) | Usa `padding: EdgeInsets.zero` y `constraints: const BoxConstraints()` ($20\times 20\text{dp}$). | Usar `IconButton` estándar con `constraints: const BoxConstraints(minWidth: 48, minHeight: 48)` y `tooltip: 'Cerrar ventana'`. |
| Línea `388-459` (`_buildPrioridadRail`) | `GestureDetector` de `height: 36` sin semántica de selección ni foco por teclado/switch. | Elevar altura mínima a `48dp`, envolver cada opción en `Semantics(button: true, selected: isSelected, label: 'Prioridad $label')` y `InkWell` con borde de alto contraste cuando esté activo. |
| Línea `653-684` (`FilledButton` "Enviar reporte") | `SizedBox(height: 44)` inferior al estándar WCAG/Material de `48dp`. | Incrementar a `ConstrainedBox(constraints: const BoxConstraints(minHeight: 52))` para adaptarse también a escalado de fuente del sistema (`textScaler`). |
| Línea `20-25` (`AegisCampusApp.theme`) | Colores hardcodeados (`Colors.white`, `0xFF64748B`, `0xFF94A3B8`) en widgets hijos que impiden modo de alto contraste. | Extraer tokens semánticos vía `Theme.of(context).colorScheme` + `ValueNotifier<bool>` de Modo Alto Contraste y soporte automático de `MediaQuery.highContrastOf(context)`. |
| Línea `267-286` (`_enviarReporte` éxito) | Solo muestra un `SnackBar` efímero y borra todo de inmediato, sin mostrar ni leer instrucciones de emergencia. | Presentar hoja/panel accesible persistente con confirmación de folio, estado de instrucciones IA y controles TTS. |

---

### 3.2 Dependencias y Permisos de Plataforma

#### Paquetes a incorporar en `aegis_campus_mobile/pubspec.yaml`

| Paquete | Versión Recomendada | Función |
| :--- | :--- | :--- |
| `speech_to_text` | `^7.0.0` | Reconocimiento de voz nativo del sistema operativo para dictar la descripción de la emergencia (STT). |
| `flutter_tts` | `^4.2.0` | Síntesis de voz nativa para leer la confirmación del folio y las `instrucciones_usuario` de Gemini (TTS). |

*(Nota arquitectónica: Para mantener la refactorización mínima, limpia y sin dependencias innecesarias de gestión de estado, el Modo Alto Contraste se controlará con `ValueNotifier<bool>` nativo de Flutter).*

#### Permisos en Android (`android/app/src/main/AndroidManifest.xml`)

En Android 11+ (API 30+), tanto el servicio de reconocimiento de voz como el motor TTS requieren visibilidad explícita en el bloque `<queries>` además del permiso de micrófono:

```xml
<!-- Permiso requerido para Speech-to-Text -->
<uses-permission android:name="android.permission.RECORD_AUDIO" />

<!-- Dentro del bloque <queries> existente en AndroidManifest.xml -->
<queries>
    <intent>
        <action android:name="android.intent.action.PROCESS_TEXT"/>
        <data android:mimeType="text/plain"/>
    </intent>
    <!-- Visibilidad de servicios nativos STT en Android 11+ -->
    <intent>
        <action android:name="android.speech.RecognitionService" />
    </intent>
    <!-- Visibilidad de motores nativos TTS en Android 11+ -->
    <intent>
        <action android:name="android.intent.action.TTS_SERVICE" />
    </intent>
</queries>
```

#### Permisos en iOS (`ios/Runner/Info.plist`)

```xml
<key>NSMicrophoneUsageDescription</key>
<string>Aegis Campus necesita acceso al micrófono únicamente para que puedas dictar los detalles de tu reporte de emergencia por voz.</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>Aegis Campus utiliza el reconocimiento de voz del dispositivo para transcribir tu reporte de emergencia de forma rápida y accesible.</string>
```

---

### 3.3 Flujo Exacto de Reporte por Voz (Speech-to-Text — STT)

```mermaid
stateDiagram-v2
    [*] --> Inactivo
    Inactivo --> VerificandoPermiso: Usuario pulsa botón "Dictar por voz" (>=48dp)
    VerificandoPermiso --> PermisoDenegado: Sin permiso / Dispositivo sin motor STT
    PermisoDenegado --> Inactivo: Muestra aviso accesible + foco en teclado
    VerificandoPermiso --> Escuchando: initialize() == true (es_MX)
    Escuchando --> Escuchando: onResult(partialResults) -> actualiza _descripcionController
    Escuchando --> Procesado: Usuario pulsa "Detener" o pausa de silencio (4s) / límite (30s)
    Procesado --> Inactivo: HapticFeedback + Anuncio Semantics + Pre-sugerencia opcional de categoría
```

#### Especificación Paso a Paso del Dictado por Voz

1. **Ubicación e Interfaz del Control:**
   - En la sección *"Detalles de la situación"* (`_descripcionController`), se coloca una barra de acción accesible con un botón prominente `OutlinedButton.icon` / `IconButton.filledTonal` de altura mínima `48dp` con etiqueta visible **"Dictar por voz"** (y **"Detener dictado"** en rojo activo mientras escucha).
2. **Prevención de Colisión de Audio:**
   - Antes de iniciar `_speech.listen(...)`, se invoca `_tts.stop()` para evitar que el micrófono capture audio residual de síntesis de voz.
3. **Configuración de `speech_to_text`:**
   - Inicialización perezosa (`lazy init`) la primera vez que el usuario toca el botón de micrófono —nunca al abrir la app en frío, evitando diálogos de permisos intrusivos al arrancar—.
   - Parámetros de escucha:
     - `localeId`: `'es_MX'` (con búsqueda automática del primer locale `es_*` disponible en el sistema si `es_MX` no está instalado).
     - `listenFor`: `const Duration(seconds: 30)`
     - `pauseFor`: `const Duration(seconds: 4)`
     - `listenOptions`: `SpeechListenOptions(partialResults: true, cancelOnError: true, listenMode: ListenMode.dictation)`
4. **Escritura Segura sobre `_descripcionController`:**
   - Al iniciar el dictado, se guarda `_textoBasePrevio = _descripcionController.text.trim()`.
   - Cada resultado parcial concatena `$_textoBasePrevio ${result.recognizedWords}`.trim() truncado de forma segura a **300 caracteres** (`maxLength` actual del formulario) y posiciona el cursor al final.
5. **Asistencia Inteligente No Intrusiva (Autoselección sugerida):**
   - Cuando `result.finalResult == true`, si `_tipoSeleccionado == null`, una función local ligera inspecciona el texto dictado:
     - Si detecta *"rampa"*, *"silla de ruedas"*, *"elevador"*, *"muletas"* $\rightarrow$ selecciona `'Accesibilidad'`.
     - Si detecta *"desmayo"*, *"sangre"*, *"herido"*, *"alergia"* $\rightarrow$ selecciona `'Medica'`.
     - Si detecta *"humo"*, *"fuego"*, *"incendio"* $\rightarrow$ selecciona `'Incendio'`.
   - Si el usuario ya había elegido un tipo manualmente, **se respeta su selección**.

---

### 3.4 Flujo Exacto de Lectura en Voz Alta (Text-to-Speech — TTS) de Confirmación e Instrucciones de Gemini

```mermaid
sequenceDiagram
    autonumber
    participant U as Usuario
    participant UI as ReportarEmergenciaScreen
    participant TTS as FlutterTts (es-MX)
    participant API as Backend Aegis Campus

    U->>UI: Pulsa "Enviar reporte"
    UI->>API: POST /api/v1/incidentes
    API-->>UI: 201 Created { id: "INC-XXXX", instrucciones_preliminares }
    UI->>UI: Abre Modal/Panel Accesible de Confirmación (foco semántico)
    UI->>TTS: Lee Fase 1: "Reporte enviado con éxito. Folio INC-XXXX. Consultando instrucciones de seguridad."
    loop Máximo 3 intentos (cada 2 segundos, tope 6s)
        UI->>API: GET /api/v1/incidentes/INC-XXXX/instrucciones
        API-->>UI: { listo: true/false, analisis_ia }
    end
    alt listo == true (Gemini o Fallback Backend)
        UI->>UI: Renderiza analisis_ia.instrucciones_usuario + badge de urgencia
        UI->>TTS: Lee Fase 2: "Instrucciones importantes: [instrucciones_usuario]"
    else Sin red / Timeout local
        UI->>UI: Muestra instrucciones_preliminares locales
        UI->>TTS: Lee Fase 2: "Instrucciones de seguridad: [instrucciones_preliminares]"
    end
```

#### Reglas de Ingeniería para `FlutterTts` y Convivencia con Lectores de Pantalla

1. **Configuración Inicial del Motor TTS:**
   - Idioma: `await _tts.setLanguage('es-MX')` (fallback `'es-ES'`).
   - Velocidad comprensible en situación de estrés: `await _tts.setSpeechRate(0.47)` y `await _tts.setPitch(1.0)`.
   - En iOS: `await _tts.setSharedInstance(true)` con categoría de audio reproducible incluso con interruptor de silencio si el usuario pulsa "Escuchar instrucciones".
2. **Regla de Oro de Coexistencia con TalkBack / VoiceOver:**
   - Si `MediaQuery.accessibleNavigationOf(context)` es `true` (el usuario ya tiene TalkBack o VoiceOver activo), **no se dispara `_tts.speak()` automáticamente** encima del lector del sistema para no superponer dos voces simultáneas e ininteligibles; en su lugar, el contenedor de instrucciones usa `Semantics(liveRegion: true)` para que TalkBack/VoiceOver lo lea ordenadamente con la voz configurada por el usuario, manteniendo visible el botón explícito **"Reproducir voz alta"** (`>=48dp`).
   - Si `accessibleNavigationOf(context)` es `false` (ej. persona con baja visión, dislexia, adulto mayor o estudiante en crisis sin lector del sistema activo), `FlutterTts` **sí lee automáticamente** la confirmación y las instrucciones de Gemini en cuanto llegan, ofreciendo un botón grande **"Detener lectura"** / **"Repetir instrucciones"** (`>=48dp`).
3. **Limpieza de Ciclo de Vida:**
   - En `dispose()` del widget y al cerrar la hoja de confirmación se invoca siempre `_tts.stop()` y `_speech.stop()`.

---

### 3.5 Refactorización Mínima para Modo Alto Contraste, Tamaños $\ge 48\text{dp}$ y `Semantics`

Para evitar sobre-ingeniería, la estructura de archivos de `aegis_campus_mobile/lib/` se mantendrá compacta en **dos archivos**:
- `lib/accessibility_theme.dart` (nuevo, ~110 líneas): Define `AegisThemes.standard` y `AegisThemes.highContrast` + paleta semántica con ratios de contraste WCAG AAA ($\ge 7:1$).
- `lib/main.dart` (modificado): Integra el toggle de Alto Contraste, widgets con `BoxConstraints(minWidth: 48, minHeight: 48)`, `Semantics`, STT y TTS.

#### Especificación Cromática del Modo Alto Contraste (WCAG 2.1 AAA)

| Token Visual | Tema Institucional Estándar | Tema Alto Contraste (AAA) | Ratio Contraste AAA |
| :--- | :--- | :--- | :--- |
| Fondo Pantalla (`scaffoldBackgroundColor`) | `#F0F4F9` | `#000000` (Negro puro) | — |
| Superficie Tarjeta (`surface`) | `#FFFFFF` | `#0A0A0A` con borde `#FFFFFF` (`2px`) | $19.6 : 1$ |
| Texto Principal (`onSurface`) | `#1F1F1F` | `#FFFFFF` (Blanco puro) | $21.0 : 1$ |
| Texto Secundario / Hints | `#64748B` | `#E2E8F0` (Gris hielo luminoso) | $16.1 : 1$ |
| Acción Primaria / Acento Crítico | `#C8102E` (Rojo UVM) | `#FFCC00` (Amarillo táctico AAA sobre texto `#000000`) | $13.5 : 1$ |
| Foco / Selección Activa | Borde `#C8102E` (`1.5px`) | Borde `#00FFFF` o `#FFCC00` (`3.0px`) | $> 13 : 1$ |

- **Detección Automática + Control Manual:** `AegisCampusApp` respetará automáticamente `MediaQuery.highContrastOf(context)` del sistema operativo y además ofrecerá en la cabecera superior un botón conmutador accesible (`IconButton` de $48\times 48\text{dp}$ con ícono `Icons.contrast`, `Semantics(toggled: isHighContrast, label: 'Modo de alto contraste')`) para activarlo o desactivarlo con un toque.

#### Checklist Exacto de Tamaños Táctiles ($\ge 48\text{dp}$) y Etiquetas `Semantics`

1. **Cabecera Superior (`ReportarEmergenciaScreen`):**
   - Botón **Alto Contraste**: `SizedBox(width: 48, height: 48)` + `Semantics(button: true, toggled: highContrast, label: 'Modo alto contraste')`.
   - Botón **Alertas por correo**: eliminar `minimumSize: Size.zero` y `shrinkWrap`; aplicar `minimumSize: const Size(48, 48)` y `Semantics(button: true, label: 'Suscribirse a alertas de seguridad por correo')`.
   - Íconos decorativos (`Icons.shield_outlined`, puntos de color): envolver en `ExcludeSemantics()` para evitar ruido en TalkBack/VoiceOver.
2. **Título Principal:**
   - Envolver `'Reportar una emergencia'` en `Semantics(header: true, child: ...)`.
3. **Etiquetas de Campos (`_buildFieldLabel`):**
   - Envolver el `RichText` en `Semantics(label: '$label, ${isRequired ? "campo obligatorio" : "opcional"}', excludeSemantics: true, child: ...)` para que el lector no deletree el asterisco `"*"` de forma ambigua.
4. **Selector de Prioridad (`_buildPrioridadRail`):**
   - Reemplazar `height: 36` por `constraints: const BoxConstraints(minHeight: 48)`.
   - Envolver cada opción en:
     ```dart
     Semantics(
       button: true,
       selected: isSelected,
       label: 'Prioridad $label',
       hint: isSelected ? 'Seleccionada actualmente' : 'Toca dos veces para seleccionar prioridad $label',
       child: InkWell( ... ),
     )
     ```
   - En Modo Alto Contraste, la opción seleccionada mostrará un borde sólido de `2.5px` además de cambio de fondo, garantizando diferenciación sin depender únicamente del color (criterio WCAG 1.4.1).
5. **Botón de Envío (`FilledButton`):**
   - Reemplazar `SizedBox(height: 44)` por `ConstrainedBox(constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 52))` (sin techo fijo de altura para no truncar el texto cuando el usuario configure fuente al `200%` en accesibilidad del teléfono).

---

## 4. Plan de PWA Real en `frontend/`

### 4.1 Archivos Nuevos y Modificados en `frontend/` y `backend/`

| Archivo | Acción | Propósito |
| :--- | :--- | :--- |
| `frontend/manifest.json` | **CREAR** | Web App Manifest estándar W3C para instalación nativa en Android, ChromeOS y escritorio. |
| `frontend/sw.js` | **CREAR** | Service Worker ligero en raíz (`/sw.js`) para caché del App Shell público sin comprometer rutas autenticadas. |
| `frontend/img/icons/icon-192.png` y `icon-512.png` (más versiones `maskable` y `apple-touch-icon.png`) | **COPIAR / GENERAR** | Reutilizar los activos oficiales ya existentes en `aegis_campus_mobile/web/icons/` y `aegis_campus_mobile/assets/icon/aegis_icon.png` para identidad visual unificada. |
| `frontend/reportar.html`, `frontend/login.html`, `frontend/dashboard.html` | **MODIFICAR `<head>`** | Inyectar enlace a `/manifest.json`, `theme-color` y meta tags específicos de iOS/Safari. |
| `frontend/js/app.js` | **MODIFICAR** | Registrar `/sw.js` en `window.load`, manejar eventos `online`/`offline` y escuchar `incidente_analizado`. |
| `backend/server.js` | **VERIFICAR CABECERAS** | Configurar `Cache-Control: no-cache` para `sw.js` y `manifest.json` dentro de `express.static` (`server.js` línea 541) y verificar directiva `manifestSrc: ["'self'"]` / `workerSrc: ["'self'"]` en `helmet` CSP. |

---

### 4.2 Especificación Exacta de `frontend/manifest.json`

```json
{
  "id": "/",
  "name": "Aegis Campus • UVM Mérida",
  "short_name": "Aegis Campus",
  "description": "Sistema accesible de alerta temprana, reporte de emergencias e inclusión universitaria para UVM Campus Mérida.",
  "lang": "es-MX",
  "dir": "ltr",
  "start_url": "/?source=pwa",
  "scope": "/",
  "display": "standalone",
  "orientation": "portrait-primary",
  "background_color": "#F0F4F9",
  "theme_color": "#C8102E",
  "categories": ["security", "education", "utilities", "health"],
  "icons": [
    {
      "src": "/img/icons/icon-192.png",
      "sizes": "192x192",
      "type": "image/png",
      "purpose": "any"
    },
    {
      "src": "/img/icons/icon-512.png",
      "sizes": "512x512",
      "type": "image/png",
      "purpose": "any"
    },
    {
      "src": "/img/icons/icon-maskable-192.png",
      "sizes": "192x192",
      "type": "image/png",
      "purpose": "maskable"
    },
    {
      "src": "/img/icons/icon-maskable-512.png",
      "sizes": "512x512",
      "type": "image/png",
      "purpose": "maskable"
    }
  ],
  "shortcuts": [
    {
      "name": "Reportar Emergencia",
      "short_name": "Reportar",
      "description": "Enviar alerta inmediata al Centro de Mando",
      "url": "/?shortcut=emergencia",
      "icons": [{ "src": "/img/icons/icon-192.png", "sizes": "192x192" }]
    }
  ]
}
```

---

### 4.3 Meta Tags de iOS y PWA en las Vistas HTML (`frontend/*.html`)

Bloque exacto que se añadirá dentro del `<head>` de `frontend/reportar.html`, `frontend/login.html` y `frontend/dashboard.html`:

```html
<!-- PWA Web App Manifest & Theme -->
<link rel="manifest" href="/manifest.json">
<meta name="theme-color" content="#C8102E">
<meta name="application-name" content="Aegis Campus">

<!-- Compatibilidad iOS / iPadOS (Safari Add to Home Screen) -->
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="Aegis Campus">
<link rel="apple-touch-icon" sizes="180x180" href="/img/icons/apple-touch-icon.png">
```

---

### 4.4 Diseño del Service Worker Ligero (`frontend/sw.js`)

Dado que `backend/server.js` (línea 541) sirve `../frontend` en la raíz del dominio (`app.use(express.static(...))`), ubicar el archivo en `frontend/sw.js` lo expone automáticamente en `https://<dominio>/sw.js` con alcance (`scope`) global `'/'`.

#### Matriz de Estrategias de Caché y Seguridad

| Tipo de Petición / Ruta | Estrategia | Justificación de Seguridad y Resiliencia |
| :--- | :--- | :--- |
| Métodos `POST`, `PATCH`, `DELETE` | **Bypass total (`return`)** | Los reportes y mutaciones jamás deben ser interceptados como respuestas cacheadas. |
| `/api/*`, `/soap/*`, `/socket.io/*`, `/healthz` | **Network Only (Exclusión estricta)** | Previene fugas de datos autenticados, tokens caducados o interferencia con polling/WebSockets en tiempo real. |
| `/centro-mando` y `/dashboard.html` | **Network Only (Exclusión estricta)** | Ruta protegida por `verificarToken` (JWT HttpOnly). Nunca se almacena en Cache Storage para impedir acceso residual tras `logout` en equipos compartidos. |
| `/descargas/*.apk` | **Network Only** | Evita consumir decenas de MB de cuota de almacenamiento local del navegador móvil. |
| Navegación pública (`/` y `/login`) | **Network-First con Fallback a App Shell** | Prioriza HTML fresco desde Express; si no hay cobertura celular en un pasillo o sótano del campus, entrega `reportar.html` desde `aegis-shell-v1`. |
| Estáticos propios (`/css/styles.css`, `/js/app.js`, `/img/icons/*`, `/manifest.json`) | **Stale-While-Revalidate** | Carga instantánea de la interfaz base (<50 ms) mientras actualiza silenciosamente en segundo plano cuando hay red. |

#### Ciclo de Vida Exacto de `frontend/sw.js`

1. **Constantes de Versión:**
   ```javascript
   const CACHE_VERSION = 'aegis-shell-v1';
   const APP_SHELL_ASSETS = [
     '/',
     '/reportar.html',
     '/login.html',
     '/css/styles.css',
     '/js/app.js',
     '/manifest.json',
     '/img/icons/icon-192.png',
     '/img/icons/icon-512.png',
     '/img/icons/apple-touch-icon.png'
   ];
   ```
2. **Evento `install`:** Pre-cachea `APP_SHELL_ASSETS` con `cache.addAll(...)` y ejecuta `self.skipWaiting()` para activar mejoras críticas sin esperar al cierre de pestañas.
3. **Evento `activate`:** Elimina cualquier clave en `caches.keys()` distinta de `CACHE_VERSION` y ejecuta `self.clients.claim()`.
4. **Evento `fetch`:**
   - Ignora esquemas no HTTP/HTTPS (ej. `chrome-extension:`) y peticiones `req.method !== 'GET'`.
   - Aplica lista negra inmediata para `/api/`, `/socket.io/`, `/soap/`, `/centro-mando`, `/dashboard.html` y `/descargas/`.
   - Para `req.mode === 'navigate'`: intenta `fetch(req)` y, en caso de excepción de red, responde con `caches.match('/') || caches.match('/reportar.html')`.
   - Para activos estáticos del mismo origen (`url.origin === self.location.origin`): responde desde caché si existe y dispara actualización asíncrona en background.
5. **Indicador Accesible de Estado Offline en `frontend/reportar.html`:**
   - Si `!navigator.onLine`, `frontend/js/app.js` mostrará un banner accesible (`role="status"`, `aria-live="polite"`) en la parte superior del formulario indicando que la interfaz cargó en modo sin conexión y reintentará o notificará en cuanto regrese la señal del campus.

---

## 5. Secuencia Recomendada para la Fase de Implementación

Para ejecutar la construcción con cero regresiones sobre el monorepo actual, la implementación deberá seguir estrictamente este orden de cuatro entregas atómicas:

1. **Fase A — Núcleo IA y Privacidad en Backend (`backend/`):**
   - Instalar `@google/genai` y `zod`.
   - Crear `backend/services/gemini.js` con `AnalisisIaSchema`, `DiagnosticoCampusSchema`, `redactarPII()`, timeout de `6000 ms` (`AbortController` + `Promise.race`) y motores de fallback heurístico.
   - Integrar `setImmediate` en `POST /api/v1/incidentes`, agregar `analisis_ia` al `SELECT` de `GET /api/v1/incidentes/activos`, exponer `GET /api/v1/incidentes/:id/instrucciones` y crear `GET /api/v1/ia/diagnostico` protegido con `verificarToken`.
2. **Fase B — Tiempo Real, Analítica y PWA en Web (`frontend/` + `backend/server.js`):**
   - Copiar íconos PWA a `frontend/img/icons/`, crear `frontend/manifest.json` y `frontend/sw.js`, inyectar meta tags iOS/PWA en HTML y cabeceras `no-cache` para `sw.js`.
   - Actualizar `frontend/js/app.js` y `frontend/dashboard.html` para renderizar `incidente_analizado` en vivo y el panel/modal de Diagnóstico Predictivo IA (`/api/v1/ia/diagnostico`).
3. **Fase C — Inclusión y Accesibilidad Universal en Móvil (`aegis_campus_mobile/`):**
   - Configurar `pubspec.yaml`, `AndroidManifest.xml` e `Info.plist`.
   - Crear `lib/accessibility_theme.dart` y refactorizar `lib/main.dart` con Modo Alto Contraste AAA, objetivos táctiles $\ge 48\text{dp}$, árbol `Semantics`, dictado STT y confirmación/instrucciones con lectura TTS.
4. **Fase D — Verificación Integral (QA Técnico y Accesibilidad):**
   - Pruebas con `GEMINI_API_KEY` activa, pruebas forzando timeout/ausencia de API key (validación de fallback heurístico $<1\text{ms}$), auditoría Lighthouse PWA y recorrido completo con TalkBack / escalado de texto al `200%`.
