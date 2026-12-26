/* Aplicación sin conexión. Guarda solo los archivos de la app: nunca peticiones
   autenticadas, respuestas de API ni imágenes de usuarios.

   tool/stamp_web.py escribe la versión y la lista real de archivos después de
   `flutter build web`. Cada versión usa su propia caché y se entrega completa,
   así nunca se mezclan archivos de dos versiones. */
const BUILD = '__BUILD__';
const FILES = [/*__FILES__*/];
const STAMPED = FILES.length > 0;
const PREFIX = 'pos-pro-shell-';
const CACHE = PREFIX + BUILD;
const scope = new URL(self.registration.scope);
const INDEX = new URL('index.html', scope).href;
const urls = new Set(FILES.map((file) => new URL(file, scope).href));

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    if (!STAMPED) return self.skipWaiting();
    const cache = await caches.open(CACHE);
    // `reload` evita que la caché HTTP entregue un archivo de la versión anterior.
    await cache.addAll([...urls].map((url) => new Request(url, {cache: 'reload'})));
    // Las versiones 1.14 o anteriores no saben pedir la actualización.
    if (await caches.has('pos-pro-shell-light-3')) await self.skipWaiting();
  })());
});

self.addEventListener('message', (event) => {
  if (event.data === 'activate') self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith(PREFIX) && key !== CACHE) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  // Sin sello no se guarda nada: siempre se usa la red.
  if (!STAMPED || req.method !== 'GET' || req.headers.has('authorization')) return;
  const url = new URL(req.url);
  if (url.origin !== location.origin) return;
  url.search = '';
  url.hash = '';
  const page = req.mode === 'navigate' && (url.href === scope.href || url.href === INDEX);
  const key = page ? INDEX : url.href;
  if (!urls.has(key)) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    return (await cache.match(key)) || fetch(req);
  })());
});
