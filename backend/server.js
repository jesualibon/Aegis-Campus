require('dotenv').config();
const crypto = require('crypto');
const express = require('express');
const http = require('http');
const { Server } = require('socket.io');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const path = require('path');
const fs = require('fs');
const cookieParser = require('cookie-parser');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcrypt');
const nodemailer = require('nodemailer');
const googleTTS = require('google-tts-api');
const { pool, initDB } = require('./database/db');
const {
    AREAS_UVM_MERIDA,
    sanitizarDatosPersonales,
    limitarInstrucciones,
    contieneRiesgoEvacuacion,
    analizarIncidente,
    generarAnalisisFallback,
    generarDiagnosticoCampus,
    orientarUsuario,
    autocompletarIncidenteConIA,
    transcribirAudioConGemini
} = require('./services/gemini');

// Validación estricta de variables de entorno obligatorias antes de iniciar el servidor
const missingEnvVars = ['JWT_SECRET', 'DATABASE_URL'].filter((key) => !process.env[key]);
if (missingEnvVars.length > 0) {
    console.error(`[Aegis Campus] ERROR CRÍTICO: Faltan variables de entorno obligatorias: ${missingEnvVars.join(', ')}. Configure backend/.env o las variables de entorno en Render.`);
    process.exit(1);
}

const PRODUCTION_ORIGIN = 'https://aegis-campus.onrender.com';
const JWT_SECRET = process.env.JWT_SECRET;
const rawAllowedOrigin = (process.env.ALLOWED_ORIGIN || '*').trim() || '*';
const isWildcardOrigin = rawAllowedOrigin === '*';
const parsedOrigins = rawAllowedOrigin.split(',').map((o) => o.trim()).filter(Boolean);
if (!isWildcardOrigin && !parsedOrigins.includes(PRODUCTION_ORIGIN)) {
    parsedOrigins.push(PRODUCTION_ORIGIN);
}
const allowedOrigin = isWildcardOrigin
    ? '*'
    : (parsedOrigins.length === 1 ? parsedOrigins[0] : parsedOrigins);
const corsCredentials = !isWildcardOrigin;

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
function isValidEmail(value) {
    return typeof value === 'string' && EMAIL_REGEX.test(value.trim());
}

const flutterWebDir = path.join(__dirname, '../aegis_campus_mobile/build/web');
const legacyFrontendDir = path.join(__dirname, '../frontend');
const hasFlutterWeb = fs.existsSync(flutterWebDir) && fs.existsSync(path.join(flutterWebDir, 'index.html'));

const app = express();
app.set('trust proxy', 1); // Proxy en la nube (Render, Nginx) para IP real en rate limiters
const server = http.createServer(app);
const io = new Server(server, {
    cors: {
        origin: allowedOrigin,
        credentials: corsCredentials,
        methods: ["GET", "POST"]
    }
});

// Medidas de Seguridad con Helmet y CSP estricto y compatible
app.use(helmet({
    contentSecurityPolicy: {
        directives: {
            defaultSrc: ["'self'"],
            scriptSrc: [
                "'self'",
                "'unsafe-inline'",
                "'wasm-unsafe-eval'",
                "https://www.gstatic.com",
                "https://cdn.tailwindcss.com",
                "https://unpkg.com"
            ],
            styleSrc: [
                "'self'",
                "'unsafe-inline'",
                "https://unpkg.com",
                "https://fonts.googleapis.com"
            ],
            fontSrc: [
                "'self'",
                "https://fonts.gstatic.com",
                "data:"
            ],
            imgSrc: [
                "'self'",
                "data:",
                "blob:",
                "https://api.qrserver.com"
            ],
            mediaSrc: [
                "'self'",
                "data:",
                "blob:"
            ],
            connectSrc: [
                "'self'",
                PRODUCTION_ORIGIN,
                "ws:",
                "wss:",
                "http:",
                "https:"
            ],
            manifestSrc: ["'self'"],
            workerSrc: ["'self'", "blob:"]
        }
    },
    crossOriginEmbedderPolicy: false
}));

app.use(cors({ origin: allowedOrigin, credentials: corsCredentials }));
app.use(cookieParser());
const jsonParser10kb = express.json({ limit: '10kb' });
app.use((req, res, next) => {
    if (req.path === '/api/v1/transcribir' || req.path === '/api/v1/incidentes/autocompletar') {
        return next();
    }
    return jsonParser10kb(req, res, next);
}); // Limita tamaño del payload global a 10kb (excepto /api/v1/transcribir [5mb] y /api/v1/incidentes/autocompletar [6mb])
app.use(express.text({ type: ['text/xml', 'application/xml', 'text/plain'], limit: '50kb' })); // Soporte XML para SOAP

// URL del Puente HTTPS para despacho de correos vía Google Apps Script (Bypass de puertos SMTP en la nube)
const GOOGLE_SCRIPT_URL = process.env.GOOGLE_SCRIPT_URL || '';

// Configuración de servicio de correo Nodemailer (Gmail nativo o SMTP personalizado como respaldo)
const smtpUser = process.env.SMTP_USER || process.env.EMAIL_USER;
const smtpPass = (process.env.SMTP_PASS || process.env.EMAIL_PASS || '').replace(/\s+/g, ''); // Remueve espacios si la app password los incluye

const transporterConfig = {
    ...((process.env.SMTP_HOST && process.env.SMTP_HOST !== 'smtp.gmail.com')
        ? {
            host: process.env.SMTP_HOST,
            port: parseInt(process.env.SMTP_PORT, 10) || 587,
            secure: process.env.SMTP_SECURE === 'true',
            auth: {
                user: smtpUser,
                pass: smtpPass
            }
        }
        : {
            service: 'gmail',
            auth: {
                user: smtpUser,
                pass: smtpPass
            }
        }),
    connectionTimeout: 8000,
    greetingTimeout: 8000,
    socketTimeout: 10000
};

const transporter = nodemailer.createTransport(transporterConfig);
const mailTransporter = transporter;

/**
 * Notificación asíncrona de incidentes por correo electrónico a suscriptores y red comunitaria.
 * Prioriza el puente HTTPS de Google Apps Script y utiliza Nodemailer como respaldo automático.
 */
async function enviarNotificacionIncidente(incidente, analisisIa = null) {
    if (!incidente) return;

    const zonaLimpia = (incidente.zona_id || incidente.zona || '').replace(/\s*\([^)]*\)/g, '').trim();
    const folio = incidente.id || 'S/N';
    const tipo = incidente.tipo_emergencia || 'General';
    const prioridad = incidente.severidad || 'MEDIA';
    const iaData = analisisIa || incidente.analisis_ia || null;

    const asunto = `Aviso de incidente en UVM Mérida • Folio ${folio}`;
    const lineasCuerpo = [
        'Nuevo incidente registrado en el campus UVM Mérida.',
        '',
        `Folio: ${folio}`,
        `Ubicación: ${zonaLimpia}`,
        `Tipo: ${tipo}`,
        `Prioridad: ${prioridad}`
    ];

    if (iaData && typeof iaData === 'object') {
        if (iaData.nivel_urgencia) {
            lineasCuerpo.push(`Urgencia Triaje IA: ${iaData.nivel_urgencia}/5 (${iaData.categoria_sugerida || tipo})`);
        }
        if (iaData.es_barrera_accesibilidad) {
            lineasCuerpo.push('Alerta de Accesibilidad (ODS 10/11): Barrera detectada');
        }
        if (iaData.resumen_ejecutivo) {
            lineasCuerpo.push(`Resumen Ejecutivo IA: ${iaData.resumen_ejecutivo}`);
        }
    }

    lineasCuerpo.push('', 'El centro de monitoreo ya atiende el reporte.');
    const cuerpo = lineasCuerpo.join('\n');

    try {
        const emailsSet = new Set();

        // 1. Destinos desde variable de entorno si existe
        if (process.env.EMAIL_DESTINOS) {
            process.env.EMAIL_DESTINOS
                .split(',')
                .map(e => e.trim().toLowerCase())
                .filter(Boolean)
                .forEach(e => emailsSet.add(e));
        }

        // 2. Destinos desde la tabla suscriptores de Neon DB
        try {
            const { rows } = await pool.query('SELECT email FROM suscriptores;');
            rows.forEach(r => {
                if (r.email) emailsSet.add(r.email.trim().toLowerCase());
            });
        } catch (dbErr) {
            console.warn('[Email] Error al consultar suscriptores de la base de datos:', dbErr.message);
        }

        const listaCorreos = Array.from(emailsSet);
        if (listaCorreos.length === 0) {
            console.log('[Email] No se encontraron destinatarios ni suscriptores registrados.');
            return;
        }

        let enviadoPorBridge = false;

        // Envío prioritario vía Puente HTTPS (Google Apps Script)
        if (GOOGLE_SCRIPT_URL) {
            try {
                console.log(`[Email HTTPS] Despachando aviso vía puente Google Apps Script a ${listaCorreos.length} destinatario(s)...`);
                const response = await fetch(GOOGLE_SCRIPT_URL, {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    redirect: 'follow',
                    signal: AbortSignal.timeout(8000),
                    body: JSON.stringify({
                        bcc: listaCorreos.join(','),
                        subject: asunto,
                        text: cuerpo
                    })
                });

                if (response.ok) {
                    const result = await response.json().catch(() => null);
                    console.log('[Email HTTPS] Despacho completado:', result);

                    if (result && result.ok) {
                        enviadoPorBridge = true;
                    } else {
                        console.warn('[Email HTTPS] El puente respondió sin confirmación exitosa. Recurriendo a respaldo Nodemailer...');
                    }
                } else {
                    console.warn(`[Email HTTPS] El puente respondió con status HTTP ${response.status}. Recurriendo a respaldo Nodemailer...`);
                }
            } catch (bridgeErr) {
                console.error('[Email HTTPS] Error en puente Google Apps Script:', bridgeErr.message);
                console.log('[Email HTTPS] Recurriendo a respaldo Nodemailer...');
            }
        }

        // Respaldo mediante Nodemailer en caso de que el puente HTTPS no haya confirmado el despacho
        if (!enviadoPorBridge) {
            const userEmisor = process.env.SMTP_USER || process.env.EMAIL_USER;
            const passEmisor = process.env.SMTP_PASS || process.env.EMAIL_PASS;

            if (!userEmisor || !passEmisor) {
                console.log(`[Email] Despacho simulado (sin credenciales SMTP configuradas):\n${asunto}\n${cuerpo}`);
                return;
            }

            try {
                const mailOptions = {
                    from: `"Aegis Campus" <${userEmisor}>`,
                    to: userEmisor,
                    bcc: listaCorreos,
                    subject: asunto,
                    text: cuerpo
                };

                const info = await mailTransporter.sendMail(mailOptions);
                console.log(`[Email Respaldo] Notificación enviada con éxito (${listaCorreos.length} destinatarios). ID: ${info.messageId}`);
            } catch (smtpErr) {
                console.error('[Email Respaldo] Error en despacho Nodemailer:', smtpErr.message);
            }
        }
    } catch (err) {
        console.error('[Email] Error general en notificación de incidente:', err.message);
    }
}

