# Inventario App

Aplicación móvil personal hecha en **Flutter** para llevar el control de un negocio pequeño: inventario, catálogo de productos con fotos y códigos de barras, clientes, ventas (a crédito por defecto o de contado), pagos, deudas, recordatorios por WhatsApp y respaldo en Google Drive. La tasa del dólar se sincroniza con el **Banco Central de Venezuela (BCV)** y los montos se manejan en **USD** con su equivalente en **bolívares (Bs)**.

Versión actual: **1.1.0+2**.

<p align="center">
  <img src="docs/screenshots/01-inicio.png" width="250" alt="Inicio" />
  <img src="docs/screenshots/02-nueva-venta.png" width="250" alt="Nueva venta" />
  <img src="docs/screenshots/13-recordatorio-whatsapp.png" width="250" alt="Recordatorio por WhatsApp" />
</p>

## Novedades de la versión 1.1.0

- **Fotos de productos:** se toman con la cámara o se eligen de la galería y se optimizan automáticamente antes de guardarse (máx. 1024 px y ~90 KB). Se muestran en catálogo, selector de productos y formulario.
- **Códigos de barras y lector:** campo de código único, lectura con la cámara al registrar un producto o al vender, generación de código interno y vista previa Code128.
- **Recordatorios de pago por WhatsApp:** desde la lista de deudores o la ficha del cliente, con un mensaje editable que incluye saldo en USD, equivalente en Bs, tasa del día y detalle de ventas. Se puede abrir WhatsApp con el mensaje listo (gratis, desde tu número) o enviar automáticamente con Green API (opcional, plan gratuito limitado).
- **Respaldo en Google Drive:** subida manual y automática opcional de un JSON con todos los movimientos e imágenes de productos.
- **Nombre del negocio configurable:** se usa en el inicio y como firma en los recordatorios.
- **Icono de la app:** caja registradora en la paleta verde azulada, con versiones para Android (icono adaptativo y clásico) e iOS. Los fuentes vectoriales están en `assets/icon/` y se generan con `dart run flutter_launcher_icons`.

## Qué incluye

- **Inicio:** saldo total por cobrar en USD y Bs, ventas del día, productos con stock bajo, tasa BCV vigente, accesos rápidos y últimas ventas.
- **Catálogo e inventario:** productos con foto, nombre, categoría, SKU, código de barras, descripción, precio, costo, stock actual y mínimo; búsqueda por nombre/categoría/SKU/código de barras, filtro por categoría, stock inicial, entradas/salidas, historial de movimientos y activación/desactivación.
- **Clientes:** registro, edición, búsqueda, ficha con saldo pendiente, cuentas pendientes, historial de ventas y envío de recordatorio.
- **Ventas:** **crédito por defecto**, opción de contado, abono inicial opcional, búsqueda o escaneo de productos, descuento automático de stock y anulación con devolución de inventario.
- **Pagos y deudas:** abonos parciales o pago total, métodos de pago, progreso pagado/saldo, prevención de sobrepagos y pantalla de cuentas por cobrar.
- **Monedas:** USD como moneda principal; Bs como secundaria. Cada venta y cada pago guardan su propia tasa y monto en bolívares.
- **Tasa BCV:** lectura de `div#dolar` en `www.bcv.org.ve`, sincronización automática al abrir si falta o tiene más de 6 horas, actualización manual y tasa manual de respaldo.

## Imágenes de productos

- Se eligen con **Tomar foto** o **Galería** (`image_picker`). En Android se usa el selector de fotos del sistema y la app de cámara; en iOS se agregaron los textos de permiso `NSCameraUsageDescription` y `NSPhotoLibraryUsageDescription`.
- Flujo de optimización:
  1. `image_picker` reduce la captura a un máximo de 1600 px y calidad 88 antes de entregarla a la app.
  2. En un isolate aparte se decodifica la imagen, se corrige la orientación EXIF, se eliminan metadatos, se aplana la transparencia sobre blanco y se limita a **1024 px** de lado mayor.
  3. Se codifica en JPEG probando calidades de 70 a 34 y reduciendo el tamaño progresivamente hasta acercarse a **90 KB**.
  4. Se guarda en `documentos_de_la_app/inventario_media/product_images/prod_<timestamp>.jpg`. En SQLite solo se guarda la ruta relativa.
