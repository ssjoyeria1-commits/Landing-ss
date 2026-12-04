# Landing NFC · SS Joyería

Página que se abre al acercar el celular al sticker NFC de cada caja de joyería: muestra la garantía, el
contador del Círculo SS (programa de referidos) y botones de WhatsApp. Incluye un panel `/admin` para los
dos socios. Todo en **español de Colombia**, mobile-first, carga rápida en 4G.

- Especificación: `Especificación landing NFC – SS Joyería.md`
- Decisiones tomadas con los socios (prevalecen sobre la especificación): `DECISIONES.md`
- Lanzamiento previsto: mediados de noviembre / inicios de diciembre de 2026.

## Stack y servicios

- **Astro 7** con render en servidor + adaptador `@astrojs/cloudflare` → **Cloudflare Workers** (no Pages).
- **Supabase** (Postgres + Auth), proyecto `dtwlwoyvpcpbaswbkanx`, región São Paulo. Cuenta de Cloudflare
  y de GitHub del negocio (usuario de GitHub `ssjoyeria1-commits`; el correo lo tienen los socios). El
  repositorio es **público** por ahora: no escribir correos, teléfonos ni datos de clientes en él.
- Publicado: **https://ssjoyeria.com** (conectado el 10 nov 2026; `routes` con `custom_domain` en `wrangler.jsonc`).
  www y http redirigen a https://ssjoyeria.com desde `src/worker.ts`, salvo las páginas fijas (`/`, `/garantia`,
  `/datos`), que Cloudflare sirve antes del Worker. También sigue activa
  https://ss-joyeria-landing.ss-joyeria-landing.workers.dev (los enlaces de aliados ya enviados la usan).
- Repositorio: https://github.com/ssjoyeria1-commits/Landing-ss (rama `main`).
- Dominio `ssjoyeria.com`: comprado y en la cuenta de Cloudflare del negocio (zona con DNS de Cloudflare). Las URLs
  de los chips usan ese dominio (`src/config/sitio.ts`) y ya abren la página.
- `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY` van en `wrangler.jsonc` (`vars`): no son secretos, la
  protección la dan las políticas RLS. Nunca usar ni pedir la clave secreta (`sb_secret_…`).

## Comandos (Windows, PowerShell 5.1)

En cada comando de PowerShell, recargar el PATH primero (Node y Git se instalaron con la sesión abierta):
`$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')`

| Tarea | Comando |
|---|---|
| Servidor local | `npm run dev` (o `preview_start` con `astro-dev` de `.claude/launch.json`) → http://127.0.0.1:4321 |
| Revisar tipos | `npx astro check` (debe dar 0 errores) |
| Pruebas de la base de datos | `npm run test:db` (PGlite, sin servidor; 60 pruebas) |
| Publicar | `npm run build` y luego `npx wrangler deploy` |
| Tipos de las variables | `npm run types` (usa `--include-runtime=false`; ver abajo) |
| Aplicar migraciones | `npx supabase db push --linked --dry-run`, luego sin `--dry-run` y con `--yes` |
| Consultar la base real | `npx supabase db query --linked "select ..."` (en una sola línea) |
| Revisión de seguridad | `npx supabase db advisors --linked` |

## Estructura

- `supabase/migrations/` — esquema, RLS y funciones. Las **reglas del Círculo** viven en
  `privado.circulo_reglas()` y `privado.circulo_hitos()`. Desde el 17 nov 2026 (migración
  `20261117120000_circulo_gramos.sql`) se mide en **gramos**: cada compra suma todos sus gramos (sin monto mínimo;
  anuladas y ventas a aliados no), quien refirió suma el 10% de los gramos de la **primera** compra del referido
  (redondeado a centésimas), premios a los 5, 10 y 15 g y tope 15. Vista `clientes_circulo` con `gramos_propios`,
  `gramos_referidos`, `gramos`; `pagina_caja` devuelve `circulo.gramos`. Los premios se sincronizan también al
  cambiar las piezas (trigger `piezas_premios`). Cambiar reglas = nueva migración.