/**
 * Middleware para validar el JWT de autenticación.
 * Extrae el token desde una cookie HttpOnly llamada 'token'.
 * Si no existe o es inválido, redirige a /login (o responde 401 si es petición API).
 */
function verificarToken(req, res, next) {
    const token = req.cookies && req.cookies.token;
    if (!token) {
        if (req.path.startsWith('/api/')) {
            return res.status(401).json({ error: "401 Unauthorized: Sesión no iniciada.", redirect: "/login" });
        }
        return res.redirect('/login');
    }

    try {
        const decoded = jwt.verify(token, JWT_SECRET);
        req.user = decoded;
        next();
    } catch (err) {
        res.clearCookie('token');
        if (req.path.startsWith('/api/')) {
            return res.status(401).json({ error: "401 Unauthorized: Token inválido o expirado.", redirect: "/login" });
        }
        return res.redirect('/login');
    }
}

/**
 * Middleware para autorización RBAC: Requerir rol SUPERADMIN.
 * Asume que verificarToken ya se ejecutó y validó el JWT inyectando req.user.
 * Si el rol del usuario no es 'SUPERADMIN', rechaza con estado 403 Forbidden.
 */
function requerirSuperAdmin(req, res, next) {
    if (!req.user || req.user.rol !== 'SUPERADMIN') {
        return res.status(403).json({ error: "403 Forbidden: Se requieren permisos de SUPERADMIN para esta acción." });
    }
    next();
}

// Rate Limiters para autenticación y suscripciones
const loginLimiter = rateLimit({
    windowMs: 15 * 60 * 1000, // 15 minutos
    max: 10,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: "Demasiados intentos de inicio de sesión. Por favor espere 15 minutos." }
});

const subscriberLimiter = rateLimit({
    windowMs: 15 * 60 * 1000, // 15 minutos
    max: 10,
    standardHeaders: true,
    legacyHeaders: false,
    message: { ok: false, error: "Demasiadas solicitudes de suscripción desde esta IP. Intente más tarde." }
});

// Health Check para Render y monitoreo
app.get('/healthz', (req, res) => {
    return res.status(200).json({ status: 'ok' });
});

// Rutas de Vistas Web
// Ruta de respaldo para favicon para evitar 404
app.get('/favicon.ico', (req, res) => res.status(204).end());

// 1. Ruta raíz y /app: Flutter Web si existe, o vista móvil pública heredada (100% PÚBLICA)
app.get(['/', '/app'], (req, res) => {
    if (hasFlutterWeb) {
        return res.sendFile(path.join(flutterWebDir, 'index.html'));
    }
    return res.sendFile(path.resolve(__dirname, '../frontend/reportar.html'));
});

// 2. Ruta de inicio de sesión táctica (Login de operadores - siempre frontend/login.html)
app.get('/login', (req, res) => {
    const token = req.cookies && req.cookies.token;
    if (token) {
        try {
            jwt.verify(token, JWT_SECRET);
            return res.redirect('/centro-mando');
        } catch (e) {
            res.clearCookie('token');
        }
    }
    return res.sendFile(path.resolve(__dirname, '../frontend/login.html'));
});

// 3. Ruta Centro de Mando: Vista del monitor táctico en tiempo real (Protegida con verificarToken)
app.get('/centro-mando', verificarToken, (req, res) => {
    return res.sendFile(path.resolve(__dirname, '../frontend/dashboard.html'));
});

// Endpoint de autenticación táctica (Login)
app.post('/api/v1/auth/login', loginLimiter, async (req, res) => {
    try {
        const { email, password } = req.body || {};
        if (!email || !password) {
            return res.status(400).json({ error: "Debe proporcionar correo institucional y contraseña." });
        }

        const queryOperador = "SELECT id, email, password_hash, rol, activo FROM operadores WHERE email = $1 LIMIT 1;";
        const { rows } = await pool.query(queryOperador, [email.toLowerCase().trim()]);

        if (rows.length === 0) {
            return res.status(401).json({ error: "Credenciales no válidas." });
        }

        const operador = rows[0];

        // Validación de seguridad: cuenta desactivada
        if (!operador.activo) {
            return res.status(403).json({ error: "Cuenta desactivada." });
        }

        const match = await bcrypt.compare(password, operador.password_hash);
        if (!match) {
            return res.status(401).json({ error: "Credenciales no válidas." });
        }

        const token = jwt.sign(
            { id: operador.id, email: operador.email, rol: operador.rol },
            JWT_SECRET,
            { expiresIn: '8h' }
        );

        res.cookie('token', token, {
            httpOnly: true,
            secure: process.env.NODE_ENV === 'production',
            sameSite: 'lax',
            maxAge: 8 * 60 * 60 * 1000 // 8 horas
        });

        return res.json({
            mensaje: "Autenticación concedida.",
            usuario: { id: operador.id, email: operador.email, rol: operador.rol }
        });
    } catch (err) {
        console.error('[Auth] Error durante inicio de sesión:', err);
        return res.status(500).json({ error: "Error interno en el servidor de autenticación." });
    }
});

// Endpoint para consultar datos del operador autenticado en sesión
app.get('/api/v1/auth/me', verificarToken, (req, res) => {
    const { id, email, rol } = req.user || {};
    return res.json({
        id,
        email,
        rol
    });
});

// Endpoint para que el operador autenticado cambie su propia contraseña
app.patch('/api/v1/auth/password', verificarToken, async (req, res) => {
    try {
        const { password_actual, password_nuevo } = req.body || {};

        if (!password_actual || !password_nuevo) {
            return res.status(400).json({ error: "Debe proporcionar la contraseña actual y la nueva contraseña." });
        }

        if (typeof password_nuevo !== 'string' || password_nuevo.length < 6) {
            return res.status(400).json({ error: "La nueva contraseña debe tener al menos 6 caracteres." });
        }

        const userId = req.user && req.user.id;
        if (!userId) {
            return res.status(401).json({ error: "Sesión no válida o no autenticada." });
        }

        // Consultar hash actual del operador
        const { rows } = await pool.query("SELECT id, email, password_hash FROM operadores WHERE id = $1 LIMIT 1;", [userId]);
        if (rows.length === 0) {
            return res.status(404).json({ error: "Operador no encontrado en la base de datos." });
        }

        const operador = rows[0];

        // Verificar la contraseña actual con bcrypt.compare
        const coincide = await bcrypt.compare(password_actual, operador.password_hash);
        if (!coincide) {
            return res.status(401).json({ error: "La contraseña actual no coincide con nuestros registros." });
        }

        // Encriptar la nueva contraseña con bcrypt
        const nuevoHash = await bcrypt.hash(password_nuevo, 10);

        // Actualizar en PostgreSQL
        await pool.query("UPDATE operadores SET password_hash = $1 WHERE id = $2;", [nuevoHash, userId]);

        return res.json({ mensaje: "Contraseña actualizada exitosamente." });
    } catch (err) {
        console.error('[Auth] Error al actualizar contraseña:', err);
        return res.status(500).json({ error: "Error interno al actualizar la contraseña." });
    }
});

// Endpoint de cierre de sesión táctica (Logout)
app.post('/api/v1/auth/logout', (req, res) => {
    res.clearCookie('token');
    return res.json({ mensaje: "Sesión cerrada exitosamente." });
});

// =========================================================================
// RUTAS ADMINISTRATIVAS DE GESTIÓN DE OPERADORES (RBAC: SUPERADMIN)
// =========================================================================

