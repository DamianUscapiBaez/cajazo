# Runia para Dart y Flutter

Conecta una app con **Runia Control**: prueba gratis, claves cortas y varios días sin Internet.

## Usar

```dart
final runia = Runia(
  RuniaConfig(
    server: Uri.parse('https://control.tudominio.com'),
    product: 'cajita',
    publicKey: 'lo que imprime php artisan runia:keys',
    device: idDelEquipo,          // que sobreviva a reinstalar; viaja solo su huella
    label: 'Samsung de la tienda',
  ),
  miAlmacenamiento,               // implementa RuniaStore: leer y escribir un texto
);

await runia.load();                                     // al abrir la app, sin Internet
await runia.startTrial(name: 'Bodega Rosa', email: correo, business: idDelNegocio);
await runia.account(tokenDeSesion);                     // el plan de quien inició sesión, sin clave
await runia.activate('CAJA-7K2P-9QXM-4TRW');            // con session: queda unida a esa cuenta
if (runia.shouldRefresh) await runia.refresh();         // recoge renovaciones

if (runia.license.canOperate) { /* vender */ }
```

`business` es un UUID que la app guarda dentro de los datos del negocio, para que viaje en su copia de seguridad.

## Situaciones

| `license.status` | Significa | ¿Vende? |
|---|---|---|
| `trial` | En prueba | Sí |
| `active` | Pagado | Sí |
| `expired` | Terminó la prueba o el período | No |
| `offline` | Muchos días sin conectarse | No, hasta conectarse una vez |
| `blocked` | Desactivada desde el panel | No |
| `none` | Sin empezar | No |

La app nunca debe borrar datos ni impedir verlos o exportarlos.

## Plan por cuenta

`account` recibe el token de acceso de Supabase Auth. Runia pregunta de quién es, comprueba que el correo esté confirmado y busca su plan. Si no hay lugar responde `seats` con `devices`; se repite con `replace` para cambiar uno. Sin plan responde `no_plan`. No hace falta Internet para vender: el permiso guardado sigue valiendo.

Los errores son `RuniaException`: `code` es estable y `message` se puede mostrar.

## Límites

- Un equipo sin conexión no se entera de una suspensión hasta que vence su permiso.
- Quien modifique la app puede quitar la comprobación. No es una protección absoluta.
- En la web no hay un dato del equipo que sobreviva a borrar el navegador: ahí la prueba se reconoce por correo y negocio.