- `tests/db.test.mjs` — pruebas de reglas y permisos sobre PGlite con un entorno que imita a Supabase.
  Agregar una prueba por cada regla o permiso nuevo.
- `src/config/` — textos editables: `sitio.ts` (WhatsApp, redes, URL de chips), `circulo.ts` (premios),
  `mensajes.ts` (plantillas de WhatsApp), `textos.ts` (garantía, cuidado).
- `src/lib/` — `supabase.ts` (cliente con sesión en cookies httpOnly), `caja.ts` (página pública),
  `venta.ts` (formulario de venta), `exportar.ts` + `csv.ts` (informes), `whatsapp.ts`, `formato.ts`.
- `src/middleware.ts` — protege `/admin/*`: exige sesión y estar en la tabla `admins`.
- `src/pages/catalogo.astro` y `catalogo/[codigo].astro` — catálogo público (lee `catalogo_publico()`,
  fotos del bucket `catalogo`, `src/lib/catalogo.ts`).
- `src/pages/c/[codigo]/index.astro` — página del chip; su cuerpo (propia, regalo o neutra) está en
  `src/components/caja/PaginaCaja.astro`. Debajo de las piezas, "Ver tu certificado" lleva a
  `/c/[codigo]/certificado` (`Certificado.astro`: tarjeta 18K con luz dorada y reclamo de garantía por
  WhatsApp; lee `pagina_caja(codigo, false)`, que **no** suma escaneo). La garantía ya no va en la página
  del chip: debajo del Círculo, "Ver términos de garantía" lleva a `/garantia`. `/garantia` y `/datos` leen `src/config/legal.ts`.
  `src/pages/admin/` — panel. Estilo moderno con tarjetas (3 dic 2026, `src/layouts/Admin.astro`): menú lateral con íconos y
  grupos en computador (≥ 64 rem), barra de arriba con "Registrar venta" y secciones que se deslizan en celular; tarjetas
  blancas sobre fondo cálido, tablas dentro de tarjetas. Clientes en tarjetas con barra del Círculo (`ListaClientes.astro`).
  Inventario en tarjetas (4 dic 2026, `ListaInventario.astro`): cifras arriba, saltos por categoría, foto, existencias y
  precios por peso destacados; "Tabla" (`?vista=tabla`) para costos. Prueba: `/pruebas/inventario`.
  Ventas en tarjetas por día (4 dic 2026, `ListaVentas.astro` y `FiltrosVentas.astro`): cifras arriba, estado en botones, barra
  para anular o reactivar varias que se fija abajo al marcar. Prueba: `/pruebas/ventas`. Clientes: búsqueda que se acota al
  escribir (`BusquedaEnVivo.astro`).
  Estilo sin sesión: `/pruebas/panel` (en desarrollo las páginas de `/pruebas` con este layout muestran el menú).
- `src/pages/micirculo.astro` — /micirculo (28 nov 2026): el cliente ve su Círculo con su WhatsApp y su código del Círculo
  (formulario POST, sin caché, `noindex`; cuerpo en `MiCirculo.astro`). Función `mi_circulo(whatsapp, codigo)` para anon
  (migración `20261128120000_mi_circulo.sql`): 5 intentos fallidos por número en una hora lo bloquean (`privado.intentos_circulo`,
  porque la API se puede llamar sin pasar por el Worker); el Worker limita 10 por minuto por IP. Prueba: `/pruebas/micirculo?estado=…`.
- `src/pages/index.astro` — inicio (fija): portada, franja destacada al catálogo, tarjetas a `/garantia` y `/datos`
  y la sección que explica el Círculo SS (premios de `src/config/circulo.ts`).
- **Cajas de premio** (11 nov 2026, migración `20261111130000_caja_premio.sql`): el premio y su chip se crean solos
  al llegar al nivel (trigger `ventas_premios` → `privado.sincronizar_premios`, también para quien refirió; una anulación
  borra los no entregados que ya no le tocan). `premios.fecha_entrega` vacía = pendiente; "Marcar entregado" solo la
  anota. `premios.codigo_chip`, `referencia`, nota pública `detalle`; `pagina_caja` devuelve `tipo: premio` (bienvenida,
  "Tu premio" con certificado 18K y el Círculo). URL, QR y nota de cada caja en la ficha del cliente.
  Pruebas: `/pruebas/casos?datos=premio|premio-elite`.