// 1. GET /api/v1/admin/operadores: Listar todos los operadores (excluyendo password_hash)
app.get('/api/v1/admin/operadores', verificarToken, requerirSuperAdmin, async (req, res) => {
    try {
        const queryText = `
            SELECT id, email, rol, activo
            FROM operadores
            ORDER BY id ASC;
        `;
        const { rows } = await pool.query(queryText);
        return res.json(rows);
    } catch (err) {
        console.error('[Admin Operadores] Error al listar operadores:', err);
        return res.status(500).json({ error: "Error interno al consultar la lista de operadores." });
    }
});

// 2. POST /api/v1/admin/operadores: Crear un nuevo operador táctico
app.post('/api/v1/admin/operadores', verificarToken, requerirSuperAdmin, async (req, res) => {
    try {
        let { email, password, rol } = req.body || {};

        if (!isValidEmail(email)) {
            return res.status(400).json({ error: "Debe proporcionar un correo institucional válido." });
        }

        if (!password || typeof password !== 'string' || password.length < 6) {
            return res.status(400).json({ error: "La contraseña es requerida y debe contener al menos 6 caracteres." });
        }

        email = email.toLowerCase().trim();
        rol = (rol && typeof rol === 'string') ? rol.toUpperCase().trim() : 'OPERADOR';

        if (!['OPERADOR', 'SUPERADMIN'].includes(rol)) {
            rol = 'OPERADOR';
        }

        const passwordHash = await bcrypt.hash(password, 10);

        const insertQuery = `
            INSERT INTO operadores (email, password_hash, rol, activo)
            VALUES ($1, $2, $3, TRUE)
            RETURNING id, email, rol, activo;
        `;
        const { rows } = await pool.query(insertQuery, [email, passwordHash, rol]);

        return res.status(201).json({
            mensaje: "Operador creado con éxito.",
            operador: rows[0]
        });
    } catch (err) {
        if (err.code === '23505') { // Violación de unicidad en PostgreSQL
            return res.status(409).json({ error: "Ya existe un operador registrado con este correo electrónico." });
        }
        console.error('[Admin Operadores] Error al registrar operador:', err);
        return res.status(500).json({ error: "Error interno al registrar el nuevo operador." });
    }
});

// 3. PATCH /api/v1/admin/operadores/:id: Desactivar operador (Soft Delete)
app.patch(['/api/v1/admin/operadores/:id', '/api/v1/admin/operadores/:id/desactivar'], verificarToken, requerirSuperAdmin, async (req, res) => {
    try {
        const { id } = req.params;
        const operadorId = parseInt(id, 10);

        if (isNaN(operadorId)) {
            return res.status(400).json({ error: "Identificador de operador no válido." });
        }

        // Medida de seguridad: prevenir que el SUPERADMIN en sesión se desactive a sí mismo
        if (req.user && req.user.id === operadorId) {
            return res.status(400).json({ error: "No es posible desactivar su propia cuenta en la sesión actual." });
        }

        const updateQuery = `
            UPDATE operadores
            SET activo = FALSE
            WHERE id = $1
            RETURNING id, email, rol, activo;
        `;
        const { rows } = await pool.query(updateQuery, [operadorId]);

        if (rows.length === 0) {
            return res.status(404).json({ error: `Operador con ID ${operadorId} no encontrado.` });
        }

        return res.json({
            mensaje: `Operador ${rows[0].email} desactivado exitosamente (Soft Delete).`,
            operador: rows[0]
        });
    } catch (err) {
        console.error('[Admin Operadores] Error al desactivar operador:', err);
        return res.status(500).json({ error: "Error interno al desactivar el operador." });
    }
});

// Ruta dedicada y segura para descarga directa del APK de Android con MIME oficial
app.get(['/downloads/aegis-campus.apk', '/descargas/aegis-campus.apk'], (req, res) => {
    const apkPath = path.resolve(__dirname, '../frontend/descargas/aegis-campus.apk');
    res.download(apkPath, 'Aegis-Campus-UVM.apk', {
        headers: {
            'Content-Type': 'application/vnd.android.package-archive'
        }
    }, (err) => {
        if (err && !res.headersSent) {
            res.status(404).json({ error: "Paquete de instalación APK no encontrado." });
        }
    });
});

// Servicio de archivos estáticos (JS, CSS, imágenes) deshabilitando index automático para priorizar las rutas
const staticOptions = {
    index: false,
    setHeaders: (res, filePath) => {
        if (filePath.endsWith('.apk')) {
            res.setHeader('Content-Type', 'application/vnd.android.package-archive');
        } else if (filePath.endsWith('sw.js') || filePath.endsWith('flutter_service_worker.js')) {
            res.setHeader('Cache-Control', 'no-cache');
        } else if (filePath.endsWith('manifest.json')) {
            res.setHeader('Cache-Control', 'no-cache');
            res.setHeader('Content-Type', 'application/manifest+json; charset=utf-8');
        }
    }
};

if (hasFlutterWeb) {
    app.use(express.static(flutterWebDir, staticOptions));
}
app.use(express.static(legacyFrontendDir, staticOptions));

// Rate Limiter para reportes de emergencia
const reportLimiter = rateLimit({
    windowMs: 3 * 60 * 1000, // 3 minutos
    max: 10, // Ajustado a 10 para demos interactivas fluidas sin permitir flood
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: "Demasiados reportes enviados desde esta IP. Por favor espere un momento." }
});

// Rate Limiter independiente para polling de instrucciones IA (evita agotar reportLimiter)
const instruccionesLimiter = rateLimit({
    windowMs: 3 * 60 * 1000, // 3 minutos
    max: 60,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: "Demasiadas consultas de instrucciones desde esta IP. Por favor espere un momento." }
});

// Rate Limiter dedicado para analítica predictiva IA (protección de cuota Gemini)
const iaDiagnosticoLimiter = rateLimit({
    windowMs: 15 * 60 * 1000, // 15 minutos
    max: 6,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: "Límite de consultas de diagnóstico IA alcanzado. Espere unos minutos." }
});

// Rate Limiter para endpoints de voz (STT/TTS)
const voiceLimiter = rateLimit({
    windowMs: 3 * 60 * 1000, // 3 minutos
    max: 30,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: "Demasiadas solicitudes de voz desde esta IP. Por favor espere un momento." }
});

// Rate Limiter dedicado para autocompletado inteligente de incidentes (texto + foto)
const autocompleteLimiter = rateLimit({
    windowMs: 3 * 60 * 1000, // 3 minutos
    max: 30,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: "Demasiadas solicitudes de autocompletado IA desde esta IP. Por favor espere un momento." }
});

// Caché en memoria TTL 120s para GET /api/v1/ia/diagnostico
const DIAGNOSTICO_CACHE_TTL_MS = 120 * 1000;
let diagnosticoCache = {
    payload: null,
    expiresAt: 0
};

function invalidarCacheDiagnostico() {
    diagnosticoCache = {
        payload: null,
        expiresAt: 0
    };
}

/**
 * Retorna el expediente SOAP por defecto para visitantes o casos no registrados
 */
function obtenerExpedientePorDefecto(telefono, nombre) {
    return {
        titular: (nombre && nombre !== "Anónimo") ? nombre : "Visitante / Comunidad UVM",
        afiliacion: "Visitante / Comunidad UVM",
        estatus_poliza: "COBERTURA GENERAL RESPONSABILIDAD CIVIL CAMPUS",
        tipo_sangre: "O+",
        alergias: "Ninguna registrada (Verificar en sitio)",
        poliza: "AXA-CAMPUS-99201",
        contacto: (telefono && telefono !== "No proporcionado" && telefono !== "Anónimo") ? telefono : "No proporcionado"
    };
}

/**
 * Consulta de forma asíncrona la tabla expedientes_soap mediante consulta parametrizada.
 * Asigna un objeto por defecto si no hay resultados.
 */
async function buscarExpedienteSoap(telefono, nombre = "") {
    if (!telefono || telefono === "No proporcionado" || telefono === "Anónimo") {
        return obtenerExpedientePorDefecto(telefono, nombre);
    }

    const digitos = telefono.replace(/\D/g, '');
    try {
        const queryExp = `
            SELECT id, telefono, tipo_sangre, alergias, poliza, contacto
            FROM expedientes_soap
            WHERE telefono = $1 OR contacto = $1 OR telefono = $2 OR contacto = $2
            LIMIT 1;
        `;
        const { rows } = await pool.query(queryExp, [telefono, digitos]);

        if (rows.length > 0) {
            const exp = rows[0];
            return {
                titular: (nombre && nombre !== "Anónimo") ? nombre : "Comunidad UVM",
                afiliacion: "Comunidad UVM",
                estatus_poliza: "ACTIVA",
                tipo_sangre: exp.tipo_sangre || "No especificado",
                alergias: exp.alergias || "Ninguna registrada",
                poliza: exp.poliza || "S/N",
                contacto: exp.contacto || exp.telefono || telefono
            };
        }
    } catch (err) {
        console.error('[Database] Error al consultar expedientes_soap:', err);
    }

    return obtenerExpedientePorDefecto(telefono, nombre);
}

// Función de sanitización y limpieza de cadenas
function sanitizeString(str, maxLen = 200) {
    if (typeof str !== 'string') return '';
    return str
        .replace(/[<>]/g, '') // Elimina caracteres susceptibles de XSS
        .trim()
        .slice(0, maxLen);
}

