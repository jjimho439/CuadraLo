# CuadraLo

**CuadraLo** es una aplicación móvil multiplataforma (*local-first*, desarrollada en Flutter) diseñada para detectar automáticamente pagos realizados con el móvil, preguntar mediante una notificación interactiva si deseas registrar el gasto como compartido y ayudarte a llevar el control exacto de quién ya te ha devuelto su parte (vía Bizum, efectivo, transferencia u otro método) y quién sigue pendiente.

---

## Características principales

- **Captura automática de pagos con Apple Pay (iOS 17+):**
  - Integración en segundo plano mediante `AppIntents` (`openAppWhenRun = false`) conectada a la automatización personal de **Cartera > Transacción** de Apple Atajos.
  - **Deduplicación inteligente de 3 minutos:** si llega un reintento con el mismo comercio (*case-insensitive* / *trimmed*) o el mismo importe exacto, actualiza el borrador vigente conservando su `id` y reemplaza la notificación anterior en lugar de duplicarla.
  - **Notificación interactiva con deep link (`cuadralo://split?id=<uuid>`):** permite abrir directamente el modal de reparto precargado o descartar el aviso.
- **Bandeja de Pagos Detectados (48 horas):**
  - Los pagos detectados que no atiendas al momento se conservan temporalmente durante **48 horas** en el almacén nativo sin ensuciar la base de datos principal.
  - Accesible desde el icono con badge numérico en la cabecera de `HomeScreen` (`DetectedExpensesInboxSheet`), con acciones para **Dividir**, **Descartar** individualmente o **Limpiar todo**.
- **Guía visual de configuración de Atajos (exclusiva de iOS):**
  - Hoja modal `ShortcutsSetupSheet` con **3 pasos visuales** y acceso seguro a `shortcuts://` para configurar la automatización en iPhone en menos de un minuto.
  - Visible exclusivamente en iOS (`Theme.of(context).platform == TargetPlatform.iOS`), dejando reservado el mismo espacio contextual para la futura configuración de acceso a notificaciones en Android (Hito 4).
- **Modal de Reparto Rápido (`SplitExpenseSheet`):**
  - Comercio e importe editables (precargados si provienen de un pago detectado o vacíos en modo manual).
  - Selección de **1 o N personas** desde contactos reales de la agenda (`flutter_contacts`), contactos frecuentes/recientes o **invitados manuales solo por nombre** (y teléfono opcional).
  - Búsqueda por nombre/teléfono adaptada al teclado sin overflows, manteniendo visibles el buscador y los resultados filtrados mientras escribes.
  - Dos modos de reparto:
    - **A partes iguales:** con opción *"Incluirme a mí en el reparto"* activada por defecto (el pagador no genera deuda consigo mismo).
    - **Importes exactos:** sincronización automática inicial que respeta ediciones manuales y valida que la suma asignada no supere el importe total.
- **Dashboard Principal (`HomeScreen`):**
  - Resumen superior del importe total pendiente de cobro.
  - **Pestaña Personas:** agrupa el saldo pendiente por deudor y permite liquidar todo de golpe o gasto a gasto registrando fecha y método de pago (**Bizum**, **Efectivo**, **Transferencia**, **Otro**).
  - **Pestaña Gastos:** historial cronológico con estado (`Pendiente`, `Parcial`, `Saldado`), progreso de cobro, reversión de cobros y eliminación segura.

---

## Arquitectura (Local-First & Desacoplada)

La aplicación sigue una separación estricta en tres capas (**Domain / Data / Presentation**) apoyada en el patrón repositorio:

- La capa de presentación (`HomeScreen`, `DashboardController`, widgets) **nunca** accede directamente a SQLite ni a detalles de almacenamiento concretos; todo pasa por `ContactRepository` y `ExpenseRepository`.
- **Fase 1 (MVP Local-First):** persistencia relacional offline mediante **SQLite (`sqflite`)** en el dispositivo, con respuesta instantánea y sin fricción de registro/login.
- **Fase 2 (Cloud opcional):** preparada para conectar un adaptador remoto (**Supabase / PostgreSQL + Edge Functions**) sobre las mismas interfaces de repositorio sin modificar la UI.

### Estructura del proyecto

```text
lib/
├── main.dart                                # Composición de dependencias y arranque
├── domain/
│   ├── entities/                            # Contact, Expense, ExpenseSplit, DetectedExpenseDraft
│   ├── repositories/                        # Interfaces ContactRepository y ExpenseRepository
│   └── services/                            # SplitCalculator, PhoneNumberNormalizer, DeviceContactsGateway
├── data/
│   ├── datasources/local/                   # DatabaseHelper (esquema SQLite)
│   ├── mappers/                             # Mapeo filas SQLite <-> entidades de dominio
│   ├── repositories/                        # SqliteContactRepository y SqliteExpenseRepository
│   └── services/                            # NativePaymentCaptureService, LocalNotificationService, FlutterDeviceContactsGateway
└── presentation/
    ├── app.dart                             # CuadraLoApp (MaterialApp y tema)
    ├── controllers/                         # DashboardController
    ├── screens/                             # HomeScreen
    ├── utils/                               # SpanishFormatters (moneda, fechas, tiempo relativo)
    └── widgets/                             # SplitExpenseSheet, DetectedExpensesInboxSheet, ShortcutsSetupSheet, SettleDebtSheet, etc.

ios/Runner/
├── AppDelegate.swift                        # Registro de notificaciones y puente Flutter
├── SceneDelegate.swift                      # Captura de deep links cuadralo://split
├── RecordDetectedExpenseIntent.swift        # AppIntent "Registrar gasto detectado" (iOS 17+)
├── PendingExpenseStore.swift                # Almacén temporal 48 h + deduplicación 3 min
├── DetectedExpenseNotificationManager.swift # Notificaciones locales interactivas
└── PaymentCaptureBridge.swift               # MethodChannel com.cuadralo/payment_capture
```