- **Apartados** (4 dic 2026, migración `20261204120000_apartados.sql`): en Registrar venta, "Es un apartado" con abono inicial
  (`registrar_apartado(p, p_abono)`, todo o nada). Tabla `abonos` (fecha, monto, medio de pago y comisión propios; no pasa del
  saldo). `ventas.apartado_fecha` y `apartado_abierto` (debe saldo): mientras está abierto no suma en el Círculo ni en
  Contabilidad; al completar el pago, `ventas.fecha` pasa a la del último abono y la comisión de la venta es la suma de las de
  sus abonos (lo hace `privado.ventas_costos`). Abonos y saldo en el detalle de la venta; filtro "Apartados" en Ventas; aviso
  de apartados abiertos en Contabilidad. Informes (`piezas_vendidas`) sí incluye los abiertos (sus piezas ya salieron).
- `src/components/caja/LogoCirculo.astro` — avance del Círculo con el símbolo (11 nov 2026): nivel 1 (5 g) el rombo de
  abajo, nivel 2 (10 g) los de abajo y el del centro, nivel 3 (15 g) todo en oro; los ganados parpadean en dorado
  (interior y contorno) fila por fila hacia arriba. Lo usan la página del chip (`Circulo.astro`, con la frase
  de `animo()` de `src/config/circulo.ts`) y el inicio. Prueba: `/pruebas/circulo-logo`.
- `src/components/Logo.astro` — símbolo de los 7 rombos redibujado en SVG (medidas del logo original).
- `.claude/skills/` — skills de diseño instaladas (origen y qué ejecutan: `.claude/skills-fuentes/FUENTES.md`).
  `impeccable` descarga un ejecutable la primera vez; sus hooks están apagados.

## Seguridad y privacidad (no romper)

- El visitante anónimo solo puede llamar a `public.pagina_caja(codigo)`, `catalogo_publico()`, `catalogo_aliado(token)` y
  `mi_circulo(whatsapp, codigo)`; no lee ninguna tabla.
  Las funciones internas van en el esquema `privado` (no expuesto por la API).
- La página pública muestra solo el primer nombre; nunca WhatsApp ni ids internos.
- `/c/*` lleva `noindex`, `Cache-Control: private, no-store` y `Referrer-Policy: no-referrer`.
- Al crear funciones nuevas: `revoke execute ... from public, anon` y conceder solo lo necesario.
  Si un valor por defecto de columna llama a una función de `privado`, `authenticated` necesita `execute`.

## Convenciones

- Código, comentarios, nombres y textos en español. Commits en español.
- Marca: rojo `#d0041a` (medido en el logo digital; referencia impresa Pantone 7620 C) y negro `#000`.
  Variables en `src/layouts/Base.astro`. El panel usa la serif del sistema (`--serif`).
- Página pública, dirección "Oscura" (`src/layouts/Publica.astro`): todo negro, texto marfil `#f2ece4`,
  gris `#a39a92`. Una sola fuente web, Cormorant Garamond (`src/assets/fuentes/`, OFL, 37 KB, `swap`),
  para títulos, piezas, contador y código. Primera pantalla: el logo completo a pantalla entera.
  Cada sección es una tarjeta vino oscuro (`--franja`) con tres rombos del imagotipo arriba. Rojo solo
  para el botón principal y los rombos ganados del Círculo. Botones oscuros con filete marfil.