- Al reemplazar o quitar una foto se borra el archivo anterior; si se cancela el formulario se limpia la foto nueva no guardada.
- Prueba real en el emulador Android: una foto de cámara se optimizó a **33 KB (768×1024 px)** y se mostró en catálogo, formulario y selector de venta.

Código: `lib/data/product_image_service.dart`, `lib/ui/widgets/product_image.dart`.

## Códigos de barras y lector

- Campo **Código de barras** único por producto (máx. 64 caracteres ASCII imprimibles). La base de datos tiene un índice único parcial sobre `barcode`.
- En el formulario de producto:
  - se puede escribir el código;
  - se puede **escanear** con la cámara (icono de escáner dentro del campo);
  - se puede **generar un código interno** `INV-XXXXXXXX` con el botón correspondiente;
  - se muestra una vista previa Code128 cuando el código es compatible.
- Durante una venta:
  - botón **Escanear** en la tarjeta de productos (también con el carrito vacío);
  - si el código coincide con un producto activo con stock, se agrega o incrementa la cantidad en el carrito;
  - si no existe, está inactivo o no tiene stock, se muestra un aviso;
  - el buscador del selector de productos también busca por código de barras.
- El lector usa `mobile_scanner` (ML Kit en Android) con vista de cámara, marco de enfoque, linterna cuando está disponible y manejo de permiso denegado.

> En el emulador se verificó que la pantalla del escáner abre, muestra la cámara y cierra correctamente; la lectura de un código físico impreso debe probarse en un dispositivo real porque la cámara virtual del emulador no tiene códigos reales. La búsqueda por código y el alta/venta están cubiertas por pruebas unitarias y de widget.

## Recordatorios por WhatsApp

### Opción recomendada: abrir WhatsApp desde tu propio número

No requiere configuración ni cuenta en servicios externos. La app genera el mensaje y abre WhatsApp con el chat y el texto precargados mediante enlaces `whatsapp://send` y `https://wa.me/...`; tú solo revisas y pulsas enviar desde tu WhatsApp personal. Es gratis, sin límites y sin APIs no oficiales.

- Funciona con el número tal como esté en la ficha del cliente. Los números locales venezolanos (`0414...`, `414...`, `0212...`) se normalizan a `58...`; para otros países conviene guardar el número con `+` y código de país.
- Si WhatsApp no está instalado, se intenta abrir el enlace web `wa.me` en el navegador (en el emulador se abrió Chrome).
- El mensaje se puede editar, regenerar o copiar antes de enviarlo.

### Opción automática: Green API (plan Developer gratuito, limitado)

Se integró **Green API** como alternativa opcional para enviar el recordatorio sin abrir WhatsApp, usando tu propio número vinculado por QR:

- Configuración en **Ajustes → Recordatorios por WhatsApp → Configurar Green API**: `IdInstance` y `ApiToken`.
- Envía `POST https://api.greenapi.com/waInstance{idInstance}/sendMessage/{apiToken}` con `chatId: "{telefono}@c.us"` y el texto del recordatorio.
- El plan **Developer** gratuito permite **1 instancia y hasta 3 chats** (los límites pueden cambiar; se consultaron en diciembre de 2026). Para más chats hay planes pagos.
- Es una **API no oficial**: WhatsApp puede restringir números que envían spam. Úsala solo con clientes que esperan el mensaje.
- El `ApiToken` se guarda solo en la base local del teléfono y **se excluye de los respaldos de Google Drive**.

### Por qué no se usó otra API

- **Meta WhatsApp Cloud API** es la vía oficial, pero requiere cuenta de WhatsApp Business, número propio, plantillas aprobadas y método de pago; el nivel gratuito es limitado y no envía desde tu WhatsApp personal.
- **CallMeBot** es gratuito para uso personal, pero solo permite enviar mensajes **a ti mismo**, no a clientes.
- **UltraMsg** solo ofrece prueba de 3 días; **WAHA/Evolution API** son gratuitos pero requieren servidor propio. Green API fue la opción alojada con plan gratuito permanente más directa para este caso.

