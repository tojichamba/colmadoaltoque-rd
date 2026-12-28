# ColmadoAlToque RD

Pedidos rápidos a colmados de barrio, con contraentrega y fiado. **Estado: demo** (los datos viven en cada teléfono; Supabase aún no está conectado).

## Carpetas
- `app/`: la PWA.
- `supabase/supabase.sql`: esquema para una instalación nueva. Probar en una copia y confirmar antes las tablas de CobraFácil.

## Probar en la computadora
    cd app && python3 -m http.server 8000
Abrir http://localhost:8000

## Publicar en Vercel
Importar el repositorio y poner **Root Directory = `app`** (sin paso de compilación).

## Pendiente
Conectar Supabase, política de privacidad, borrado de cuenta y paquete Android (PWABuilder + assetlinks.json).