- Datos de prueba de la página del chip sin base de datos: `/pruebas/casos?datos=demo|peor|cero|diez|regalo|regalo-sin-nombre|neutra|temporal`
  (solo en desarrollo; en producción da 404; sus datos están en `src/pages/pruebas/_casos.ts`). Certificado: `/pruebas/certificado?datos=…` (mismos casos). Fotos del producto sin sesión ni Storage: `/pruebas/fotos`. QR de respaldo: `/pruebas/qr`. Catálogo de aliado: `/pruebas/aliados`. Caso con 25 balines: `/pruebas/casos?datos=balines`. Registrar venta (cliente o aliado, muestra el JSON sin guardar): `/pruebas/venta?aliado=a1` (`?cliente=+57…` = llegar desde la ficha del cliente, con su WhatsApp escrito). Contabilidad con datos de ejemplo: `/pruebas/contabilidad?vista=semana|mes|anio`; sus ajustes: `/pruebas/ajustes`. Catálogo: `/pruebas/catalogo?datos=demo|peor|uno|vacio|temporal`
  (`&ficha=CODIGO` para la ficha, `&whatsapp=1` para ver el botón con un número de ejemplo).
- Nombres con mayúscula inicial (`capitalizar()` al guardar y al mostrar).
- CSV "informes" para Excel en español: separador `;` y decimales con coma. Los de "respaldo técnico"
  usan formato estándar con coma.
- Revisar cada cambio visible en el navegador en tamaño de celular (375 px) antes de publicar.

## Trampas conocidas

- **Mensajes de commit**: PowerShell 5.1 rompe comillas dobles en argumentos. Escribir el mensaje en un
  archivo del scratchpad y usar `git commit -F <archivo>`. Terminar con
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- `npx supabase db query` con SQL de varias líneas falla: pasar el SQL en una sola línea.
- El servidor local se fija a `127.0.0.1` (en Windows escuchaba solo en IPv6). Tarda ~30 s en arrancar.
- `wrangler types` con los tipos completos del runtime choca con los del navegador; por eso
  `--include-runtime=false` y el módulo `cloudflare:workers` se declara en `src/env.d.ts`.
- npm bloquea scripts de instalación: aprobados solo `esbuild` y `workerd` (`allowScripts` en package.json).
- Operaciones interactivas (login de wrangler/supabase, `git push` con credenciales) van en la terminal
  del panel (`run_in_terminal`), no en el shell en segundo plano.
- A veces falla la red (DNS) en un comando: reintentar antes de investigar.
- **Safari 26 en iPhone** no dibuja capas fijas (el degradado del fondo) bajo la franja de la hora
  ni bajo su barra de abajo: ahí muestra el contenido y el color de base de la página. Por eso la
  base de `Publica.astro` es `#3d0710` (el vino en que termina el degradado) y `.tinte-arriba`, una
  banda negra fija de 8 px que Safari lee para pintar de negro la franja de la hora. Para que la lea
  tiene que estar encima del contenido y sin `pointer-events: none`. Probado en iPhone (4 nov 2026).
- El servidor local a veces no alcanza Supabase ("internal error" en `catalogo_publico`): es la red
  del simulador local; la página publicada funciona. Para revisar diseño usar `/pruebas/catalogo`.

## Datos de prueba en producción

- Venta de prueba de un socio con la caja `pc2pv27v4i` (referencia `SS-4GKKS`): ya está anulada (17 nov 2026),
  así que su chip da 404. Para revisar el sitio publicado sin sumar escaneos: `select pagina_caja(codigo, false)`.
- Admins: los dos socios (tabla `admins` de Supabase). No iniciar sesión con sus contraseñas;
  las pruebas con sesión las hacen ellos.

## Estado (26 de octubre de 2026)

- [x] Fase 0 — proyecto base, Cloudflare y GitHub.
- [x] Fase 1 — base de datos, reglas del Círculo, RLS y pruebas.
- [x] Fase 2 — panel: login, registrar venta, clientes, avisar por WhatsApp, premios, anular/regenerar
      chip, exportar (informes para Excel y respaldo técnico).
