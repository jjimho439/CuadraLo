# Contexto del Proyecto: CuadraLo

## 1. Visión del Producto
**CuadraLo** es una aplicación móvil multiplataforma (iOS y Android) diseñada para detectar automáticamente pagos realizados con el móvil, preguntar al usuario mediante una notificación interactiva si desea registrar el gasto como compartido, y permitir dividirlo entre uno o varios contactos para llevar el control de quién ha devuelto su parte (vía Bizum, efectivo, transferencia, etc.) y quién sigue pendiente.

## 2. Stack Tecnológico y Arquitectura (Local-First & Desacoplada)
- **Frontend Mobile:** Flutter (código base único para UI, lógica de negocio, estado y dashboard).
- **Estrategia de Datos (Patrón Repositorio Desacoplado):**
  - La capa de presentación (UI) y los controladores de estado **nunca** deben hablar directamente con una base de datos concreta. Todo acceso a datos debe pasar por interfaces abstractas (`ExpenseRepository`, `ContactRepository`).
  - **Fase 1 (MVP Local-First):** Persistencia local relacional mediante **SQLite (`sqflite`)** en el dispositivo. Garantiza respuesta instantánea, funcionamiento 100% offline y cero fricción de registro/login inicial.
  - **Fase 2 (Sincronización Cloud y Bizums iOS):** Implementación futura de adaptador remoto (**Supabase / PostgreSQL + Edge Functions**) sobre las mismas interfaces de repositorio sin modificar la UI, actuando como servidor receptor 24/7 (Open Banking PSD2 o reenvío de emails bancarios) para tachar Bizums recibidos en iOS automáticamente.
- **Sensores Nativos (Bifurcación por plataforma):**
  - **iOS (`ios/Runner` en Swift):** Implementación de `AppIntents` (`openAppWhenRun = false`) conectado a la automatización personal de **Cartera / Transacción** de Apple Atajos (iOS 17+). Al detectar un pago con Apple Pay, guarda los datos temporalmente en `PendingExpenseStore` (retención de 48 h, sin escribir en SQLite) aplicando una **ventana de deduplicación inteligente de 3 minutos**: si ya existe un borrador activo reciente con el mismo comercio (*case-insensitive* y *trimmed*) o el mismo importe exacto, actualiza dicho borrador conservando su `id` y renovando `detectedAt` en lugar de duplicarlo. Después dispara una notificación local interactiva (`UNUserNotificationCenter`) usando el `id` del borrador como `identifier` de `UNNotificationRequest` para actualizar la notificación previa ante reintentos de tarjeta, con deep link (`cuadralo://split?id=<uuid>`) al modal de reparto.
  - **Android (`android/app` en Kotlin):** Implementación de `NotificationListenerService` para capturar en segundo plano notificaciones de Google Wallet y apps bancarias españolas (BBVA, Santander, CaixaBank, Revolut, etc.), parsear importe y comercio mediante Regex, aplicar la misma ventana de deduplicación de 3 minutos y retención temporal de 48 h, y lanzar la notificación interactiva propia de la app reutilizando el `id` del borrador.
  - **Estándar del canal `com.cuadralo/payment_capture` (paridad iOS y Android):**
    - `consumeInitialDetectedExpense`: devuelve y consume el borrador que abrió la app en arranque en frío (*cold start*).
    - `onDetectedExpenseOpened` (nativo -> Flutter): entrega en caliente (*warm start*) el borrador pulsado desde una notificación o deep link.
    - `getPendingExpenses`: devuelve la lista de borradores vigentes (últimas 48 h) ordenados del más reciente al más antiguo.
    - `clearPendingExpense` (`{"id": "<uuid>"}`): elimina un borrador individual del almacén temporal y limpia su notificación.
    - `clearAllPendingExpenses`: vacía todos los borradores temporales pendientes y limpia sus notificaciones asociadas.
    - `openShortcutsApp` (solo iOS): comprueba `canOpenURL` para el esquema `shortcuts://` (`LSApplicationQueriesSchemes: ["shortcuts"]` en `Info.plist`) y abre la app Apple Atajos de forma segura devolviendo `bool` sin propagar excepciones si no está disponible.
    - `isNotificationListenerEnabled` (solo Android): comprueba si CuadraLo tiene concedido el permiso de **Acceso a notificaciones** (`NotificationListenerService`) devolviendo `bool` sin propagar excepciones.
    - `openNotificationListenerSettings` (solo Android): abre de forma segura `Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS` devolviendo `bool` sin propagar excepciones.

