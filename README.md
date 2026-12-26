# Inventario App

Aplicación móvil personal hecha en **Flutter** para llevar el control de un negocio pequeño: inventario, catálogo de productos, clientes, ventas (a crédito por defecto o de contado), pagos, deudas y tasa oficial del dólar del **Banco Central de Venezuela (BCV)**.

Los montos principales se llevan en **dólares (USD)** y su equivalente en **bolívares (Bs)** se calcula con la tasa BCV. La app funciona sin conexión; la tasa se sincroniza con [www.bcv.org.ve](https://www.bcv.org.ve/) y se guarda localmente.

<p align="center">
  <img src="docs/screenshots/01-inicio.png" width="270" alt="Pantalla de inicio" />
  <img src="docs/screenshots/02-nueva-venta.png" width="270" alt="Nueva venta a crédito" />
  <img src="docs/screenshots/03-detalle-venta.png" width="270" alt="Detalle de venta" />
</p>

## Qué incluye

- **Inicio:** saldo total por cobrar en USD y Bs, ventas del día, productos con stock bajo, tasa BCV vigente, accesos rápidos y últimas ventas.
- **Catálogo e inventario:** creación y edición de productos (nombre, categoría, SKU, descripción, precio, costo, stock mínimo), búsqueda, filtro por categoría, stock inicial, ajustes de entrada/salida, historial de movimientos y activación/desactivación.
- **Clientes:** registro y edición, búsqueda, ficha con saldo pendiente en USD/Bs, cuentas pendientes e historial de ventas.
- **Ventas:**
  - **Crédito por defecto**, con cliente obligatorio y abono inicial opcional.
  - **Contado**, con pago completo automático y cliente opcional (“Consumidor final”).
  - El stock se descuenta automáticamente y no se permite vender más de lo disponible.
  - Las ventas se pueden **anular**: se devuelve el stock y dejan de contar en ingresos y deudas (los pagos quedan como historial).
- **Pagos y deudas:** abonos parciales o pago total, métodos de pago (efectivo, pago móvil, transferencia, Zelle, otro), progreso pagado/saldo, prevención de sobrepagos y listado de cuentas por cobrar.
- **Monedas:** precios, ventas, pagos y deudas en USD; equivalente en Bs calculado con la tasa BCV. Cada venta y cada pago guardan su propia tasa y su monto en Bs.
- **Tasa BCV:** sincronización automática al abrir la app si no hay tasa o si tiene más de 6 horas, botón de actualización manual y opción de tasa manual como respaldo.

## Capturas

| | |
|---|---|
| ![Inicio](docs/screenshots/01-inicio.png) | ![Nueva venta](docs/screenshots/02-nueva-venta.png) |
| Inicio con tasa BCV y saldo por cobrar | Venta a crédito con abono inicial |
| ![Registrar pago](docs/screenshots/04-registrar-pago.png) | ![Venta pagada](docs/screenshots/05-venta-pagada.png) |
| Registro de abono | Venta pagada con historial de pagos |
| ![Catálogo](docs/screenshots/06-catalogo.png) | ![Clientes](docs/screenshots/09-cliente-detalle.png) |
| Catálogo con stock y precios en USD/Bs | Ficha de cliente con deuda e historial |
| ![Cuentas por cobrar](docs/screenshots/10-cuentas-por-cobrar.png) | ![Ajustes](docs/screenshots/08-ajustes.png) |
| Cuentas por cobrar | Tasa BCV y configuración |

> Las capturas se tomaron en un emulador Android con datos de ejemplo.

## Cómo funciona el dinero

- Todos los montos se guardan en **centavos** (enteros) para evitar errores de punto flotante.
- La moneda principal es el **dólar (USD)**. La moneda secundaria es el **bolívar (Bs)**.
- La tasa se expresa como **Bs por 1 USD** y se guarda con la mayor precisión posible (el BCV suele publicar 6 decimales).
- Al registrar una venta se guarda la tasa usada y el total en Bs de esa venta. Al registrar un pago se guarda la tasa usada y su equivalente en Bs.
- Las deudas pendientes se muestran en USD y su equivalente en Bs **a la tasa BCV vigente** en el momento de la consulta.
- Los pagos se ingresan en dólares (monto equivalente); el monto en Bs se calcula con la tasa vigente. No se lleva una caja separada en bolívares.

## Sincronización con el BCV

La tasa se lee de `https://www.bcv.org.ve/`, dentro del elemento `div#dolar` (concretamente su `<strong>`), por ejemplo:

```html
<div id="dolar" class="col-sm-12 col-xs-12 ">
  ...
  <strong class="strong-tb">949,22260000</strong>
</div>
```

El servicio `BcvRateService` descarga la página, analiza el valor con formato venezolano (`949,22260000` → `949.2226`) y también extrae la “Fecha Valor” publicada.

### Nota técnica: cadena TLS incompleta del BCV

Al momento de desarrollar esto, el servidor `www.bcv.org.ve` no envía el certificado intermedio completo en el handshake TLS. Navegadores y macOS lo completan, pero Dart en Android falla al validar la cadena.

Para resolverlo sin desactivar la seguridad:

- La app incluye el certificado intermedio público de Sectigo en `lib/data/bcv_certificates.dart`.
- Solo el cliente HTTP que consulta el BCV confía además en ese intermedio; se mantienen activas la verificación TLS y la validación del hostname.
- Si el BCV cambia de autoridad certificadora, la sincronización podría fallar; en ese caso se puede actualizar el certificado incluido o usar la **tasa manual** desde Ajustes.

Puedes comprobar la consulta real desde la terminal del proyecto con:

```bash
dart run tool/check_bcv.dart
```

## Arquitectura

- **Flutter 3.41.9 / Dart 3.11.5**, Material 3.
- **Provider** (`ChangeNotifier`) para el estado de la aplicación.
- **SQLite** con `sqflite` como almacenamiento local offline-first.
- **http + html** para consultar y analizar la página del BCV.
- **intl** para formatos de moneda en español de Venezuela.

```text
lib/
├── main.dart                     # Inicialización de BD, controladores y providers
├── app.dart                      # MaterialApp, tema y localización es-VE
├── core/
│   ├── app_theme.dart            # Colores y tema Material 3
│   ├── formatters.dart           # Formatos de moneda (USD/Bs) y fechas
│   └── money.dart                # Aritmética en centavos y parseo de montos
├── data/
│   ├── app_database.dart         # Esquema SQLite y apertura de la BD
│   ├── models.dart               # Product, Client, Sale, Payment, etc.
│   ├── inventory_repository.dart # Consultas y transacciones
│   ├── bcv_rate_service.dart     # Cliente y parser de la tasa BCV
│   └── bcv_certificates.dart     # Certificado intermedio público del BCV
├── state/
│   ├── settings_controller.dart  # Tasa BCV, sincronización y tasa manual
│   ├── catalog_controller.dart   # Productos e inventario
│   ├── clients_controller.dart   # Clientes
│   └── sales_controller.dart     # Ventas, pagos y cuentas por cobrar
└── ui/
    ├── shell.dart                # Navegación inferior
    ├── home/                     # Panel principal
    ├── products/                 # Catálogo, formulario, ajustes y movimientos
    ├── clients/                  # Listado, formulario y ficha del cliente
    ├── sales/                    # Ventas, nueva venta, detalle, pagos y cobros
    ├── settings/                 # Tasa BCV y ajustes
    └── widgets/                  # Componentes reutilizables
```

### Base de datos

Tablas principales:

- `products`: datos del producto, precio/costo en centavos, stock actual y stock mínimo.
- `stock_movements`: entradas, salidas por venta, ajustes, devoluciones y stock inicial.
- `clients`: datos de contacto y notas.
- `sales`: tipo de venta (`credito`/`contado`), tasa aplicada, totales USD/Bs, estado (`activa`/`anulada`).
- `sale_items`: productos vendidos con nombre, precio y subtotal congelados al momento de la venta.
- `payments`: abonos y pagos con monto USD/Bs, tasa aplicada, método y tipo (`contado`, `inicial`, `abono`).
- `settings`: tasa BCV, fecha de actualización, fecha valor y origen (`bcv`/`manual`).

Reglas de integridad implementadas en el repositorio:

- Crear venta, descontar stock, registrar pago inicial y movimientos ocurre en una sola transacción.
- Los precios se toman de la base de datos al confirmar la venta.
- No se permite stock negativo, abono inicial mayor al total, pago mayor al saldo ni pagos sobre ventas anuladas.
- Anular una venta devuelve el stock y la excluye de ingresos y deudas.

## Puesta en marcha

Requisitos:

- Flutter 3.41 o superior (Dart 3.11+).
- Android SDK y un **JDK 17 a 24**. El template de Flutter 3.41 usa Gradle 8.14, que no es compatible con JDK 25.
- Para iOS: macOS con Xcode completo.

> En esta máquina se instaló JDK 21 con Homebrew y se configuró Flutter con:
>
> ```bash
> flutter config --jdk-dir=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
> ```
>
> Si trabajas en otro equipo, instala un JDK 17–24 y configura `flutter config --jdk-dir=...` si el JDK por defecto no es compatible.

Comandos:

```bash
cd /Users/miguelherrera/Documents/inventario_app

flutter pub get
flutter run                 # elige un emulador o dispositivo Android/iOS

# Calidad y pruebas
flutter analyze
flutter test

# APK de depuración
flutter build apk --debug
# Resultado: build/app/outputs/flutter-apk/app-debug.apk
```

Para Android real o emulador, el permiso de internet ya está declarado en `android/app/src/main/AndroidManifest.xml`. El nombre visible de la app es **Inventario**.

## Flujo de uso recomendado

1. Abre **Ajustes** y verifica la tasa BCV. La app intenta sincronizarla automáticamente al iniciar; también puedes pulsar **Actualizar desde BCV**.
2. En **Catálogo**, crea tus productos con precio en USD, stock inicial y stock mínimo.
3. En **Clientes**, registra a las personas que compran a crédito.
4. En **Inicio** pulsa **Vender** (o el botón **Nueva venta** en Ventas):
   - selecciona el cliente;
   - agrega productos;
   - deja **Crédito** (opción por defecto) o cambia a **Contado**;
   - si es a crédito, puedes registrar un abono inicial;
   - pulsa **Registrar venta a crédito** o **Registrar venta de contado**.
5. Para cobrar:
   - desde **Inicio → Por cobrar** o **Ventas → Cuentas por cobrar**, abre la venta pendiente y pulsa **Registrar pago**;
   - o desde la ficha del cliente, pulsa **Registrar abono**;
   - usa **Pagar todo** o escribe un monto parcial.
6. Desde el menú de cada producto puedes **Ajustar stock**, ver **Movimientos**, editarlo, desactivarlo o reactivarlo.
7. Desde el detalle de una venta, en el menú superior, puedes **Anular venta**.

## Pruebas

```bash
flutter analyze
flutter test
```

La suite cubre:

- Parseo y formato de montos en USD/Bs, incluidos separadores venezolanos.
- Lectura del HTML del BCV, valores con coma decimal, fecha valor y errores de red.
- Validez del certificado intermedio incluido.
- Inventario: stock inicial, ajustes, movimientos y bloqueo de stock negativo.
- Ventas a crédito y de contado, abono inicial, pagos parciales/totales, sobrepagos y anulación con devolución de stock.
- Controladores de estado y sincronización de tasa con un servicio BCV simulado.
- Prueba de widget del flujo completo: venta a crédito por defecto con abono inicial y cobro posterior desde el detalle.

## Decisiones y límites actuales

- **Offline-first:** toda la información se guarda solo en el dispositivo (SQLite). No hay backend ni sincronización entre teléfonos.
- **Sin respaldo/exportación todavía:** desinstalar la app borra los datos. Se recomienda como siguiente paso agregar exportar/importar JSON o respaldo en la nube.
- **Ventas inmutables:** una venta no se edita; se anula y se vuelve a registrar para mantener la trazabilidad.
- **Pagos en equivalentes de USD:** no se maneja una caja separada en bolívares ni pagos parciales con tasa distinta por abono (cada pago sí guarda su propia tasa).
- **Catálogo:** sin imágenes, código de barras ni variantes; los productos se desactivan, no se eliminan.
- **Clientes:** no se eliminan; se pueden editar.
- **Alcance de la verificación:** el APK debug fue compilado y probado en un emulador Android 16 (API 36.1), incluyendo la sincronización real con el BCV. La compilación iOS no se pudo validar en este equipo porque Xcode está incompleto.
- **Firma de release:** `android/app/build.gradle.kts` usa la firma debug para release; antes de publicar en una tienda hay que configurar una firma propia.

## Próximos pasos sugeridos

1. Exportar e importar respaldo (JSON o SQLite) y, opcionalmente, respaldo en la nube.
2. Reportes por período: ventas, cobros, utilidad estimada y productos más vendidos.
3. Recordatorios de cobro y registro de fechas de vencimiento por venta.
4. Abonos expresados directamente en bolívares con conversión a la tasa del día.
5. Escaneo de código de barras y fotos de productos.
6. Notificaciones locales de stock bajo y cuentas por cobrar.