- [x] Fase 3 — página del chip (compra propia) y página neutra. Identidad de marca aplicada.
- [x] Fase 4 — versión de regalo en `/c/[codigo]` (saludo con el primer nombre del destinatario o solo
      "Hola", "Te lo regala {comprador}", piezas, Círculo sin contador con WhatsApp que lleva el código
      del comprador; debajo del nombre, el **mensaje del regalo** que deja el comprador, `cajas.mensaje_regalo`,
      hasta 300 caracteres, se escribe en Registrar venta o en el detalle de la venta; desde el 19 nov, al pasar por el centro de la pantalla el resto de la página se desenfoca, `.enfoque-regalo` en `PaginaCaja.astro`) y páginas `/garantia` y `/datos` (muestran un aviso con WhatsApp hasta que
      `src/config/legal.ts` tenga los textos).
- [x] **Fases 4A–4E (inventario, antes de la fase 5).** Decisiones de los socios (28 oct 2026):
      inventario por **referencias con cantidad**, pero **cada pieza física tiene su propio peso**
      (se anota al registrar el lote; no hay peso de referencia); todas las piezas son de **18k** (no se
      pregunta la ley); costo por pieza = peso × (costo del oro por gramo del **lote** + mano de obra por gramo de
      la **categoría**); precio de venta **por gramo, por categoría**; descuento opcional en la venta;
      un proveedor por ahora (igual se registra).
  - [x] 4A — catálogo: categorías (mano de obra y precio por gramo) y productos/referencias (código,
        nombre, categoría, stock mínimo), páginas del panel. Aplicada y publicada.
  - [x] 4B — lotes y existencias: proveedores, lotes con costo del oro por gramo, y cada pieza física
        (tabla `unidades`) con su referencia y su peso; la mano de obra se copia a la pieza al entrar.
        Vistas `unidades_detalle`, `existencias`, `lotes_resumen`; `registrar_lote(p)` atómica.
        Carga rápida pegando "código peso" desde Excel. Aplicada y publicada.
  - [x] 4C — precio por pieza en la venta (migración `20261028140000_venta_por_pieza.sql` aplicada
        y publicada; también acepta piezas "fuera del inventario" con precio escrito a mano): se elige la pieza física del inventario (trae su peso),
        la marca `vendida` (las vendidas no se borran ni cambian), guarda precio y costo del momento; el monto total = suma − descuento (lo usa el Círculo); la venta descuenta inventario y
        la anulación lo devuelve. Precios y costos nunca llegan a `pagina_caja`.
  - [x] **Precio fijo y venta por cantidad** (decisión 10 nov 2026, balinería; migración
        `20261111120000_precio_fijo_y_cantidad.sql`): `productos.precio_unitario_cop` (y `precio_aliado_unitario_cop`)
        reemplaza peso × precio por gramo en `unidades_detalle` (`precio_cop`, `precio_aliado_cop`), catálogos y
        venta a aliados; se edita en la ficha del producto. `registrar_venta` acepta piezas
        `{producto_id, peso_gramos, cantidad}` y toma esa cantidad del lote más antiguo (el formulario de venta
        a cliente ya manda así cada fila del inventario). Piezas iguales salen agrupadas ("25 × 0,03 g") en la
        página del chip, el certificado y el detalle de la venta (`agruparPiezas` en `src/lib/caja.ts`).
  - [x] 4D — informes cruzados (`/admin/informes`, vista `piezas_vendidas` con el descuento repartido
        por pieza): ventas y margen por mes, categoría y producto, inventario valorizado, productos sin
        ventas y piezas con más de 90 días; CSV para Excel de ventas por pieza e inventario disponible.
        Aplicada y publicada.
  - [x] 4E — conteo físico por producto y peso (`/admin/inventario/productos/[id]/conteo`, función
        `registrar_conteo`: las faltantes se dan de baja), bajas y reintegros sueltos con motivo
        (`ajustar_inventario`), tablas `conteos` y `ajustes` de solo lectura para el panel, historial en
        la ficha del producto. Aplicada y publicada.
  - [x] **Eliminar producto** (13 nov 2026, migración `20261113120000_eliminar_producto.sql`): al final de la ficha,
        `eliminar_producto(id)` borra el producto con sus piezas (también las de baja), fotos, conteos y ajustes, y los
        lotes que quedan vacíos. Si alguna pieza salió en una venta (aunque esté anulada) no se elimina: se desactiva. Revisión de seguridad (29 oct): anon solo ejecuta
        `pagina_caja` y no lee tablas; las funciones del panel verifican `es_admin()`.
