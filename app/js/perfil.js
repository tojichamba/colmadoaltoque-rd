// Onboarding de perfil (cliente vs colmadero) y datos extra del pedido
(() => {
  const KEY_PERFIL = 'altoque_perfil_v1';
  let perfil = { rol: 'cliente', nombre: '', tel: '' };
  try { perfil = { ...perfil, ...(JSON.parse(localStorage.getItem(KEY_PERFIL) || '{}')) }; } catch (e) {}

  function guardarPerfil() {
    try { localStorage.setItem(KEY_PERFIL, JSON.stringify(perfil)); } catch (e) {}
  }

  function aplicarRol() {
    const navBtns = [...document.querySelectorAll('nav button[data-v]')];
    if (perfil.rol === 'colmadero') {
      navBtns.forEach(b => { b.hidden = false; });
    } else {
      navBtns.forEach(b => { b.hidden = b.dataset.v !== 'v'; });
      if (typeof vista !== 'undefined' && vista !== 'v') {
        vista = 'v';
        if (typeof render === 'function') render();
      }
    }
  }

  function montarBarra() {
    const header = document.querySelector('header');
    if (!header || document.getElementById('perfil-bar')) return;
    const bar = document.createElement('div');
    bar.id = 'perfil-bar';
    bar.style.cssText = 'display:flex;gap:8px;align-items:center;padding:6px 12px;background:#e6efed;border-bottom:1px solid #cfdbd8;font-size:.9rem';
    bar.innerHTML = `
      <span>Perfil:</span>
      <select id="rol-sel" style="width:auto;margin:0;padding:6px 8px">
        <option value="cliente">Vecino / Cliente</option>
        <option value="colmadero">Colmadero</option>
      </select>`;
    header.insertAdjacentElement('afterend', bar);
    const sel = document.getElementById('rol-sel');
    sel.value = perfil.rol;
    sel.onchange = () => {
      perfil.rol = sel.value;
      guardarPerfil();
      aplicarRol();
    };

    const form = document.getElementById('f');
    if (form) {
      if (perfil.nombre && form.nombre && !form.nombre.value) form.nombre.value = perfil.nombre;
      if (perfil.tel && form.tel && !form.tel.value) form.tel.value = perfil.tel;
      form.addEventListener('change', () => {
        if (form.nombre?.value) perfil.nombre = form.nombre.value.trim();
        if (form.tel?.value) perfil.tel = form.tel.value.trim();
        guardarPerfil();
      });
    }
    aplicarRol();
  }

  if (typeof extra === 'function') {
    const prevExtra = extra;
    extra = () => ({ ...prevExtra(), rol_autor: perfil.rol });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', montarBarra);
  } else {
    montarBarra();
  }
})();
