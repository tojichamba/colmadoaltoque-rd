// Transiciones y etiquetas de estados de pedido (ColmadoAlToque RD)
window.ESTADOS = {
  publicado: 'Publicado',
  por_aprobar: 'Por aprobar',
  tomado: 'Tomado',
  camino: 'En camino',
  entregado: 'Entregado',
  cancelado: 'Cancelado',
  expirado: 'Expirado'
};

window.puedeTransicionar = function (actual, siguiente) {
  const mapa = {
    publicado: ['por_aprobar', 'cancelado', 'expirado'],
    por_aprobar: ['tomado', 'publicado', 'cancelado', 'expirado'],
    tomado: ['camino', 'publicado'],
    camino: ['entregado'],
    expirado: ['publicado'],
    entregado: [],
    cancelado: []
  };
  return (mapa[actual] || []).includes(siguiente);
};