- [x] **Catálogo web (antes de la fase 5).** Decisiones (3 nov 2026): fotos por producto (hasta 5,
      se esperan ~3), cada peso disponible con su precio y **nunca cantidades**, al principio solo con
      el enlace (`noindex`), botón "Me interesa" por WhatsApp (falta el número).
  - [x] C1 — `productos.publicado` y `descripcion_publica`, tabla `fotos_producto`, bucket público
        `catalogo` (solo admins suben; nadie lista), función `catalogo_publico()` para anon. Aplicada.
  - [x] C2 — panel: fotos en la ficha del producto (se achican en el navegador a WebP o JPEG y
        se suben por el Worker, `src/lib/catalogo.ts`; desde el 3 nov: 1440/600 px en el lado corto,
        reducción por pasos, hasta 1 MB), interruptor y descripción, aviso de
        referencias sin foto en el lote. Aplicada y publicada.
  - [x] C3 — `/catalogo` (cuadrícula por categoría) y `/catalogo/[codigo]` (fotos que se deslizan,
        con flechas en computador; cada peso con su precio; "Me interesa" por WhatsApp con el peso
        elegido, oculto mientras `whatsappNegocio` sea el de ceros; ya tiene el número real). `noindex`, caché de 60 s.
        Componentes en `src/components/catalogo/`. Portada con "Catálogo" sobre el logo animado
        (con luz dorada) y fondo en degradado negro → vino en las páginas públicas. Publicado.
  - [x] **Agotados** (13 nov 2026, migración `20261113130000_catalogo_agotados.sql`): un producto publicado y con foto
        pero sin piezas disponibles sale en `catalogo_publico()` con `opciones` vacío, al final de su categoría: foto
        apagada con sello "Agotado" y, en la ficha, "Avísame cuando vuelva" por WhatsApp. Prueba: `/pruebas/catalogo?ficha=AN-040`.
        Desde el 20 nov, una categoría con todo agotado va al final (también su botón). Prueba: `/pruebas/catalogo?datos=agotados`.
  - [x] **Carrito** (16 nov 2026): en la ficha, "Cantidad" (se escribe o con − y +, hasta 999; 18 nov) y "Agregar al pedido" (el peso elegido) y "Preguntar por WhatsApp"; burbuja
        "Tu pedido" abajo a la derecha que abre la lista (cantidad, quitar, total) y "Enviar pedido por WhatsApp" con todo
        escrito. Solo en el navegador del visitante (`localStorage`, `src/lib/carrito.ts`; nada llega a la base); al abrir el
        catálogo quita lo vendido u oculto y pone los precios de hoy. `src/components/catalogo/Carrito.astro` se mueve a
        `.publica` al cargar porque `.con-monograma` recorta con clip-path lo fijo.
  - [x] **Showroom** (18 nov 2026): `/showroom` y `/showroom/[codigo]`, el catálogo sin precios, botones ni carrito para
        socios estratégicos que piden piezas prestadas para fotografía. Enlace fijo para compartir (`noindex`), solo
        piezas con existencias; la ficha muestra fotos, descripción, pesos y referencia. Es el modo `showroom` de
        `Catalogo.astro` y `Ficha.astro`. Prueba: `/pruebas/catalogo?showroom=1`.
  - [ ] **Simulador de manillas** (prototipo, 23 nov 2026): `/manilla` (enlace oculto, `noindex`, sin enlaces desde el
        sitio) y `/pruebas/manilla`; `src/components/catalogo/SimuladorManilla.astro`. Hilo, talla, patrón (con largo de la
        serie; el resto es macramé de nudo plano hasta el cierre corredizo) o balín por balín; vista 3D con Three.js
        (`src/lib/manilla3d.ts`, balines diamantados, luz de estudio real `public/3d/estudio.hdr` —"Studio Small 09" de Poly Haven,
        CC0, 1,6 MB, se carga después—, sombra suave y desenfoque de cámara; se gira con el dedo; sin WebGL queda el dibujo plano),
        dibujo a escala, peso, total y mensaje de WhatsApp. **Datos de ejemplo**: faltan diámetros, precios e hilos reales
        de los socios, conectarlo al carrito y a las existencias.
