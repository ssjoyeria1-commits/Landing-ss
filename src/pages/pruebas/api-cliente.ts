import type { APIRoute } from 'astro';
import { normalizarWhatsapp } from '../../lib/whatsapp';

/**
 * SOLO DESARROLLO: respuesta de ejemplo de la búsqueda del cliente para /pruebas/venta (la real, /admin/api/cliente,
 * necesita sesión). Un número que termina en 0 es un cliente existente; cualquier otro, uno nuevo. En producción, 404.
 */
export const GET: APIRoute = ({ url }) => {
  if (import.meta.env.PROD) return new Response(null, { status: 404 });
  const whatsapp = normalizarWhatsapp(url.searchParams.get('numero') ?? '', url.searchParams.get('pais') ?? 'CO');
  if (!whatsapp) return Response.json({ valido: false });
  const cliente = whatsapp.endsWith('0')
    ? { id: 'c1', nombre: 'María José', apellido: 'Restrepo', codigo_referido: 'MARIA-4821', gramos: 7.35, autorizo_datos: true }
    : null;
  return Response.json({ valido: true, whatsapp, cliente });
};