## 3. Modelo de Datos Relacional (SQLite hoy / PostgreSQL mañana)
Separación estricta entre el gasto pagado y las divisiones individuales por deudor:

1. **`contacts` (Agenda de deudores):**
   - `id`: TEXT (UUID v4)
   - `device_contact_id`: TEXT nullable (ID nativo de la agenda del teléfono)
   - `display_name`: TEXT (nombre del contacto real o nombre manual)
   - `phone_number`: TEXT nullable (normalizado con prefijo internacional, ej. `+34...`, para futuros enlaces de WhatsApp `wa.me` y cruce de Bizum)
   - `is_manual`: INTEGER (`1` si se creó al vuelo solo con nombre, `0` si proviene de la agenda del teléfono)

2. **`expenses` (Cabecera del pago):**
   - `id`: TEXT (UUID v4)
   - `merchant`: TEXT (ej. "Mercadona", "Restaurante")
   - `total_amount`: REAL
   - `source`: TEXT (`'apple_pay'`, `'android_notification'`, `'manual'`)
   - `paid_at`: TEXT (ISO-8601 Timestamp)
   - `status`: TEXT (`'pending'`, `'partial'`, `'settled'`)

3. **`expense_splits` (Deudas individuales por gasto):**
   - `id`: TEXT (UUID v4)
   - `expense_id`: TEXT (FK -> `expenses.id`)
   - `contact_id`: TEXT (FK -> `contacts.id`)
   - `amount_owed`: REAL
   - `status`: TEXT (`'pending'`, `'paid'`)
   - `settled_at`: TEXT nullable (ISO-8601 Timestamp del día en que saldó la deuda)
   - `payment_method`: TEXT nullable (`'bizum'`, `'cash'`, `'transfer'`, `'other'`)

## 4. Flujo UX Definido (Fase 1 - MVP)
1. **Captura, Deduplicación y Notificación:** Tras pagar con el móvil, el sensor nativo aplica una **ventana de deduplicación de 3 minutos** (si llega un reintento con el mismo comercio *case-insensitive/trimmed* o mismo importe exacto, actualiza el borrador existente manteniendo su `id`, renueva `detectedAt` y reemplaza la notificación previa en lugar de duplicarla) y lanza la notificación local: *"Se ha detectado un gasto de [Importe] en [Comercio]. ¿Deseas registrarlo como pago compartido?"*. Si el usuario la descarta explícitamente, se elimina; si la ignora sin abrirla, permanece disponible durante **48 horas** en la Bandeja de Pagos Detectados sin ensuciar SQLite ni el dashboard principal.
2. **Bandeja de Pagos Detectados (48 h):**
   - Accesible desde un botón en la barra superior de `HomeScreen` con un **badge numérico** cuando existan borradores pendientes de revisar.
   - Abre la hoja modal `DetectedExpensesInboxSheet` con los pagos detectados en las últimas 48 horas ordenados del más reciente al más antiguo, mostrando comercio, importe, origen y tiempo transcurrido.
   - Permite **Dividir** cada pago (abriendo `SplitExpenseSheet` precargado y eliminándolo automáticamente de la bandeja al guardar o descartar), **Descartar** individualmente o pulsar **Limpiar todo** para vaciar la bandeja.