- [ ] **Fase 5 (seguridad, respaldos, rendimiento).** Decisiones (5 nov 2026): repositorio a privado
      (pendiente: la cuenta de GitHub tiene un problema de verificación), reglas fuertes de contraseña
      en lugar de la protección contra contraseñas filtradas (esa es solo del plan Pro), respaldo
      diario cifrado en GitHub cuando el repositorio sea privado.
  - [x] 5A — cabeceras de seguridad (`src/lib/seguridad.ts` para el Worker y `public/_headers` para
        los estáticos: mantener iguales). CSP solo en producción. Publicada.
  - [x] 5B — límite de intentos por IP con un contador exacto (Durable Object `ContadorIntentos`,
        `src/lib/contador.ts`, entrada propia `src/worker.ts`): `/c/` 30 por minuto, login 5 por minuto.
        El binding `ratelimits` de Cloudflare se probó y no frenaba en producción. Publicada.
  - [ ] 5C — tarea diaria `.github/workflows/mantener-activo.yml` que evita la pausa de Supabase
        (hecha). Respaldo diario cifrado: **esperar a que el repositorio sea privado** (en uno público
        cualquiera puede descargar los archivos de una tarea).
  - [x] 5D — QR de respaldo para la carta: en el detalle de la venta y en `/admin/ventas/[id]/qr`
        (hoja imprimible, fichas de 5,5 × 7 cm con QR de 3 cm; `src/lib/qr.ts` con `uqr`,
        `src/components/admin/HojaQR.astro`). Misma URL del sticker (`ssjoyeria.com`).
  - [x] 5E — revisión de rendimiento (5 nov 2026): HTML de 2 a 5 KB, CSS 3 KB, fuente 37,6 KB (todo
        con caché de un año), sin JavaScript que descargar, CLS 0 en catálogo, ficha y chip. Las fotos
        de la cuadrícula pesan 39 a 101 KB y la primera de la ficha unos 290 KB. Las páginas que
        consultan Supabase tardan ~0,4 s más (ida y vuelta a São Paulo). Mejora aplicada: preconnect
        a Supabase en el catálogo. LCP ~3 s por la animación de entrada (diseño, no carga).
  - Pendiente de los socios: activar en Supabase → Authentication → Passwords mínimo 12 caracteres
    con letras, números y símbolos.
- [ ] **Aliados (vendedores con comisión).** Decisiones (6 nov 2026): las piezas siguen con SS (el
      aliado vende con fotos), enlace privado sin contraseña, el aliado **sí ve cantidades**, el cliente
      final es del aliado (sus ventas no cuentan en el Círculo).
  - [x] A1 — `categorias.precio_aliado_gramo_cop` (opcional; sin él la categoría no sale), tabla
        `aliados` (enlace de 20 caracteres), `catalogo_aliado(token)` para anon y
        `regenerar_enlace_aliado(id)`. Aplicada.
  - [x] A2 — panel: precio de aliado en Categorías y `/admin/aliados` (crear, copiar o enviar el enlace
        por WhatsApp, regenerar, activar/desactivar, último acceso).
  - [x] A3 — `/aliados/[token]` (`CatalogoAliado.astro`): por peso, cantidad, su precio y el sugerido;
        Compartir (fotos + texto sin precio, menú del celular) y Descargar fotos. `noindex`, sin caché,
        `no-referrer`, límite de 30 por minuto. Prueba: `/pruebas/aliados`.
        Desde el 14 nov (migración `20261114120000_catalogo_aliado_agotados.sql`): mismas reglas del público (marcado para
        el catálogo, activo y con foto; sin piezas, "Agotado"); sin precio de aliado sale con "Por confirmar" y no se le vende.
  - [x] A4 — ventas a aliados (decisión 6 nov: **sin chip**, con pago pendiente o pagado). Una venta es
        de un cliente o de un aliado (`ventas.aliado_id`, `pagada_aliado_at`); `registrar_venta_aliado(p)`
        toma por producto y peso las piezas del lote más antiguo, a precio de aliado; su caja es interna y
        `pagina_caja` no la muestra. Se registra en Registrar venta eligiendo "A un aliado" (buscador de
        piezas por código o nombre, peso y cantidad; `src/components/admin/FormularioVenta.astro`).
        Ficha `/admin/aliados/[id]`: debe y pagado, ventas, marcar pagada; los datos se editan en Aliados.
        Migración `20261106130000_ventas_aliados.sql`.