---

## Modelo de datos relacional

| Tabla | Descripción | Campos clave |
| --- | --- | --- |
| `contacts` | Agenda de deudores (reales o invitados) | `id`, `device_contact_id`, `display_name`, `phone_number` (`+34...`), `is_manual` |
| `expenses` | Cabecera del pago realizado | `id`, `merchant`, `total_amount`, `source` (`apple_pay`, `android_notification`, `manual`), `paid_at`, `status` (`pending`, `partial`, `settled`) |
| `expense_splits` | Deudas individuales por gasto | `id`, `expense_id` (FK), `contact_id` (FK), `amount_owed`, `status` (`pending`, `paid`), `settled_at`, `payment_method` (`bizum`, `cash`, `transfer`, `other`) |

---

## Canal nativo `com.cuadralo/payment_capture`

Contrato de comunicación entre Flutter y los sensores nativos (implementado en iOS; paridad prevista para Android en el Hito 4):

| Método | Dirección | Descripción |
| --- | --- | --- |
| `consumeInitialDetectedExpense` | Flutter → Nativo | Devuelve y consume el borrador que abrió la app en arranque en frío (*cold start*). |
| `onDetectedExpenseOpened` | Nativo → Flutter | Entrega en caliente (*warm start*) el borrador pulsado desde notificación o deep link. |
| `getPendingExpenses` | Flutter → Nativo | Devuelve los borradores vigentes (últimas 48 h) del más reciente al más antiguo. |
| `clearPendingExpense` | Flutter → Nativo | Elimina un borrador por `id` y retira su notificación asociada. |
| `clearAllPendingExpenses` | Flutter → Nativo | Vacía todos los borradores pendientes y limpia sus notificaciones. |
| `openShortcutsApp` *(solo iOS)* | Flutter → Nativo | Comprueba `canOpenURL(shortcuts://)` (`LSApplicationQueriesSchemes`) y abre Apple Atajos devolviendo `bool`. |

---

## Configuración de captura automática en iOS (Apple Atajos)

También disponible paso a paso dentro de la app desde **Configurar Atajos de Apple** en `HomeScreen`:

1. Abre **Atajos** en tu iPhone, ve a **Automatización > + > Transacción** (en Cartera) y selecciona las tarjetas que usas habitualmente.
2. Activa **Ejecutar inmediatamente** para que se ejecute en segundo plano sin pedir confirmación en cada pago.
3. Añade la acción **Registrar gasto detectado** de **CuadraLo** y vincula las variables **Importe** y **Comercio** de la transacción.

---

## Requisitos y desarrollo local

### Requisitos previos
- **Flutter SDK** con Dart `^3.14.0`
- **Xcode** (para compilar y probar en iOS físico / simulador; requiere iOS 17+ para la automatización de Transacción de Cartera)
- **Android Studio / SDK** (para compilación en Android)

### Comandos habituales

```bash
# Instalar dependencias
flutter pub get

# Análisis estático
flutter analyze

# Ejecutar toda la suite de tests (unitarios, repositorios SQLite FFI y widgets)
flutter test

# Ejecutar en dispositivo conectado
flutter run
```

---

## Hoja de ruta

- **Hito 1 (Completado):** Arquitectura limpia (Domain / Data / Presentation), modelos, interfaces de repositorio, SQLite (`sqflite`) y notificaciones locales.
- **Hito 2 (Completado):** Puente nativo en Swift (`AppIntent`, deduplicación de 3 min, retención 48 h, notificaciones interactivas y deep links).
- **Hito 3 (Completado):** Modal de reparto rápido (contactos reales + manuales, partes iguales e importes exactos), Bandeja de Pagos Detectados (48 h), Dashboard principal y guía visual de Apple Atajos exclusiva de iOS.
- **Hito 4 (Próximo):** Módulo nativo en Kotlin (`NotificationListenerService`) para captura automática de pagos en Android y guía contextual de permiso de acceso a notificaciones.
- **Fase 2 (Futura):** Adaptador cloud opcional (Supabase), detección automática de Bizums recibidos y reclamación rápida por WhatsApp (`wa.me`).

---

## Flujo de trabajo Git

- Desarrollo activo en la rama `develop` con commits atómicos y firmados con GPG siguiendo **Conventional Commits** (`feat:`, `fix:`, `chore:`, `docs:`, `test:`, `refactor:`).
- Rama `main` protegida: las versiones estables se integran mediante Pull Request desde `develop` hacia `main`, generando un **Tag firmado** (`vX.Y.Z`) y su Release en GitHub.
