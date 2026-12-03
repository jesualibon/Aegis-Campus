const { GoogleGenAI, Type } = require('@google/genai');
const { z } = require('zod');

const MODELOS_BASE = [
    'gemini-3.1-flash-lite',
    'gemini-2.5-flash-lite',
    'gemini-flash-lite-latest',
    'gemini-flash-latest'
];
const ENV_GEMINI_MODEL = (process.env.GEMINI_MODEL || '').trim();
const MODELOS_GEMINI = ENV_GEMINI_MODEL
    ? [ENV_GEMINI_MODEL, ...MODELOS_BASE.filter((m) => m !== ENV_GEMINI_MODEL)]
    : MODELOS_BASE;
const GEMINI_MODEL = MODELOS_GEMINI[0];
const TRIAJE_TIMEOUT_MS = 6000;
const DIAGNOSTICO_TIMEOUT_MS = 8000;
const TRANSCRIPCION_TIMEOUT_MS = 12000;
const AUTOCOMPLETE_TIMEOUT_MS = 10000;

const CATEGORIAS_IA = ['Médica', 'Seguridad', 'Infraestructura', 'Accesibilidad'];
const NIVELES_RIESGO = ['BAJO', 'MODERADO', 'ALTO', 'CRÍTICO'];
const AREAS_RESPONSABLES = [
    'Seguridad Campus',
    'Mantenimiento e Infraestructura',
    'Servicio Médico',
    'Inclusión y Accesibilidad'
];

const CATEGORIAS_AUTOCOMPLETE = [
    'accesibilidad',
    'infraestructura_aula',
    'emergencia_medica',
    'seguridad',
    'acoso_convivencia',
    'otro'
];

const ZONAS_UVM_MERIDA = [
    'Edificio E - Fisioterapia (PB)',
    'Edificio E - Centro de Cómputo (PA)',
    'Edificio D - Lab. Gastronomía',
    'Edificio B - Biblioteca / CAE',
    'Edificio I - Taller de Diseño',
    'Edificio H - Aulas y Cubículos',
    'Zona 1 - Alberca (PB)',
    'Zona 1 - Gimnasio (PA)',
    'Zona 2 - Campo Deportivo',
    'Zona 3 - Cancha de Usos Múltiples',
    'Estacionamiento Norte (Círculo - Campo)',
    'Estacionamiento Central (Triángulo - Edificios)',
    'Estacionamiento Sur-Oeste (Cuadrado - Diseño)',
    'Por confirmar'
];

const AREAS_UVM_MERIDA = [
    'Enfermería',
    'Seguridad Campus',
    'Mantenimiento e Infraestructura',
    'Soporte TI / Aulas',
    'Bienestar Estudiantil y Género',
    'Servicios Escolares'
];

const MODALIDADES_REPORTE = ['anonimo', 'con_seguimiento'];
const ROLES_AUTOCOMPLETE = ['estudiante', 'docente', 'administrativo', 'visitante'];
const MIME_IMAGEN_PERMITIDOS = new Set(['image/jpeg', 'image/png', 'image/webp']);

// =========================================================================
// 1. ESQUEMAS ESTRICTOS ZOD (CONTRATO JSONB Y ANALÍTICA PREDICTIVA)
// =========================================================================

const AnalisisIaSchema = z.object({
    categoria_sugerida: z.enum(CATEGORIAS_IA),
    nivel_urgencia: z.number().int().min(1).max(5),
    es_barrera_accesibilidad: z.boolean(),
    resumen_ejecutivo: z.string().trim().min(10).max(240),
    instrucciones_usuario: z.string().trim().min(15).max(450),
    acciones_operador: z.array(z.string().trim().min(5).max(180)).min(2).max(5)
}).strict();

const DiagnosticoCampusSchema = z.object({
    nivel_riesgo_general: z.enum(NIVELES_RIESGO),
    resumen_ejecutivo_campus: z.string().trim().min(20).max(400),
    zonas_criticas: z.array(
        z.object({
            zona_id: z.string().trim().min(1),
            incidentes_recientes: z.number().int().min(1),
            nivel_alerta: z.enum(['MODERADO', 'ALTO', 'CRÍTICO']),
            causa_predominante: z.string().trim().min(5).max(180)
        }).strict()
    ).max(5),
    patrones_accesibilidad: z.object({
        total_barreras_detectadas: z.number().int().min(0),
        zonas_con_barreras: z.array(z.string().trim()),
        diagnostico_inclusion_ods: z.string().trim().min(15).max(350)
    }).strict(),
    recomendaciones_preventivas: z.array(
        z.object({
            orden: z.number().int().min(1).max(3),
            area_responsable: z.enum(AREAS_RESPONSABLES),
            accion_preventiva: z.string().trim().min(15).max(240),
            impacto_esperado: z.string().trim().min(10).max(180)
        }).strict()
    ).length(3)
}).strict();

const OrientacionUsuarioSchema = z.object({
    explicacion_clara: z.string().trim().min(10).max(500),
    pasos: z.array(z.string().trim().min(5).max(200)).min(2).max(5),
    recurso_canalizacion: z.string().trim().min(5).max(200)
}).strict();

const AutocompletarIaRawSchema = z.object({
    titulo: z.string().trim().min(3).max(120),
    categoria: z.enum(CATEGORIAS_AUTOCOMPLETE),
    edificio_zona: z.enum(ZONAS_UVM_MERIDA),
    nivel_urgencia: z.number().int().min(1).max(5),
    es_barrera_accesibilidad: z.boolean(),
    area_responsable: z.enum(AREAS_UVM_MERIDA),
    modalidad_recomendada: z.enum(MODALIDADES_REPORTE),
    justificacion_modalidad: z.string().trim().min(5).max(260),
    descripcion_limpia: z.string().trim().min(5).max(600),
    alt_text_imagen: z.string().trim().max(300),
    instrucciones_inmediatas: z.string().trim().min(10).max(450),
    campos_faltantes: z.array(z.string().trim().min(2).max(120)).max(6)
}).strict();

const AutocompletarIncidenteSchema = AutocompletarIaRawSchema.extend({
    instrucciones_inmediatas: z.string().trim().min(10).max(260),
    campos_faltantes: z.array(z.string().trim().min(2).max(50)).max(2),
    pii_sanitizada: z.boolean(),
    anonimato_forzado: z.boolean(),
    fuente: z.enum(['ia', 'local'])
}).strict();

// =========================================================================
// 2. ESQUEMAS DECLARATIVOS PARA GEMINI (responseSchema)
// =========================================================================

const ANALISIS_RESPONSE_SCHEMA = {
    type: Type.OBJECT,
    properties: {
        categoria_sugerida: {
            type: Type.STRING,
            enum: CATEGORIAS_IA,
            description: 'Categoría operativa más precisa para el incidente.'
        },
        nivel_urgencia: {
            type: Type.INTEGER,
            description: 'Nivel numérico entero de urgencia de 1 (informativo) a 5 (crítico vital).'
        },
        es_barrera_accesibilidad: {
            type: Type.BOOLEAN,
            description: 'true si el incidente involucra una barrera física, sensorial o de movilidad (ODS 10/11).'
        },
        resumen_ejecutivo: {
            type: Type.STRING,
            description: 'Resumen operativo de máximo 2 líneas (<=240 caracteres) sin datos personales.'
        },
        instrucciones_usuario: {
            type: Type.STRING,
            description: '2 a 3 oraciones claras, breves y concisas (<=260 caracteres), aptas para lectura en voz alta. Nunca recomendar evacuación de 15m salvo incendio, fuego, humo, fuga grave o daño estructural.'
        },
        acciones_operador: {
            type: Type.ARRAY,
            items: { type: Type.STRING },
            description: 'Lista de 2 a 5 acciones tácticas concretas para el personal de seguridad o servicio médico.'
        }
    },
    required: [
        'categoria_sugerida',
        'nivel_urgencia',
        'es_barrera_accesibilidad',
        'resumen_ejecutivo',
        'instrucciones_usuario',
        'acciones_operador'
    ]
};

const DIAGNOSTICO_RESPONSE_SCHEMA = {
    type: Type.OBJECT,
    properties: {
        nivel_riesgo_general: {
            type: Type.STRING,
            enum: NIVELES_RIESGO
        },
        resumen_ejecutivo_campus: {
            type: Type.STRING,
            description: 'Síntesis ejecutiva situacional del campus (20 a 400 caracteres).'
        },
        zonas_criticas: {
            type: Type.ARRAY,
            items: {
                type: Type.OBJECT,
                properties: {
                    zona_id: { type: Type.STRING },
                    incidentes_recientes: { type: Type.INTEGER },
                    nivel_alerta: { type: Type.STRING, enum: ['MODERADO', 'ALTO', 'CRÍTICO'] },
                    causa_predominante: { type: Type.STRING }
                },
                required: ['zona_id', 'incidentes_recientes', 'nivel_alerta', 'causa_predominante']
            }
        },
        patrones_accesibilidad: {
            type: Type.OBJECT,
            properties: {
                total_barreras_detectadas: { type: Type.INTEGER },
                zonas_con_barreras: {
                    type: Type.ARRAY,
                    items: { type: Type.STRING }
                },
                diagnostico_inclusion_ods: { type: Type.STRING }
            },
            required: ['total_barreras_detectadas', 'zonas_con_barreras', 'diagnostico_inclusion_ods']
        },
        recomendaciones_preventivas: {
            type: Type.ARRAY,
            items: {
                type: Type.OBJECT,
                properties: {
                    orden: { type: Type.INTEGER },
                    area_responsable: { type: Type.STRING, enum: AREAS_RESPONSABLES },
                    accion_preventiva: { type: Type.STRING },
                    impacto_esperado: { type: Type.STRING }
                },
                required: ['orden', 'area_responsable', 'accion_preventiva', 'impacto_esperado']
            }
        }
    },
    required: [
        'nivel_riesgo_general',
        'resumen_ejecutivo_campus',
        'zonas_criticas',
        'patrones_accesibilidad',
        'recomendaciones_preventivas'
    ]
};

const ORIENTACION_RESPONSE_SCHEMA = {
    type: Type.OBJECT,
    properties: {
        explicacion_clara: {
            type: Type.STRING,
            description: 'Explicación empática y sencilla de derechos, salud o trámite universitario (10 a 500 caracteres).'
        },
        pasos: {
            type: Type.ARRAY,
            items: { type: Type.STRING },
            description: 'Lista de 2 a 5 pasos concretos y fáciles de seguir.'
        },
        recurso_canalizacion: {
            type: Type.STRING,
            description: 'Área o ventanilla institucional específica a la que debe acudir o contactar.'
        }
    },
    required: ['explicacion_clara', 'pasos', 'recurso_canalizacion']
};

const AUTOCOMPLETE_RESPONSE_SCHEMA = {
    type: Type.OBJECT,
    properties: {
        titulo: {
            type: Type.STRING,
            description: 'Título corto y claro del incidente en el idioma solicitado (3 a 120 caracteres), sin datos personales.'
        },
        categoria: {
            type: Type.STRING,
            enum: CATEGORIAS_AUTOCOMPLETE,
            description: 'Categoría exacta del incidente.'
        },
        edificio_zona: {
            type: Type.STRING,
            enum: ZONAS_UVM_MERIDA,
            description: 'Zona exacta de UVM Campus Mérida o "Por confirmar" si no se especifica.'
        },
        nivel_urgencia: {
            type: Type.INTEGER,
            description: 'Nivel numérico entero de urgencia de 1 (bajo) a 5 (crítico vital).'
        },
        es_barrera_accesibilidad: {
            type: Type.BOOLEAN,
            description: 'true si el incidente involucra una barrera física, sensorial o de movilidad (ODS 10/11).'
        },
        area_responsable: {
            type: Type.STRING,
            enum: AREAS_UVM_MERIDA,
            description: 'Área oficial responsable en UVM Campus Mérida.'
        },
        modalidad_recomendada: {
            type: Type.STRING,
            enum: MODALIDADES_REPORTE,
            description: 'Modalidad recomendada: "anonimo" o "con_seguimiento".'
        },
        justificacion_modalidad: {
            type: Type.STRING,
            description: 'Explicación breve en el idioma solicitado de por qué se recomienda esa modalidad.'
        },
        descripcion_limpia: {
            type: Type.STRING,
            description: 'Descripción profesional, clara y sin datos personales (PII) en el idioma solicitado.'
        },
        alt_text_imagen: {
            type: Type.STRING,
            description: 'Texto alternativo accesible WCAG AAA describiendo la imagen adjunta sin PII en el idioma solicitado, o "" si no se adjuntó foto.'
        },
        instrucciones_inmediatas: {
            type: Type.STRING,
            description: '2 a 3 oraciones claras, seguras y accionables (<=260 caracteres) en el idioma solicitado; nunca evacuación salvo incendio, fuego, humo, fuga o daño estructural.'
        },
        campos_faltantes: {
            type: Type.ARRAY,
            items: { type: Type.STRING },
            description: 'Máximo 2 puntos muy breves (<=50 caracteres cada uno) con datos faltantes en el idioma solicitado (arreglo vacío si no falta nada).'
        }
    },
    required: [
        'titulo',
        'categoria',
        'edificio_zona',
        'nivel_urgencia',
        'es_barrera_accesibilidad',
        'area_responsable',
        'modalidad_recomendada',
        'justificacion_modalidad',
        'descripcion_limpia',
        'alt_text_imagen',
        'instrucciones_inmediatas',
        'campos_faltantes'
    ]
};

// =========================================================================
// 3. CLIENTE GEMINI RESILIENTE Y UTILIDADES DE PRIVACIDAD
// =========================================================================

let geminiClient = null;
let warnedMissingKey = false;

function obtenerClienteGemini() {
    const apiKey = (process.env.GEMINI_API_KEY || '').trim();
    if (!apiKey) {
        if (!warnedMissingKey) {
            console.warn('[Gemini IA] GEMINI_API_KEY no configurada. Operando en modo fallback heurístico local sin afectar la disponibilidad.');
            warnedMissingKey = true;
        }
        return null;
    }

    if (!geminiClient) {
        geminiClient = new GoogleGenAI({ apiKey });
    }
    return geminiClient;
}

/**
 * Enmascara PII (correos, teléfonos, matrículas numéricas largas) antes de enviar
 * cualquier texto libre a servicios externos de IA.
 */
function redactarPII(texto = '') {
    if (typeof texto !== 'string') return '';
    return texto
        .replace(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/g, '[CORREO_RESERVADO]')
        .replace(/(?:\+?\d{1,3}[\s-]?)?(?:\(?\d{2,4}\)?[\s-]?)?\d{3,4}[\s-]?\d{4}/g, '[TEL_RESERVADO]')
        .replace(/\b\d{8,12}\b/g, '[ID_RESERVADO]')
        .replace(/\s+/g, ' ')
        .trim()
        .slice(0, 500);
}

/**
 * Detecta y reemplaza PII (teléfonos MX/internacionales, correos electrónicos y matrículas)
 * por '[DATO PROTEGIDO]', devolviendo { textoSanitizado, piiSanitizada }.
 */