- [x] **Contabilidad** (decisiones 7 nov 2026: domicilio cobrado y pagado, medio de pago con % de comisión,
      sin impuestos). Migración `20261107120000_contabilidad.sql`: tablas `medios_pago`, `categorias_gasto`,
      `gastos`; columnas de cobro en `ventas` (la comisión se copia al registrar: cambios posteriores no tocan
      ventas viejas); vista `ventas_contables` (ingresos, costos directos —piezas, mensajero, comisión—,
      utilidad). Panel: cobro en Registrar venta y en el detalle, `/admin/gastos`, `/admin/contabilidad`
      (estado de resultados por semana, mes o año, frente al mismo tramo del periodo anterior si va en curso;
      `src/lib/contabilidad.ts`, `src/components/admin/InformeContable.astro`; desde el 13 nov: utilidad bruta = ingresos − costo de las piezas,
      utilidad operativa = bruta − empaques, mensajeros y comisiones —es `utilidad_cop` de la vista—, neta = operativa − gastos) y `/admin/contabilidad/ajustes`
      (medios de pago; categorías de gasto, activar o desactivar varias a la vez).
      **Empaques** (decisión del 9 nov; migración `20261109120000_empaque_gasto_y_costo.sql`): la compra se
      registra en Gastos, en la categoría con `es_empaque`, con fecha y `gastos.cantidad`. De ahí sale el costo
      por caja: `ventas_contables` toma la compra más reciente con fecha ≤ la venta (total ÷ cantidad) y lo
      multiplica por `ventas.empaques` (desde el 19 nov se escribe en Registrar venta como "Cajas (empaques)", aparte de los chips: 0 si no lleva caja, 1 si un regalo y una pieza propia van juntos; sigue a la cantidad de chips mientras no la cambien; corregible en el detalle). En el formulario y el detalle, cada grupo de piezas se llama "Chip" (una página). El informe **no** suma esa
      compra como gasto (la muestra como aviso). La compra de oro **no** es gasto (costo de cada pieza vendida).
- [ ] Fase 6 — [x] dominio `ssjoyeria.com` conectado (10 nov 2026); [ ] prueba con sticker real sobre la caja real; [ ] lanzamiento.
      Con el dominio: guardar `/catalogo` en la caché de Cloudflare (Cache API, que no funciona en
      `workers.dev`) y agregar una regla de límite de intentos en el panel de Cloudflare.
      Mantenimiento: `npm audit` avisa de `undici` (lo usa `wrangler`, solo en desarrollo).

## Pendiente de los socios

- ~~Número de WhatsApp de atención~~: entregado el 14 nov 2026 (`src/config/sitio.ts`); ya sale "Me interesa" en el catálogo.
- ~~Términos de la garantía y política de datos~~: listos el 28 nov 2026 en `src/config/legal.ts` (responsable de datos Sebastian Gonzalez; garantía de por vida en defectos de fábrica, sin cubrir uso ni tejidos advertidos como frágiles). Conviene que los revise un abogado.
- ~~Consejos de cuidado~~: reescritos el 28 nov 2026 (`src/config/textos.ts`), sin hacer ver frágiles las joyas; foco en jalones y enganches.
- Fuente tipográfica original del logo, si quieren usarla en lugar de la serif del sistema.