// Bounding box UVM Campus Mérida
const CAMPUS_BOUNDS = {
    minLat: 21.0450,
    maxLat: 21.0500,
    minLng: -89.6350,
    maxLng: -89.6290
};

function validarCoordenadas(coords) {
    if (!coords || typeof coords !== 'object') {
        return {
            lat: 21.0475,
            lng: -89.6322
        };
    }
    let lat = parseFloat(coords.lat);
    let lng = parseFloat(coords.lng);

    if (isNaN(lat) || isNaN(lng) ||
        lat < CAMPUS_BOUNDS.minLat || lat > CAMPUS_BOUNDS.maxLat ||
        lng < CAMPUS_BOUNDS.minLng || lng > CAMPUS_BOUNDS.maxLng) {
        // Fallback al centro oficial del campus
        lat = 21.0475;
        lng = -89.6322;
    }

    return { lat, lng };
}

// Catálogos permitidos
const TIPOS_VALIDOS = [
    'Medica', 'Seguridad', 'Incendio', 'Accesibilidad',
    'accesibilidad', 'infraestructura_aula', 'emergencia_medica', 'seguridad', 'acoso_convivencia', 'otro'
];
const SEVERIDADES_VALIDAS = ['ALTA', 'MEDIA', 'BAJA'];
const IDIOMAS_VALIDOS = ['es', 'en', 'yua'];
const ROLES_VALIDOS = ['estudiante', 'docente', 'administrativo', 'visitante'];
const MODALIDADES_VALIDAS = ['anonimo', 'con_seguimiento'];
const MIME_IMAGEN_VALIDOS = ['image/jpeg', 'image/png', 'image/webp'];

// Ruta REST Pública: Autocompletado inteligente de incidentes (texto + foto opcional + rol + privacidad)
app.post('/api/v1/incidentes/autocompletar', autocompleteLimiter, express.json({ limit: '6mb' }), async (req, res) => {
    try {
        const body = (req.body && typeof req.body === 'object') ? req.body : {};

        const texto = typeof body.texto === 'string'
            ? body.texto.replace(/[<>]/g, '').trim().slice(0, 2000)
            : '';

        let rawImagen = typeof body.imagenBase64 === 'string' ? body.imagenBase64.trim() : '';
        let mimeDesdeDataUri = '';
        const dataUriMatch = rawImagen.match(/^data:([^;]+);base64,/i);
        if (dataUriMatch) {
            mimeDesdeDataUri = dataUriMatch[1].trim().toLowerCase();
            rawImagen = rawImagen.slice(dataUriMatch[0].length).trim();
        }

        if (!texto && !rawImagen) {
            return res.status(400).json({
                error: "Debe proporcionar texto o una imagen (imagenBase64) para autocompletar el incidente."
            });
        }

        if (rawImagen && rawImagen.length > 6 * 1024 * 1024) {
            return res.status(413).json({
                error: "La imagen excede el límite máximo permitido (6MB)."
            });
        }

        const rawIdioma = body.idioma;
        const idioma = rawIdioma === undefined || rawIdioma === null || rawIdioma === ''
            ? 'es'
            : sanitizeString(String(rawIdioma), 10).toLowerCase();
        if (!IDIOMAS_VALIDOS.includes(idioma)) {
            return res.status(400).json({
                error: "Idioma no soportado. Valores permitidos: 'es', 'en' o 'yua'."
            });
        }

        const rawRol = body.rol;
        const rol = rawRol === undefined || rawRol === null || rawRol === ''
            ? 'estudiante'
            : sanitizeString(String(rawRol), 30).toLowerCase();
        if (!ROLES_VALIDOS.includes(rol)) {
            return res.status(400).json({
                error: `Rol no válido. Valores permitidos: ${ROLES_VALIDOS.join(', ')}.`
            });
        }

        let imagenMimeType = '';
        if (rawImagen) {
            const rawMime = typeof body.imagenMimeType === 'string' && body.imagenMimeType.trim()
                ? body.imagenMimeType.split(';')[0].trim().toLowerCase()
                : (mimeDesdeDataUri || 'image/jpeg');
            if (!MIME_IMAGEN_VALIDOS.includes(rawMime)) {
                return res.status(400).json({
                    error: `Tipo MIME de imagen no válido. Valores permitidos: ${MIME_IMAGEN_VALIDOS.join(', ')}.`
                });
            }
            imagenMimeType = rawMime;
        }

        const resultado = await autocompletarIncidenteConIA({
            texto,
            idioma,
            rol,
            imagenBase64: rawImagen,
            imagenMimeType
        });

        return res.status(200).json(resultado);
    } catch (err) {
        console.error('[Gemini IA] Error en POST /api/v1/incidentes/autocompletar:', err);
        return res.status(500).json({
            error: "Error interno al autocompletar el reporte de incidente."
        });
    }
});

function normalizarTextoSimple(valor = '') {
    return String(valor || '')
        .toLowerCase()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .trim();
}

function normalizarCategoriaBorrador(valor = '') {
    const norm = normalizarTextoSimple(valor);
    if (norm === 'emergencia_medica' || norm === 'medica') return 'medica';
    if (norm === 'acoso_convivencia') return 'acoso_convivencia';
    if (norm === 'seguridad') return 'seguridad';
    if (norm === 'accesibilidad') return 'accesibilidad';
    if (norm === 'infraestructura_aula' || norm === 'infraestructura') return 'infraestructura_aula';
    if (norm === 'incendio') return 'incendio';
    if (norm === 'otro') return 'otro';
    return '';
}

function inferirAreaResponsable(tipoEmergencia = '', categoriaSugerida = '') {
    const tipoNorm = normalizarCategoriaBorrador(tipoEmergencia);
    if (tipoNorm === 'medica' || categoriaSugerida === 'Médica') return 'Enfermería';
    if (tipoNorm === 'acoso_convivencia') return 'Bienestar Estudiantil y Género';
    if (tipoNorm === 'accesibilidad' || categoriaSugerida === 'Accesibilidad') return 'Mantenimiento e Infraestructura';
    if (tipoNorm === 'infraestructura_aula') return 'Soporte TI / Aulas';
    if (tipoNorm === 'incendio' || categoriaSugerida === 'Infraestructura') return 'Mantenimiento e Infraestructura';
    return 'Seguridad Campus';
}

function construirAnalisisDesdeBorradorIA(borradorIa, {
    tipo_emergencia,
    severidad,
    zona_id,
    descripcion,
    areaResponsableLimpia,
    esBarreraFlag,
    idioma,
    nivel_lectura
}) {
    if (!borradorIa || typeof borradorIa !== 'object' || Array.isArray(borradorIa)) {
        return null;
    }

    const rawInstr = typeof borradorIa.instrucciones_inmediatas === 'string'
        ? borradorIa.instrucciones_inmediatas
        : (typeof borradorIa.instrucciones_usuario === 'string' ? borradorIa.instrucciones_usuario : '');
    const instrSan = sanitizarDatosPersonales(sanitizeString(rawInstr, 450));
    const instruccionesDefinitivas = limitarInstrucciones(instrSan.textoSanitizado, 260);
    if (instruccionesDefinitivas.length < 10) {
        return null;
    }

    const catEnviada = normalizarCategoriaBorrador(tipo_emergencia);
    if (borradorIa.categoria !== undefined && borradorIa.categoria !== null && String(borradorIa.categoria).trim() !== '') {
        const catBorrador = normalizarCategoriaBorrador(borradorIa.categoria);
        if (!catBorrador || catBorrador !== catEnviada) {
            return null;
        }
    }

    const zonaBorradorRaw = borradorIa.edificio_zona || borradorIa.zona_id || borradorIa.zona;
    if (typeof zonaBorradorRaw === 'string' && zonaBorradorRaw.trim()) {
        if (normalizarTextoSimple(zonaBorradorRaw) !== normalizarTextoSimple(zona_id)) {
            return null;
        }
    }

    const mencionaEvacuacion = /(?:15\s*m(?:etros?|eters?)?|evacu(?:a|e|ar|ate)|naachkunsaba)/i.test(instruccionesDefinitivas);
    const esEvacuable = catEnviada === 'incendio' || ((catEnviada === 'infraestructura_aula' || catEnviada === 'otro') && contieneRiesgoEvacuacion(descripcion));
    if (mencionaEvacuacion && !esEvacuable) {
        return null;
    }

    let piiCampos = false;
    const camposFaltantes = (Array.isArray(borradorIa.campos_faltantes) ? borradorIa.campos_faltantes : [])
        .map((c) => {
            const limpio = sanitizeString(String(c || ''), 120);
            const san = sanitizarDatosPersonales(limpio);
            if (san.piiSanitizada) piiCampos = true;
            return san.textoSanitizado.slice(0, 50).trim();
        })
        .filter((c) => c.length >= 2)
        .slice(0, 2);

    const rawArea = sanitizeString(typeof borradorIa.area_responsable === 'string' ? borradorIa.area_responsable : '', 80);
    const areaSan = sanitizarDatosPersonales(rawArea);
    let areaResponsable = inferirAreaResponsable(tipo_emergencia, '');
    if (AREAS_UVM_MERIDA.includes(areaSan.textoSanitizado)) {
        areaResponsable = areaSan.textoSanitizado;
    } else if (areaResponsableLimpia && AREAS_UVM_MERIDA.includes(areaResponsableLimpia)) {
        areaResponsable = areaResponsableLimpia;
    }

    const esBarrera = Boolean(
        esBarreraFlag === true ||
        borradorIa.es_barrera_accesibilidad === true ||
        catEnviada === 'accesibilidad'
    );

    const fallbackBase = generarAnalisisFallback({
        tipo_emergencia,
        severidad,
        zona_id,
        descripcion,
        es_barrera_accesibilidad: esBarrera,
        idioma,
        nivel_lectura
    });

    const urgenciaRaw = Number(borradorIa.nivel_urgencia);
    const nivelUrgencia = Number.isFinite(urgenciaRaw) && urgenciaRaw >= 1
        ? Math.min(5, Math.max(1, Math.round(urgenciaRaw)))
        : fallbackBase.nivel_urgencia;

    const piiSanitizada = Boolean(
        borradorIa.pii_sanitizada === true ||
        instrSan.piiSanitizada ||
        piiCampos ||
        areaSan.piiSanitizada
    );

    const anonimatoForzado = Boolean(
        borradorIa.anonimato_forzado === true ||
        catEnviada === 'acoso_convivencia'
    );

    const fuente = borradorIa.fuente === 'ia' ? 'ia' : 'local';

    return {
        categoria_sugerida: fallbackBase.categoria_sugerida,
        nivel_urgencia: nivelUrgencia,
        es_barrera_accesibilidad: Boolean(esBarrera || fallbackBase.es_barrera_accesibilidad),
        resumen_ejecutivo: fallbackBase.resumen_ejecutivo,
        instrucciones_usuario: instruccionesDefinitivas,
        acciones_operador: fallbackBase.acciones_operador,
        area_responsable: areaResponsable,
        campos_faltantes: camposFaltantes,
        pii_sanitizada: piiSanitizada,
        anonimato_forzado: anonimatoForzado,
        fuente
    };
}