### Contenido del mensaje

Ejemplo real generado por la app:

```text
Hola *Luis Gómez* 👋
Te escribe *Bodega Ana* para recordarte tu saldo pendiente:

*Total pendiente:* $ 15,00
*Equivalente en bolívares:* Bs 14.238,34
*Tasa BCV vigente:* Bs 949,2226 por USD (valor 28/12/2026)

Detalle de ventas pendientes:
• Venta #1 del 26/12/2026: $ 15,00

Si ya realizaste el pago, por favor ignora este mensaje. ¡Gracias!
```

Incluye hasta 6 ventas pendientes en el detalle y resume el resto. Si la tasa es manual, la etiqueta dice “Tasa aplicada”.

### Dónde se usa

- **Clientes → campanita** (con contador de deudores) → lista de clientes con deuda → **Enviar recordatorio**.
- **Cuentas por cobrar → campanita** → la misma lista.
- **Ficha del cliente → Enviar recordatorio por WhatsApp** cuando tiene saldo pendiente.

Código: `lib/core/reminder_message.dart`, `lib/core/whatsapp_links.dart`, `lib/data/green_api_service.dart`, `lib/ui/reminders/`.

## Respaldo en Google Drive

- **Respaldo manual:** botón **Respaldar ahora** en Ajustes. Si no hay sesión de Google, solicita iniciar sesión y autorizar Drive.
- **Respaldo automático opcional:** interruptor que, con una cuenta conectada, sube un respaldo unos 6 segundos después de guardar ventas, pagos, anulaciones, productos, clientes o ajustes de stock. Varios cambios seguidos se agrupan en una sola subida.
- **Contenido:** archivo JSON con productos, clientes, ventas, ítems de venta, pagos, movimientos de inventario, configuración (tasa BCV, nombre del negocio, etc.) y las fotos optimizadas de productos en base64. **No incluye** el token de Green API ni credenciales de Google.
- **Ubicación:** carpeta visible **“Inventario App - Respaldos”** en el Google Drive de la cuenta conectada, con archivos `respaldo_inventario_AAAAMMDD_HHMMSS.json`.
- **Permiso:** `drive.file` (la app solo ve la carpeta y los archivos que ella misma crea).
- La tarjeta de Ajustes muestra la cuenta conectada, el último respaldo, el nombre y tamaño del archivo, errores y el botón para desconectar.

### Configuración de Google Cloud (una sola vez)

El respaldo real necesita tu propio proyecto de Google Cloud; no se incluyen credenciales en el repositorio:

