/* ==========================================================
   TDV Connect · Escáner de código de barras con la cámara
   - Usa BarcodeDetector nativo si el navegador lo tiene,
     si no, ZXing (incluido en el proyecto como WebJar, sin CDN).
   - Los lectores USB/Bluetooth no necesitan esto: escriben el
     código como un teclado y terminan con Enter.
   ========================================================== */
(function () {
  const ZXING_URL = '/webjars/zxing__library/0.21.3/umd/index.min.js';
  let modal, video, estado, stream, zxingReader, activo = false;

  function cargarZxing() {
    if (window.ZXing) return Promise.resolve();
    return new Promise((ok, mal) => {
      const s = document.createElement('script');
      s.src = ZXING_URL; s.onload = ok; s.onerror = () => mal(new Error('No se pudo cargar el lector'));
      document.head.appendChild(s);
    });
  }

  function construirModal() {
    modal = document.createElement('div');
    modal.className = 'esc-modal';
    modal.setAttribute('role', 'dialog');
    modal.setAttribute('aria-modal', 'true');
    modal.setAttribute('aria-label', 'Escanear código de barras');
    modal.innerHTML = `
      <div class="esc-caja">
        <div class="esc-cab"><strong>Escanear código</strong><button type="button" class="esc-cerrar" aria-label="Cerrar">✕</button></div>
        <div class="esc-visor"><video playsinline muted></video><div class="esc-marco"><span class="esc-laser"></span></div></div>
        <p class="esc-estado">Iniciando cámara…</p>
        <p class="esc-ayuda">Centra el código de barras dentro del recuadro. También puedes escribirlo a mano.</p>
      </div>`;
    document.body.appendChild(modal);
    video = modal.querySelector('video');
    estado = modal.querySelector('.esc-estado');
    modal.querySelector('.esc-cerrar').addEventListener('click', cerrar);
    modal.addEventListener('click', e => { if (e.target === modal) cerrar(); });
    document.addEventListener('keydown', e => { if (e.key === 'Escape' && activo) cerrar(); });

    const css = document.createElement('style');
    css.textContent = `
      .esc-modal{position:fixed;inset:0;background:rgba(4,10,20,.78);backdrop-filter:blur(4px);display:none;place-items:center;z-index:50}
      .esc-modal.abierto{display:grid}
      .esc-caja{width:min(440px,92vw);background:#0f1d31;border:1px solid var(--lamp,#ee6a2c);border-radius:16px;padding:1rem;color:#e8eef6;box-shadow:0 0 50px -10px var(--lamp,#ee6a2c)}
      .esc-cab{display:flex;justify-content:space-between;align-items:center;margin-bottom:.7rem}
      .esc-cerrar{background:none;border:1px solid #2a4366;color:#e8eef6;border-radius:8px;width:32px;height:32px;cursor:pointer}
      .esc-visor{position:relative;border-radius:12px;overflow:hidden;background:#000;aspect-ratio:4/3}
      .esc-visor video{width:100%;height:100%;object-fit:cover;display:block}
      .esc-marco{position:absolute;left:10%;right:10%;top:30%;bottom:30%;border:2px solid var(--lamp,#ee6a2c);border-radius:10px;box-shadow:0 0 0 999px rgba(0,0,0,.35)}
      .esc-laser{position:absolute;left:4%;right:4%;top:50%;height:2px;background:#ff3b3b;box-shadow:0 0 8px #ff3b3b;animation:escL 1.4s ease-in-out infinite alternate}
      @keyframes escL{from{top:12%}to{top:88%}}
      .esc-estado{margin:.7rem 0 .2rem;font-size:.9rem}
      .esc-ayuda{font-size:.75rem;color:#8396ae}
      .esc-ok .esc-marco{border-color:#4ade80;box-shadow:0 0 0 999px rgba(0,0,0,.35),0 0 30px #4ade80}`;
    document.head.appendChild(css);
  }

  function pitido() {
    try {
      const a = new (window.AudioContext || window.webkitAudioContext)();
      const o = a.createOscillator(), g = a.createGain();
      o.frequency.value = 1760; o.type = 'square';
      g.gain.setValueAtTime(.08, a.currentTime); g.gain.exponentialRampToValueAtTime(.0001, a.currentTime + .15);
      o.connect(g).connect(a.destination); o.start(); o.stop(a.currentTime + .16);
    } catch (e) { /* sin audio */ }
    if (navigator.vibrate) navigator.vibrate(80);
  }

  function detener() {
    activo = false;
    if (zxingReader) { try { zxingReader.reset(); } catch (e) {} zxingReader = null; }
    if (stream) { stream.getTracks().forEach(t => t.stop()); stream = null; }
  }

  function cerrar() {
    detener();
    if (modal) { modal.classList.remove('abierto', 'esc-ok'); }
  }

  async function abrir(onCodigo) {
    if (!modal) construirModal();
    modal.classList.add('abierto');
    modal.classList.remove('esc-ok');
    estado.textContent = 'Iniciando cámara…';
    activo = true;

    const encontrado = (texto) => {
      if (!activo || !texto) return;
      activo = false;
      pitido();
      modal.classList.add('esc-ok');
      estado.textContent = '✔ Código leído: ' + texto;
      setTimeout(() => { cerrar(); onCodigo(texto.trim()); }, 450);
    };

    if (!window.isSecureContext || !navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      estado.textContent = 'La cámara solo funciona en https:// o en localhost. Usa el lector o escribe el código.';
      return;
    }
    try {
      const formatosNativos = ('BarcodeDetector' in window) ? await BarcodeDetector.getSupportedFormats() : [];
      if (formatosNativos.includes('code_128')) {
        stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' }, audio: false });
        video.srcObject = stream; await video.play();
        const det = new BarcodeDetector({ formats: ['code_128', 'code_39', 'ean_13', 'qr_code'].filter(f => formatosNativos.includes(f)) });
        estado.textContent = 'Buscando código… (detector del navegador)';
        const ciclo = async () => {
          if (!activo) return;
          try { const r = await det.detect(video); if (r.length) return encontrado(r[0].rawValue); } catch (e) {}
          requestAnimationFrame(ciclo);
        };
        ciclo();
      } else {
        await cargarZxing();
        zxingReader = new ZXing.BrowserMultiFormatReader();
        estado.textContent = 'Buscando código…';
        await zxingReader.decodeFromConstraints({ video: { facingMode: 'environment' } }, video,
          (res) => { if (res) encontrado(res.getText()); });
      }
    } catch (e) {
      const msg = e && e.name === 'NotAllowedError' ? 'Permiso de cámara denegado.'
                : e && e.name === 'NotFoundError' ? 'No se encontró una cámara.'
                : 'No se pudo usar la cámara.';
      estado.textContent = msg + ' Usa el lector o escribe el código.';
      detener();
    }
  }

  window.TdvEscaner = { abrir, cerrar };
})();