function sanitizarDatosPersonales(texto = '') {
    if (typeof texto !== 'string' || !texto) {
        return { textoSanitizado: '', piiSanitizada: false };
    }

    let piiSanitizada = false;
    let resultado = texto;

    // 1. Correos electrónicos
    resultado = resultado.replace(
        /[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/g,
        () => {
            piiSanitizada = true;
            return '[DATO PROTEGIDO]';
        }
    );

    // 2. Matrículas con etiqueta explícita (ej. "matrícula 12345678", "matricula: A01234567")
    resultado = resultado.replace(
        /(\bmatr[ií]cula\b\s*(?:(?:es|no\.?|n[uú]m\.?|#)\s*)?[:#-]?\s*)([A-Za-z]{0,4}\d[\dA-Za-z-]{4,14}\b)/gi,
        (match, prefijo, valor) => {
            const digitos = valor.replace(/\D/g, '');
            if (digitos.length >= 5) {
                piiSanitizada = true;
                return `${prefijo}[DATO PROTEGIDO]`;
            }
            return match;
        }
    );

    // 3. Matrículas con prefijo A0... (ej. A01234567)
    resultado = resultado.replace(
        /\b[Aa]0\d{5,10}\b/g,
        () => {
            piiSanitizada = true;
            return '[DATO PROTEGIDO]';
        }
    );

    // 4. Teléfonos MX / internacionales (10 a 15 dígitos con prefijos +, 00, paréntesis, guiones, espacios o puntos)
    resultado = resultado.replace(
        /(?:\+|00)\d{1,3}(?:[\s.-]?\(?\d{1,4}\)?){2,5}\b|(?:\(\d{2,4}\)[\s.-]?|\d{2,4}[\s.-])(?:\(?\d{2,4}\)?[\s.-]?){1,4}\d{2,4}\b/g,
        (match) => {
            const digitos = match.replace(/\D/g, '');
            if (digitos.length >= 10 && digitos.length <= 15) {
                piiSanitizada = true;
                return '[DATO PROTEGIDO]';
            }
            return match;
        }
    );

    // 5. Números continuos de 8 a 12 dígitos (matrículas numéricas o teléfonos sin separadores)
    resultado = resultado.replace(
        /\b\d{8,12}\b/g,
        () => {
            piiSanitizada = true;
            return '[DATO PROTEGIDO]';
        }
    );

    const textoSanitizado = resultado.replace(/[ \t]+/g, ' ').trim();
    return { textoSanitizado, piiSanitizada };
}

function normalizarTexto(texto = '') {
    return String(texto)
        .toLowerCase()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .trim();
}

function truncar(texto, maxLen) {
    const str = String(texto || '').trim();
    if (str.length <= maxLen) return str;
    return `${str.slice(0, Math.max(0, maxLen - 3)).trim()}...`;
}

function limitarInstrucciones(texto = '', maxLen = 260) {
    const limpio = String(texto || '').replace(/\s+/g, ' ').trim();
    if (!limpio) return '';
    const oraciones = limpio.match(/[^.!?]+[.!?]*/g) || [limpio];
    const seleccion = oraciones.slice(0, 3).map((s) => s.trim()).filter(Boolean);
    let combinado = seleccion.join(' ').trim();
    while (seleccion.length > 1 && combinado.length > maxLen) {
        seleccion.pop();
        combinado = seleccion.join(' ').trim();
    }
    return truncar(combinado, maxLen);
}

function parsearJsonSeguro(rawText) {
    if (typeof rawText !== 'string' || !rawText.trim()) return null;
    const limpio = rawText
        .trim()
        .replace(/^```(?:json)?\s*/i, '')
        .replace(/\s*```$/i, '')
        .trim();
    try {
        return JSON.parse(limpio);
    } catch {
        return null;
    }
}

/**
 * Ejecuta una llamada a Gemini garantizando un hard timeout mediante
 * AbortController + Promise.race.
 */
async function ejecutarConTimeout(client, params, timeoutMs) {
    const controller = new AbortController();
    let timerId = null;

    const timeoutPromise = new Promise((_, reject) => {
        timerId = setTimeout(() => {
            controller.abort();
            const err = new Error(`Timeout de ${timeoutMs}ms excedido al consultar ${params.model}`);
            err.name = 'GeminiTimeoutError';
            reject(err);
        }, timeoutMs);
    });

    const requestPromise = client.models.generateContent({
        ...params,
        config: {
            ...(params.config || {}),
            abortSignal: controller.signal
        }
    });

    try {
        return await Promise.race([requestPromise, timeoutPromise]);
    } finally {
        if (timerId) clearTimeout(timerId);
    }
}

function obtenerStatusError(err) {
    if (!err) return null;
    const status = err.status || err.statusCode || err.code;
    if ([503, 429, 404].includes(Number(status))) {
        return Number(status);
    }
    const match = String(err.message || '').match(/\b(503|429|404)\b/);
    return match ? Number(match[1]) : null;
}

/**
 * Itera sobre MODELOS_GEMINI respetando el presupuesto total de tiempo (totalTimeoutMs).
 * Ante 503, 429 o 404 registra un aviso breve e intenta inmediatamente con el siguiente modelo.
 */
async function ejecutarConFailover(client, { contents, config, schema, totalTimeoutMs, contexto }) {
    const deadline = Date.now() + totalTimeoutMs;

    for (const modelo of MODELOS_GEMINI) {
        const restanteMs = deadline - Date.now();
        if (restanteMs <= 0) {
            console.warn(`[Gemini IA] Presupuesto total de ${totalTimeoutMs}ms agotado en ${contexto}.`);
            break;
        }

        try {
            const response = await ejecutarConTimeout(
                client,
                { model: modelo, contents, config },
                restanteMs
            );

            const rawJson = parsearJsonSeguro(response && response.text);
            const validado = schema.safeParse(rawJson);

            if (validado.success) {
                return { data: validado.data, modelo };
            }

            console.warn(
                `[Gemini IA] Modelo ${modelo} devolvió JSON inválido en ${contexto} (${validado.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ')}). Probando siguiente modelo...`
            );
        } catch (err) {
            if (err.name === 'GeminiTimeoutError') {
                console.warn(`[Gemini IA] Timeout en ${contexto} con ${modelo}: ${err.message}`);
                break;
            }

            const status = obtenerStatusError(err);
            if (status === 503 || status === 429 || status === 404) {
                console.warn(`[Gemini IA] Modelo ${modelo} devolvió ${status} en ${contexto}. Probando siguiente modelo...`);
                continue;
            }

            console.warn(`[Gemini IA] Error con ${modelo} en ${contexto} (${err.name || 'Error'}): ${err.message}. Probando siguiente modelo...`);
        }
    }

    return null;
}

// =========================================================================
// 4. MOTOR HEURÍSTICO DE FALLBACK (<1 ms) PARA TRIAJE INDIVIDUAL
// =========================================================================

const KEYWORDS_ACCESIBILIDAD = [
    'rampa', 'silla de ruedas', 'elevador', 'ascensor', 'muletas', 'baston',
    'discapacidad', 'accesibilidad', 'podotactil', 'braille', 'auditiva',
    'visual', 'ciego', 'sordo', 'escalon', 'escalera bloqueada', 'bano adaptado',
    'obstaculo', 'movilidad reducida'
];

const KEYWORDS_MEDICA_CRITICA = [
    'inconsciente', 'desmayo', 'no respira', 'asfixia', 'convulsion',
    'hemorragia', 'sangrado abundante', 'infarto', 'pecho', 'ahogamiento',
    'alergia grave', 'anafilaxia', 'paro cardiaco'
];

const KEYWORDS_INCENDIO_CRITICO = [
    'fuego', 'incendio', 'humo', 'explosion', 'fuga de gas', 'corto circuito',
    'cables caidos', 'derrumbe', 'llamas'
];

const KEYWORDS_EVACUACION_INFRA = [
    'incendio', 'fuego', 'humo', 'llamas', 'explosion',
    'fuga', 'derrumbe', 'dano estructural', 'colapso',
    'corto circuito', 'cortocircuito', 'cables caidos',
    'fire', 'smoke', 'gas leak', 'structural damage'
];

const KEYWORDS_SEGURIDAD_CRITICA = [
    'arma', 'agresion', 'violencia', 'intruso', 'amenaza', 'pelea',
    'secuestro', 'acoso', 'robo', 'asalto'
];

const KEYWORDS_INFRAESTRUCTURA = [
    'fuga de agua', 'inundacion', 'cristal roto', 'vidrio', 'piso mojado',
    'apagon', 'sin luz', 'puerta trabada', 'techo', 'bache', 'instalacion'
];

function contieneAlguna(textoNormalizado, lista) {
    return lista.some((kw) => textoNormalizado.includes(kw));
}

function contieneRiesgoEvacuacion(texto = '') {
    return contieneAlguna(normalizarTexto(texto), KEYWORDS_EVACUACION_INFRA);
}

function generarAnalisisFallback({ tipo_emergencia = '', severidad = 'MEDIA', zona_id = 'Campus UVM Mérida', descripcion = '', es_barrera_accesibilidad = false, idioma = 'es' } = {}) {
    const zona = truncar(zona_id || 'Campus UVM Mérida', 80);
    const idiomaNorm = ['es', 'en', 'yua'].includes(String(idioma || '').toLowerCase().trim())
        ? String(idioma).toLowerCase().trim()
        : 'es';
    const zonaTexto = normalizarTexto(zona) === 'por confirmar'
        ? (idiomaNorm === 'en' ? 'the campus' : (idiomaNorm === 'yua' ? 'najil xook' : 'el campus'))
        : zona;
    const tipoNorm = normalizarTexto(tipo_emergencia);
    const sevNorm = String(severidad || 'MEDIA').toUpperCase().trim();
    const descLimpia = redactarPII(descripcion || '');
    const descNorm = normalizarTexto(descLimpia);

    let nivelUrgencia = sevNorm === 'ALTA' ? 4 : sevNorm === 'BAJA' ? 2 : 3;

    const esBarrera =
        Boolean(es_barrera_accesibilidad) ||
        tipoNorm === 'accesibilidad' ||
        contieneAlguna(descNorm, KEYWORDS_ACCESIBILIDAD);

    let categoriaSugerida = 'Seguridad';
    let esAcoso = false;
    let requiereEvacuacion = false;

    // 1. Priorizar SIEMPRE el tipoNorm explícito antes de buscar palabras clave de infraestructura
    if (tipoNorm === 'emergencia_medica' || tipoNorm === 'medica') {
        categoriaSugerida = 'Médica';
        if (contieneAlguna(descNorm, KEYWORDS_MEDICA_CRITICA)) {
            nivelUrgencia = 5;
        } else {
            nivelUrgencia = Math.max(nivelUrgencia, 4);
        }
    } else if (tipoNorm === 'acoso_convivencia') {
        categoriaSugerida = 'Seguridad';
        esAcoso = true;
        nivelUrgencia = Math.max(nivelUrgencia, 4);
    } else if (tipoNorm === 'accesibilidad') {
        categoriaSugerida = 'Accesibilidad';
        nivelUrgencia = Math.max(nivelUrgencia, 3);
    } else if (tipoNorm === 'infraestructura_aula') {
        categoriaSugerida = 'Infraestructura';
        requiereEvacuacion = contieneAlguna(descNorm, KEYWORDS_EVACUACION_INFRA);
        if (requiereEvacuacion) {
            nivelUrgencia = 5;
        }
    } else if (tipoNorm === 'incendio') {
        categoriaSugerida = 'Infraestructura';
        requiereEvacuacion = true;
        nivelUrgencia = contieneAlguna(descNorm, KEYWORDS_EVACUACION_INFRA) ? 5 : Math.max(nivelUrgencia, 4);
    } else if (tipoNorm === 'seguridad') {
        categoriaSugerida = 'Seguridad';
        esAcoso = contieneAlguna(descNorm, KEYWORDS_ACOSO_CONVIVENCIA);
        if (esAcoso || contieneAlguna(descNorm, KEYWORDS_SEGURIDAD_CRITICA)) {
            nivelUrgencia = Math.max(nivelUrgencia, 4);
        }
    } else {
        // 2. Fallback por palabras clave cuando tipoNorm es 'otro' o no especificado
        if (contieneAlguna(descNorm, KEYWORDS_MEDICA_CRITICA) || esCasoMedico(descNorm)) {
            categoriaSugerida = 'Médica';
            nivelUrgencia = contieneAlguna(descNorm, KEYWORDS_MEDICA_CRITICA) ? 5 : Math.max(nivelUrgencia, 4);
        } else if (contieneAlguna(descNorm, KEYWORDS_INCENDIO_CRITICO) || contieneAlguna(descNorm, KEYWORDS_EVACUACION_INFRA)) {
            categoriaSugerida = 'Infraestructura';
            requiereEvacuacion = true;
            nivelUrgencia = 5;
        } else if (contieneAlguna(descNorm, KEYWORDS_ACOSO_CONVIVENCIA)) {
            categoriaSugerida = 'Seguridad';
            esAcoso = true;
            nivelUrgencia = Math.max(nivelUrgencia, 4);
        } else if (contieneAlguna(descNorm, KEYWORDS_SEGURIDAD_CRITICA)) {
            categoriaSugerida = 'Seguridad';
            nivelUrgencia = Math.max(nivelUrgencia, 4);
        } else if (esBarrera) {
            categoriaSugerida = 'Accesibilidad';
        } else if (contieneAlguna(descNorm, KEYWORDS_SOPORTE_AULA) || contieneAlguna(descNorm, KEYWORDS_INFRAESTRUCTURA)) {
            categoriaSugerida = 'Infraestructura';
            requiereEvacuacion = false;
        } else {
            categoriaSugerida = 'Seguridad';
        }
    }

    let resumenEjecutivo;
    let instruccionesUsuario;
    let accionesOperador;

    if (categoriaSugerida === 'Accesibilidad') {
        resumenEjecutivo = `Barrera de accesibilidad reportada en ${zona} (urgencia ${nivelUrgencia}/5). Requiere asistencia directa y liberación de paso.`;
        instruccionesUsuario = `Permanece en un punto seguro y visible en ${zonaTexto}. Evita forzar escaleras o desniveles; personal del campus va en camino para habilitar una ruta accesible.`;
        accionesOperador = [
            `Despachar personal de apoyo a ${zona} para evaluar y retirar la obstrucción o barrera física.`,
            'Asistir de inmediato a la persona reportante y guiarla por una ruta nivelada y segura.',
            'Reportar el hallazgo a Mantenimiento e Inclusión Universitaria para corrección permanente.'
        ];
    } else if (categoriaSugerida === 'Médica') {
        resumenEjecutivo = `Incidente médico en ${zona} (urgencia ${nivelUrgencia}/5).${esBarrera ? ' Involucra condición de accesibilidad.' : ''} Atención de Enfermería requerida.`;
        instruccionesUsuario = `Mantén la calma en ${zonaTexto}. No muevas bruscamente a la persona afectada salvo peligro inmediato, despeja el área para ventilación y espera a Enfermería.`;
        accionesOperador = [
            `Despachar de inmediato a Enfermería / Servicio Médico y brigadistas de primeros auxilios hacia ${zona}.`,
            'Despejar accesos y asegurar ruta libre para valoración o traslado en camilla si es necesario.',
            'Verificar en el Centro de Mando el expediente SOAP y contactar emergencias externas (911) si la urgencia es crítica.'
        ];
    } else if (categoriaSugerida === 'Infraestructura' && requiereEvacuacion) {
        resumenEjecutivo = `Riesgo de incendio, fuga o daño estructural en ${zona} (urgencia ${nivelUrgencia}/5). Se requiere acordonamiento preventivo.`;
        instruccionesUsuario = `Aléjate al menos 15 metros de la zona afectada en ${zonaTexto}. Evacua por las salidas señalizadas sin usar elevadores y dirígete al punto de reunión.`;
        accionesOperador = [
            `Enviar brigada de Protección Civil y personal de seguridad a ${zona} para acordonar el perímetro.`,
            'Evaluar corte preventivo de energía o suministros y coordinar evacuación ordenada.',
            'Notificar a Mantenimiento del campus y, en caso de incendio o fuga grave, activar apoyo de Bomberos (911).'
        ];
    } else if (categoriaSugerida === 'Infraestructura') {
        resumenEjecutivo = `Falla de equipo, aula o infraestructura en ${zona} (urgencia ${nivelUrgencia}/5). Canalizado a Soporte TI / Aulas o Mantenimiento.`;
        instruccionesUsuario = `No manipules cables eléctricos ni intentes abrir el equipo en ${zonaTexto}. Mantén despejada el área de trabajo y espera a Soporte TI / Aulas o Mantenimiento.`;
        accionesOperador = [
            `Canalizar la incidencia en ${zona} a Soporte TI / Aulas o Mantenimiento e Infraestructura.`,
            'Revisar equipo audiovisual, conectividad o mobiliario y confirmar disponibilidad de aula alterna si se requiere.',
            'Registrar el restablecimiento del servicio en el Centro de Mando.'
        ];
    } else if (esAcoso) {
        resumenEjecutivo = `Reporte confidencial de acoso o convivencia en ${zona} (urgencia ${nivelUrgencia}/5). Activar resguardo y Bienestar Estudiantil.`;
        instruccionesUsuario = `Resguárdate en un espacio iluminado con personal en ${zonaTexto}. Tu reporte es confidencial y se canaliza a Bienestar Estudiantil y Género; pide apoyo a Seguridad si hay riesgo.`;
        accionesOperador = [
            'Activar protocolo confidencial con Bienestar Estudiantil y Género protegiendo la identidad reportante.',
            `Despachar acompañamiento discreto de Seguridad Campus hacia ${zona} para resguardo inmediato.`,
            'Registrar seguimiento en bitácora reservada y canalizar apoyo psicológico.'
        ];
    } else {
        resumenEjecutivo = `Incidente de seguridad reportado en ${zona} (urgencia ${nivelUrgencia}/5). Verificación en curso.`;
        instruccionesUsuario = `Resguárdate en el aula u oficina iluminada más cercana con personal en ${zonaTexto}. Evita confrontaciones directas y espera indicaciones de Seguridad Campus.`;
        accionesOperador = [
            `Despachar elemento de vigilancia más cercano a ${zona} para verificación visual inmediata.`,
            'Monitorear accesos cercanos y resguardar a estudiantes o personal en el perímetro.',
            'Documentar el incidente en bitácora y escalar a autoridades externas si persiste una amenaza activa.'
        ];
    }

    if (idiomaNorm === 'en') {
        if (categoriaSugerida === 'Accesibilidad') {
            instruccionesUsuario = `Stay in a safe, visible area at ${zonaTexto}. Do not force stairs or obstacles; campus staff is on the way to clear an accessible route.`;
        } else if (categoriaSugerida === 'Médica') {
            instruccionesUsuario = `Stay calm at ${zonaTexto}. Do not move the affected person abruptly unless there is immediate danger, keep air space clear, and wait for Nursing.`;
        } else if (categoriaSugerida === 'Infraestructura' && requiereEvacuacion) {
            instruccionesUsuario = `Move at least 15 meters away from the hazard at ${zonaTexto}. Exit through marked routes without using elevators and go to the assembly point.`;
        } else if (categoriaSugerida === 'Infraestructura') {
            instruccionesUsuario = `Do not handle electrical wiring or open equipment at ${zonaTexto}. Keep the workspace clear and wait for IT / Classroom Support or Maintenance.`;
        } else if (esAcoso) {
            instruccionesUsuario = `Move to a well-lit area with staff at ${zonaTexto}. Your report is confidential and routed to Student Wellbeing & Gender; alert Security if in immediate danger.`;
        } else {
            instruccionesUsuario = `Take shelter in the nearest lit classroom or office with staff at ${zonaTexto}. Avoid confrontation and wait for Campus Security.`;
        }
    } else if (idiomaNorm === 'yua') {
        if (categoriaSugerida === 'Accesibilidad') {
            instruccionesUsuario = `P'áaten ti' kúuchil ma'alob yéetel chíika'an ti' ${zonaTexto}. Ma' a náakal ti' escalera wa talamil; u máakilo'ob najil xook táan u taalo'ob áantaj.`;
        } else if (categoriaSugerida === 'Médica') {
            instruccionesUsuario = `Ma' a sajaktal ti' ${zonaTexto}. Ma' a péeksik le máax k'oja'an wa ma' táan u sajbe'entsilo'; pa'at u k'uchul Enfermería.`;
        } else if (categoriaSugerida === 'Infraestructura' && requiereEvacuacion) {
            instruccionesUsuario = `Náachkunsaba 15 metros ti' le kúuchil sajbe'entsil ti' ${zonaTexto}. Xíimbalnen ti' bejo'ob chíika'ano'ob, ma' a meyajtik elevador.`;
        } else if (categoriaSugerida === 'Infraestructura') {
            instruccionesUsuario = `Ma' a machik cableil corriente mix a je'ik nu'ukul ti' ${zonaTexto}. Pa'at u k'uchul Soporte TI / Aulas wa Mantenimiento.`;
        } else if (esAcoso) {
            instruccionesUsuario = `Ooken ti' kúuchil yaan u sáasil yéetel máako'ob ti' ${zonaTexto}. A reporte ku bin ta'aka'an ti' Bienestar Estudiantil y Género; t'aan yéetel Seguridad wa k'a'abéet.`;
        } else {
            instruccionesUsuario = `Ooken ti' najil xook yaan u sáasil yéetel máako'ob ti' ${zonaTexto}. Ma' a ba'ate'el; pa'at u k'uchul Seguridad Campus.`;
        }
    }

    return AnalisisIaSchema.parse({
        categoria_sugerida: categoriaSugerida,
        nivel_urgencia: Math.min(5, Math.max(1, nivelUrgencia)),
        es_barrera_accesibilidad: Boolean(esBarrera),
        resumen_ejecutivo: truncar(resumenEjecutivo, 240),
        instrucciones_usuario: limitarInstrucciones(instruccionesUsuario, 260),
        acciones_operador: accionesOperador.map((a) => truncar(a, 180))
    });
}

// =========================================================================
// 5. TRIAJE ASÍNCRONO CON GEMINI (PRIVACY BY DESIGN)
// =========================================================================

const SYSTEM_INSTRUCTION_TRIAJE = [
    'Eres el copiloto táctico de triaje de emergencias e inclusión (ODS 10 y ODS 11) de Aegis Campus en UVM Campus Mérida.',
    'Tu tarea es clasificar el incidente y generar instrucciones breves, claras y seguras.',
    'Reglas estrictas:',
    '1. Nunca solicites ni inventes datos personales, teléfonos ni diagnósticos clínicos invasivos.',
    '2. Respeta el tipo_emergencia explícito: emergencia_medica/medica -> categoría Médica (primeros auxilios, NUNCA evacuación); acoso_convivencia -> categoría Seguridad con resguardo empático y Bienestar Estudiantil y Género; accesibilidad -> categoría Accesibilidad; infraestructura_aula -> categoría Infraestructura orientada a aula/Soporte TI SIN evacuación de 15m.',
    '3. Reserva la evacuación de 15 metros ÚNICAMENTE para incendio, fuego, humo, fuga grave o daño estructural.',
    '4. Marca es_barrera_accesibilidad = true siempre que exista obstrucción de rampas, elevadores, pasos peatonales, señalización o cualquier dificultad de movilidad/accesibilidad.',
    '5. instrucciones_usuario debe tener 2 a 3 oraciones claras y concisas (<=260 caracteres), fáciles de leer en voz alta (TTS), respetando el idioma y nivel_lectura especificados (es=español, en=inglés, yua=maya yucateco).',
    '6. resumen_ejecutivo debe tener máximo 2 líneas concisas (<=240 caracteres) en español para el Centro de Mando.',
    '7. acciones_operador debe contener de 2 a 5 pasos operativos concretos en español para el personal del campus.'
].join('\n');

function asegurarCoherenciaAnalisis(analisis, payloadSeguro, idiomaNorm) {
    const tipoNorm = normalizarTexto(payloadSeguro.tipo_emergencia);
    const descNorm = normalizarTexto(payloadSeguro.descripcion);
    const requiereEvacuacion =
        tipoNorm === 'incendio' ||
        contieneAlguna(descNorm, KEYWORDS_EVACUACION_INFRA);

    let categoria = analisis.categoria_sugerida;
    let esBarrera = Boolean(analisis.es_barrera_accesibilidad);
    let instrucciones = limitarInstrucciones(analisis.instrucciones_usuario, 260);
    const mencionaEvacuacion = /(?:15\s*m(?:etros?|eters?)?|evacu(?:a|e|ar|ate)|naachkunsaba)/i.test(instrucciones);

    let necesitaFallbackInstrucciones = false;
    if (tipoNorm === 'emergencia_medica' || tipoNorm === 'medica') {
        if (categoria !== 'Médica' || mencionaEvacuacion) {
            categoria = 'Médica';
            necesitaFallbackInstrucciones = true;
        }
    } else if (tipoNorm === 'acoso_convivencia') {
        if (categoria !== 'Seguridad' || mencionaEvacuacion) {
            categoria = 'Seguridad';
            necesitaFallbackInstrucciones = true;
        }
    } else if (tipoNorm === 'accesibilidad') {
        esBarrera = true;
        if (categoria !== 'Accesibilidad' || mencionaEvacuacion) {
            categoria = 'Accesibilidad';
            necesitaFallbackInstrucciones = true;
        }
    } else if (tipoNorm === 'infraestructura_aula') {
        if (categoria !== 'Infraestructura' || (mencionaEvacuacion && !requiereEvacuacion)) {
            categoria = 'Infraestructura';
            necesitaFallbackInstrucciones = true;
        }
    } else if (mencionaEvacuacion && !requiereEvacuacion) {
        necesitaFallbackInstrucciones = true;
    }

    if (necesitaFallbackInstrucciones) {
        const ref = generarAnalisisFallback({
            ...payloadSeguro,
            es_barrera_accesibilidad: esBarrera,
            idioma: idiomaNorm
        });
        instrucciones = ref.instrucciones_usuario;
    }

    return AnalisisIaSchema.parse({
        ...analisis,
        categoria_sugerida: categoria,
        es_barrera_accesibilidad: esBarrera,
        instrucciones_usuario: limitarInstrucciones(instrucciones, 260)
    });
}

/**
 * Analiza un incidente enviando únicamente los campos operativos permitidos
 * (nunca teléfono, nombre, correo ni expediente médico).
 */
async function analizarIncidente({ tipo_emergencia, severidad, zona_id, descripcion, idioma, nivel_lectura } = {}) {
    const idiomaNorm = ['es', 'en', 'yua'].includes(String(idioma || '').toLowerCase().trim())
        ? String(idioma).toLowerCase().trim()
        : 'es';
    const nivelNorm = typeof nivel_lectura === 'string' && nivel_lectura.trim()
        ? nivel_lectura.trim().slice(0, 30)
        : 'sencillo';

    const payloadSeguro = {
        tipo_emergencia: String(tipo_emergencia || 'Seguridad').trim().slice(0, 50),
        severidad: String(severidad || 'MEDIA').trim().toUpperCase().slice(0, 20),
        zona_id: String(zona_id || 'Campus UVM Mérida').trim().slice(0, 100),
        descripcion: redactarPII(descripcion || 'Sin descripción adicional.')
    };

    const client = obtenerClienteGemini();
    if (!client) {
        return {
            analisis_ia: generarAnalisisFallback({ ...payloadSeguro, idioma: idiomaNorm, nivel_lectura: nivelNorm }),
            fuente_ia: 'heuristica_fallback'
        };
    }

    const tienePreferenciaLectura = Boolean(idioma || nivel_lectura);
    const instruccionIdioma = tienePreferenciaLectura
        ? `Adapta exclusivamente el campo "instrucciones_usuario" al idioma "${idiomaNorm}" (es=español, en=inglés, yua=maya yucateco) y nivel de lectura "${nivelNorm}" (2-3 oraciones cortas, claras y <=260 caracteres).`
        : '';

    const prompt = [
        'Analiza el siguiente reporte operativo anonimizado de UVM Campus Mérida y responde estrictamente en JSON:',
        instruccionIdioma,
        JSON.stringify(payloadSeguro)
    ].filter(Boolean).join('\n');

    const resultado = await ejecutarConFailover(client, {
        contents: prompt,
        config: {
            systemInstruction: SYSTEM_INSTRUCTION_TRIAJE,
            responseMimeType: 'application/json',
            responseSchema: ANALISIS_RESPONSE_SCHEMA,
            temperature: 0.15
        },
        schema: AnalisisIaSchema,
        totalTimeoutMs: TRIAJE_TIMEOUT_MS,
        contexto: 'triaje'
    });

    if (resultado) {
        return {
            analisis_ia: asegurarCoherenciaAnalisis(resultado.data, payloadSeguro, idiomaNorm),
            fuente_ia: resultado.modelo
        };
    }

    console.warn('[Gemini IA] Todos los modelos fallaron o excedieron el timeout en triaje. Aplicando fallback heurístico.');
    return {
        analisis_ia: generarAnalisisFallback({ ...payloadSeguro, idioma: idiomaNorm, nivel_lectura: nivelNorm }),
        fuente_ia: 'heuristica_fallback'
    };
}

// =========================================================================
// 6. ANALÍTICA PREDICTIVA DEL CAMPUS (ÚLTIMOS 20 INCIDENTES)
// =========================================================================

function generarDiagnosticoFallback(rows = []) {
    const lista = Array.isArray(rows) ? rows : [];

    if (lista.length === 0) {
        return DiagnosticoCampusSchema.parse({
            nivel_riesgo_general: 'BAJO',
            resumen_ejecutivo_campus: 'Sin incidentes registrados en la muestra reciente. El campus UVM Mérida opera en condiciones normales de seguridad y accesibilidad.',
            zonas_criticas: [],
            patrones_accesibilidad: {
                total_barreras_detectadas: 0,
                zonas_con_barreras: [],
                diagnostico_inclusion_ods: 'No se registran barreras de accesibilidad activas en el periodo evaluado; mantener auditorías preventivas ODS 10 y ODS 11.'
            },
            recomendaciones_preventivas: [
                {
                    orden: 1,
                    area_responsable: 'Inclusión y Accesibilidad',
                    accion_preventiva: 'Realizar recorrido semanal preventivo por rampas, elevadores y rutas podotáctiles de edificios académicos.',
                    impacto_esperado: 'Garantizar accesibilidad universal continua en accesos principales.'
                },
                {
                    orden: 2,
                    area_responsable: 'Seguridad Campus',
                    accion_preventiva: 'Mantener rondines de visibilidad en estacionamientos y corredores deportivos durante cambios de horario.',
                    impacto_esperado: 'Disuasión preventiva y respuesta temprana ante cualquier eventualidad.'
                },
                {
                    orden: 3,
                    area_responsable: 'Servicio Médico',
                    accion_preventiva: 'Verificar vigencia y abastecimiento de botiquines móviles y señalización de puntos de reunión.',
                    impacto_esperado: 'Alistamiento óptimo ante emergencias médicas o de protección civil.'
                }
            ]
        });
    }

    let puntajeTotal = 0;
    const conteoZonas = new Map();
    const conteoCategorias = { Medica: 0, Seguridad: 0, Incendio: 0, Accesibilidad: 0 };
    const zonasBarrerasSet = new Set();
    let totalBarreras = 0;

    for (const row of lista) {
        const sev = String(row.severidad || 'MEDIA').toUpperCase();
        const peso = sev === 'ALTA' ? 3 : sev === 'BAJA' ? 1 : 2;
        puntajeTotal += peso;

        const zona = String(row.zona_id || 'Zona no especificada').trim();
        const entry = conteoZonas.get(zona) || { count: 0, altas: 0, tipos: new Map() };
        entry.count += 1;
        if (sev === 'ALTA') entry.altas += 1;
        const tipo = String(row.tipo_emergencia || 'General');
        entry.tipos.set(tipo, (entry.tipos.get(tipo) || 0) + 1);
        conteoZonas.set(zona, entry);

        if (Object.prototype.hasOwnProperty.call(conteoCategorias, tipo)) {
            conteoCategorias[tipo] += 1;
        }

        const esBarrera =
            normalizarTexto(tipo) === 'accesibilidad' ||
            Boolean(row.analisis_ia && row.analisis_ia.es_barrera_accesibilidad === true);

        if (esBarrera) {
            totalBarreras += 1;
            zonasBarrerasSet.add(zona);
        }
    }

    const promedioPeso = puntajeTotal / lista.length;
    let nivelRiesgo = 'BAJO';
    if (promedioPeso >= 2.5 || lista.filter((r) => String(r.severidad).toUpperCase() === 'ALTA').length >= 6) {
        nivelRiesgo = 'CRÍTICO';
    } else if (promedioPeso >= 2.1 || lista.length >= 12) {
        nivelRiesgo = 'ALTO';
    } else if (promedioPeso >= 1.5 || lista.length >= 4) {
        nivelRiesgo = 'MODERADO';
    }

    const zonasOrdenadas = Array.from(conteoZonas.entries())
        .sort((a, b) => b[1].count - a[1].count || b[1].altas - a[1].altas)
        .slice(0, 5);

    const zonasCriticas = zonasOrdenadas
        .filter(([, info], idx) => info.count >= 2 || idx === 0)
        .slice(0, 5)
        .map(([zonaId, info]) => {
            const tipoPredominante = Array.from(info.tipos.entries()).sort((a, b) => b[1] - a[1])[0]?.[0] || 'General';
            const nivelAlerta = info.altas >= 2 || info.count >= 5
                ? 'CRÍTICO'
                : info.altas >= 1 || info.count >= 3
                    ? 'ALTO'
                    : 'MODERADO';
            return {
                zona_id: truncar(zonaId, 100),
                incidentes_recientes: info.count,
                nivel_alerta: nivelAlerta,
                causa_predominante: truncar(`Concentración de reportes tipo ${tipoPredominante} (${info.count} evento(s) reciente(s)).`, 180)
            };
        });

    const zonaTop = zonasCriticas[0]?.zona_id || 'zonas académicas principales';
    const zonasBarreras = Array.from(zonasBarrerasSet);

    const diagnosticoInclusion = totalBarreras > 0
        ? truncar(`Se identificaron ${totalBarreras} barrera(s) de accesibilidad en ${zonasBarreras.slice(0, 3).join(', ')}. Priorizar despeje y señalización conforme a ODS 10 y ODS 11.`, 350)
        : 'No se detectaron barreras de accesibilidad en los últimos incidentes analizados; conservar vigilancia preventiva en rampas y accesos.';

    const recomendaciones = [
        {
            orden: 1,
            area_responsable: totalBarreras > 0 ? 'Inclusión y Accesibilidad' : 'Seguridad Campus',
            accion_preventiva: totalBarreras > 0
                ? truncar(`Inspeccionar y despejar de inmediato rutas accesibles y rampas en ${zonasBarreras[0] || zonaTop}.`, 240)
                : truncar(`Reforzar rondines preventivos de vigilancia en ${zonaTop} durante horarios de mayor afluencia.`, 240),
            impacto_esperado: totalBarreras > 0
                ? 'Eliminación inmediata de obstáculos para movilidad autónoma y segura.'
                : 'Reducción en tiempos de detección y respuesta táctica en la zona más activa.'
        },
        {
            orden: 2,
            area_responsable: conteoCategorias.Medica >= conteoCategorias.Incendio ? 'Servicio Médico' : 'Mantenimiento e Infraestructura',
            accion_preventiva: conteoCategorias.Medica >= conteoCategorias.Incendio
                ? truncar(`Revisar disponibilidad de botiquín móvil y ruta de ambulancia hacia ${zonaTop}.`, 240)
                : truncar(`Ejecutar revisión preventiva de instalaciones eléctricas, salidas y señalización en ${zonaTop}.`, 240),
            impacto_esperado: 'Disminución de la severidad ante eventos recurrentes en el campus.'
        },
        {
            orden: 3,
            area_responsable: 'Mantenimiento e Infraestructura',
            accion_preventiva: 'Auditar señalización visible de alto contraste, iluminación y puntos de auxilio en edificios y estacionamientos.',
            impacto_esperado: 'Fortalecimiento de la seguridad integral e inclusión universitaria (ODS 10 y ODS 11).'
        }
    ];

    return DiagnosticoCampusSchema.parse({
        nivel_riesgo_general: nivelRiesgo,
        resumen_ejecutivo_campus: truncar(
            `Análisis estadístico sobre los últimos ${lista.length} incidente(s): riesgo general ${nivelRiesgo}, con mayor concentración en ${zonaTop} y ${totalBarreras} barrera(s) de accesibilidad detectada(s).`,
            400
        ),
        zonas_criticas: zonasCriticas,
        patrones_accesibilidad: {
            total_barreras_detectadas: totalBarreras,
            zonas_con_barreras: zonasBarreras,
            diagnostico_inclusion_ods: diagnosticoInclusion
        },
        recomendaciones_preventivas: recomendaciones
    });
}

const SYSTEM_INSTRUCTION_DIAGNOSTICO = [
    'Eres el Director de Analítica Preventiva y Accesibilidad Universitaria (ODS 10 y ODS 11) de Aegis Campus en UVM Campus Mérida.',
    'Recibirás un lote anonimizado de hasta 20 incidentes recientes del campus.',
    'Genera un diagnóstico estructurado en español neutro/mexicano con:',
    '1. Nivel de riesgo general del campus (BAJO, MODERADO, ALTO o CRÍTICO).',
    '2. Zonas críticas con mayor recurrencia o severidad.',
    '3. Patrones de barreras de accesibilidad detectadas alineados a ODS 10 y ODS 11.',
    '4. Exactamente 3 recomendaciones preventivas concretas asignadas a áreas responsables reales del campus.'
].join('\n');

/**
 * Genera el diagnóstico predictivo del campus a partir de los últimos 20 incidentes.
 * @returns {Promise<{ diagnostico: object, fuente: string }>}
 */
async function generarDiagnosticoCampus(rows = []) {
    const lista = Array.isArray(rows) ? rows : [];

    if (lista.length === 0) {
        return {
            diagnostico: generarDiagnosticoFallback([]),
            fuente: 'base_sin_incidentes'
        };
    }

    const client = obtenerClienteGemini();
    if (!client) {
        return {
            diagnostico: generarDiagnosticoFallback(lista),
            fuente: 'analitica_heuristica_local'
        };
    }

    // Proyección estrictamente anonimizada (Zero-PII)
    const muestraAnonimizada = lista.slice(0, 20).map((row) => ({
        id: row.id,
        tipo_emergencia: row.tipo_emergencia,
        severidad: row.severidad,
        zona_id: row.zona_id,
        descripcion: redactarPII(row.descripcion || ''),
        estado: row.estado,
        timestamp: row.timestamp,
        categoria_ia: row.analisis_ia?.categoria_sugerida || null,
        nivel_urgencia_ia: row.analisis_ia?.nivel_urgencia || null,
        es_barrera_accesibilidad: Boolean(row.analisis_ia?.es_barrera_accesibilidad)
    }));

    const prompt = [
        `Analiza los últimos ${muestraAnonimizada.length} incidentes anonimizados de UVM Campus Mérida y responde estrictamente en JSON:`,
        JSON.stringify(muestraAnonimizada)
    ].join('\n');

    const resultado = await ejecutarConFailover(client, {
        contents: prompt,
        config: {
            systemInstruction: SYSTEM_INSTRUCTION_DIAGNOSTICO,
            responseMimeType: 'application/json',
            responseSchema: DIAGNOSTICO_RESPONSE_SCHEMA,
            temperature: 0.2
        },
        schema: DiagnosticoCampusSchema,
        totalTimeoutMs: DIAGNOSTICO_TIMEOUT_MS,
        contexto: 'diagnóstico predictivo'
    });

    if (resultado) {
        return {
            diagnostico: resultado.data,
            fuente: resultado.modelo
        };
    }

    console.warn('[Gemini IA] Todos los modelos fallaron o excedieron el timeout en diagnóstico predictivo. Aplicando fallback estadístico.');
    return {
        diagnostico: generarDiagnosticoFallback(lista),
        fuente: 'analitica_heuristica_local'
    };
}

// =========================================================================
// 7. ASISTENTE DE ORIENTACIÓN INCLUSIVA (ODS 10 - PUENTES DE OPORTUNIDAD)
// =========================================================================

const ORIENTACION_TIMEOUT_MS = 6000;

function generarOrientacionFallback(pregunta = '', perfil = {}) {
    const idioma = ['es', 'en', 'yua'].includes(String(perfil?.idioma || '').toLowerCase().trim())
        ? String(perfil.idioma).toLowerCase().trim()
        : 'es';
    const norm = normalizarTexto(pregunta);

    let tema = 'general';
    if (norm.includes('acoso') || norm.includes('hostig') || norm.includes('genero') || norm.includes('discrimin') || norm.includes('violencia') || norm.includes('derecho') || norm.includes('queja') || norm.includes('harass') || norm.includes('bullying') || norm.includes('p\'ekbail')) {
        tema = 'derechos';
    } else if (norm.includes('proyector') || norm.includes('hdmi') || norm.includes('wifi') || norm.includes('wi-fi') || norm.includes('internet') || norm.includes('computo') || norm.includes('computadora') || norm.includes('audio') || norm.includes('soporte ti') || norm.includes('projector')) {
        tema = 'soporte_ti';
    } else if (norm.includes('seguro') || norm.includes('medico') || norm.includes('doctor') || norm.includes('enfermer') || norm.includes('imss') || norm.includes('salud') || norm.includes('accidente') || norm.includes('health') || norm.includes('nurse')) {
        tema = 'salud';
    } else if (norm.includes('rampa') || norm.includes('silla') || norm.includes('accesib') || norm.includes('discap') || norm.includes('elevador') || norm.includes('inclusion') || norm.includes('braille') || norm.includes('wheelchair') || norm.includes('ramp')) {
        tema = 'accesibilidad';
    } else if (norm.includes('beca') || norm.includes('colegiatura') || norm.includes('pago') || norm.includes('descuento') || norm.includes('constancia') || norm.includes('credencial') || norm.includes('servicios escolares') || norm.includes('cae') || norm.includes('scholarship')) {
        tema = 'becas';
    } else if (norm.includes('clima') || norm.includes('aire acondicionado') || norm.includes('luz') || norm.includes('fuga') || norm.includes('bano') || norm.includes('mantenimiento') || norm.includes('infraestructura') || norm.includes('maintenance')) {
        tema = 'mantenimiento';
    } else if (norm.includes('seguridad') || norm.includes('vigilancia') || norm.includes('estacionamiento') || norm.includes('robo') || norm.includes('objeto perdido') || norm.includes('extravie') || norm.includes('security') || norm.includes('parking')) {
        tema = 'seguridad';
    }

    const plantillas = {
        es: {
            becas: {
                explicacion_clara: 'En UVM Campus Mérida puedes tramitar becas académicas o socioeconómicas, prórrogas, constancias y validación de Seguro Facultativo IMSS en Servicios Escolares / CAE (Edificio B).',
                pasos: [
                    'Ten a la mano tu matrícula institucional y un resumen breve de tu trámite o solicitud.',
                    'Acude a Servicios Escolares / CAE en Edificio B o escribe desde tu correo institucional.',
                    'Solicita el calendario vigente de renovación, prórrogas o becas socioeconómicas.'
                ],
                recurso_canalizacion: 'Servicios Escolares / CAE — Edificio B (Biblioteca / CAE).'
            },
            salud: {
                explicacion_clara: 'Cuentas con Enfermería gratuita dentro de UVM Campus Mérida para primeros auxilios y valoración inicial, además de orientación para activar tu Seguro Facultativo IMSS y pase de accidente escolar.',
                pasos: [
                    'Si presentas malestar o accidente en el campus, acude o solicita apoyo inmediato a Enfermería.',
                    'Ten a la mano tu matrícula y tu Número de Seguridad Social (NSS) para gestionar el Seguro Facultativo IMSS.',
                    'Si requieres alta o actualización del Seguro Facultativo IMSS, acude a Servicios Escolares / CAE en Edificio B.'
                ],
                recurso_canalizacion: 'Enfermería del Campus y Servicios Escolares / CAE (Edificio B — Seguro Facultativo IMSS).'
            },
            accesibilidad: {
                explicacion_clara: 'Tienes derecho a transitar y estudiar sin barreras físicas ni sensoriales. Puedes reportar rampas bloqueadas o elevadores dañados y solicitar ajustes razonables en el campus.',
                pasos: [
                    'Reporta de inmediato cualquier rampa bloqueada, elevador fuera de servicio o barrera en Aegis Campus bajo Accesibilidad.',
                    'Si un vehículo bloquea una rampa, Seguridad Campus acudirá a despejarla; daños físicos los atiende Mantenimiento e Infraestructura.',
                    'Solicita ajustes razonables académicos o acompañamiento en Servicios Escolares / CAE (Edificio B).'
                ],
                recurso_canalizacion: 'Mantenimiento e Infraestructura, Seguridad Campus y CAE — Edificio B.'
            },
            derechos: {
                explicacion_clara: 'Toda la comunidad de UVM Campus Mérida tiene derecho a un entorno seguro y libre de acoso, hostigamiento o discriminación. Puedes recibir atención confidencial y reportar de forma anónima.',
                pasos: [
                    'Si te sientes en riesgo ahora mismo, resguárdate en un espacio iluminado con personal y avisa a Seguridad Campus.',
                    'Envía un reporte confidencial o anónimo en Aegis Campus eligiendo la categoría Acoso / Convivencia.',
                    'Contacta a Bienestar Estudiantil y Género para activar el protocolo de resguardo y acompañamiento psicológico.'
                ],
                recurso_canalizacion: 'Bienestar Estudiantil y Género (protocolo confidencial) y Seguridad Campus.'
            },
            soporte_ti: {
                explicacion_clara: 'Las fallas de proyectores, pantallas, audio, computadoras o red Wi-Fi en salones y laboratorios se atienden directamente por Soporte TI / Aulas.',
                pasos: [
                    'No manipules cables eléctricos internos ni abras equipos dañados.',
                    'Reporta la falla en Aegis Campus indicando edificio, número de aula y equipo afectado (categoría Infraestructura / Aula).',
                    'Para soporte presencial en laboratorios de cómputo, acude al Edificio E - Centro de Cómputo (PA).'
                ],
                recurso_canalizacion: 'Soporte TI / Aulas — Edificio E - Centro de Cómputo (PA).'
            },
            mantenimiento: {
                explicacion_clara: 'Fugas de agua, fallas eléctricas, iluminación, clima o daños físicos en edificios y áreas deportivas son atendidos por Mantenimiento e Infraestructura.',
                pasos: [
                    'Mantén distancia segura si hay cables expuestos, vidrios rotos o agua en el piso.',
                    'Registra el incidente en Aegis Campus seleccionando el edificio exacto para agilizar la atención.',
                    'Si existe riesgo inmediato para personas, notifica también a Seguridad Campus para acordonar el área.'
                ],
                recurso_canalizacion: 'Mantenimiento e Infraestructura y Seguridad Campus.'
            },
            seguridad: {
                explicacion_clara: 'Seguridad Campus brinda vigilancia continua en edificios y estacionamientos (Norte, Central y Sur-Oeste), resguardo inmediato y atención a objetos extraviados.',
                pasos: [
                    'Acércate al guardia o caseta más cercana, o resguárdate en un edificio con personal.',
                    'Envía un reporte en Aegis Campus indicando zona exacta (edificio o estacionamiento) y descripción breve.',
                    'Para objetos extraviados o incidencias de acceso, consulta directamente en caseta de Seguridad Campus o CAE (Edificio B).'
                ],
                recurso_canalizacion: 'Seguridad Campus (vigilancia y accesos) — UVM Campus Mérida.'
            },
            general: {
                explicacion_clara: 'En UVM Campus Mérida cuentas con Enfermería, Seguridad Campus, Mantenimiento e Infraestructura, Soporte TI / Aulas, Bienestar Estudiantil y Género, y Servicios Escolares / CAE en Edificio B.',
                pasos: [
                    'Para becas, constancias, ajustes de accesibilidad o Seguro Facultativo IMSS, acude a Servicios Escolares / CAE en Edificio B.',
                    'Para atención médica acude a Enfermería; para acoso o convivencia contacta a Bienestar Estudiantil y Género (también en modo anónimo).',
                    'Para fallas en aulas, barreras físicas o seguridad, envía un reporte rápido en Aegis Campus.'
                ],
                recurso_canalizacion: 'Servicios Escolares / CAE (Edificio B), Enfermería, Seguridad Campus y Bienestar Estudiantil y Género.'
            }
        },
        en: {
            becas: {
                explicacion_clara: 'At UVM Campus Mérida you can request academic or socioeconomic scholarships, payment extensions, certificates, and IMSS Student Insurance enrollment at Student Services / CAE (Building B).',
                pasos: [
                    'Keep your student ID and a brief summary of your request ready.',
                    'Visit Student Services / CAE in Building B or write from your institutional email.',
                    'Ask for the current scholarship renewal, payment extension, or financial aid schedule.'
                ],
                recurso_canalizacion: 'Servicios Escolares / CAE — Building B (Library / CAE).'
            },
            salud: {
                explicacion_clara: 'Free on-campus Nursing (Enfermería) is available for first aid and initial assessment, plus guidance to activate your IMSS Student Insurance (Seguro Facultativo) and campus accident pass.',
                pasos: [
                    'If you feel unwell or suffer an injury on campus, go to or request Campus Nursing (Enfermería) immediately.',
                    'Have your student ID and Social Security Number (NSS) ready to verify IMSS Student Insurance.',
                    'To enroll or update IMSS coverage, visit Student Services / CAE in Building B.'
                ],
                recurso_canalizacion: 'Enfermería (Campus Nursing) & Servicios Escolares / CAE (Building B — IMSS Student Insurance).'
            },
            accesibilidad: {
                explicacion_clara: 'You have the right to move and learn without physical or sensory barriers. You can report blocked ramps or broken elevators and request reasonable accommodations.',
                pasos: [
                    'Report any blocked ramp, broken elevator, or physical barrier immediately in Aegis Campus under Accessibility.',
                    'Security clears vehicles blocking ramps; Maintenance & Infrastructure handles structural repairs.',
                    'Request academic accommodations or mobility support at Student Services / CAE (Building B).'
                ],
                recurso_canalizacion: 'Mantenimiento e Infraestructura, Seguridad Campus & CAE — Building B.'
            },
            derechos: {
                explicacion_clara: 'Everyone at UVM Campus Mérida has the right to a safe campus free from harassment, gender violence, or discrimination, with confidential support and anonymous reporting.',
                pasos: [
                    'If you feel unsafe right now, move to a well-lit room with staff and alert Campus Security.',
                    'Submit a confidential or anonymous report in Aegis Campus under Harassment / Coexistence.',
                    'Contact Student Wellbeing & Gender (Bienestar Estudiantil y Género) for protective measures and counseling.'
                ],
                recurso_canalizacion: 'Bienestar Estudiantil y Género (confidential protocol) & Seguridad Campus.'
            },
            soporte_ti: {
                explicacion_clara: 'Projector, screen, audio, computer, or Wi-Fi issues in classrooms and labs are handled directly by IT / Classroom Support (Soporte TI / Aulas).',
                pasos: [
                    'Do not handle internal power cables or open damaged devices.',
                    'Submit a report in Aegis Campus specifying the building, room number, and affected equipment.',
                    'For in-person computer lab assistance, go to Building E - Computing Center (Upper Floor).'
                ],
                recurso_canalizacion: 'Soporte TI / Aulas — Building E - Centro de Cómputo (PA).'
            },
            mantenimiento: {
                explicacion_clara: 'Water leaks, power outages, lighting, AC, restroom, or facility issues across buildings and sports zones are handled by Maintenance & Infrastructure.',
                pasos: [
                    'Keep a safe distance from exposed wiring, broken glass, or standing water.',
                    'Report the exact building or zone in Aegis Campus so technicians can respond quickly.',
                    'If there is immediate danger to people, alert Campus Security to cordon off the area.'
                ],
                recurso_canalizacion: 'Mantenimiento e Infraestructura & Seguridad Campus.'
            },
            seguridad: {
                explicacion_clara: 'Campus Security provides round-the-clock monitoring across buildings and parking lots (North, Central, South-West), immediate shelter, and lost-and-found assistance.',
                pasos: [
                    'Approach the nearest security guard or shelter inside a staffed building.',
                    'Submit an alert in Aegis Campus specifying the exact building or parking lot.',
                    'For lost items or access assistance, check the Campus Security booth or CAE (Building B).'
                ],
                recurso_canalizacion: 'Seguridad Campus — UVM Campus Mérida.'
            },
            general: {
                explicacion_clara: 'UVM Campus Mérida provides Nursing (Enfermería), Campus Security, Maintenance & Infrastructure, IT / Classroom Support, Student Wellbeing & Gender, and Student Services / CAE (Building B).',
                pasos: [
                    'Visit Student Services / CAE (Building B) for scholarships, certificates, accessibility adjustments, or IMSS Student Insurance.',
                    'Visit Enfermería for medical care, or Bienestar Estudiantil y Género for confidential harassment support.',
                    'Use Aegis Campus to quickly report classroom tech issues, barriers, or urgent incidents.'
                ],
                recurso_canalizacion: 'Servicios Escolares / CAE (Building B), Enfermería, Seguridad Campus & Bienestar Estudiantil y Género.'
            }
        },
        yua: {
            becas: {
                explicacion_clara: 'Ti\' UVM Campus Mérida ku páajtal a k\'áatik beca, prórroga, ju\'uno\'ob xook yéetel Seguro Facultativo IMSS ti\' Servicios Escolares / CAE (Edificio B).',
                pasos: [
                    'Ch\'a\' a matrícula yéetel a t\'aanil ba\'ax k\'a\'abéet tech.',
                    'Xeen ti\' Servicios Escolares / CAE ti\' Edificio B wa túuxt correo institucional.',
                    'K\'áat ba\'ax k\'iinil ku je\'ebel u k\'a\'amal u ju\'unil beca wa áantaj.'
                ],
                recurso_canalizacion: 'Servicios Escolares / CAE — Edificio B (Biblioteca / CAE).'
            },
            salud: {
                explicacion_clara: 'Ichil UVM Campus Mérida yaan Enfermería xma\' bo\'olil utia\'al yáax ts\'aak yéetel áantaj utia\'al a Seguro Facultativo IMSS.',
                pasos: [
                    'Wa k\'oja\'anech wa úuch tech loob ichil najil xook, xeen tu séeba\'anil ti\' Enfermería.',
                    'Ch\'a\' a matrícula yéetel a número NSS utia\'al u ila\'al a Seguro Facultativo IMSS.',
                    'Utia\'al a ts\'áaik a k\'aaba\' ti\' Seguro Facultativo IMSS, xeen ti\' Servicios Escolares / CAE ti\' Edificio B.'
                ],
                recurso_canalizacion: 'Enfermería yéetel Servicios Escolares / CAE (Edificio B — Seguro Facultativo IMSS).'
            },
            accesibilidad: {
                explicacion_clara: 'Yaan a páajtalil a xíimbal yéetel a xook xma\' talamil. Ku páajtal a wa\'alik tu\'ux k\'ala\'an rampa wa elevador yéetel a k\'áatik áantaj.',
                pasos: [
                    'Túuxt t\'aan tu séeba\'anil ti\' Aegis Campus yéetel u jaatsil Accesibilidad.',
                    'Seguridad Campus ku lu\'usik kisbuuts\' k\'alik bej; Mantenimiento ku yutskíintik rampa yéetel elevador.',
                    'K\'áat áantajil xook ti\' Servicios Escolares / CAE (Edificio B).'
                ],
                recurso_canalizacion: 'Mantenimiento e Infraestructura, Seguridad Campus yéetel CAE — Edificio B.'
            },
            derechos: {
                explicacion_clara: 'Tuláakal máak ti\' UVM Campus Mérida yaan u páajtalil u kuxtal xma\' acoso mix p\'ekbail. Yaan áantaj ta\'aka\'an yéetel reporte anónimo.',
                pasos: [
                    'Wa yaan sajakil beora, ooken ti\' jump\'éel naj yaan u sáasil yéetel máako\'ob, t\'aan yéetel Seguridad Campus.',
                    'Túuxt reporte anónimo ti\' Aegis Campus yéetel u jaatsil Acoso / Convivencia.',
                    'T\'aan yéetel Bienestar Estudiantil y Género utia\'al kanáanil yéetel áantaj.'
                ],
                recurso_canalizacion: 'Bienestar Estudiantil y Género (kanáanil ta\'aka\'an) yéetel Seguridad Campus.'
            },
            soporte_ti: {
                explicacion_clara: 'Wa ma\' táan u meyaj proyector, pantalla, audio, computadora wa Wi-Fi ti\' najil xook, Soporte TI / Aulas ku yutskíintik.',
                pasos: [
                    'Ma\' a machik u cableil corriente mix a je\'ik nu\'ukul k\'aschaja\'an.',
                    'Túuxt reporte ti\' Aegis Campus a wa\'alik ba\'ax edificio yéetel salón.',
                    'Utia\'al áantaj ti\' cómputo, xeen ti\' Edificio E - Centro de Cómputo (PA).'
                ],
                recurso_canalizacion: 'Soporte TI / Aulas — Edificio E - Centro de Cómputo (PA).'
            },
            mantenimiento: {
                explicacion_clara: 'Mantenimiento e Infraestructura ku yutskíintik ja\' ku jóok\'ol, sáasil, clima, baños yéetel najilo\'ob k\'aschaja\'ano\'ob.',
                pasos: [
                    'Náachkunsaba wa yaan cable, vidrio ka\'acha\'an wa ja\' ti\' lu\'um.',
                    'Túuxt reporte ti\' Aegis Campus a wa\'alik tu\'ux edificio yanik.',
                    'Wa yaan sajbe\'entsil, a\'al xan ti\' Seguridad Campus.'
                ],
                recurso_canalizacion: 'Mantenimiento e Infraestructura yéetel Seguridad Campus.'
            },
            seguridad: {
                explicacion_clara: 'Seguridad Campus ku kanáantik najilo\'ob yéetel estacionamientos (Norte, Central yéetel Sur-Oeste), bey xan ba\'alo\'ob sa\'atalo\'ob.',
                pasos: [
                    'Náats\'en ti\' j-kanan najil xook wa ooken ti\' naj yaan máako\'ob.',
                    'Túuxt t\'aan ti\' Aegis Campus a wa\'alik tu\'ux edificio wa estacionamiento yanikech.',
                    'Utia\'al ba\'alo\'ob sa\'atalo\'ob, k\'áat ti\' Seguridad Campus wa CAE (Edificio B).'
                ],
                recurso_canalizacion: 'Seguridad Campus — UVM Campus Mérida.'
            },
            general: {
                explicacion_clara: 'Ti\' UVM Campus Mérida yaan Enfermería, Seguridad Campus, Mantenimiento e Infraestructura, Soporte TI / Aulas, Bienestar Estudiantil y Género, yéetel Servicios Escolares / CAE ti\' Edificio B.',
                pasos: [
                    'Utia\'al becas, ju\'uno\'ob wa Seguro Facultativo IMSS, xeen ti\' Servicios Escolares / CAE ti\' Edificio B.',
                    'Utia\'al ts\'aak xeen ti\' Enfermería; utia\'al acoso t\'aan yéetel Bienestar Estudiantil y Género (xma\' a ts\'áaik a k\'aaba\').',
                    'Utia\'al talamil ti\' aulas, rampas wa seguridad, túuxt t\'aan ti\' Aegis Campus.'
                ],
                recurso_canalizacion: 'Servicios Escolares / CAE (Edificio B), Enfermería, Seguridad Campus yéetel Bienestar Estudiantil y Género.'
            }
        }
    };

    const bloque = (plantillas[idioma] || plantillas.es)[tema] || plantillas.es.general;
    return OrientacionUsuarioSchema.parse(bloque);
}

const SYSTEM_INSTRUCTION_ORIENTACION = [
    'Eres un guía empático de orientación institucional, derechos universitarios, salud básica y servicios en UVM Campus Mérida (ODS 10 - Puentes de oportunidad).',
    'Áreas y protocolos oficiales de UVM Campus Mérida que debes canalizar con precisión:',
    '- Enfermería: atención médica primaria gratuita en campus, pase por accidente escolar y orientación inicial para Seguro Facultativo IMSS.',
    '- Seguridad Campus: vigilancia en edificios y estacionamientos (Norte, Central, Sur-Oeste), resguardo inmediato, despeje vehicular de rampas y objetos extraviados.',
    '- Mantenimiento e Infraestructura: rampas, elevadores, iluminación, baños, clima, fugas y daños físicos en edificios (B, D, E, H, I y Zonas 1-3).',
    '- Soporte TI / Aulas: proyectores, audio/video, computadoras y red Wi-Fi en aulas y Edificio E - Centro de Cómputo (PA).',
    '- Bienestar Estudiantil y Género: protocolo confidencial contra acoso, hostigamiento, discriminación y violencia de género; acompañamiento psicológico y opción de reporte anónimo.',
    '- Servicios Escolares / CAE en Edificio B: becas académicas y socioeconómicas, prórrogas, constancias, alta/validación de Seguro Facultativo IMSS (con matrícula y NSS) y ajustes razonables de accesibilidad.',
    'Reglas estrictas:',
    '1. Responde siempre en el idioma indicado ("es"=español claro, "en"=inglés, "yua"=maya yucateco respetuoso y comprensible).',
    '2. Adapta la redacción al nivel indicado: "sencillo" (lenguaje cotidiano, sin tecnicismos) o "paso_a_paso" (acciones secuenciales muy claras).',
    '3. Nunca des diagnósticos médicos definitivos ni recetes medicamentos; orienta a Enfermería o instancias oficiales del campus.',
    '4. Nunca solicites ni repitas datos personales sensibles como teléfonos, correos, matrículas o contraseñas.',
    '5. Devuelve estrictamente JSON con explicacion_clara, pasos (2 a 5 elementos) y recurso_canalizacion.'
].join('\n');

/**
 * Orienta al usuario en lenguaje claro sobre derechos, salud, áreas y trámites de UVM Campus Mérida.
 * @returns {Promise<{ explicacion_clara: string, pasos: string[], recurso_canalizacion: string, fuente: 'ia' | 'local' }>}
 */
async function orientarUsuario(pregunta, perfil = {}) {
    const { textoSanitizado } = sanitizarDatosPersonales(pregunta || '');
    const preguntaLimpia = textoSanitizado.slice(0, 500);
    const idioma = ['es', 'en', 'yua'].includes(String(perfil?.idioma || '').toLowerCase().trim())
        ? String(perfil.idioma).toLowerCase().trim()
        : 'es';
    const nivel = ['sencillo', 'paso_a_paso'].includes(String(perfil?.nivel || '').toLowerCase().trim())
        ? String(perfil.nivel).toLowerCase().trim()
        : 'sencillo';

    if (!preguntaLimpia) {
        const base = generarOrientacionFallback('', { idioma, nivel });
        return { ...base, fuente: 'local' };
    }

    const client = obtenerClienteGemini();
    if (!client) {
        const base = generarOrientacionFallback(preguntaLimpia, { idioma, nivel });
        return { ...base, fuente: 'local' };
    }

    const prompt = [
        `Idioma requerido: ${idioma} | Nivel requerido: ${nivel}`,
        `Consulta del usuario (anonimizada): ${preguntaLimpia}`
    ].join('\n');

    const resultado = await ejecutarConFailover(client, {
        contents: prompt,
        config: {
            systemInstruction: SYSTEM_INSTRUCTION_ORIENTACION,
            responseMimeType: 'application/json',
            responseSchema: ORIENTACION_RESPONSE_SCHEMA,
            temperature: 0.25
        },
        schema: OrientacionUsuarioSchema,
        totalTimeoutMs: ORIENTACION_TIMEOUT_MS,
        contexto: 'orientación usuario'
    });

    if (resultado) {
        return {
            ...resultado.data,
            fuente: 'ia'
        };
    }

    console.warn('[Gemini IA] Todos los modelos fallaron o excedieron el timeout en orientación usuario. Aplicando fallback local.');
    const fallback = generarOrientacionFallback(preguntaLimpia, { idioma, nivel });
    return {
        ...fallback,
        fuente: 'local'
    };
}

// =========================================================================
// 8. AUTOCOMPLETADO INTELIGENTE DE INCIDENTES (TEXTO + FOTO + ROL + PRIVACIDAD)
// =========================================================================

const KEYWORDS_ACOSO_CONVIVENCIA = [
    'acoso', 'acosando', 'acosador', 'hostigamiento', 'hostigando',
    'violencia de genero', 'violencia sexual', 'agresion sexual', 'abuso sexual',
    'tocamiento', 'tocamientos', 'me persigue', 'me sigue', 'persiguiendo',
    'intimidacion', 'intimidando', 'discriminacion', 'bullying', 'ciberacoso',
    'amenaza sexual', 'violencia verbal', 'insultos graves',
    'harassment', 'harassing', 'stalking', 'following me', 'gender violence',
    'sexual assault', 'discrimination', 'p\'ekbail'
];

const KEYWORDS_SOPORTE_AULA = [
    'proyector', 'canon', 'hdmi', 'vga', 'pantalla', 'pizarron interactivo',
    'pizarron digital', 'equipo audiovisual', 'audiovisual', 'bocina', 'bocinas',
    'microfono', 'sonido del aula', 'sin audio', 'computadora', 'monitor',
    'wifi', 'wi-fi', 'internet', 'sin red', 'cable de red', 'red del aula',
    'no da senal', 'sin senal', 'projector', 'classroom screen', 'microphone',
    'speaker', 'no wifi', 'network down', 'computer not working'
];

const KEYWORDS_ACCESIBILIDAD_AUTO = [
    ...KEYWORDS_ACCESIBILIDAD,
    'barrera', 'barrera fisica', 'ramp', 'wheelchair', 'elevator', 'lift',
    'accessible', 'accessibility', 'crutches', 'mobility', 'blocked ramp',
    'k\'ala\'an bej', 'talamil xiimbal'
];

const KEYWORDS_MEDICA_AUTO = [
    ...KEYWORDS_MEDICA_CRITICA,
    'mareo', 'fractura', 'se fracturo', 'herida', 'herido', 'sangrando', 'sangra', 'sangrado',
    'esguince', 'torcedura', 'lesion', 'se lastimo', 'lastimado', 'lastimada',
    'golpe de calor', 'deshidratacion', 'vomito', 'caida fuerte', 'dolor fuerte',
    'sufrio una caida', 'tuvo una caida',
    'persona caida', 'alumno caido', 'estudiante caido', 'se desmayo', 'desmayado', 'desmayada',
    'se desplomo', 'se tropezo', 'tropezo', 'se golpeo', 'golpe en la cabeza',
    'quemadura', 'se quemo', 'atragantamiento', 'no reacciona', 'persona tirada',
    'enfermeria', 'fainted', 'unconscious', 'bleeding', 'seizure', 'injury',
    'fracture', 'chest pain', 'medical emergency', 'someone fell', 'person fell',
    'fell down', 'passed out', 'k\'oja\'an', 'ki\'ik\'', 'luub'
];

const ES_CAIDA_NO_MEDICA_REGEX = /\b(?:internet|wifi|wi-fi|red|sistema|conexion|servidor|pagina|plataforma|luz|senal|proyector|pantalla|cable|cables|techo|plafon|muro|pared|arbol|rama|puerta|lampara)\b/;
const ES_CAIDA_PERSONA_REGEX = /\b(?:persona|alumno|alumna|estudiante|companero|companera|docente|profesor|profesora|maestro|maestra|alguien|senor|senora|joven|chico|chica|visitante|me cai|nos caimos|person fell|someone fell|passed out)\b/;

const KEYWORDS_SEGURIDAD_AUTO = [
    'robo', 'asalto', 'intruso', 'arma', 'pelea', 'rina', 'amenaza',
    'sospechoso', 'cristalazo', 'vandalismo', 'vehiculo sospechoso', 'agresion',
    'theft', 'robbery', 'intruder', 'weapon', 'fight', 'suspicious', 'threat', 'ookol'
];

const KEYWORDS_INFRA_GENERAL = [
    ...KEYWORDS_INFRAESTRUCTURA,
    'aire acondicionado', 'clima', 'lampara', 'foco', 'cortocircuito',
    'fuego', 'incendio', 'humo', 'fuga de gas', 'puerta rota', 'silla rota',
    'mesa rota', 'water leak', 'power outage', 'fire', 'smoke', 'gas leak'
];

function detectarZonaUvm(textoNorm = '') {
    if (!textoNorm) return 'Por confirmar';

    // Edificio E - Centro de Cómputo (PA) antes de Edificio E general
    if (
        textoNorm.includes('centro de computo') ||
        textoNorm.includes('lab de computo') ||
        textoNorm.includes('laboratorio de computo') ||
        textoNorm.includes('computing center') ||
        textoNorm.includes('computer lab') ||
        textoNorm.includes('computo') ||
        (/\b(?:edif(?:icio)?\.?|building|bloque)\s+e\b/.test(textoNorm) && (
            textoNorm.includes('planta alta') ||
            /\bpa\b/.test(textoNorm) ||
            textoNorm.includes('segundo piso') ||
            textoNorm.includes('2do piso') ||
            textoNorm.includes('upper floor') ||
            textoNorm.includes('second floor')
        ))
    ) {
        return 'Edificio E - Centro de Cómputo (PA)';
    }

    // Edificio E - Fisioterapia (PB)
    if (
        textoNorm.includes('fisioterapia') ||
        textoNorm.includes('physiotherapy') ||
        textoNorm.includes('fisio') ||
        /\b(?:edif(?:icio)?\.?|building|bloque)\s+e\b/.test(textoNorm)
    ) {
        return 'Edificio E - Fisioterapia (PB)';
    }

    if (
        textoNorm.includes('gastronomia') ||
        textoNorm.includes('gastronomy') ||
        textoNorm.includes('cocina') ||
        /\b(?:edif(?:icio)?\.?|building|bloque)\s+d\b/.test(textoNorm)
    ) {
        return 'Edificio D - Lab. Gastronomía';
    }

    if (
        textoNorm.includes('biblioteca') ||
        textoNorm.includes('library') ||
        /\bcae\b/.test(textoNorm) ||
        textoNorm.includes('centro de atencion estudiantil') ||
        textoNorm.includes('servicios escolares') ||
        /\b(?:edif(?:icio)?\.?|building|bloque)\s+b\b/.test(textoNorm)
    ) {
        return 'Edificio B - Biblioteca / CAE';
    }

    if (
        textoNorm.includes('taller de diseno') ||
        textoNorm.includes('design workshop') ||
        textoNorm.includes('diseno') ||
        /\b(?:edif(?:icio)?\.?|building|bloque)\s+i\b/.test(textoNorm)
    ) {
        return 'Edificio I - Taller de Diseño';
    }

    if (
        textoNorm.includes('cubiculos') ||
        textoNorm.includes('cubiculo') ||
        /\b(?:edif(?:icio)?\.?|building|bloque)\s+h\b/.test(textoNorm) ||
        /\b(?:salon|aula|room)\s+h\b/.test(textoNorm)
    ) {
        return 'Edificio H - Aulas y Cubículos';
    }

    if (textoNorm.includes('alberca') || textoNorm.includes('piscina') || textoNorm.includes('natacion') || textoNorm.includes('swimming pool') || /\bpool\b/.test(textoNorm)) {
        return 'Zona 1 - Alberca (PB)';
    }

    if (textoNorm.includes('gimnasio') || /\bgym\b/.test(textoNorm) || /\b(?:zona|zone)\s+1\b/.test(textoNorm)) {
        return 'Zona 1 - Gimnasio (PA)';
    }

    if (textoNorm.includes('campo deportivo') || textoNorm.includes('campo de futbol') || textoNorm.includes('sports field') || /\b(?:zona|zone)\s+2\b/.test(textoNorm)) {
        return 'Zona 2 - Campo Deportivo';
    }

    if (textoNorm.includes('usos multiples') || textoNorm.includes('cancha') || textoNorm.includes('court') || /\b(?:zona|zone)\s+3\b/.test(textoNorm)) {
        return 'Zona 3 - Cancha de Usos Múltiples';
    }

    if (
        textoNorm.includes('estacionamiento norte') ||
        textoNorm.includes('estacionamiento circulo') ||
        textoNorm.includes('north parking') ||
        ((textoNorm.includes('estacionamiento') || textoNorm.includes('parking')) && (textoNorm.includes('norte') || textoNorm.includes('north') || textoNorm.includes('circulo') || textoNorm.includes('campo')))
    ) {
        return 'Estacionamiento Norte (Círculo - Campo)';
    }

    if (
        textoNorm.includes('estacionamiento central') ||
        textoNorm.includes('estacionamiento triangulo') ||
        textoNorm.includes('central parking') ||
        ((textoNorm.includes('estacionamiento') || textoNorm.includes('parking')) && (textoNorm.includes('central') || textoNorm.includes('triangulo')))
    ) {
        return 'Estacionamiento Central (Triángulo - Edificios)';
    }

    if (
        textoNorm.includes('estacionamiento sur') ||
        textoNorm.includes('estacionamiento suroeste') ||
        textoNorm.includes('estacionamiento sur-oeste') ||
        textoNorm.includes('estacionamiento cuadrado') ||
        textoNorm.includes('south parking') ||
        ((textoNorm.includes('estacionamiento') || textoNorm.includes('parking')) && (textoNorm.includes('sur') || textoNorm.includes('south') || textoNorm.includes('cuadrado') || textoNorm.includes('diseno')))
    ) {
        return 'Estacionamiento Sur-Oeste (Cuadrado - Diseño)';
    }

    return 'Por confirmar';
}

function esCasoAcoso(textoNorm = '') {
    return contieneAlguna(textoNorm, KEYWORDS_ACOSO_CONVIVENCIA);
}

function esCasoAccesibilidad(textoNorm = '') {
    return contieneAlguna(textoNorm, KEYWORDS_ACCESIBILIDAD_AUTO);
}

function esCasoSoporteAula(textoNorm = '') {
    return contieneAlguna(textoNorm, KEYWORDS_SOPORTE_AULA) ||
        /\bpc\b/.test(textoNorm);
}

function esCasoMedico(textoNorm = '') {
    if (contieneAlguna(textoNorm, KEYWORDS_MEDICA_AUTO)) {
        return true;
    }
    const tieneMencionCaida = /\b(?:se cayo|me cai|nos caimos|cayo|caida|fell)\b/.test(textoNorm);
    if (tieneMencionCaida) {
        if (!ES_CAIDA_NO_MEDICA_REGEX.test(textoNorm)) {
            return true;
        }
        if (ES_CAIDA_PERSONA_REGEX.test(textoNorm) && !/\b(?:internet|wifi|wi-fi|red|sistema|conexion|servidor|senal)\b/.test(textoNorm)) {
            return true;
        }
    }
    return false;
}

function esCasoMedicoCritico(textoNorm = '') {
    return contieneAlguna(textoNorm, KEYWORDS_MEDICA_CRITICA) ||
        textoNorm.includes('unconscious') ||
        textoNorm.includes('chest pain') ||
        textoNorm.includes('seizure') ||
        textoNorm.includes('not breathing');
}

function obtenerTextosLocalizadosAutocompletar(idioma = 'es') {
    const dic = {
        es: {
            anonForcedJustif: 'Se activó el modo anónimo automáticamente para proteger tu identidad, confidencialidad y seguridad ante una situación sensible.',
            anonForcedInstr: 'Resguárdate de inmediato en un espacio iluminado con personal del campus. Tu reporte se canaliza de forma confidencial a Bienestar Estudiantil y Género; si existe riesgo inmediato, avisa también a Seguridad Campus.',
            followUpDocenteJustif: 'Se recomienda seguimiento para coordinar la revisión directa del equipo en el aula con el docente.',
            followUpGeneralJustif: 'Se recomienda seguimiento para informarte cuando el área responsable atienda el reporte.',
            anonOptionalJustif: 'Se recomienda reporte anónimo para cuidar tu privacidad mientras se atiende la situación.',
            altFallback: (zona) => `Fotografía adjunta por la persona reportante como evidencia del incidente en ${zona}; requiere revisión visual del equipo de atención.`,
            missingZone: 'Confirmar edificio o zona exacta',
            missingDesc: 'Agregar breve descripción',
            missingRoom: 'Confirmar aula o laboratorio',
            titles: {
                accesibilidad: 'Barrera de accesibilidad en campus',
                infraestructura_aula: 'Falla de equipo o infraestructura en aula',
                emergencia_medica: 'Atención médica requerida en campus',
                seguridad: 'Incidente de seguridad en campus',
                acoso_convivencia: 'Reporte confidencial de acoso o convivencia',
                otro: 'Incidente general en campus'
            },
            instr: {
                accesibilidad: (zona) => `Permanece en un punto seguro y visible en ${zona}. Evita forzar escaleras o desniveles; personal del campus acudirá a despejar el acceso y habilitar una ruta accesible segura.`,
                infraestructura_aula: (zona) => `No manipules cables eléctricos ni abras el equipo en ${zona}. Verifica solo que el interruptor externo esté libre de riesgo y espera a Soporte TI / Aulas o Mantenimiento.`,
                emergencia_medica: (zona) => `Mantén la calma en ${zona}. No muevas bruscamente a la persona afectada salvo peligro inmediato, despeja el espacio para ventilación y espera la llegada de Enfermería.`,
                seguridad: (zona) => `Resguárdate en el aula u oficina iluminada más cercana con personal en ${zona}. Evita confrontaciones directas y espera indicaciones de Seguridad Campus.`,
                acoso_convivencia: (zona) => `Resguárdate de inmediato en un lugar seguro e iluminado con personal en ${zona}. Tu reporte se canaliza en modo anónimo a Bienestar Estudiantil y Género.`,
                otro: (zona) => `Mantente en una zona segura en ${zona} y comparte cualquier detalle adicional útil con el personal de atención del campus.`
            },
            descFallback: (zona) => `Reporte registrado en ${zona} con evidencia adjunta para valoración del área responsable.`
        },
        en: {
            anonForcedJustif: 'Anonymous mode was enabled automatically to protect your identity, confidentiality, and safety in a sensitive situation.',
            anonForcedInstr: 'Move immediately to a well-lit room with campus staff. Your report is routed confidentially to Bienestar Estudiantil y Género; if there is immediate danger, alert Seguridad Campus as well.',
            followUpDocenteJustif: 'Follow-up mode is recommended so IT / Classroom Support can coordinate directly with the instructor in the room.',
            followUpGeneralJustif: 'Follow-up mode is recommended so the responsible campus area can notify you once resolved.',
            anonOptionalJustif: 'Anonymous reporting is recommended to protect your privacy while the issue is addressed.',
            altFallback: (zona) => `Photo attached by the reporter as visual evidence of the incident at ${zona}; awaiting visual review by campus staff.`,
            missingZone: 'Confirm exact building or zone',
            missingDesc: 'Add brief description',
            missingRoom: 'Confirm room or lab number',
            titles: {
                accesibilidad: 'Campus accessibility barrier reported',
                infraestructura_aula: 'Classroom equipment or facility issue',
                emergencia_medica: 'Medical assistance needed on campus',
                seguridad: 'Campus security incident reported',
                acoso_convivencia: 'Confidential harassment or coexistence report',
                otro: 'General campus incident report'
            },
            instr: {
                accesibilidad: (zona) => `Stay in a safe, visible spot at ${zona}. Do not force stairs or uneven steps; campus staff will arrive to clear the barrier and guide you along an accessible route.`,
                infraestructura_aula: (zona) => `Do not touch internal electrical wiring or open damaged equipment at ${zona}. Keep the area clear and wait for Soporte TI / Aulas or Maintenance.`,
                emergencia_medica: (zona) => `Stay calm at ${zona}. Do not move the affected person abruptly unless there is immediate danger, keep air space clear, and wait for Campus Nursing (Enfermería).`,
                seguridad: (zona) => `Shelter in the nearest well-lit classroom or staffed office near ${zona}. Avoid direct confrontation and wait for Seguridad Campus.`,
                acoso_convivencia: (zona) => `Move immediately to a safe, well-lit area with staff near ${zona}. Your report is routed anonymously to Bienestar Estudiantil y Género.`,
                otro: (zona) => `Remain in a safe spot at ${zona} and share any extra details needed by campus staff.`
            },
            descFallback: (zona) => `Incident submitted at ${zona} with attached visual evidence for review by the assigned campus team.`
        },
        yua: {
            anonForcedJustif: 'Ts\'a\'ab modo anónimo tu juunal utia\'al u kanáantik a k\'aaba\' yéetel a toj óolal ti\' jump\'éel talamil nojoch.',
            anonForcedInstr: 'Ooken tu séeba\'anil ti\' jump\'éel naj yaan u sáasil yéetel máako\'ob. A reporte ku bin ta\'aka\'an ti\' Bienestar Estudiantil y Género; wa yaan sajbe\'entsil beora, t\'aan xan yéetel Seguridad Campus.',
            followUpDocenteJustif: 'Ma\'alob seguimiento utia\'al ka u kaxto\'ob le j-ka\'ansaj tu najil xook yéetel u yutskíinto\'ob le nu\'ukulo\'.',
            followUpGeneralJustif: 'Ma\'alob seguimiento utia\'al u ts\'a\'abal a wojéelt ken ts\'o\'okok u yutskíinta\'al.',
            anonOptionalJustif: 'Ma\'alob reporte anónimo utia\'al u kanáanta\'al a k\'aaba\' le táan u yutskíinta\'al.',
            altFallback: (zona) => `Oochel túuxta\'an utia\'al u ye\'esik ba\'ax úuch ti\' ${zona}; yaan u yila\'al tumen u máakilo\'ob najil xook.`,
            missingZone: 'A\'al ba\'ax edificio wa kúuchil',
            missingDesc: 'Ts\'íibt junp\'íit ba\'ax úuch',
            missingRoom: 'A\'al ba\'ax salón wa lab',
            titles: {
                accesibilidad: 'Talamil accesibilidad ichil najil xook',
                infraestructura_aula: 'Nu\'ukul wa najil xook k\'aschaja\'an',
                emergencia_medica: 'K\'a\'abéet áantajil ts\'aak ichil najil xook',
                seguridad: 'Talamil seguridad ichil najil xook',
                acoso_convivencia: 'Reporte ta\'aka\'an ti\' acoso wa convivencia',
                otro: 'Reporte ti\' najil xook'
            },
            instr: {
                accesibilidad: (zona) => `P'áaten ti' kúuchil ma'alob yéetel chíika'an ti' ${zona}. Ma' a náakal ti' escalera wa talamil; u máakilo'ob najil xook ku taalo'ob áantaj.`,
                infraestructura_aula: (zona) => `Ma' a machik cableil corriente ti' ${zona}. Pa'at u k'uchul Soporte TI / Aulas wa Mantenimiento utia'al u yutskíintik.`,
                emergencia_medica: (zona) => `Ma' a sajaktal ti' ${zona}. Ma' a péeksik le máax k'oja'an wa ma' táan u sajbe'entsilo'; pa'at u k'uchul Enfermería.`,
                seguridad: (zona) => `Ooken ti' jump'éel najil xook yaan u sáasil yéetel máako'ob ti' ${zona}. Ma' a ba'ate'el; pa'at Seguridad Campus.`,
                acoso_convivencia: (zona) => `Ooken tu séeba'anil ti' kúuchil ma'alob yéetel máako'ob ti' ${zona}. A reporte ku bin xma' a k'aaba' ti' Bienestar Estudiantil y Género.`,
                otro: (zona) => `P'áaten ti' jump'éel kúuchil ma'alob ti' ${zona} yéetel ts'aa uláak' t'aan wa k'a'abéet.`
            },
            descFallback: (zona) => `Reporte ts'a'aban ti' ${zona} yéetel oochel utia'al u yila'al tumen u máakilo'ob áantaj.`
        }
    };
    return dic[idioma] || dic.es;
}

function generarAutocompletadoFallback({ textoSanitizado = '', idioma = 'es', rol = 'estudiante', tieneImagen = false } = {}) {
    const loc = obtenerTextosLocalizadosAutocompletar(idioma);
    const norm = normalizarTexto(textoSanitizado);
    const zonaDetectada = detectarZonaUvm(norm);

    let categoria = 'otro';
    let nivelUrgencia = 2;
    let esBarrera = false;
    let areaResponsable = 'Seguridad Campus';
    let modalidad = 'con_seguimiento';
    let justificacion = loc.followUpGeneralJustif;

    if (esCasoAcoso(norm)) {
        categoria = 'acoso_convivencia';
        nivelUrgencia = 4;
        areaResponsable = 'Bienestar Estudiantil y Género';
        modalidad = 'anonimo';
        justificacion = loc.anonForcedJustif;
    } else if (esCasoMedico(norm)) {
        categoria = 'emergencia_medica';
        nivelUrgencia = esCasoMedicoCritico(norm) ? 5 : 4;
        esBarrera = esCasoAccesibilidad(norm);
        areaResponsable = 'Enfermería';
        modalidad = 'con_seguimiento';
    } else if (esCasoAccesibilidad(norm)) {
        categoria = 'accesibilidad';
        nivelUrgencia = (norm.includes('silla de ruedas') || norm.includes('wheelchair') || norm.includes('bloquead') || norm.includes('elevador') || norm.includes('elevator')) ? 4 : 3;
        esBarrera = true;
        areaResponsable = 'Mantenimiento e Infraestructura';
        modalidad = 'con_seguimiento';
    } else if (esCasoSoporteAula(norm)) {
        categoria = 'infraestructura_aula';
        nivelUrgencia = 2;
        areaResponsable = 'Soporte TI / Aulas';
        modalidad = 'con_seguimiento';
        if (rol === 'docente') {
            justificacion = loc.followUpDocenteJustif;
        }
    } else if (esCasoSeguridad(norm)) {
        categoria = 'seguridad';
        nivelUrgencia = (norm.includes('arma') || norm.includes('weapon') || norm.includes('asalto') || norm.includes('pelea') || norm.includes('intruso')) ? 5 : 4;
        areaResponsable = 'Seguridad Campus';
        modalidad = 'anonimo';
        justificacion = loc.anonOptionalJustif;
    } else if (contieneAlguna(norm, KEYWORDS_INFRA_GENERAL)) {
        categoria = 'infraestructura_aula';
        nivelUrgencia = contieneAlguna(norm, KEYWORDS_EVACUACION_INFRA) ? 5 : 3;
        areaResponsable = 'Mantenimiento e Infraestructura';
        modalidad = 'con_seguimiento';
    }

    const zonaTexto = zonaDetectada === 'Por confirmar'
        ? (idioma === 'en' ? 'the campus' : (idioma === 'yua' ? 'najil xook' : 'el campus'))
        : zonaDetectada;

    const descripcionLimpia = textoSanitizado
        ? truncar(textoSanitizado, 600)
        : loc.descFallback(zonaTexto);

    const camposFaltantes = [];
    if (zonaDetectada === 'Por confirmar') {
        camposFaltantes.push(loc.missingZone);
    }
    if (!textoSanitizado) {
        camposFaltantes.push(loc.missingDesc);
    }
    if (categoria === 'infraestructura_aula' && !/\b(?:salon|aula|lab|laboratorio|room)\s*[a-z0-9-]*\d/i.test(norm)) {
        camposFaltantes.push(loc.missingRoom);
    }

    let instruccionesInmediatas = (loc.instr[categoria] || loc.instr.otro)(zonaTexto);
    if (categoria === 'infraestructura_aula' && contieneAlguna(norm, KEYWORDS_EVACUACION_INFRA)) {
        instruccionesInmediatas = idioma === 'en'
            ? `Move at least 15 meters away from the hazard at ${zonaTexto}. Exit via marked routes without using elevators.`
            : (idioma === 'yua'
                ? `Náachkunsaba 15 metros ti' le kúuchil sajbe'entsil ti' ${zonaTexto}. Xíimbalnen ti' bejo'ob chíika'ano'ob.`
                : `Aléjate al menos 15 metros de la zona afectada en ${zonaTexto}. Evacua por salidas señalizadas sin usar elevadores.`);
    }

    return {
        titulo: truncar(loc.titles[categoria] || loc.titles.otro, 120),
        categoria,
        edificio_zona: zonaDetectada,
        nivel_urgencia: nivelUrgencia,
        es_barrera_accesibilidad: esBarrera,
        area_responsable: areaResponsable,
        modalidad_recomendada: modalidad,
        justificacion_modalidad: truncar(justificacion, 260),
        descripcion_limpia: truncar(descripcionLimpia, 600),
        alt_text_imagen: tieneImagen ? truncar(loc.altFallback(zonaTexto), 300) : '',
        instrucciones_inmediatas: limitarInstrucciones(instruccionesInmediatas, 260),
        campos_faltantes: camposFaltantes.map((c) => truncar(c, 50)).slice(0, 2)
    };
}

function esCasoSeguridad(textoNorm = '') {
    return contieneAlguna(textoNorm, KEYWORDS_SEGURIDAD_AUTO);
}

/**
 * Post-procesamiento determinista obligatorio del lado servidor.
 * Garantiza reglas de privacidad (Zero-PII), anonimato forzado en acoso/género,
 * emergencias médicas (caídas/lesiones/desmayos en aulas o laboratorios),
 * canalización correcta de Soporte TI / Aulas y barreras de accesibilidad en Edificio E.
 */
function aplicarReglasNegocioAutocompletar(base, {
    textoSanitizado = '',
    piiSanitizadaEntrada = false,
    idioma = 'es',
    rol = 'estudiante',
    tieneImagen = false,
    fuente = 'local'
}) {
    const loc = obtenerTextosLocalizadosAutocompletar(idioma);
    const textoNorm = normalizarTexto(textoSanitizado);
    const zonaHeuristica = detectarZonaUvm(textoNorm);

    // 1. Sanitización de salida para garantizar Zero-PII en cualquier campo textual
    const titSan = sanitizarDatosPersonales(base.titulo || '');
    const descSan = sanitizarDatosPersonales(base.descripcion_limpia || '');
    const justSan = sanitizarDatosPersonales(base.justificacion_modalidad || '');
    const instrSan = sanitizarDatosPersonales(base.instrucciones_inmediatas || '');
    const altSan = sanitizarDatosPersonales(base.alt_text_imagen || '');

    let piiSanitizada = Boolean(
        piiSanitizadaEntrada ||
        titSan.piiSanitizada ||
        descSan.piiSanitizada ||
        justSan.piiSanitizada ||
        instrSan.piiSanitizada ||
        altSan.piiSanitizada
    );

    const camposFaltantesLimpios = (Array.isArray(base.campos_faltantes) ? base.campos_faltantes : [])
        .map((c) => {
            const s = sanitizarDatosPersonales(String(c || ''));
            if (s.piiSanitizada) piiSanitizada = true;
            return truncar(s.textoSanitizado, 50);
        })
        .filter((c) => c.length >= 2)
        .slice(0, 2);

    const categoriaBase = CATEGORIAS_AUTOCOMPLETE.includes(base.categoria) ? base.categoria : 'otro';
    let categoria = categoriaBase;
    let edificioZona = ZONAS_UVM_MERIDA.includes(base.edificio_zona) ? base.edificio_zona : 'Por confirmar';
    let nivelUrgencia = Math.min(5, Math.max(1, Math.round(Number(base.nivel_urgencia) || 2)));
    let esBarrera = Boolean(base.es_barrera_accesibilidad);
    let areaResponsable = AREAS_UVM_MERIDA.includes(base.area_responsable) ? base.area_responsable : 'Seguridad Campus';
    let modalidad = MODALIDADES_REPORTE.includes(base.modalidad_recomendada) ? base.modalidad_recomendada : 'con_seguimiento';
    let justificacion = justSan.textoSanitizado || loc.followUpGeneralJustif;
    let titulo = titSan.textoSanitizado || loc.titles[categoria] || loc.titles.otro;

    // 2. Refuerzo de zona exacta UVM Mérida si la heurística detectó zona explícita
    if (edificioZona === 'Por confirmar' && zonaHeuristica !== 'Por confirmar') {
        edificioZona = zonaHeuristica;
    }

    const zonaTexto = edificioZona === 'Por confirmar'
        ? (idioma === 'en' ? 'the campus' : (idioma === 'yua' ? 'najil xook' : 'el campus'))
        : edificioZona;

    let instrucciones = instrSan.textoSanitizado || loc.instr.otro(zonaTexto);
    let descripcionLimpia = descSan.textoSanitizado || (textoSanitizado || loc.descFallback(zonaTexto));
    let altText = tieneImagen ? (altSan.textoSanitizado || loc.altFallback(zonaTexto)) : '';
    let anonimatoForzado = false;

    // 3. Reglas de negocio deterministas (acoso -> médica -> accesibilidad -> soporte aula)
    if (categoria === 'acoso_convivencia' || esCasoAcoso(textoNorm)) {
        categoria = 'acoso_convivencia';
        modalidad = 'anonimo';
        areaResponsable = 'Bienestar Estudiantil y Género';
        anonimatoForzado = true;
        nivelUrgencia = Math.max(nivelUrgencia, 4);
        if (!justificacion || (!justificacion.toLowerCase().includes('anón') && !justificacion.toLowerCase().includes('anon'))) {
            justificacion = loc.anonForcedJustif;
        }
        if (!instrucciones || instrucciones.length < 15 || categoriaBase !== 'acoso_convivencia') {
            instrucciones = loc.instr.acoso_convivencia(zonaTexto);
        }
    } else if (categoria === 'emergencia_medica' || esCasoMedico(textoNorm)) {
        categoria = 'emergencia_medica';
        areaResponsable = 'Enfermería';
        esBarrera = esBarrera || esCasoAccesibilidad(textoNorm);
        nivelUrgencia = Math.max(nivelUrgencia, esCasoMedicoCritico(textoNorm) ? 5 : 4);
        if (categoriaBase !== 'emergencia_medica') {
            titulo = loc.titles.emergencia_medica;
            instrucciones = loc.instr.emergencia_medica(zonaTexto);
        }
    } else if (esCasoAccesibilidad(textoNorm) || categoria === 'accesibilidad') {
        esBarrera = true;
        categoria = 'accesibilidad';
        if (
            (zonaHeuristica === 'Edificio E - Fisioterapia (PB)' || zonaHeuristica === 'Edificio E - Centro de Cómputo (PA)') &&
            edificioZona !== zonaHeuristica
        ) {
            edificioZona = zonaHeuristica;
        }
        if (areaResponsable !== 'Mantenimiento e Infraestructura' && areaResponsable !== 'Seguridad Campus') {
            areaResponsable = 'Mantenimiento e Infraestructura';
        }
        nivelUrgencia = Math.max(nivelUrgencia, 3);
        if (!instrucciones || instrucciones.length < 15 || categoriaBase !== 'accesibilidad') {
            instrucciones = loc.instr.accesibilidad(zonaTexto);
        }
    } else if (esCasoSoporteAula(textoNorm)) {
        categoria = 'infraestructura_aula';
        areaResponsable = 'Soporte TI / Aulas';
        if (rol === 'docente') {
            modalidad = 'con_seguimiento';
            if (!justificacion || justificacion.length < 10) {
                justificacion = loc.followUpDocenteJustif;
            }
        }
        if (categoriaBase !== 'infraestructura_aula') {
            instrucciones = loc.instr.infraestructura_aula(zonaTexto);
        }
    }

    // Bloquear instrucciones contradictorias de evacuación salvo incendio/fuego/humo/fuga/daño estructural
    const mencionaEvacuacion = /(?:15\s*m(?:etros?|eters?)?|evacu(?:a|e|ar|ate)|naachkunsaba)/i.test(instrucciones);
    const esEmergenciaEvacuable = categoria === 'infraestructura_aula' && contieneAlguna(textoNorm, KEYWORDS_EVACUACION_INFRA);
    if (mencionaEvacuacion && !esEmergenciaEvacuable) {
        instrucciones = (loc.instr[categoria] || loc.instr.otro)(zonaTexto);
    }

    if (edificioZona === 'Por confirmar' && camposFaltantesLimpios.length === 0) {
        camposFaltantesLimpios.push(truncar(loc.missingZone, 50));
    }

    return AutocompletarIncidenteSchema.parse({
        titulo: truncar(titulo, 120),
        categoria,
        edificio_zona: edificioZona,
        nivel_urgencia: nivelUrgencia,
        es_barrera_accesibilidad: esBarrera,
        area_responsable: areaResponsable,
        modalidad_recomendada: modalidad,
        justificacion_modalidad: truncar(justificacion, 260),
        descripcion_limpia: truncar(descripcionLimpia, 600),
        alt_text_imagen: truncar(altText, 300),
        instrucciones_inmediatas: limitarInstrucciones(instrucciones, 260),
        campos_faltantes: camposFaltantesLimpios.slice(0, 2),
        pii_sanitizada: piiSanitizada,
        anonimato_forzado: anonimatoForzado,
        fuente: fuente === 'ia' ? 'ia' : 'local'
    });
}

const SYSTEM_INSTRUCTION_AUTOCOMPLETE = [
    'Eres el asistente de autocompletado inteligente de incidentes de Aegis Campus en UVM Campus Mérida (ODS 10 y ODS 11).',
    'A partir del relato del usuario (y opcionalmente una fotografía) y su rol (estudiante, docente, administrativo, visitante), estructura el reporte en JSON estricto.',
    'Zonas exactas válidas de UVM Campus Mérida (elige exactamente una o "Por confirmar" si no se especifica):',
    ZONAS_UVM_MERIDA.map((z) => `- ${z}`).join('\n'),
    'Áreas responsables exactas válidas:',
    AREAS_UVM_MERIDA.map((a) => `- ${a}`).join('\n'),
    'Reglas estrictas:',
    '1. TODOS los campos de texto libre (titulo, justificacion_modalidad, descripcion_limpia, alt_text_imagen, instrucciones_inmediatas, campos_faltantes) DEBEN estar en el idioma solicitado: "es" (español claro), "en" (inglés) o "yua" (maya yucateco respetuoso).',
    '2. NUNCA incluyas teléfonos, correos electrónicos, matrículas, placas vehiculares ni nombres personales en ningún campo; usa "[DATO PROTEGIDO]" si es indispensable referir un dato omitido.',
    '3. Si el caso involucra acoso, hostigamiento, discriminación o violencia de género: categoria="acoso_convivencia", modalidad_recomendada="anonimo", area_responsable="Bienestar Estudiantil y Género", con resguardo empático y SIN evacuación.',
    '4. Si es caída de persona, lesión, golpe, desmayo, sangrado, quemadura o emergencia médica en cualquier laboratorio o aula (ej. "Una persona se cayó en el Laboratorio de Gastronomía"): categoria="emergencia_medica", area_responsable="Enfermería", edificio_zona correspondiente (ej. "Edificio D - Lab. Gastronomía") e instrucciones médicas breves (NUNCA evacuación).',
    '5. Si es falla de proyector, equipo audiovisual, red Wi-Fi o computadora en aula: categoria="infraestructura_aula", area_responsable="Soporte TI / Aulas", SIN evacuación de 15 metros (reserva evacuación de 15m únicamente para incendio/fuego/humo/fuga grave/daño estructural).',
    '6. Si involucra rampa bloqueada, elevador, silla de ruedas o barrera física/sensorial: categoria="accesibilidad", es_barrera_accesibilidad=true, y da instrucciones inmediatas seguras.',
    '7. Limita instrucciones_inmediatas a 2-3 oraciones claras y concisas (<=260 caracteres) y campos_faltantes a máximo 2 puntos muy breves (<=50 caracteres cada uno).',
    '8. Si se adjunta una imagen, genera un alt_text_imagen objetivo estilo WCAG AAA (sin datos personales) describiendo lo visible; si NO hay imagen, devuelve alt_text_imagen="".',
    '9. Responde exclusivamente en JSON conforme al esquema.'
].join('\n');

/**
 * Autocompleta de forma inteligente un reporte de incidente (texto + foto opcional + rol)
 * aplicando sanitización Zero-PII previa, failover Gemini y post-procesamiento determinista.
 */
async function autocompletarIncidenteConIA({
    texto = '',
    idioma = 'es',
    rol = 'estudiante',
    imagenBase64 = '',
    imagenMimeType = ''
} = {}) {
    const idiomaNorm = ['es', 'en', 'yua'].includes(String(idioma || '').toLowerCase().trim())
        ? String(idioma).toLowerCase().trim()
        : 'es';
    const rolNorm = ROLES_AUTOCOMPLETE.includes(String(rol || '').toLowerCase().trim())
        ? String(rol).toLowerCase().trim()
        : 'estudiante';

    const { textoSanitizado, piiSanitizada } = sanitizarDatosPersonales(
        typeof texto === 'string' ? texto.replace(/[<>]/g, '').slice(0, 2000) : ''
    );

    const rawImg = typeof imagenBase64 === 'string'
        ? imagenBase64.replace(/^data:[^;]+;base64,/i, '').trim()
        : '';
    const mimeBase = String(imagenMimeType || '').split(';')[0].trim().toLowerCase();
    const tieneImagen = Boolean(rawImg && MIME_IMAGEN_PERMITIDOS.has(mimeBase));

    const client = obtenerClienteGemini();
    if (!client) {
        const local = generarAutocompletadoFallback({
            textoSanitizado,
            idioma: idiomaNorm,
            rol: rolNorm,
            tieneImagen
        });
        return aplicarReglasNegocioAutocompletar(local, {
            textoSanitizado,
            piiSanitizadaEntrada: piiSanitizada,
            idioma: idiomaNorm,
            rol: rolNorm,
            tieneImagen,
            fuente: 'local'
        });
    }

    const textoPrompt = [
        `Idioma requerido para textos legibles: ${idiomaNorm}`,
        `Rol de quien reporta: ${rolNorm}`,
        `Fotografía adjunta: ${tieneImagen ? 'SÍ (analiza la imagen y redacta alt_text_imagen WCAG AAA sin PII)' : 'NO (devuelve alt_text_imagen="")'}`,
        `Relato sanitizado del usuario: ${textoSanitizado || '(Sin texto; analizar únicamente la fotografía adjunta)'}`
    ].join('\n');

    const parts = [{ text: textoPrompt }];
    if (tieneImagen) {
        parts.push({
            inlineData: {
                data: rawImg,
                mimeType: mimeBase
            }
        });
    }

    const resultado = await ejecutarConFailover(client, {
        contents: [{ role: 'user', parts }],
        config: {
            systemInstruction: SYSTEM_INSTRUCTION_AUTOCOMPLETE,
            responseMimeType: 'application/json',
            responseSchema: AUTOCOMPLETE_RESPONSE_SCHEMA,
            temperature: 0.15
        },
        schema: AutocompletarIaRawSchema,
        totalTimeoutMs: AUTOCOMPLETE_TIMEOUT_MS,
        contexto: 'autocompletar incidente'
    });

    if (resultado) {
        return aplicarReglasNegocioAutocompletar(resultado.data, {
            textoSanitizado,
            piiSanitizadaEntrada: piiSanitizada,
            idioma: idiomaNorm,
            rol: rolNorm,
            tieneImagen,
            fuente: 'ia'
        });
    }

    console.warn('[Gemini IA] Todos los modelos fallaron o excedieron el timeout en autocompletar incidente. Aplicando fallback local.');
    const local = generarAutocompletadoFallback({
        textoSanitizado,
        idioma: idiomaNorm,
        rol: rolNorm,
        tieneImagen
    });
    return aplicarReglasNegocioAutocompletar(local, {
        textoSanitizado,
        piiSanitizadaEntrada: piiSanitizada,
        idioma: idiomaNorm,
        rol: rolNorm,
        tieneImagen,
        fuente: 'local'
    });
}

const IDIOMAS_TRANSCRIPCION = new Set(['es', 'en', 'yua']);
const MIME_AUDIO_PERMITIDOS = new Set([
    'audio/webm',
    'audio/mp4',
    'audio/m4a',
    'audio/x-m4a',
    'audio/mpeg',
    'audio/mp3',
    'audio/ogg',
    'audio/wav',
    'audio/aac',
    'audio/flac'
]);

const SYSTEM_INSTRUCTION_TRANSCRIPCION = [
    'Eres un motor de transcripción de audio de alta precisión para un sistema universitario de emergencias y orientación.',
    'Transcribe exactamente lo que dice la persona en el audio en el idioma indicado.',
    'Reglas estrictas:',
    '1. Devuelve ÚNICAMENTE el texto transcrito limpio, sin comillas, sin markdown, sin prefijos ni explicaciones.',
    "2. Respeta la ortografía natural del idioma solicitado (en maya yucateco / Maaya T'aan usa su escritura estándar cuando corresponda).",
    '3. Si el audio no contiene voz inteligible o está en silencio, devuelve una cadena vacía.'
].join('\n');

/**
 * Transcribe un audio codificado en Base64 utilizando Gemini multimodal.
 * @returns {Promise<{ texto: string }>}
 */
async function transcribirAudioConGemini({ audioBase64, mimeType = 'audio/webm', idioma = 'es' } = {}) {
    const rawBase64 = typeof audioBase64 === 'string'
        ? audioBase64.replace(/^data:[^;]+;base64,/i, '').trim()
        : '';
    if (!rawBase64) {
        const err = new Error('El campo audioBase64 es obligatorio para transcribir.');
        err.statusCode = 400;
        throw err;
    }

    const idiomaLimpio = IDIOMAS_TRANSCRIPCION.has(String(idioma || '').toLowerCase().trim())
        ? String(idioma).toLowerCase().trim()
        : 'es';

    const mimeBase = String(mimeType || 'audio/webm').split(';')[0].trim().toLowerCase();
    const mimeLimpio = MIME_AUDIO_PERMITIDOS.has(mimeBase) ? mimeBase : 'audio/webm';

    const client = obtenerClienteGemini();
    if (!client) {
        const err = new Error('Servicio de transcripción IA no disponible (GEMINI_API_KEY no configurada).');
        err.statusCode = 503;
        throw err;
    }

    const etiquetaIdioma = idiomaLimpio === 'en'
        ? 'English (en)'
        : (idiomaLimpio === 'yua' ? "Maya yucateco / Maaya T'aan (yua)" : 'Español (es)');

    const contents = [
        {
            role: 'user',
            parts: [
                { text: `Transcribe este audio exactamente en ${etiquetaIdioma}. Devuelve solo el texto transcrito.` },
                {
                    inlineData: {
                        data: rawBase64,
                        mimeType: mimeLimpio
                    }
                }
            ]
        }
    ];

    const deadline = Date.now() + TRANSCRIPCION_TIMEOUT_MS;
    let ultimoError = null;

    for (const modelo of MODELOS_GEMINI) {
        const restanteMs = deadline - Date.now();
        if (restanteMs <= 0) {
            console.warn(`[Gemini IA] Presupuesto total de ${TRANSCRIPCION_TIMEOUT_MS}ms agotado en transcripción.`);
            break;
        }

        try {
            const response = await ejecutarConTimeout(
                client,
                {
                    model: modelo,
                    contents,
                    config: {
                        systemInstruction: SYSTEM_INSTRUCTION_TRANSCRIPCION,
                        temperature: 0.1
                    }
                },
                restanteMs
            );

            const textoLimpio = String(response && response.text ? response.text : '')
                .trim()
                .replace(/^```(?:\w+)?\s*/i, '')
                .replace(/\s*```$/i, '')
                .replace(/^["'«»]+|["'«»]+$/g, '')
                .trim();

            return { texto: textoLimpio };
        } catch (err) {
            ultimoError = err;
            if (err.name === 'GeminiTimeoutError') {
                console.warn(`[Gemini IA] Timeout en transcripción con ${modelo}: ${err.message}`);
                break;
            }
            const status = obtenerStatusError(err);
            if (status === 503 || status === 429 || status === 404) {
                console.warn(`[Gemini IA] Modelo ${modelo} devolvió ${status} en transcripción. Probando siguiente modelo...`);
                continue;
            }
            console.warn(`[Gemini IA] Error con ${modelo} en transcripción (${err.name || 'Error'}): ${err.message}. Probando siguiente modelo...`);
        }
    }

    const err = new Error('No se pudo transcribir el audio con Gemini en este momento.');
    err.statusCode = 502;
    err.cause = ultimoError;
    throw err;
}

module.exports = {
    GEMINI_MODEL,
    MODELOS_GEMINI,
    CATEGORIAS_AUTOCOMPLETE,
    ZONAS_UVM_MERIDA,
    AREAS_UVM_MERIDA,
    MODALIDADES_REPORTE,
    ROLES_AUTOCOMPLETE,
    AnalisisIaSchema,
    DiagnosticoCampusSchema,
    OrientacionUsuarioSchema,
    AutocompletarIncidenteSchema,
    redactarPII,
    sanitizarDatosPersonales,
    limitarInstrucciones,
    contieneRiesgoEvacuacion,
    analizarIncidente,
    generarAnalisisFallback,
    generarDiagnosticoCampus,
    generarDiagnosticoFallback,
    orientarUsuario,
    orientarAsistente: orientarUsuario,
    generarOrientacionFallback,
    autocompletarIncidenteConIA,
    generarAutocompletadoFallback,
    transcribirAudioConGemini
};