// Ruta REST: Crear Reporte de Emergencia
app.post('/api/v1/incidentes', reportLimiter, async (req, res) => {
    try {
        let {
            nombre_reportante,
            telefono,
            correo,
            email,
            recibe_alertas,
            recibeAlertas,
            tipo_emergencia,
            categoria,
            severidad,
            prioridad,
            zona_id,
            zona,
            edificio_zona,
            coordenadas,
            descripcion,
            detalles,
            rol,
            area_responsable,
            modalidad,
            es_barrera_accesibilidad,
            alt_text_imagen,
            borrador_ia
        } = req.body || {};

        tipo_emergencia = tipo_emergencia || categoria;
        zona_id = zona_id || zona || edificio_zona;
        severidad = severidad || prioridad || "MEDIA";
        descripcion = descripcion || detalles || "";

        // Campos opcionales enriquecidos (compatibles con el schema SQL existente)
        const rolNorm = sanitizeString(typeof rol === 'string' ? rol : '', 30).toLowerCase();
        const rolValidado = ROLES_VALIDOS.includes(rolNorm) ? rolNorm : null;

        const modalidadNorm = sanitizeString(typeof modalidad === 'string' ? modalidad : '', 30).toLowerCase();
        let modalidadValidada = MODALIDADES_VALIDAS.includes(modalidadNorm) ? modalidadNorm : null;
        if (
            normalizarCategoriaBorrador(tipo_emergencia) === 'acoso_convivencia' ||
            (borrador_ia && typeof borrador_ia === 'object' && borrador_ia.anonimato_forzado === true)
        ) {
            modalidadValidada = 'anonimo';
        }

        const areaResponsableLimpia = sanitizeString(typeof area_responsable === 'string' ? area_responsable : '', 80) || null;
        const altTextImagenLimpio = sanitizeString(typeof alt_text_imagen === 'string' ? alt_text_imagen : '', 300) || null;

        let esBarreraFlag = null;
        if (es_barrera_accesibilidad === true || es_barrera_accesibilidad === 'true' || es_barrera_accesibilidad === 1) {
            esBarreraFlag = true;
        } else if (es_barrera_accesibilidad === false || es_barrera_accesibilidad === 'false' || es_barrera_accesibilidad === 0) {
            esBarreraFlag = false;
        }

        // Sanitización y valores por defecto para campos de identidad opcionales
        nombre_reportante = sanitizeString(nombre_reportante, 100);
        if (!nombre_reportante || modalidadValidada === 'anonimo') {
            nombre_reportante = "Anónimo";
        }

        telefono = sanitizeString(telefono, 30);
        if (!telefono || modalidadValidada === 'anonimo') {
            telefono = "Anónimo";
        }

        // Sanitización de correo electrónico y preferencia de alertas
        let correoSanitizado = sanitizeString(correo || email || '', 255).toLowerCase();
        if (!isValidEmail(correoSanitizado)) {
            correoSanitizado = null;
        }

        const aceptaAlertas = Boolean(
            recibe_alertas === true || recibe_alertas === 'true' || recibe_alertas === 1 ||
            recibeAlertas === true || recibeAlertas === 'true' || recibeAlertas === 1
        );

        // Si el usuario aceptó recibir alertas y proporcionó correo válido, suscribirlo
        if (aceptaAlertas && correoSanitizado) {
            try {
                await pool.query(
                    `INSERT INTO suscriptores (email)
                     SELECT $1::varchar
                     WHERE NOT EXISTS (SELECT 1 FROM suscriptores WHERE email = $1::varchar)
                     ON CONFLICT (email) DO NOTHING;`,
                    [correoSanitizado]
                );
            } catch (subErr) {
                console.warn('[Suscriptores] Error al registrar suscriptor en BD:', subErr.message);
            }
        }

        tipo_emergencia = sanitizeString(tipo_emergencia, 50);
        severidad = sanitizeString(severidad, 20).toUpperCase();
        zona_id = sanitizeString(zona_id, 100);
        descripcion = sanitizeString(descripcion, 800);

        // Validación estricta de campos obligatorios
        if (!tipo_emergencia || !zona_id) {
            return res.status(400).json({
                error: "Faltan campos obligatorios en el reporte (tipo_emergencia o zona_id)."
            });
        }

        if (!TIPOS_VALIDOS.includes(tipo_emergencia)) {
            return res.status(400).json({
                error: `Tipo de emergencia no válido. Valores permitidos: ${TIPOS_VALIDOS.join(', ')}.`
            });
        }

        if (!SEVERIDADES_VALIDAS.includes(severidad)) {
            severidad = "MEDIA";
        }

        const coordsValidadas = validarCoordenadas(coordenadas);
        const idioma = sanitizeString(req.body?.idioma || '', 10).toLowerCase() || undefined;
        const nivel_lectura = sanitizeString(req.body?.nivel_lectura || '', 30).toLowerCase() || undefined;

        const analisisDesdeBorrador = construirAnalisisDesdeBorradorIA(borrador_ia, {
            tipo_emergencia,
            severidad,
            zona_id,
            descripcion,
            areaResponsableLimpia,
            esBarreraFlag,
            idioma,
            nivel_lectura
        });

        const areaResponsableEfectiva = areaResponsableLimpia || analisisDesdeBorrador?.area_responsable || null;

        // Búsqueda asíncrona parametrizada en expedientes_soap con objeto por defecto
        const expedienteSoap = await buscarExpedienteSoap(telefono, nombre_reportante);

        // Adjuntar metadatos enriquecidos en expediente_json sin alterar el schema SQL
        const metadatosReporte = {};
        if (rolValidado) metadatosReporte.rol = rolValidado;
        if (areaResponsableEfectiva) metadatosReporte.area_responsable = areaResponsableEfectiva;
        if (modalidadValidada) metadatosReporte.modalidad = modalidadValidada;
        if (esBarreraFlag !== null) metadatosReporte.es_barrera_accesibilidad = esBarreraFlag;
        if (altTextImagenLimpio) metadatosReporte.alt_text_imagen = altTextImagenLimpio;
        if (Object.keys(metadatosReporte).length > 0) {
            expedienteSoap.metadatos_reporte = metadatosReporte;
        }

        const id = `INC-${crypto.randomUUID().slice(0, 8).toUpperCase()}`;
        const timestamp = new Date().toISOString();
        const estado = "REPORTADO";
        const descFinal = descripcion || "Sin descripción proporcionada.";

        // Inserción en la tabla incidentes incluyendo correo, recibe_alertas y analisis_ia si viene borrador_ia válido
        const insertQuery = `
            INSERT INTO incidentes (
                id, telefono, tipo_emergencia, severidad, zona_id, 
                lat, lng, descripcion, estado, timestamp, expediente_json,
                recibe_alertas, correo, analisis_ia
            ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14::jsonb)
            RETURNING *;
        `;
        const insertValues = [
            id,
            telefono,
            tipo_emergencia,
            severidad,
            zona_id,
            coordsValidadas.lat,
            coordsValidadas.lng,
            descFinal,
            estado,
            timestamp,
            JSON.stringify(expedienteSoap),
            aceptaAlertas,
            correoSanitizado,
            analisisDesdeBorrador ? JSON.stringify(analisisDesdeBorrador) : null
        ];

        const { rows: insertedRows } = await pool.query(insertQuery, insertValues);
        const nuevoIncidenteDB = insertedRows[0];

        // Construir objeto respuesta compatible con el formato requerido por el frontend
        const nuevoIncidente = {
            id: nuevoIncidenteDB.id,
            nombre_reportante,
            telefono: nuevoIncidenteDB.telefono,
            correo: nuevoIncidenteDB.correo,
            recibe_alertas: nuevoIncidenteDB.recibe_alertas,
            tipo_emergencia: nuevoIncidenteDB.tipo_emergencia,
            severidad: nuevoIncidenteDB.severidad,
            zona_id: nuevoIncidenteDB.zona_id,
            coordenadas: {
                lat: parseFloat(nuevoIncidenteDB.lat),
                lng: parseFloat(nuevoIncidenteDB.lng)
            },
            descripcion: nuevoIncidenteDB.descripcion,
            estado: nuevoIncidenteDB.estado,
            timestamp: nuevoIncidenteDB.timestamp,
            expediente_soap: nuevoIncidenteDB.expediente_json,
            analisis_ia: nuevoIncidenteDB.analisis_ia || analisisDesdeBorrador || null,
            ...(rolValidado ? { rol: rolValidado } : {}),
            ...(areaResponsableEfectiva ? { area_responsable: areaResponsableEfectiva } : {}),
            ...(modalidadValidada ? { modalidad: modalidadValidada } : {}),
            ...(esBarreraFlag !== null ? { es_barrera_accesibilidad: esBarreraFlag } : {}),
            ...(altTextImagenLimpio ? { alt_text_imagen: altTextImagenLimpio } : {})
        };

        // Invalidar caché de diagnóstico predictivo al ingresar un nuevo incidente
        invalidarCacheDiagnostico();

        // Emitir alerta en tiempo real exclusivamente a operadores autenticados en el Centro de Mando Web
        io.to('operadores').emit('nueva_alerta', nuevoIncidente);

        if (analisisDesdeBorrador) {
            // Reutiliza el análisis validado de borrador_ia sin lanzar otro analizarIncidente redundante
            setImmediate(async () => {
                io.to('operadores').emit('incidente_analizado', {
                    id: nuevoIncidente.id,
                    analisis_ia: analisisDesdeBorrador,
                    fuente_ia: analisisDesdeBorrador.fuente
                });

                try {
                    await enviarNotificacionIncidente(nuevoIncidente, analisisDesdeBorrador);
                } catch (mailErr) {
                    console.error('[Email] Error en despacho asíncrono de notificación:', mailErr);
                }
            });

            return res.status(201).json({
                mensaje: "Emergencia registrada y transmitida al Centro de Mando con éxito.",
                incidente: {
                    id: nuevoIncidente.id,
                    zona_id: nuevoIncidente.zona_id,
                    tipo_emergencia: nuevoIncidente.tipo_emergencia,
                    severidad: nuevoIncidente.severidad,
                    estado: nuevoIncidente.estado,
                    timestamp: nuevoIncidente.timestamp,
                    ...(rolValidado ? { rol: rolValidado } : {}),
                    ...(areaResponsableEfectiva ? { area_responsable: areaResponsableEfectiva } : {}),
                    ...(modalidadValidada ? { modalidad: modalidadValidada } : {}),
                    ...(esBarreraFlag !== null ? { es_barrera_accesibilidad: esBarreraFlag } : {}),
                    ...(altTextImagenLimpio ? { alt_text_imagen: altTextImagenLimpio } : {})
                },
                analisis_listo: true,
                analisis_ia: analisisDesdeBorrador,
                instrucciones_preliminares: analisisDesdeBorrador.instrucciones_usuario
            });
        }

        // Guía preliminar síncrona (<1ms) mediante motor heurístico para latencia cero cuando no hay borrador_ia
        const preliminar = generarAnalisisFallback({
            tipo_emergencia: nuevoIncidente.tipo_emergencia,
            severidad: nuevoIncidente.severidad,
            zona_id: nuevoIncidente.zona_id,
            descripcion: nuevoIncidente.descripcion,
            es_barrera_accesibilidad: esBarreraFlag === true,
            idioma,
            nivel_lectura
        });

        // Despacho en segundo plano asíncrono (sin bloquear la respuesta HTTP 201)
        setImmediate(async () => {
            let analisisPersistido = null;
            try {
                // Regla estricta de privacidad: solo se envían los campos operativos permitidos
                const { analisis_ia, fuente_ia } = await analizarIncidente({
                    tipo_emergencia: nuevoIncidente.tipo_emergencia,
                    severidad: nuevoIncidente.severidad,
                    zona_id: nuevoIncidente.zona_id,
                    descripcion: nuevoIncidente.descripcion,
                    idioma,
                    nivel_lectura
                });

                const areaInferida = areaResponsableLimpia || inferirAreaResponsable(
                    nuevoIncidente.tipo_emergencia,
                    analisis_ia.categoria_sugerida
                );
                analisisPersistido = {
                    ...analisis_ia,
                    area_responsable: areaInferida,
                    fuente: fuente_ia === 'heuristica_fallback' ? 'local' : 'ia'
                };

                // Persistir resultado validado en Neon PostgreSQL (columna JSONB)
                await pool.query(
                    'UPDATE incidentes SET analisis_ia = $1::jsonb WHERE id = $2;',
                    [JSON.stringify(analisisPersistido), nuevoIncidente.id]
                );

                // Invalidar caché para que el siguiente diagnóstico refleje el nuevo analisis_ia
                invalidarCacheDiagnostico();

                // Emitir actualización en tiempo real exclusivamente a la sala de operadores
                io.to('operadores').emit('incidente_analizado', {
                    id: nuevoIncidente.id,
                    analisis_ia: analisisPersistido,
                    fuente_ia
                });
            } catch (iaErr) {
                console.error('[Gemini IA] Error en orquestación asíncrona de triaje:', iaErr);
            }

            try {
                await enviarNotificacionIncidente(nuevoIncidente, analisisPersistido);
            } catch (mailErr) {
                console.error('[Email] Error en despacho asíncrono de notificación:', mailErr);
            }
        });

        return res.status(201).json({
            mensaje: "Emergencia registrada y transmitida al Centro de Mando con éxito.",
            incidente: {
                id: nuevoIncidente.id,
                zona_id: nuevoIncidente.zona_id,
                tipo_emergencia: nuevoIncidente.tipo_emergencia,
                severidad: nuevoIncidente.severidad,
                estado: nuevoIncidente.estado,
                timestamp: nuevoIncidente.timestamp,
                ...(rolValidado ? { rol: rolValidado } : {}),
                ...(areaResponsableEfectiva ? { area_responsable: areaResponsableEfectiva } : {}),
                ...(modalidadValidada ? { modalidad: modalidadValidada } : {}),
                ...(esBarreraFlag !== null ? { es_barrera_accesibilidad: esBarreraFlag } : {}),
                ...(altTextImagenLimpio ? { alt_text_imagen: altTextImagenLimpio } : {})
            },
            analisis_listo: false,
            instrucciones_preliminares: preliminar.instrucciones_usuario
        });
    } catch (err) {
        console.error('[Database] Error al registrar incidente:', err);
        return res.status(500).json({ error: "Error interno al registrar el incidente en la base de datos." });
    }
});

