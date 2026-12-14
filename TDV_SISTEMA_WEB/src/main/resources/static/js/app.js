/* ==========================================================
   TDV Connect · módulos del operario (SPA ligera sin frameworks)
   ========================================================== */
(function () {
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const csrf = { h: $('meta[name=_csrf_header]').content, t: $('meta[name=_csrf]').content };
  const fecha = v => v ? new Date(String(v).replace(' ', 'T')).toLocaleString('es-PE', { dateStyle: 'medium', timeStyle: 'short' }) : '–';
  const dia = v => v ? new Date(String(v) + 'T00:00:00').toLocaleDateString('es-PE', { day: '2-digit', month: 'short', year: 'numeric' }) : '–';
  const txt = s => String(s || '').replace(/_/g, ' ');

  function toast(msg) { const t = $('#toast'); t.textContent = msg; t.classList.add('show'); setTimeout(() => t.classList.remove('show'), 2800); }

  async function api(url, opts = {}) {
    const o = { headers: { 'Accept': 'application/json' }, ...opts };
    if (o.body) { o.headers['Content-Type'] = 'application/json'; o.headers[csrf.h] = csrf.t; o.body = JSON.stringify(o.body); }
    const r = await fetch(url, o);
    if (r.status === 401) { toast('Tu sesión expiró. Vuelve a escanear tu fotocheck.'); setTimeout(() => location.href = '/login', 1200); throw new Error('401'); }
    const data = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(data.error || 'Error inesperado');
    return data;
  }

  /* ---------------- Color elegido en el login ---------------- */
  try { const c = JSON.parse(localStorage.getItem('tdvColor')); if (c && c.hex) { $('#prendaChip').style.background = c.hex; $('#prendaChip').title = 'Tu color: ' + c.nombre; } } catch (e) {}

  /* ---------------- Reloj y turno ---------------- */
  function reloj() {
    const d = new Date();
    $('#reloj').textContent = d.toLocaleTimeString('es-PE', { hour: '2-digit', minute: '2-digit' });
    const h = d.getHours();
    $('#turno').textContent = h >= 6 && h < 14 ? 'Turno mañana' : h >= 14 && h < 22 ? 'Turno tarde' : 'Turno noche';
  }
  reloj(); setInterval(reloj, 30000);

  /* ---------------- Navegación ---------------- */
  const nombres = { inicio: 'Inicio', ordenes: 'Mis órdenes', procedimientos: 'Procedimientos', seguimiento: 'Seguimiento', incidencias: 'Incidencias', asistente: 'Asistente IA' };
  const cargado = {};
  function ir() {
    const [mod, arg] = (location.hash.slice(1) || 'inicio').split('/');
    const m = nombres[mod] ? mod : 'inicio';
    $$('.mod').forEach(s => s.classList.toggle('visible', s.dataset.mod === m));
    $$('#menu a').forEach(a => a.classList.toggle('activo', a.dataset.mod === m));
    $('#miga').textContent = nombres[m];
    $('#side').classList.remove('abierta'); $('#velo').classList.remove('visible');
    const init = { inicio: cargarInicio, ordenes: cargarOrdenes, procedimientos: cargarProc, seguimiento: initSeg, incidencias: cargarInc, asistente: () => $('#pregunta').focus() }[m];
    if (m === 'seguimiento' && arg) { initSeg(); consultarSeg(decodeURIComponent(arg)); }
    else if (init && (!cargado[m] || m === 'inicio')) init();
    cargado[m] = true;
  }
  window.addEventListener('hashchange', ir);
  $('#hamb').addEventListener('click', () => { $('#side').classList.add('abierta'); $('#velo').classList.add('visible'); });
  $('#velo').addEventListener('click', () => { $('#side').classList.remove('abierta'); $('#velo').classList.remove('visible'); });

  /* ---------------- INICIO ---------------- */
  function contar(el, fin) {
    const ini = performance.now(), dur = 700;
    const paso = t => { const p = Math.min(1, (t - ini) / dur); el.textContent = Math.round(fin * (1 - Math.pow(1 - p, 3))); if (p < 1) requestAnimationFrame(paso); };
    requestAnimationFrame(paso);
  }
  async function cargarInicio() {
    try {
      const r = await api('/api/resumen');
      $$('#kpis [data-k]').forEach(b => contar(b, Number(r[b.dataset.k] || 0)));
      $('#badgeOrdenes').textContent = r.ordenes_area || '';
      $('#badgeInc').textContent = r.incidencias_abiertas || '';
      $('#consultasHoy').textContent = (r.consultas_hoy || 0) + ' consultas hoy · avance promedio del área ' + (r.avance_promedio || 0) + '%';
      const acc = await api('/api/accesos');
      const metodos = { CAMARA: '📷 Fotocheck · cámara', LECTOR: '▥ Fotocheck · lector', MANUAL: '⌨ Fotocheck · digitado', PASSWORD: '🔑 Contraseña' };
      $('#tablaAccesos tbody').innerHTML = acc.map(a => `<tr><td>${fecha(a.fecha)}</td>
        <td><span class="estado ${a.resultado === 'RECHAZADO' ? 'e-DETENIDO' : a.resultado === 'SALIDA' ? 'e-PROGRAMADO' : 'e-TERMINADO'}">${txt(a.resultado)}</span>${a.motivo ? ' <small>' + esc(a.motivo) + '</small>' : ''}</td>
        <td>${metodos[a.metodo] || esc(a.metodo)}</td><td>${esc(a.ip || '–')}</td></tr>`).join('') || '<tr><td colspan="4">Sin registros</td></tr>';
    } catch (e) { if (e.message !== '401') toast(e.message); }
  }

  /* ---------------- MIS ÓRDENES ---------------- */
  let ordenes = [], filtroOrden = 'todas';
  async function cargarOrdenes() {
    $('#listaOrdenes').innerHTML = '<div class="vacio">Cargando órdenes…</div>';
    try { ordenes = await api('/api/ordenes'); pintarOrdenes(); llenarPedidos(); }
    catch (e) { $('#listaOrdenes').innerHTML = `<div class="vacio">${esc(e.message)}</div>`; }
  }
  function pintarOrdenes() {
    const q = $('#buscaOrden').value.trim().toLowerCase();
    const lista = ordenes.filter(o =>
      (filtroOrden === 'todas' || o.estado === filtroOrden) &&
      (!q || (o.codigo + ' ' + o.prenda).toLowerCase().includes(q)));
    $('#listaOrdenes').innerHTML = lista.map(o => `
      <article class="orden">
        <div class="fila"><code>${esc(o.codigo)}</code><span class="estado e-${esc(o.estado)}">${txt(o.estado)}</span></div>
        <div class="prenda">${esc(o.prenda)}</div>
        <div class="meta">${Number(o.cantidad).toLocaleString('es-PE')} prendas · Cliente: ${esc(o.cliente)}</div>
        <div class="fila meta"><span>Fuente: ${esc(o.fuente)}</span><b>${Number(o.avance_pct)}%</b></div>
        <div class="barra"><span data-w="${Number(o.avance_pct)}"></span></div>
        <div class="fila meta"><span class="dias ${o.dias_para_entrega < 10 ? 'urge' : ''}">Entrega ${dia(o.fecha_entrega)} (${o.dias_para_entrega} días)</span>
          <a class="btn-sec" href="#seguimiento/${encodeURIComponent(o.codigo)}">Seguimiento →</a></div>
      </article>`).join('') || '<div class="vacio">No hay órdenes con ese filtro.</div>';
    requestAnimationFrame(() => $$('#listaOrdenes .barra span').forEach(s => s.style.width = s.dataset.w + '%'));
  }
  $$('#filtrosOrdenes button').forEach(b => b.addEventListener('click', () => {
    filtroOrden = b.dataset.f; $$('#filtrosOrdenes button').forEach(x => x.setAttribute('aria-pressed', x === b)); pintarOrdenes();
  }));
  $('#buscaOrden').addEventListener('input', pintarOrdenes);
  function llenarPedidos() {
    $('#dlPedidos').innerHTML = ordenes.map(o => `<option value="${esc(o.codigo)}">${esc(o.prenda)}</option>`).join('');
    $('#chipsSeg').innerHTML = ordenes.map(o => `<button type="button" data-c="${esc(o.codigo)}">${esc(o.codigo)}</button>`).join('');
  }
  $('#chipsSeg').addEventListener('click', e => { const c = e.target.dataset.c; if (c) consultarSeg(c); });

  /* ---------------- PROCEDIMIENTOS ---------------- */
  let procs = [];
  async function cargarProc() {
    $('#listaProc').innerHTML = '<div class="vacio">Cargando procedimientos…</div>';
    try { procs = await api('/api/procedimientos'); pintarProc(); }
    catch (e) { $('#listaProc').innerHTML = `<div class="vacio">${esc(e.message)}</div>`; }
  }
  const pasos = c => String(c).split(/\s*\d+\)\s*/).filter(Boolean);
  function resaltar(t, q) { const s = esc(t); if (!q) return s; return s.replace(new RegExp('(' + q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ')', 'gi'), '<mark>$1</mark>'); }
  function pintarProc() {
    const q = $('#buscaProc').value.trim(), solo = $('#soloArea').checked;
    const lista = procs.filter(p => (!solo || Number(p.es_mi_area)) &&
      (!q || (p.codigo + p.titulo + p.contenido + p.area).toLowerCase().includes(q.toLowerCase())));
    $('#listaProc').innerHTML = lista.map((p, i) => `
      <details ${i === 0 && q ? 'open' : ''}>
        <summary><code>${esc(p.codigo)}</code><b>${resaltar(p.titulo, q)}</b><small>${esc(p.area)} · v${esc(p.version_procedimiento)}</small></summary>
        <ol class="pasos">${pasos(p.contenido).map(x => `<li>${resaltar(x, q)}</li>`).join('')}</ol>
        <p class="fuente">Fuente: ${esc(p.fuente)} (${txt(p.tipo_fuente).toLowerCase()}) v${esc(p.version_fuente)} · vigente desde ${dia(p.fecha_vigencia)}</p>
      </details>`).join('') || `<div class="vacio">Sin resultados. ${solo ? 'Desmarca “Solo mi área” o ' : ''}pregunta al <a href="#asistente"><b>Asistente IA</b></a>.</div>`;
  }
  $('#buscaProc').addEventListener('input', pintarProc);
  $('#soloArea').addEventListener('change', pintarProc);

  /* ---------------- SEGUIMIENTO ---------------- */
  function initSeg() { if (!ordenes.length) api('/api/ordenes').then(o => { ordenes = o; llenarPedidos(); }).catch(() => {}); $('#codSeg').focus(); }
  async function consultarSeg(codigo) {
    codigo = String(codigo || '').trim().toUpperCase();
    $('#codSeg').value = codigo;
    if (!/^[A-Z0-9-]{3,20}$/.test(codigo)) { toast('Escribe un código de pedido válido'); return; }
    $('#resSeg').innerHTML = '<div class="vacio">Consultando…</div>';
    try {
      const r = await api('/api/seguimiento/' + encodeURIComponent(codigo));
      const p = r.pedido;
      if (p.resultado !== 'RESPONDIDA') {
        $('#resSeg').innerHTML = `<div class="derivada"><b>${esc(p.ultima_observacion)}</b><br>Consulta derivada a <b>${esc(p.responsable)}</b> · ${esc(p.contacto)}</div>`;
        return;
      }
      $('#resSeg').innerHTML = `
        <div class="panel">
          <div class="segCard">
            <div class="anillo" id="anillo"><div><b>${Number(p.avance_pct)}%</b><small>avance</small></div></div>
            <div>
              <div class="fila" style="display:flex;gap:.6rem;align-items:center;margin-bottom:.7rem"><h3 style="margin:0">${esc(p.codigo)} · ${esc(p.prenda)}</h3><span class="estado e-${esc(p.estado)}">${txt(p.estado)}</span></div>
              <div class="datos">
                <div><span>Cliente</span>${esc(p.cliente)}</div>
                <div><span>Cantidad</span>${Number(p.cantidad).toLocaleString('es-PE')}</div>
                <div><span>Entrega</span>${dia(p.fecha_entrega)}</div>
                <div><span>Área actual</span>${esc(p.area_actual)}</div>
                <div><span>Última observación</span>${esc(p.ultima_observacion || '–')}</div>
                <div><span>Fuente del dato</span>${esc(p.fuente)} · ${fecha(p.fecha_dato)}</div>
              </div>
            </div>
          </div>
          <div class="linea">${r.etapas.map((e, n) => `
            <div class="etapa ${esc(e.etapa)}"><div class="pt">${e.etapa === 'COMPLETADA' ? '✓' : n + 1}</div>
              <b>${esc(e.area)}</b><small>${e.avance_pct != null ? Number(e.avance_pct) + '% · ' : ''}${esc(e.observacion || (e.etapa === 'PENDIENTE' ? 'Pendiente' : ''))}</small></div>`).join('')}
          </div>
        </div>`;
      const an = $('#anillo'); let v = 0; const fin = Number(p.avance_pct);
      const paso = () => { v = Math.min(fin, v + Math.max(1, fin / 30)); an.style.setProperty('--p', v); if (v < fin) requestAnimationFrame(paso); };
      paso();
      history.replaceState(null, '', '#seguimiento/' + encodeURIComponent(codigo));
    } catch (e) { $('#resSeg').innerHTML = `<div class="vacio">${esc(e.message)}</div>`; }
  }
  $('#formSeg').addEventListener('submit', e => { e.preventDefault(); consultarSeg($('#codSeg').value); });
  $('#camSeg').addEventListener('click', () => TdvEscaner.abrir(c => consultarSeg(c)));

  /* ---------------- INCIDENCIAS ---------------- */
  let tipoSel = null;
  async function cargarInc() {
    try {
      const [tipos, mias] = await Promise.all([api('/api/incidencias/tipos'), api('/api/incidencias')]);
      $('#tiposInc').innerHTML = tipos.map(t => `<button type="button" data-id="${t.id_tipo}" aria-pressed="false"><b>${esc(t.nombre)}</b><span class="estado c-${esc(t.criticidad)}">${esc(t.criticidad)}</span></button>`).join('');
      pintarInc(mias);
      if (!ordenes.length) api('/api/ordenes').then(o => { ordenes = o; llenarPedidos(); }).catch(() => {});
    } catch (e) { toast(e.message); }
  }
  function pintarInc(mias) {
    $('#listaInc').innerHTML = mias.map(i => `
      <div class="item"><div class="fila"><b>#${i.id_incidencia} ${esc(i.tipo)}</b><span class="estado c-${esc(i.criticidad)}">${esc(i.criticidad)}</span><span class="estado e-${esc(i.estado)}">${txt(i.estado)}</span></div>
        <p>${esc(i.descripcion)}</p><p>${i.codigo_pedido ? 'Pedido ' + esc(i.codigo_pedido) + ' · ' : ''}${fecha(i.registrada_en)} · → ${esc(i.responsable)}</p></div>`).join('')
      || '<div class="vacio">Aún no reportaste incidencias.</div>';
    $('#badgeInc').textContent = mias.filter(i => i.estado !== 'CERRADA').length || '';
  }
  $('#tiposInc').addEventListener('click', e => {
    const b = e.target.closest('button'); if (!b) return;
    tipoSel = Number(b.dataset.id); $$('#tiposInc button').forEach(x => x.setAttribute('aria-pressed', x === b));
  });
  $('#descInc').addEventListener('input', e => { $('#cuentaInc').textContent = e.target.value.length + '/500'; });
  $('#formInc').addEventListener('submit', async e => {
    e.preventDefault();
    const desc = $('#descInc').value.trim(), ped = $('#pedInc').value.trim().toUpperCase();
    const err = !tipoSel ? 'Elige el tipo de incidencia' : desc.length < 10 ? 'Describe la incidencia (mínimo 10 caracteres)'
              : ped && !/^[A-Z0-9-]{3,20}$/.test(ped) ? 'Código de pedido no válido' : '';
    $('#errInc').textContent = err; if (err) return;
    const btn = $('#formInc .btn'); btn.disabled = true;
    try {
      const r = await api('/api/incidencias', { method: 'POST', body: { idTipo: tipoSel, codigoPedido: ped, descripcion: desc } });
      const crit = ['ALTA', 'CRITICA'].includes(r.criticidad);
      $('#resInc').innerHTML = `<div class="resultado ${crit ? 'critica' : ''}"><b>Incidencia #${r.id_incidencia} registrada</b><br>
        Responsable: <b>${esc(r.responsable)}</b> · ${esc(r.contacto)}<br>${crit ? '⚠ ' : ''}${esc(r.indicacion)}</div>`;
      $('#descInc').value = ''; $('#pedInc').value = ''; $('#cuentaInc').textContent = '0/500';
      tipoSel = null; $$('#tiposInc button').forEach(x => x.setAttribute('aria-pressed', false));
      pintarInc(await api('/api/incidencias'));
      toast('Incidencia derivada a ' + r.responsable);
    } catch (e2) { $('#errInc').textContent = e2.message; }
    finally { btn.disabled = false; }
  });

  /* ---------------- ASISTENTE ---------------- */
  function burbuja(html, quien) {
    const d = document.createElement('div'); d.className = 'msg ' + quien; d.innerHTML = html;
    $('#mensajes').appendChild(d); $('#mensajes').scrollTop = 1e9; return d;
  }
  async function preguntar(q) {
    q = q.trim(); if (!q) return;
    burbuja(esc(q), 'yo'); $('#pregunta').value = '';
    const espera = burbuja('<span class="escribiendo"><span></span><span></span><span></span></span>', 'bot');
    try {
      const cod = q.toUpperCase().match(/PED-\d{4}-\d{4}/);
      let html;
      if (cod) {
        const r = await api('/api/seguimiento/' + cod[0]); const p = r.pedido;
        html = p.resultado === 'RESPONDIDA'
          ? `El pedido <b>${esc(p.codigo)}</b> (${esc(p.prenda)}) está <b>${txt(p.estado).toLowerCase()}</b> en <b>${esc(p.area_actual)}</b> con <b>${Number(p.avance_pct)}%</b> de avance. Última observación: “${esc(p.ultima_observacion)}”.
             <span class="src">Fuente: ${esc(p.fuente)} · ${fecha(p.fecha_dato)} · <a href="#seguimiento/${esc(p.codigo)}">ver línea de tiempo →</a></span>`
          : `No encuentro el pedido <b>${esc(cod[0])}</b>. Consulta a <b>${esc(p.responsable)}</b> (${esc(p.contacto)}).`;
      } else {
        const r = await api('/api/asistente', { method: 'POST', body: { pregunta: q } });
        html = r.resultado === 'RESPONDIDA'
          ? `<b>${esc(r.titulo)}</b> <small>(${esc(r.codigo)} · ${esc(r.area)})</small><ol>${pasos(r.contenido).map(x => `<li>${esc(x)}</li>`).join('')}</ol>
             <span class="src">Fuente: ${esc(r.fuente)} v${esc(r.version_fuente)} · procedimiento v${esc(r.version_procedimiento)} vigente desde ${dia(r.fecha_vigencia)}</span>`
          : `No tengo un procedimiento oficial que responda eso, así que no voy a inventar una respuesta. Tu consulta fue derivada a <b>${esc(r.responsable)}</b> · ${esc(r.contacto)}.`;
      }
      setTimeout(() => { espera.innerHTML = html; $('#mensajes').scrollTop = 1e9; }, 350);
    } catch (e) { espera.innerHTML = esc(e.message); }
  }
  $('#formChat').addEventListener('submit', e => { e.preventDefault(); preguntar($('#pregunta').value); });
  $('#sugerencias').addEventListener('click', e => { if (e.target.tagName === 'BUTTON') preguntar(e.target.textContent); });

  ir();
})();
