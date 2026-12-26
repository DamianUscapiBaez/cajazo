{{flutter_js}}
{{flutter_build_config}}

// Pantalla de carga: se retira cuando Flutter dibuja el primer cuadro.
(() => {
  const boot = document.getElementById('boot');
  if (!boot) return;
  const slow = setTimeout(() => {
    document.getElementById('boot-help').hidden = false;
    const retry = document.getElementById('boot-retry');
    retry.hidden = false;
    retry.onclick = () => location.reload();
  }, 20000);
  let done = false;
  const finish = () => {
    if (done) return;
    done = true;
    clearTimeout(slow);
    observer.disconnect();
    boot.style.opacity = '0';
    setTimeout(() => boot.remove(), 220);
  };
  // Respaldo: detecta la vista de Flutter si el evento no llegara.
  const observer = new MutationObserver(() => {
    if (document.querySelector('flutter-view, flt-glass-pane')) setTimeout(finish, 1500);
  });
  observer.observe(document.body, {childList: true, subtree: true});
  addEventListener('flutter-first-frame', finish, {once: true});
})();

// Los recursos de dibujo se sirven junto a la app, no desde un CDN externo.
_flutter.loader.load({config: {canvasKitBaseUrl: 'canvaskit/'}});

// Modo sin conexión y aviso de versión nueva. Nunca se recarga sola: el
// carrito en curso vive en memoria y se perdería.
if ('serviceWorker' in navigator && _flutter.buildConfig.builds.some(
    (b) => b.compileTarget === 'dart2js' && b.mainJsPath === 'main.dart.js')) {
  const notice = document.getElementById('update');
  const offer = (worker) => {
    notice.hidden = false;
    document.getElementById('update-later').onclick = () => { notice.hidden = true; };
    document.getElementById('update-now').onclick = () => {
      navigator.serviceWorker.addEventListener('controllerchange',
        () => location.reload(), {once: true});
      worker.postMessage('activate');
    };
  };
  navigator.serviceWorker.register('pos_offline.js', {updateViaCache: 'none'}).then((reg) => {
    const watch = (worker) => worker && worker.addEventListener('statechange', () => {
      if (worker.state === 'installed' && navigator.serviceWorker.controller) offer(worker);
    });
    if (reg.waiting && navigator.serviceWorker.controller) offer(reg.waiting);
    watch(reg.installing);
    reg.addEventListener('updatefound', () => watch(reg.installing));
    // Una caja puede quedar abierta todo el día: busca novedades cada hora.
    setInterval(() => reg.update().catch(() => {}), 60 * 60 * 1000);
  }).catch(() => console.warn('Cajazo: no se pudo preparar el modo sin conexión.'));
}