// Ruta REST Pública (ODS 10 - Puentes de oportunidad): Asistente de orientación inclusiva en lenguaje claro
app.post('/api/v1/asistente', reportLimiter, async (req, res) => {
    try {
        const rawPregunta = req.body && typeof req.body.pregunta === 'string' ? req.body.pregunta : '';
        const pregunta = sanitizeString(rawPregunta, 500);

        if (!pregunta) {
            return res.status(400).json({ error: "Debe proporcionar una pregunta válida." });
        }

        const rawPerfil = (req.body && typeof req.body.perfil === 'object' && req.body.perfil !== null)
            ? req.body.perfil
            : {};

        const perfil = {
            idioma: sanitizeString(rawPerfil.idioma || req.body?.idioma || 'es', 10).toLowerCase(),
            nivel: sanitizeString(rawPerfil.nivel || req.body?.nivel || 'sencillo', 30).toLowerCase()
        };

        const orientacion = await orientarUsuario(pregunta, perfil);
        return res.status(200).json(orientacion);
    } catch (err) {
        console.error('[Gemini IA] Error en POST /api/v1/asistente:', err);
        return res.status(500).json({ error: "Error interno al procesar la orientación." });
    }
});

function normalizarFoneticaMaya(texto = '') {
    return String(texto)
        .replace(/X/g, 'Sh')
        .replace(/x/g, 'sh')
        .replace(/([aeiouáéíóúAEIOUÁÉÍÓÚ])['’ʼ]([aeiouáéíóúAEIOUÁÉÍÓÚ])/g, '$1 $2')
        .replace(/['’ʼ]/g, '')
        .trim();
}

// Ruta REST Pública: Transcripción de audio (STT) con Gemini multimodal en es, en, yua
app.post('/api/v1/transcribir', voiceLimiter, express.json({ limit: '5mb' }), async (req, res) => {
    try {
        const rawAudio = req.body && typeof req.body.audioBase64 === 'string'
            ? req.body.audioBase64.replace(/^data:[^;]+;base64,/i, '').trim()
            : '';

        if (!rawAudio) {
            return res.status(400).json({ error: "Debe proporcionar un audioBase64 válido." });
        }

        if (rawAudio.length > 5 * 1024 * 1024) {
            return res.status(413).json({ error: "El audio excede el límite máximo permitido (5MB)." });
        }

        const rawMime = req.body && typeof req.body.mimeType === 'string'
            ? req.body.mimeType.trim().toLowerCase()
            : 'audio/webm';
        if (!rawMime.startsWith('audio/')) {
            return res.status(400).json({ error: "mimeType inválido. Debe ser de tipo audio/*." });
        }

        const rawIdioma = req.body?.idioma;
        const idioma = rawIdioma === undefined || rawIdioma === null || rawIdioma === ''
            ? 'es'
            : sanitizeString(String(rawIdioma), 10).toLowerCase();
        if (!['es', 'en', 'yua'].includes(idioma)) {
            return res.status(400).json({ error: "Idioma no soportado. Use 'es', 'en' o 'yua'." });
        }

        const resultado = await transcribirAudioConGemini({
            audioBase64: rawAudio,
            mimeType: rawMime,
            idioma
        });
        return res.status(200).json({ texto: resultado.texto });
    } catch (err) {
        console.error('[Voice STT] Error en POST /api/v1/transcribir:', err);
        const status = err.statusCode || 500;
        return res.status(status).json({ error: err.message || "Error interno al transcribir el audio." });
    }
});

// Ruta REST Pública: Síntesis de voz (TTS) en MP3 para es, en, yua (con normalización fonética maya)
app.post('/api/v1/tts', voiceLimiter, async (req, res) => {
    try {
        const rawTexto = req.body && typeof req.body.texto === 'string'
            ? req.body.texto.replace(/[<>]/g, '').trim().slice(0, 2000)
            : '';

        if (!rawTexto) {
            return res.status(400).json({ error: "Debe proporcionar un texto válido para sintetizar." });
        }

        const rawIdioma = req.body?.idioma;
        const idioma = rawIdioma === undefined || rawIdioma === null || rawIdioma === ''
            ? 'es'
            : sanitizeString(String(rawIdioma), 10).toLowerCase();
        if (!['es', 'en', 'yua'].includes(idioma)) {
            return res.status(400).json({ error: "Idioma no soportado. Use 'es', 'en' o 'yua'." });
        }

        const textoFinal = idioma === 'yua' ? normalizarFoneticaMaya(rawTexto) : rawTexto;
        if (!textoFinal) {
            return res.status(400).json({ error: "El texto normalizado está vacío." });
        }

        const ttsLang = idioma === 'en' ? 'en' : 'es';
        const slow = idioma === 'yua';

        let audioBase64;
        if (textoFinal.length > 200) {
            const segmentos = await googleTTS.getAllAudioBase64(textoFinal, {
                lang: ttsLang,
                slow,
                host: 'https://translate.google.com',
                timeout: 10000
            });
            const buffers = segmentos.map((seg) => Buffer.from(seg.base64, 'base64'));
            audioBase64 = Buffer.concat(buffers).toString('base64');
        } else {
            audioBase64 = await googleTTS.getAudioBase64(textoFinal, {
                lang: ttsLang,
                slow,
                host: 'https://translate.google.com',
                timeout: 10000
            });
        }

        return res.status(200).json({
            audioBase64,
            mimeType: 'audio/mpeg'
        });
    } catch (err) {
        console.error('[Voice TTS] Error en POST /api/v1/tts:', err);
        return res.status(502).json({ error: "No se pudo generar el audio TTS en este momento." });
    }
});

// Ruta REST: Obtener incidentes activos para el mapa desde la base de datos (Protegida con JWT)
app.get('/api/v1/incidentes/activos', verificarToken, async (req, res) => {
    try {
        const queryText = `
            SELECT id, telefono, tipo_emergencia, severidad, zona_id, 
                   lat, lng, descripcion, estado, timestamp, expediente_json, analisis_ia
            FROM incidentes
            WHERE estado IN ('REPORTADO', 'EN ATENCIÓN')
            ORDER BY timestamp DESC
            LIMIT $1;
        `;
        const { rows } = await pool.query(queryText, [50]);

        // Mapear al formato anidado esperado por el frontend
        const incidentesFormateados = rows.map(row => {
            const meta = (row.expediente_json && typeof row.expediente_json.metadatos_reporte === 'object')
                ? row.expediente_json.metadatos_reporte
                : null;
            return {
                id: row.id,
                telefono: row.telefono,
                tipo_emergencia: row.tipo_emergencia,
                severidad: row.severidad,
                zona_id: row.zona_id,
                coordenadas: {
                    lat: parseFloat(row.lat),
                    lng: parseFloat(row.lng)
                },
                descripcion: row.descripcion,
                estado: row.estado,
                timestamp: row.timestamp,
                expediente_soap: row.expediente_json,
                analisis_ia: row.analisis_ia || null,
                nombre_reportante: row.expediente_json?.titular || 'Anónimo',
                ...(meta?.rol ? { rol: meta.rol } : {}),
                ...(meta?.area_responsable ? { area_responsable: meta.area_responsable } : {}),
                ...(meta?.modalidad ? { modalidad: meta.modalidad } : {}),
                ...(typeof meta?.es_barrera_accesibilidad === 'boolean' ? { es_barrera_accesibilidad: meta.es_barrera_accesibilidad } : {}),
                ...(meta?.alt_text_imagen ? { alt_text_imagen: meta.alt_text_imagen } : {})
            };
        });

        res.json(incidentesFormateados);
    } catch (err) {
        console.error('[Database] Error al consultar incidentes activos:', err);
        res.status(500).json({ error: "Error interno al consultar incidentes activos." });
    }
});

// Ruta REST Pública (Zero-PII): Consultar instrucciones de seguridad generadas por IA para lectura TTS/reportante
app.get('/api/v1/incidentes/:id/instrucciones', instruccionesLimiter, async (req, res) => {
    try {
        const id = sanitizeString(req.params.id || '', 100);
        if (!id) {
            return res.status(400).json({ error: "Identificador de incidente no válido." });
        }

        const { rows } = await pool.query(
            'SELECT id, analisis_ia FROM incidentes WHERE id = $1 LIMIT 1;',
            [id]
        );

        if (rows.length === 0) {
            return res.status(404).json({ error: `Incidente ${id} no encontrado.` });
        }

        const ia = rows[0].analisis_ia;
        const listo = Boolean(ia && typeof ia === 'object');

        return res.json({
            id: rows[0].id,
            listo,
            analisis_ia: listo
                ? {
                    categoria_sugerida: ia.categoria_sugerida,
                    nivel_urgencia: ia.nivel_urgencia,
                    es_barrera_accesibilidad: Boolean(ia.es_barrera_accesibilidad),
                    instrucciones_usuario: ia.instrucciones_usuario,
                    ...(ia.area_responsable ? { area_responsable: ia.area_responsable } : {}),
                    ...(Array.isArray(ia.campos_faltantes) ? { campos_faltantes: ia.campos_faltantes } : {}),
                    ...(typeof ia.pii_sanitizada === 'boolean' ? { pii_sanitizada: ia.pii_sanitizada } : {}),
                    ...(typeof ia.anonimato_forzado === 'boolean' ? { anonimato_forzado: ia.anonimato_forzado } : {}),
                    ...(ia.fuente ? { fuente: ia.fuente } : {})
                }
                : null
        });
    } catch (err) {
        console.error('[Database] Error al consultar instrucciones IA del incidente:', err);
        return res.status(500).json({ error: "Error interno al consultar las instrucciones del incidente." });
    }
});

// Endpoint de Tracking de Incidentes (Ciclo de Vida: 'EN ATENCIÓN', 'RESUELTO', etc.) - Protegido con JWT
app.patch('/api/v1/incidentes/:id', verificarToken, async (req, res) => {
    try {
        const { id } = req.params;
        let { estado } = req.body || {};

        if (!estado || typeof estado !== 'string') {
            return res.status(400).json({ error: "Debe proporcionar un estado válido (ej. 'EN ATENCIÓN', 'RESUELTO')." });
        }

        estado = sanitizeString(estado, 50).toUpperCase().trim();

        const updateQuery = `
            UPDATE incidentes
            SET estado = $1
            WHERE id = $2
            RETURNING *;
        `;
        const { rows } = await pool.query(updateQuery, [estado, id]);

        if (rows.length === 0) {
            return res.status(404).json({ error: `Incidente ${id} no encontrado en la base de datos.` });
        }

        const incidenteActualizado = rows[0];
        invalidarCacheDiagnostico();

        // Emitir evento WebSocket según el ciclo de vida exclusivamente a operadores autenticados
        if (estado === 'EN ATENCIÓN') {
            io.to('operadores').emit('incidente_actualizado', incidenteActualizado);
        } else if (estado === 'RESUELTO') {
            io.to('operadores').emit('incidente_resuelto', { id: Number(id) || id });
        }

        return res.json({
            mensaje: `Incidente ${id} actualizado a '${estado}'.`,
            incidente: incidenteActualizado
        });
    } catch (err) {
        console.error('[Database] Error al actualizar estado del incidente:', err);
        return res.status(500).json({ error: "Error interno al actualizar el estado del incidente." });
    }
});

// Endpoint de Analítica Predictiva IA del Campus (Protegido con JWT + Rate Limit + Caché TTL 120s)
app.get(['/api/v1/ia/diagnostico', '/api/v1/diagnostico'], verificarToken, iaDiagnosticoLimiter, async (req, res) => {
    try {
        const ahora = Date.now();
        if (diagnosticoCache.payload && ahora < diagnosticoCache.expiresAt) {
            return res.json({
                ...diagnosticoCache.payload,
                cache_hit: true
            });
        }

        // Consulta estrictamente anonimizada de los últimos 20 incidentes (Zero-PII)
        const queryUltimos = `
            SELECT id, tipo_emergencia, severidad, zona_id,
                   descripcion, estado, timestamp, analisis_ia
            FROM incidentes
            ORDER BY timestamp DESC
            LIMIT 20;
        `;
        const { rows } = await pool.query(queryUltimos);
        const { diagnostico, fuente } = await generarDiagnosticoCampus(rows);

        const payloadBase = {
            generado_en: new Date().toISOString(),
            muestra_analizada: rows.length,
            fuente,
            diagnostico
        };

        diagnosticoCache = {
            payload: payloadBase,
            expiresAt: Date.now() + DIAGNOSTICO_CACHE_TTL_MS
        };

        return res.json({
            ...payloadBase,
            cache_hit: false
        });
    } catch (err) {
        console.error('[Gemini IA] Error al generar diagnóstico predictivo:', err);
        return res.status(500).json({ error: "Error interno al generar el diagnóstico predictivo del campus." });
    }
});

// Endpoint Directo para Suscripción de Alertas por Correo (Ruta 100% PÚBLICA con rate limit)
app.post(['/api/v1/suscriptores', '/api/v1/comunidad/suscribir'], subscriberLimiter, async (req, res) => {
    try {
        const rawEmail = req.body ? (req.body.email || req.body.correo || '') : '';
        const email = rawEmail.toString().trim().toLowerCase();

        if (!isValidEmail(email)) {
            return res.status(400).json({ ok: false, error: "Por favor proporciona un correo electrónico válido." });
        }

        const emailLimpio = sanitizeString(email, 255);

        const insertQuery = `
            INSERT INTO suscriptores (email)
            SELECT $1::varchar
            WHERE NOT EXISTS (SELECT 1 FROM suscriptores WHERE email = $1::varchar)
            ON CONFLICT (email) DO NOTHING;
        `;
        await pool.query(insertQuery, [emailLimpio]);

        return res.status(200).json({
            ok: true,
            mensaje: "Suscripción activada con éxito.",
            email: emailLimpio
        });
    } catch (err) {
        console.error('[Database] Error al registrar suscriptor:', err);
        return res.status(500).json({ ok: false, error: "Error interno al procesar la suscripción." });
    }
});

// Ruta especial para la Expo: Limpiar el tablero y archivar incidentes (Protegida con JWT + SUPERADMIN)
app.post('/api/v1/expo/reset', verificarToken, requerirSuperAdmin, async (req, res) => {
    try {
        await pool.query(
            "UPDATE incidentes SET estado = 'ARCHIVADO' WHERE estado IN ('REPORTADO', 'EN ATENCIÓN');"
        );
        invalidarCacheDiagnostico();
        io.to('operadores').emit('limpiar_mapa', {});
        return res.json({ mensaje: "Tablero reiniciado y registros archivados con éxito." });
    } catch (dbErr) {
        console.error('[Database] Error al archivar incidentes en PostgreSQL:', dbErr.message);
        return res.status(500).json({ error: "Error interno al archivar los incidentes en la base de datos." });
    }
});

// Endpoint SOAP (XML): Consulta asíncrona a expedientes_soap con datos reales
app.post('/soap/ExpedienteMedicoService', async (req, res) => {
    try {
        let telefono = '';
        let matricula = '';

        // Extracción de parámetros si se recibe JSON
        if (typeof req.body === 'object' && req.body !== null) {
            telefono = req.body.telefono || req.body.contacto || req.body.phone || '';
            matricula = req.body.matricula || '';
        } else if (typeof req.body === 'string') {
            // Extracción mediante expresiones regulares en caso de XML SOAP
            const telMatch = req.body.match(/<(?:med:)?(?:Telefono|Contacto|telefono|contacto)>(.*?)<\/(?:med:)?(?:Telefono|Contacto|telefono|contacto)>/i);
            if (telMatch && telMatch[1]) {
                telefono = telMatch[1].trim();
            }
            const matMatch = req.body.match(/<(?:med:)?(?:Matricula|matricula)>(.*?)<\/(?:med:)?(?:Matricula|matricula)>/i);
            if (matMatch && matMatch[1]) {
                matricula = matMatch[1].trim();
            }
        }

        // Parámetros por query string como fallback
        if (!telefono && req.query) {
            telefono = req.query.telefono || req.query.contacto || '';
            matricula = matricula || req.query.matricula || '';
        }

        telefono = sanitizeString(telefono, 30);
        matricula = sanitizeString(matricula, 30);

        // Búsqueda asíncrona en la base de datos
        const expediente = await buscarExpedienteSoap(telefono);

        const xmlResponse = `<?xml version="1.0" encoding="UTF-8"?>
<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/" xmlns:med="http://aegiscampus.uvm.edu.mx/ws/medicos">
   <soapenv:Body>
      <med:ConsultarExpedienteResponse>
         <med:Titular>${expediente.titular || 'Visitante / Comunidad UVM'}</med:Titular>
         <med:Afiliacion>${expediente.afiliacion || 'Visitante / Comunidad UVM'}</med:Afiliacion>
         <med:EstatusPoliza>${expediente.estatus_poliza || 'ACTIVA'}</med:EstatusPoliza>
         <med:TipoSangre>${expediente.tipo_sangre || 'No registrado'}</med:TipoSangre>
         <med:AlergiasCriticas>${expediente.alergias || 'Ninguna registrada'}</med:AlergiasCriticas>
         <med:PolizaSeguro>${expediente.poliza || 'S/N'}</med:PolizaSeguro>
         <med:ContactoEmergencia>${expediente.contacto || 'No proporcionado'}</med:ContactoEmergencia>
      </med:ConsultarExpedienteResponse>
   </soapenv:Body>
</soapenv:Envelope>`;
        
        res.setHeader('Content-Type', 'text/xml');
        res.send(xmlResponse);
    } catch (err) {
        console.error('[Database] Error en endpoint SOAP:', err);
        res.status(500).setHeader('Content-Type', 'text/xml').send(`<?xml version="1.0" encoding="UTF-8"?>
<soapenv:Envelope xmlns:soapenv="http://schemas.xmlsoap.org/soap/envelope/">
   <soapenv:Body>
      <soapenv:Fault>
         <faultcode>soapenv:Server</faultcode>
         <faultstring>Error al consultar expediente médico en la base de datos.</faultstring>
      </soapenv:Fault>
   </soapenv:Body>
</soapenv:Envelope>`);
    }
});

// Manejador 404 / fallback SPA explícito al final de todas las rutas y estáticos
app.use((req, res) => {
    if (req.path.startsWith('/api/') || req.path.startsWith('/soap/')) {
        return res.status(404).json({ error: "Recurso API no encontrado." });
    }
    if (hasFlutterWeb && req.method === 'GET') {
        return res.sendFile(path.join(flutterWebDir, 'index.html'));
    }
    return res.status(404).sendFile(path.resolve(__dirname, '../frontend/reportar.html'));
});

/**
 * Extrae una cookie específica del encabezado HTTP Cookie del handshake de Socket.io
 */
function obtenerCookieDeHeader(cookieHeader, nombre) {
    if (!cookieHeader || typeof cookieHeader !== 'string') return null;
    const partes = cookieHeader.split(';');
    for (const parte of partes) {
        const idx = parte.indexOf('=');
        if (idx === -1) continue;
        const clave = parte.slice(0, idx).trim();
        if (clave === nombre) {
            return decodeURIComponent(parte.slice(idx + 1).trim());
        }
    }
    return null;
}

// Gestión de conexiones de Socket.io con autenticación JWT por cookie
io.on('connection', (socket) => {
    const cookieToken = obtenerCookieDeHeader(socket.handshake.headers.cookie, 'token');
    const authToken = socket.handshake.auth && socket.handshake.auth.token;
    const token = cookieToken || authToken;

    if (token) {
        try {
            const decoded = jwt.verify(token, JWT_SECRET);
            socket.user = decoded;
            socket.join('operadores');
            console.log(`[Socket.io] Operador autenticado conectado: ${socket.id} (${decoded.email})`);
        } catch (err) {
            console.warn(`[Socket.io] Conexión con token inválido rechazada de sala operadores: ${socket.id}`);
        }
    } else {
        console.log(`[Socket.io] Cliente sin sesión conectado (sin acceso a sala operadores): ${socket.id}`);
    }

    socket.on('disconnect', () => {
        console.log(`[Socket.io] Cliente desconectado: ${socket.id}`);
    });
});

const PORT = process.env.PORT || 3000;

async function startServer() {
    try {
        await initDB();
    } catch (err) {
        console.error('[Aegis Campus] Error inicializando base de datos:', err);
    }

    server.listen(PORT, () => {
        console.log(`[Aegis Campus] Servidor activo en http://localhost:${PORT}`);
    });
}

startServer();