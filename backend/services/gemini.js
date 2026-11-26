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

const CATEGORIAS_IA = ['Médica', 'Seguridad', 'Infraestructura', 'Accesibilidad'];
const NIVELES_RIESGO = ['BAJO', 'MODERADO', 'ALTO', 'CRÍTICO'];
const AREAS_RESPONSABLES = [
    'Seguridad Campus',
    'Mantenimiento e Infraestructura',
    'Servicio Médico',
    'Inclusión y Accesibilidad'
];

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
            description: 'Pasos breves y claros de primeros auxilios no invasivos o ruta alterna segura, aptos para lectura en voz alta (<=450 caracteres).'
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

function generarAnalisisFallback({ tipo_emergencia = '', severidad = 'MEDIA', zona_id = 'Campus UVM Mérida', descripcion = '' } = {}) {
    const zona = truncar(zona_id || 'Campus UVM Mérida', 80);
    const tipoNorm = normalizarTexto(tipo_emergencia);
    const sevNorm = String(severidad || 'MEDIA').toUpperCase().trim();
    const descLimpia = redactarPII(descripcion || '');
    const descNorm = normalizarTexto(descLimpia);

    let nivelUrgencia = sevNorm === 'ALTA' ? 4 : sevNorm === 'BAJA' ? 2 : 3;

    const esBarrera =
        tipoNorm === 'accesibilidad' ||
        contieneAlguna(descNorm, KEYWORDS_ACCESIBILIDAD);

    let categoriaSugerida = 'Seguridad';

    if (contieneAlguna(descNorm, KEYWORDS_MEDICA_CRITICA)) {
        categoriaSugerida = 'Médica';
        nivelUrgencia = 5;
    } else if (contieneAlguna(descNorm, KEYWORDS_INCENDIO_CRITICO)) {
        categoriaSugerida = 'Infraestructura';
        nivelUrgencia = 5;
    } else if (contieneAlguna(descNorm, KEYWORDS_SEGURIDAD_CRITICA)) {
        categoriaSugerida = 'Seguridad';
        nivelUrgencia = Math.max(nivelUrgencia, 4);
    } else if (esBarrera) {
        categoriaSugerida = tipoNorm === 'medica' ? 'Médica' : 'Accesibilidad';
    } else if (contieneAlguna(descNorm, KEYWORDS_INFRAESTRUCTURA)) {
        categoriaSugerida = 'Infraestructura';
    } else if (tipoNorm === 'medica') {
        categoriaSugerida = 'Médica';
    } else if (tipoNorm === 'incendio') {
        categoriaSugerida = 'Infraestructura';
        nivelUrgencia = Math.max(nivelUrgencia, 4);
    } else if (tipoNorm === 'seguridad') {
        categoriaSugerida = 'Seguridad';
    }

    let resumenEjecutivo;
    let instruccionesUsuario;
    let accionesOperador;

    if (categoriaSugerida === 'Accesibilidad') {
        resumenEjecutivo = `Barrera de accesibilidad reportada en ${zona} (urgencia ${nivelUrgencia}/5). Requiere asistencia directa y liberación de paso.`;
        instruccionesUsuario = `Permanezca en un punto seguro y visible en ${zona}. Evite forzar el paso por escaleras o desniveles; personal del campus va en camino para habilitar una ruta alterna accesible y asistirle.`;
        accionesOperador = [
            `Despachar personal de apoyo a ${zona} para evaluar y retirar la obstrucción o barrera física.`,
            'Asistir de inmediato a la persona reportante y guiarla por una ruta nivelada y segura.',
            'Reportar el hallazgo a Mantenimiento e Inclusión Universitaria para corrección permanente.'
        ];
    } else if (categoriaSugerida === 'Médica') {
        resumenEjecutivo = `Incidente médico en ${zona} (urgencia ${nivelUrgencia}/5).${esBarrera ? ' Involucra condición de accesibilidad.' : ''} Atención médica requerida.`;
        instruccionesUsuario = `Mantenga la calma en ${zona}. No mueva bruscamente a la persona afectada salvo peligro inmediato, despeje el área para ventilación y espere la llegada de Servicio Médico UVM.`;
        accionesOperador = [
            `Despachar de inmediato a Servicio Médico y brigadistas de primeros auxilios hacia ${zona}.`,
            'Despejar accesos y asegurar ruta libre para traslado en camilla o ambulancia si es necesario.',
            'Verificar en el Centro de Mando el expediente SOAP y contactar emergencias externas (911) si la urgencia es crítica.'
        ];
    } else if (categoriaSugerida === 'Infraestructura') {
        resumenEjecutivo = `Riesgo de infraestructura o protección civil en ${zona} (urgencia ${nivelUrgencia}/5). Se requiere acordonamiento preventivo.`;
        instruccionesUsuario = `Aléjese al menos 15 metros de la zona afectada en ${zona}. Evacue por las salidas señalizadas sin usar elevadores y siga las indicaciones de los brigadistas hacia el punto de reunión.`;
        accionesOperador = [
            `Enviar brigada de Protección Civil y personal de seguridad a ${zona} para acordonar el perímetro.`,
            'Evaluar corte preventivo de energía o suministros y coordinar evacuación ordenada si existe humo, fuego o daño estructural.',
            'Notificar a Mantenimiento del campus y, en caso de incendio o fuga grave, activar apoyo de Bomberos (911).'
        ];
    } else {
        resumenEjecutivo = `Incidente de seguridad reportado en ${zona} (urgencia ${nivelUrgencia}/5). Verificación táctica en curso.`;
        instruccionesUsuario = `Resguárdese en el aula, oficina o punto iluminado más cercano con personal institucional cerca de ${zona}. Evite confrontaciones directas y permanezca atento a las indicaciones de seguridad.`;
        accionesOperador = [
            `Despachar elemento de vigilancia más cercano a ${zona} para verificación visual inmediata.`,
            'Monitorear accesos cercanos y resguardar a estudiantes o personal en el perímetro.',
            'Documentar el incidente en bitácora y escalar a autoridades externas si persiste una amenaza activa.'
        ];
    }

    const idiomaNorm = ['es', 'en', 'yua'].includes(String(arguments[0]?.idioma || '').toLowerCase().trim())
        ? String(arguments[0].idioma).toLowerCase().trim()
        : 'es';

    if (idiomaNorm === 'en') {
        const guiaEn = {
            Accesibilidad: `Stay in a safe, visible area at ${zona}. Do not force stairs or obstacles; campus staff is on the way to clear an accessible route and assist you.`,
            Médica: `Stay calm at ${zona}. Do not move the injured person unless there is immediate danger, keep space clear for air, and wait for UVM Medical Service.`,
            Infraestructura: `Move at least 15 meters away from the hazard at ${zona}. Exit through marked routes without using elevators and follow brigade staff to the assembly point.`,
            Seguridad: `Take shelter in the nearest lit classroom or office with staff near ${zona}. Avoid confrontation and stay alert for campus security updates.`
        };
        instruccionesUsuario = guiaEn[categoriaSugerida] || guiaEn.Seguridad;
    } else if (idiomaNorm === 'yua') {
        const guiaYua = {
            Accesibilidad: `P'áaten ti' jump'éel kúuchil ma'alob yéetel chíika'an ti' ${zona}. Ma' a náakal ti' escalera wa talamil; u máakilo'ob najil xook táan u taalo'ob áantaj.`,
            Médica: `Ma' a sajaktal ti' ${zona}. Ma' a péeksik le máax k'oja'an wa ma' táan u sajbe'entsilo'; pa'at u k'uchul u ts'aakil najil xook.`,
            Infraestructura: `Náachkunsaba 15 metros ti' le kúuchil sajbe'entsil ti' ${zona}. Xíimbalnen ti' bejo'ob chíika'ano'ob, ma' a meyajtik elevador.`,
            Seguridad: `Ooken ti' jump'éel najil xook yaan u sáasil yéetel máako'ob ti' ${zona}. Pa'at u k'uchul u kanan najil xook.`
        };
        instruccionesUsuario = guiaYua[categoriaSugerida] || guiaYua.Seguridad;
    }

    return AnalisisIaSchema.parse({
        categoria_sugerida: categoriaSugerida,
        nivel_urgencia: Math.min(5, Math.max(1, nivelUrgencia)),
        es_barrera_accesibilidad: Boolean(esBarrera),
        resumen_ejecutivo: truncar(resumenEjecutivo, 240),
        instrucciones_usuario: truncar(instruccionesUsuario, 450),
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
    '2. Marca es_barrera_accesibilidad = true siempre que exista obstrucción de rampas, elevadores, pasos peatonales, señalización o cualquier dificultad de movilidad/accesibilidad.',
    '3. instrucciones_usuario debe ser empático, directo y fácil de entender al leerse en voz alta (Text-to-Speech), respetando el idioma y nivel_lectura si se especifican (es=español, en=inglés, yua=maya yucateco).',
    '4. resumen_ejecutivo debe tener máximo 2 líneas concisas (<=240 caracteres) en español para el Centro de Mando.',
    '5. acciones_operador debe contener de 2 a 5 pasos operativos concretos en español para el personal del campus.'
].join('\n');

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
        ? `Adapta exclusivamente el campo "instrucciones_usuario" al idioma "${idiomaNorm}" (es=español, en=inglés, yua=maya yucateco) y nivel de lectura "${nivelNorm}" (oraciones cortas, claras y sin tecnicismos).`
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
            analisis_ia: resultado.data,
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
    if (norm.includes('beca') || norm.includes('colegiatura') || norm.includes('pago') || norm.includes('descuento') || norm.includes('scholarship')) {
        tema = 'becas';
    } else if (norm.includes('seguro') || norm.includes('medico') || norm.includes('doctor') || norm.includes('enfermer') || norm.includes('imss') || norm.includes('salud') || norm.includes('health')) {
        tema = 'salud';
    } else if (norm.includes('rampa') || norm.includes('silla') || norm.includes('accesib') || norm.includes('discap') || norm.includes('elevador') || norm.includes('inclusion') || norm.includes('braille')) {
        tema = 'accesibilidad';
    } else if (norm.includes('derecho') || norm.includes('acoso') || norm.includes('queja') || norm.includes('discrimin') || norm.includes('apoyo')) {
        tema = 'derechos';
    }

    const plantillas = {
        es: {
            becas: {
                explicacion_clara: 'Tienes derecho a solicitar becas académicas, socioeconómicas o prórrogas de pago. El equipo de Servicios Escolares y Finanzas Estudiantiles puede revisar tu caso sin costo.',
                pasos: [
                    'Reúne tu matrícula y un resumen breve de tu situación académica o económica.',
                    'Acude a la ventanilla de Servicios Escolares o escribe desde tu correo institucional.',
                    'Solicita el calendario vigente de renovación o beca socioeconómica.'
                ],
                recurso_canalizacion: 'Servicios Escolares y Finanzas Estudiantiles (Edificio Administrativo / CAE).'
            },
            salud: {
                explicacion_clara: 'Como estudiante cuentas con Servicio Médico gratuito dentro del campus y orientación para activar tu seguro facultativo del IMSS o póliza de accidentes.',
                pasos: [
                    'Si tienes malestar físico o emergencia, acude de inmediato al Servicio Médico del campus.',
                    'Ten a la mano tu número de matrícula o NSS para validar tu seguro facultativo.',
                    'Para accidentes dentro del campus, solicita el pase médico de cobertura institucional.'
                ],
                recurso_canalizacion: 'Servicio Médico Universitario y Coordinación de Bienestar Estudiantil.'
            },
            accesibilidad: {
                explicacion_clara: 'Tienes derecho a transitar y estudiar sin barreras físicas ni sensoriales. Puedes pedir ajustes razonables, apoyo de movilidad o reportar obstáculos en el campus.',
                pasos: [
                    'Identifica el edificio o ruta donde necesitas apoyo o ajuste de accesibilidad.',
                    'Reporta barreras físicas al instante en Aegis Campus eligiendo la categoría Accesibilidad.',
                    'Solicita ajustes académicos o acompañamiento en el Centro de Atención Estudiantil (CAE).'
                ],
                recurso_canalizacion: 'Centro de Atención Estudiantil (CAE) — Área de Inclusión y Accesibilidad.'
            },
            derechos: {
                explicacion_clara: 'Toda la comunidad universitaria tiene derecho a un trato digno, seguro y libre de discriminación. Existen canales confidenciales para recibir acompañamiento.',
                pasos: [
                    'Describe lo ocurrido anotando fecha, lugar y personas involucradas si te sientes seguro.',
                    'Acude a Bienestar Estudiantil o Defensoría de Derechos Universitarios.',
                    'Solicita medidas de resguardo o canalización psicológica gratuita si lo necesitas.'
                ],
                recurso_canalizacion: 'Bienestar Estudiantil y Defensoría / Comité de Convivencia Universitaria.'
            },
            general: {
                explicacion_clara: 'En UVM Campus Mérida cuentas con acompañamiento gratuito para trámites escolares, becas, atención médica básica y apoyos de inclusión y accesibilidad.',
                pasos: [
                    'Ten a la mano tu matrícula institucional o identificación vigente.',
                    'Acércate al Centro de Atención Estudiantil (CAE) para recibir orientación directa.',
                    'Si es una urgencia física o barrera de acceso, envía un reporte inmediato en Aegis Campus.'
                ],
                recurso_canalizacion: 'Centro de Atención Estudiantil (CAE) — Edificio B.'
            }
        },
        en: {
            becas: {
                explicacion_clara: 'You can apply for academic or socioeconomic scholarships and payment extensions. Student Services can review your options confidentially.',
                pasos: [
                    'Have your student ID and a brief summary of your request ready.',
                    'Visit the Student Services desk or contact them via your institutional email.',
                    'Ask for the current scholarship renewal or financial aid calendar.'
                ],
                recurso_canalizacion: 'Student Services & Financial Aid Office (Building B / CAE).'
            },
            salud: {
                explicacion_clara: 'Students have access to free on-campus Medical Service and guidance to activate student health insurance (IMSS) or accident coverage.',
                pasos: [
                    'If you feel unwell or have an urgent need, visit the Campus Medical Service right away.',
                    'Keep your student ID or social security number (NSS) handy to verify coverage.',
                    'Request an institutional accident pass if the incident happened on campus.'
                ],
                recurso_canalizacion: 'Campus Medical Service & Student Wellbeing Office.'
            },
            accesibilidad: {
                explicacion_clara: 'You have the right to move and learn without physical or sensory barriers. You may request reasonable accommodations or report blocked routes.',
                pasos: [
                    'Note the building or route where you need accessibility support.',
                    'Report physical obstacles immediately in Aegis Campus under Accessibility.',
                    'Request academic accommodations at the Student Support Center (CAE).'
                ],
                recurso_canalizacion: 'Student Support Center (CAE) — Inclusion & Accessibility Desk.'
            },
            derechos: {
                explicacion_clara: 'Every member of the university community has the right to respectful, safe treatment free from discrimination through confidential support channels.',
                pasos: [
                    'Write down the date, place, and details of the situation when you feel safe.',
                    'Contact Student Wellbeing or the University Ombuds Office.',
                    'Request protective measures or free counseling support if needed.'
                ],
                recurso_canalizacion: 'Student Wellbeing & University Rights Office.'
            },
            general: {
                explicacion_clara: 'At UVM Mérida you have free guidance for scholarships, health coverage, student rights, and accessibility accommodations.',
                pasos: [
                    'Keep your student ID ready.',
                    'Visit the Student Support Center (CAE) for direct step-by-step guidance.',
                    'For urgent safety or access barriers, submit an alert in Aegis Campus.'
                ],
                recurso_canalizacion: 'Student Support Center (CAE) — Building B.'
            }
        },
        yua: {
            becas: {
                explicacion_clara: 'Yaan a páajtalil a k\'áatik áantajil beca wa u je\'elsik u bo\'olil xook. U najil Servicios Escolares ku páajtal u áantikech.',
                pasos: [
                    'Ch\'a\' a matrícula yéetel a t\'aanil ba\'ax k\'a\'abéet tech.',
                    'Xeen ti\' u kúuchil Servicios Escolares wa túuxt correo institucional.',
                    'K\'áat ba\'ax k\'iinil ku je\'ebel u k\'a\'amal u ju\'unil beca.'
                ],
                recurso_canalizacion: 'Servicios Escolares yéetel CAE (Edificio B).'
            },
            salud: {
                explicacion_clara: 'Ichil najil xook yaan ts\'aak xma\' bo\'olil yéetel áantaj utia\'al a seguro médico facultativo.',
                pasos: [
                    'Wa k\'oja\'anech, xeen tu séeba\'anil ti\' Servicio Médico ichil najil xook.',
                    'Ch\'a\' a matrícula wa a número NSS utia\'al u ila\'al a seguro.',
                    'K\'áat u ju\'unil áantaj wa úuch tech loob ichil najil xook.'
                ],
                recurso_canalizacion: 'Servicio Médico Universitario yéetel Bienestar Estudiantil.'
            },
            accesibilidad: {
                explicacion_clara: 'Yaan a páajtalil a xíimbal yéetel a xook xma\' talamil. Ku páajtal a k\'áatik áantaj wa a wa\'alik tu\'ux k\'ala\'an bej.',
                pasos: [
                    'Il ba\'ax najil wa bej k\'a\'abéet u yutskíinta\'al.',
                    'Túuxt t\'aan ti\' Aegis Campus yéetel u jaatsil Accesibilidad.',
                    'K\'áat áantaj ti\' Centro de Atención Estudiantil (CAE).'
                ],
                recurso_canalizacion: 'Centro de Atención Estudiantil (CAE) — Inclusión y Accesibilidad.'
            },
            derechos: {
                explicacion_clara: 'Tuláakal máak yaan u páajtalil u k\'a\'amal yéetel tsiikil, xma\' p\'ekbail. Yaan kúuchil tu\'ux ku yu\'uba\'al a t\'aan.',
                pasos: [
                    'Ts\'íibt ba\'ax úuch, tu\'ux yéetel ba\'ax k\'iinil.',
                    'T\'aan yéetel Bienestar Estudiantil wa Defensoría Universitaria.',
                    'K\'áat áantaj yéetel kanáanil wa k\'a\'abéet tech.'
                ],
                recurso_canalizacion: 'Bienestar Estudiantil yéetel Defensoría Universitaria.'
            },
            general: {
                explicacion_clara: 'Ti\' UVM Mérida yaan áantaj xma\' bo\'olil utia\'al becas, toj óolal, páajtalilo\'ob yéetel accesibilidad.',
                pasos: [
                    'Ch\'a\' a identificación wa matrícula.',
                    'Xeen ti\' Centro de Atención Estudiantil (CAE) utia\'al áantaj.',
                    'Wa yaan talamil wa sajbe\'entsil, túuxt t\'aan ti\' Aegis Campus.'
                ],
                recurso_canalizacion: 'Centro de Atención Estudiantil (CAE) — Edificio B.'
            }
        }
    };

    const bloque = (plantillas[idioma] || plantillas.es)[tema] || plantillas.es.general;
    return OrientacionUsuarioSchema.parse(bloque);
}

const SYSTEM_INSTRUCTION_ORIENTACION = [
    'Eres un guía empático de derechos universitarios, orientación básica de salud y trámites escolares (becas, seguro facultativo IMSS, accesibilidad e inclusión) en UVM Campus Mérida (ODS 10 - Puentes de oportunidad).',
    'Reglas estrictas:',
    '1. Responde siempre en el idioma indicado ("es"=español claro, "en"=inglés, "yua"=maya yucateco respetuoso y comprensible).',
    '2. Adapta la redacción al nivel indicado: "sencillo" (lenguaje cotidiano, sin tecnicismos) o "paso_a_paso" (acciones secuenciales muy claras).',
    '3. Nunca des diagnósticos médicos definitivos ni recetes medicamentos; orienta a servicios médicos o instancias oficiales del campus.',
    '4. Nunca solicites datos personales sensibles como teléfonos o contraseñas.',
    '5. Devuelve estrictamente JSON con explicacion_clara, pasos (2 a 5 elementos) y recurso_canalizacion.'
].join('\n');

/**
 * Orienta al usuario en lenguaje claro sobre derechos, salud y trámites universitarios.
 * @returns {Promise<{ explicacion_clara: string, pasos: string[], recurso_canalizacion: string, fuente: string }>}
 */
async function orientarUsuario(pregunta, perfil = {}) {
    const preguntaLimpia = redactarPII(pregunta || '');
    const idioma = ['es', 'en', 'yua'].includes(String(perfil?.idioma || '').toLowerCase().trim())
        ? String(perfil.idioma).toLowerCase().trim()
        : 'es';
    const nivel = ['sencillo', 'paso_a_paso'].includes(String(perfil?.nivel || '').toLowerCase().trim())
        ? String(perfil.nivel).toLowerCase().trim()
        : 'sencillo';

    if (!preguntaLimpia) {
        const base = generarOrientacionFallback('', { idioma, nivel });
        return { ...base, fuente: 'orientacion_heuristica_local' };
    }

    const client = obtenerClienteGemini();
    if (!client) {
        const base = generarOrientacionFallback(preguntaLimpia, { idioma, nivel });
        return { ...base, fuente: 'orientacion_heuristica_local' };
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
            fuente: resultado.modelo
        };
    }

    console.warn('[Gemini IA] Todos los modelos fallaron o excedieron el timeout en orientación usuario. Aplicando fallback local.');
    const fallback = generarOrientacionFallback(preguntaLimpia, { idioma, nivel });
    return {
        ...fallback,
        fuente: 'orientacion_heuristica_local'
    };
}

module.exports = {
    GEMINI_MODEL,
    MODELOS_GEMINI,
    AnalisisIaSchema,
    DiagnosticoCampusSchema,
    OrientacionUsuarioSchema,
    redactarPII,
    analizarIncidente,
    generarAnalisisFallback,
    generarDiagnosticoCampus,
    generarDiagnosticoFallback,
    orientarUsuario,
    generarOrientacionFallback
};