1. Entra a [console.cloud.google.com](https://console.cloud.google.com/) con la cuenta de Google cuyo Drive usarás y crea o selecciona un proyecto.
2. En **APIs y servicios → Biblioteca**, habilita **Google Drive API**.
3. Configura **Pantalla de consentimiento OAuth**: tipo Externo, modo Prueba, y agrega tu correo como usuario de prueba.
4. En **Credenciales**, crea un **ID de cliente OAuth de tipo Android**:
   - Nombre del paquete: `com.miguelherrera.inventario_app`
   - SHA-1 del APK debug de este equipo: `33:10:DE:3E:6D:CF:57:D2:06:7C:0B:7B:B2:77:FA:67:40:D5:F4:AF`
   - Si compilas release o desde otro equipo, agrega también el SHA-1 correspondiente.
5. Crea otro **ID de cliente OAuth de tipo Aplicación web** y copia su Client ID (termina en `.apps.googleusercontent.com`).
6. En la app: **Ajustes → Respaldo en Google Drive → Configurar** y pega ese Client ID. Luego pulsa **Conectar con Google Drive**.
7. Los pasos también están dentro de la app en **“¿Cómo configurar Google Drive?”**.

> **Estado de verificación:** la exportación JSON, la exclusión de secretos, el controlador de respaldo (con un Drive simulado), los diálogos y la compilación Android están probados. La conexión real con Google Drive no se pudo ejecutar en este entorno porque requiere las credenciales OAuth de tu cuenta de Google; al configurarlas debe funcionar sin cambios de código. Si Google devuelve error de configuración, revisa package name, SHA-1, Client ID web y que tu correo esté como usuario de prueba.

> **Importante:** por ahora el respaldo es de **exportación** (no hay restauración automática desde Drive). El JSON es legible y contiene toda la información para una futura importación.

## Monedas y tasa BCV

- Todos los montos se guardan en **centavos** (enteros) para evitar errores de punto flotante.
- La moneda principal es el **dólar (USD)**. La moneda secundaria es el **bolívar (Bs)**.
- La tasa se expresa como **Bs por 1 USD**; cada venta y cada pago guardan la tasa usada y su monto histórico en Bs.
- Las deudas pendientes se muestran en USD y su equivalente en Bs **a la tasa BCV vigente**.
- Los pagos se ingresan en dólares (monto equivalente); el monto en Bs se calcula con la tasa vigente. No se lleva una caja separada en bolívares.

### Sincronización con el BCV

La tasa se lee de `https://www.bcv.org.ve/`, dentro de `div#dolar` (su `<strong>`), por ejemplo `949,22260000` → `949.2226`. También se extrae la “Fecha Valor”.

**Cadena TLS incompleta del BCV:** el servidor no envía el certificado intermedio completo en el handshake TLS. Navegadores y macOS lo completan, pero Dart en Android falla. La app incluye el intermedio público de Sectigo en `lib/data/bcv_certificates.dart` y solo el cliente HTTP que consulta al BCV confía además en él; la verificación TLS y del hostname siguen activas. Si el BCV cambia de autoridad certificadora, se puede actualizar el certificado o usar la tasa manual mientras tanto.

Comprobación rápida desde terminal:

```bash
dart run tool/check_bcv.dart
# Tasa BCV: 949.2226 VES por USD
# Fecha valor: 2026-12-28
```

## Capturas

| | |
|---|---|
| ![Inicio](docs/screenshots/01-inicio.png) | ![Nueva venta](docs/screenshots/02-nueva-venta.png) |
| Inicio con tasa BCV, nombre del negocio y saldo por cobrar | Venta a crédito con búsqueda o escaneo de productos |
| ![Producto](docs/screenshots/11-producto-form.png) | ![Catálogo](docs/screenshots/06-catalogo.png) |
| Producto con foto optimizada y código de barras | Catálogo con miniatura, código y stock |
| ![Recordatorios](docs/screenshots/12-recordatorios.png) | ![Recordatorio WhatsApp](docs/screenshots/13-recordatorio-whatsapp.png) |
| Lista de clientes con deuda | Mensaje editable con USD, Bs y tasa del día |
| ![Escáner](docs/screenshots/14-escaner.png) | ![Ajustes](docs/screenshots/15-ajustes-whatsapp-drive.png) |
| Lector de códigos de barras | Configuración de WhatsApp y respaldo |
| ![Ficha del cliente](docs/screenshots/09-cliente-detalle.png) | ![Ajustes generales](docs/screenshots/08-ajustes.png) |
| Ficha con recordatorio y cuentas pendientes | Negocio, tasa BCV y recordatorios |
| ![Detalle de venta](docs/screenshots/03-detalle-venta.png) | ![Venta pagada](docs/screenshots/05-venta-pagada.png) |
| Detalle de venta a crédito | Venta pagada con historial de pagos |

> Capturas tomadas en emuladores Android con datos de ejemplo. En `docs/screenshots/` hay más (pago, ayuda de Google Drive, etc.).

## Arquitectura

- **Flutter 3.41.9 / Dart 3.11.5**, Material 3.
- **Provider** (`ChangeNotifier`) para el estado.
- **SQLite** con `sqflite`, offline-first.
- **http + html** para el BCV; **image_picker + image** para fotos; **mobile_scanner + barcode_widget** para códigos; **url_launcher** para WhatsApp; **google_sign_in + googleapis** para Drive; **path_provider** para archivos locales.

```text
lib/
├── main.dart                     # BD, servicios, controladores y providers
├── app.dart                      # MaterialApp, tema y localización es-VE
├── core/
│   ├── app_theme.dart
│   ├── formatters.dart           # Formatos USD/Bs y fechas
│   ├── money.dart                # Aritmética en centavos
│   ├── reminder_message.dart     # Texto del recordatorio
│   └── whatsapp_links.dart       # Normalización de teléfono y enlaces wa.me
├── data/
│   ├── app_database.dart         # Esquema v2 y migración v1→v2
│   ├── models.dart
│   ├── inventory_repository.dart # Consultas, transacciones y snapshot de respaldo
│   ├── bcv_rate_service.dart     # Tasa BCV + cliente TLS con intermedio
│   ├── bcv_certificates.dart
│   ├── product_image_service.dart# Compresión JPEG, guardado y borrado
│   ├── green_api_service.dart    # Envío automático opcional por WhatsApp
│   ├── backup_service.dart       # JSON de respaldo con tablas e imágenes
│   └── google_drive_service.dart # Google Sign-In + subida a Drive
├── state/
│   ├── settings_controller.dart  # Tasa, negocio y credenciales Green API
│   ├── catalog_controller.dart
│   ├── clients_controller.dart
│   ├── sales_controller.dart
│   └── backup_controller.dart    # Conexión, respaldo manual/automático
└── ui/
    ├── shell.dart
    ├── home/ products/ clients/ sales/ settings/ reminders/ scanner/
    └── widgets/                  # AppCard, SaleTile, ProductImage, etc.
```

### Base de datos (esquema v2)

- `products`: incluye `barcode` (con índice único parcial) e `image_path` (ruta relativa de la foto).
- `stock_movements`, `clients`, `sales`, `sale_items`, `payments`, `settings` como en la v1.
- La migración v1→v2 agrega `barcode`, `image_path` y el índice único sin perder datos existentes.
- La creación de venta, descuento de stock, pago inicial y movimientos ocurre en una sola transacción; se validan stock, sobrepagos, códigos duplicados y ventas anuladas.

## Puesta en marcha

Requisitos:

- Flutter 3.41 o superior (Dart 3.11+).
- Android SDK y un **JDK 17 a 24**. El template de Flutter 3.41 usa Gradle 8.14, incompatible con JDK 25.
- Para iOS: macOS con Xcode completo y CocoaPods.

En esta máquina se instaló OpenJDK 21 con Homebrew y se configuró:

```bash
flutter config --jdk-dir=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
```

Comandos:

```bash
cd /Users/miguelherrera/Documents/inventario_app

flutter pub get
flutter run                 # elige emulador o dispositivo

flutter analyze
flutter test
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
dart run tool/check_bcv.dart
```

Android:

- Permisos declarados: `INTERNET` y `CAMERA`; `uses-feature camera required=false`.
- `image_picker` usa el selector de fotos del sistema; no requiere permisos de almacenamiento adicionales en versiones modernas.
- Si aparece un error de clases duplicadas `GeneratedPluginRegistrant` tras cambiar plugins, ejecuta `flutter clean && flutter pub get` antes de recompilar.

iOS:

- `Info.plist` ya incluye `NSCameraUsageDescription` y `NSPhotoLibraryUsageDescription`.
- Para Google Sign-In en iOS hay que agregar el esquema de URL con el Client ID inverso (`REVERSED_CLIENT_ID`) en `Info.plist`; Apple no se pudo compilar/validar en este equipo porque Xcode está incompleto.
- Ejecuta `pod install` en `ios/` al compilar por primera vez.

## Flujo de uso recomendado

1. En **Ajustes**, define el nombre del negocio y verifica la tasa BCV. Configura opcionalmente Green API y Google Drive.
2. En **Catálogo**, crea productos con foto, precio, código de barras (escaneado o generado), stock inicial y stock mínimo.
3. En **Clientes**, registra a las personas que compran a crédito.
4. En **Inicio → Vender**:
   - selecciona el cliente (obligatorio para crédito);
   - agrega productos con **Escanear** o **Agregar**;
   - deja **Crédito** (por defecto) o cambia a **Contado**;
   - si es a crédito, registra un abono inicial si lo hay;
   - pulsa **Registrar venta a crédito** o **Registrar venta de contado**.
5. Para cobrar: abre la venta desde **Inicio → Por cobrar**, **Ventas → Cuentas por cobrar** o la ficha del cliente; registra abonos parciales o **Pagar todo**.
6. Para recordar: entra a **Clientes → campanita**, **Cuentas por cobrar → campanita** o la ficha del cliente; revisa/edita el mensaje y pulsa **Abrir WhatsApp y enviar** (o el envío automático si Green API está configurado).
7. En **Ajustes → Respaldo en Google Drive**, conecta tu cuenta y usa **Respaldar ahora** o activa el respaldo automático.
8. Desde el menú de cada producto puedes ajustar stock, ver movimientos, editarlo, desactivarlo o reactivarlo; desde el detalle de una venta puedes anularla.

## Pruebas

```bash
flutter analyze   # sin observaciones
flutter test      # 70 pruebas
```

Cubren:

- Montos en centavos, formatos USD/Bs y separadores venezolanos.
- Lectura del HTML del BCV, fecha valor, errores de red y validez del certificado intermedio.
- Inventario, stock, movimientos, códigos de barras únicos, migración v1→v2 y snapshot de respaldo.
- Ventas a crédito/contado, abono inicial, pagos, sobrepagos, anulación y devolución de stock.
- Compresión de imágenes ruidosas/PNG con transparencia, límite de tamaño, guardado, lectura y borrado.
- Recordatorios: normalización de teléfonos, enlaces `wa.me`/`whatsapp://`, mensaje con USD/Bs/tasa/detalle.
- Green API con cliente HTTP simulado (éxito, 403, errores y respuesta sin `idMessage`).
- Respaldo JSON con tablas e imágenes, exclusión del token y `BackupController` con Drive simulado.
- Flujo de widget de venta a crédito + cobro y flujo de widget de lista de deudores + recordatorio editable.

## Decisiones y límites actuales

- **Datos locales:** la información vive en SQLite en el teléfono. Solo sale si activas Google Drive o un envío por Green API.
- **Respaldo sin restauración automática:** el JSON se sube a Drive, pero aún no hay botón para importarlo/restaurarlo desde la app.
- **Google Drive requiere configuración propia:** sin Client ID y cliente OAuth Android (package + SHA-1) la conexión no funciona; la subida real no se validó con una cuenta Google en este entorno.
- **Green API es opcional y no oficial:** límites del plan gratuito y riesgo de restricción si se usa para spam; no se probó con una instancia real por no tener credenciales.
- **Escáner:** la pantalla y la cámara funcionan en el emulador; la lectura de un código físico impreso y el permiso en iOS deben probarse en dispositivo real. En un emulador muy lento con cámara virtual se observó lentitud/ANR al cerrar la cámara; en hardware real el análisis corre en ML Kit.
- **WhatsApp directo:** requiere WhatsApp instalado para abrir la app; si no, se abre `wa.me` en el navegador. No envía nada automáticamente sin pulsar enviar.
- **Fotos:** el formato HEIC depende de que `image_picker` lo convierta antes de la compresión; si una imagen no se puede decodificar se muestra un error y no se guarda.
- **Ventas inmutables:** no se editan; se anulan y se vuelven a registrar.
- **iOS:** no compilado en este equipo (Xcode incompleto); Google Sign-In en iOS requiere además el esquema de URL invertido.
- **Firma release:** `android/app/build.gradle.kts` usa la firma debug; antes de publicar hay que configurar firma propia y actualizar SHA-1/Client ID.

## Próximos pasos sugeridos

1. Restauración desde Google Drive (descargar y validar el JSON) y exportación local.
2. Envío de recordatorios programados o masivos con control de límites y consentimiento.
3. Reportes por período: ventas, cobros, utilidad estimada y productos más vendidos.
4. Fechas de vencimiento por venta y recordatorios automáticos.
5. Abonos expresados directamente en bolívares con conversión a la tasa del día.
6. Etiquetas/impresión de códigos internos y escaneo continuo de varios productos.
