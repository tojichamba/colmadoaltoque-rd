// Captura GPS opcional/asistida y cálculo de distancia en km (Haversine)
(() => {
  const KEY_GPS = 'altoque_gps_coords';
  let coords = null;
  try { coords = JSON.parse(localStorage.getItem(KEY_GPS) || 'null'); } catch (e) {}

  function haversineKm(a, b) {
    const R = 6371;
    const toRad = d => (d * Math.PI) / 180;
    const dLat = toRad(b.lat - a.lat);
    const dLon = toRad(b.lng - a.lng);
    const s =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLon / 2) ** 2;
    return +(2 * R * Math.asin(Math.min(1, Math.sqrt(s)))).toFixed(1);
  }

  function pedirGPS() {
    if (!navigator.geolocation) return alert('Tu navegador no soporta GPS.');
    navigator.geolocation.getCurrentPosition(
      pos => {
        coords = {
          lat: +pos.coords.latitude.toFixed(6),
          lng: +pos.coords.longitude.toFixed(6),
          acc: Math.round(pos.coords.accuracy || 0)
        };
        try { localStorage.setItem(KEY_GPS, JSON.stringify(coords)); } catch (e) {}
        pintar();
      },
      () => alert('No se pudo obtener el GPS. Revisa los permisos de ubicación.'),
      { enableHighAccuracy: true, timeout: 12000 }
    );
  }

  function pintar() {
    let box = document.getElementById('gps-box');
    const form = document.getElementById('f');
    if (!form) return;
    if (!box) {
      box = document.createElement('div');
      box.id = 'gps-box';
      box.className = 'm';
      box.style.margin = '6px 0';
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.textContent = '📍 Usar mi ubicación GPS';
      btn.onclick = pedirGPS;
      form.insertBefore(btn, form.querySelector('button.go'));
      form.insertBefore(box, form.querySelector('button.go'));
    }
    box.textContent = coords
      ? `GPS listo: ${coords.lat}, ${coords.lng} (±${coords.acc || '?'} m)`
      : 'GPS no activado (se usará distancia por sector).';
  }

  if (typeof extra === 'function') {
    const prevExtra = extra;
    extra = () => ({ ...prevExtra(), ...(coords ? { gps: coords } : {}) });
  }
  if (typeof kmDe === 'function') {
    const prevKm = kmDe;
    kmDe = p => (coords && p.gps ? haversineKm(coords, p.gps) : prevKm(p));
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', pintar);
  } else {
    pintar();
  }
})();
