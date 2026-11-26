/**
 * Aegis Campus - Service Worker Ligero (PWA App Shell)
 * Caché segura únicamente para la interfaz pública; exclusión estricta de APIs,
 * WebSockets, SOAP y rutas protegidas por JWT.
 */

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

const NETWORK_ONLY_PREFIXES = [
    '/api/',
    '/socket.io/',
    '/soap/',
    '/centro-mando',
    '/dashboard.html',
    '/downloads/',
    '/descargas/',
    '/healthz'
];

function esRutaExcluida(pathname) {
    return NETWORK_ONLY_PREFIXES.some((prefix) => pathname === prefix || pathname.startsWith(prefix));
}

function esActivoEstaticoPropio(pathname) {
    return (
        pathname === '/manifest.json' ||
        pathname.startsWith('/css/') ||
        pathname.startsWith('/js/') ||
        pathname.startsWith('/img/icons/')
    );
}

self.addEventListener('install', (event) => {
    event.waitUntil(
        caches
            .open(CACHE_VERSION)
            .then((cache) => cache.addAll(APP_SHELL_ASSETS))
            .then(() => self.skipWaiting())
    );
});

self.addEventListener('activate', (event) => {
    event.waitUntil(
        caches
            .keys()
            .then((keys) =>
                Promise.all(
                    keys
                        .filter((key) => key !== CACHE_VERSION)
                        .map((key) => caches.delete(key))
                )
            )
            .then(() => self.clients.claim())
    );
});

self.addEventListener('fetch', (event) => {
    const req = event.request;

    // 1. Bypass total para métodos distintos a GET (POST, PATCH, DELETE, etc.)
    if (req.method !== 'GET') return;

    const url = new URL(req.url);

    // 2. Solo interceptar peticiones HTTP/HTTPS del mismo origen
    if (url.origin !== self.location.origin) return;

    // 3. Exclusión estricta (Network Only): APIs, Socket.io, SOAP, Centro de Mando, APK
    if (esRutaExcluida(url.pathname)) return;

    // 4. Navegación HTML pública ('/' y '/login'): Network-First con fallback a App Shell
    if (req.mode === 'navigate' || url.pathname === '/' || url.pathname === '/login') {
        event.respondWith(
            fetch(req)
                .then((networkRes) => {
                    if (networkRes && networkRes.ok && networkRes.type === 'basic') {
                        const resClone = networkRes.clone();
                        caches.open(CACHE_VERSION).then((cache) => cache.put(req, resClone));
                    }
                    return networkRes;
                })
                .catch(async () => {
                    const cachedExact = await caches.match(req);
                    if (cachedExact) return cachedExact;
                    if (url.pathname === '/login') {
                        return (await caches.match('/login.html')) || (await caches.match('/'));
                    }
                    return (await caches.match('/')) || (await caches.match('/reportar.html'));
                })
        );
        return;
    }

    // 5. Activos estáticos propios (/css/, /js/, /img/icons/, /manifest.json): Stale-While-Revalidate
    if (esActivoEstaticoPropio(url.pathname)) {
        event.respondWith(
            caches.open(CACHE_VERSION).then(async (cache) => {
                const cached = await cache.match(req);
                const networkPromise = fetch(req)
                    .then((networkRes) => {
                        if (networkRes && networkRes.ok && networkRes.type === 'basic') {
                            cache.put(req, networkRes.clone());
                        }
                        return networkRes;
                    })
                    .catch(() => null);

                return cached || networkPromise;
            })
        );
    }
});