3. **Modal de Reparto Rápido (Deep Link desde notificación o desde la Bandeja):**
   - Muestra comercio e importe total precargados (editables).
   - Permite seleccionar **1 o N personas** desde los contactos reales del teléfono (`flutter_contacts`) como opción predeterminada, o crear un **contacto rápido solo por nombre** ("invitado") si no está en la agenda.
   - Modos de reparto: **A partes iguales** (con opción *"Incluirme a mí en el reparto"* activada por defecto; el usuario que paga no genera fila de deuda consigo mismo, solo se crean `expense_splits` para los demás) o **Importes exactos**.
4. **Dashboard Principal:**
   - **Vista por Personas:** Agrupa cuánto debe cada contacto en total y permite liquidar todo de golpe o gasto a gasto (marcando fecha y método: Bizum, efectivo, etc.).
   - **Vista por Gastos:** Historial cronológico con barra/estado de cobro de cada pago compartido.
5. **Configuración Guiada por Plataforma (exclusiva por SO en `HomeScreen`):**
   - **iOS (`Theme.of(context).platform == TargetPlatform.iOS`):** Muestra un acceso rápido en la cabecera (`Configurar Atajos de Apple`) y una tarjeta recordatorio discreta/descartable (mientras no existan borradores detectados ni gastos de Apple Pay) que abren `ShortcutsSetupSheet`. Esta hoja modal explica en 3 pasos visuales cómo crear la automatización de **Cartera > Transacción** con **Ejecutar inmediatamente** y la acción **Registrar gasto detectado** de CuadraLo (vinculando **Importe** y **Comercio**), e incluye el botón seguro para abrir `shortcuts://`. Oculta por completo en Android y plataformas no iOS.
   - **Android (`Theme.of(context).platform == TargetPlatform.android`):** Muestra un acceso rápido en la cabecera (`Acceso a notificaciones`) y un aviso discreto/descartable (mientras el permiso de escucha siga pendiente) con acceso directo a `Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS` y la hoja modal `NotificationListenerSetupSheet` para comprobar el estado del servicio `NotificationListenerService`. Oculto por completo en iOS y el resto de plataformas.

## 5. Hoja de Ruta (Orden de Ejecución)
- **Hito 1 (Completado):** Estructura limpia del proyecto (Domain / Data / Presentation), modelos, interfaces de repositorio e implementación local con SQLite (`sqflite`) + configuración de notificaciones locales.
- **Hito 2 (Completado):** Puente nativo en Swift (`AppIntent` + notificación local con deep link) para probar la captura de Apple Pay en dispositivo físico iOS.
- **Hito 3 (Completado):** UI del Modal de Reparto (contactos reales + manuales, división N personas) y Dashboard principal.
- **Hito 4 (Actual):** Módulo nativo en Kotlin (`NotificationListenerService`) para captura automática en Android.
- **Fase 2 (Futura):** Adaptador cloud opcional (Supabase), detección automática de recepción de Bizum (notificaciones en Android / Open Banking PSD2 o reenvío de email en iOS) y reclamación rápida por WhatsApp.

## 6. Reglas de Desarrollo y Git para el Agente
- **Flujo de trabajo individual:** Trabajar directamente sobre la rama `develop` realizando commits atómicos y firmados con GPG usando Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`).
- **Rama `main` protegida:** Nunca hacer push directo a `main`. Las versiones estables se integran mediante Pull Request desde `develop` (o rama `release/vX.Y.Z`) hacia `main`, generando un **Tag firmado** (`vX.Y.Z`) y su correspondiente **Release** en GitHub.
- Priorizar código limpio, modular y fuertemente tipado (Dart, Swift, Kotlin).
- Antes de modificar archivos nativos (`Info.plist`, `AndroidManifest.xml`, `Runner.entitlements`), listar los cambios previstos.
- Mantener toda la UI y textos orientados al usuario en español.
