# Connek Frontend — Architecture

## Overview

Connek is a **B2B2C Flutter platform** that connects businesses with clients. It has two primary user modes — **Business** and **Client** — with a third mode for **Employees**. Internally, businesses also have access to an AI assistant called **Greg**.

The app targets Android, iOS, macOS, Windows, Linux, and Web from a single codebase.

---

## Directory Structure

```
lib/
├── main.dart                  # Entry point
├── core/                      # Shared infrastructure
│   ├── config/                # API endpoint configuration
│   ├── constants/             # App-wide constants (icons, categories)
│   ├── models/                # Shared domain models (UserProfile, Greg)
│   ├── providers/             # Global Riverpod providers (auth, theme, locale, user mode)
│   ├── router/                # GoRouter configuration
│   ├── services/              # Infrastructure services (API, auth, notifications, offline queue)
│   └── widgets/               # Reusable layout widgets (AppLayout, AppHeader, etc.)
├── features/                  # Feature modules
│   ├── auth/                  # Login, register, password reset, onboarding
│   ├── business/              # Business dashboard and management
│   ├── chat/                  # Messaging and AI chat
│   ├── client/                # Client dashboard and booking
│   ├── call/                  # Voice/video calls (WebRTC)
│   ├── employee/              # Employee dashboard
│   ├── home/                  # Landing page
│   ├── leads/                 # Lead management
│   ├── marketing/             # Marketing tools
│   ├── notifications/         # Push and in-app notifications
│   ├── office/                # Internal AI office (Greg) and staff management
│   ├── search/                # Business and service discovery
│   ├── settings/              # User settings and profile
│   ├── social/                # User profiles and social features
│   ├── splash/                # Splash screen
│   └── staff/                 # Staff management
├── shared/                    # Cross-feature models, services, and widgets
│   ├── models/                # Shared booking models
│   ├── pages/                 # Shared pages (booking details, legal)
│   ├── providers/             # Shared booking provider
│   ├── services/              # Shared booking service
│   └── widgets/               # Shared widgets (info sheet)
└── system_ui/                 # Design system library (50+ components)
    ├── core/                  # Design tokens (colors, spacing, radius)
    ├── data_display/          # Cards, tables, avatars, badges, charts, accordions
    ├── feedback/              # Dialogs, toasts, sheets, alerts, skeletons, progress
    ├── form/                  # Inputs, selects, checkboxes, OTP, date pickers, sliders
    ├── layout/                # Buttons, grid, collapsible, scroll areas, separators
    ├── navigation/            # Tabs, menus, breadcrumbs, pagination
    ├── typography.dart        # Font and text theme definitions
    └── system_ui.dart         # Barrel export
```

---

## Feature Module Structure

Each feature follows a consistent internal layout:

```
features/<name>/
├── models/                    # Data models for this feature
├── presentation/
│   ├── pages/                 # Full-screen views
│   ├── widgets/               # Feature-specific UI components
│   ├── providers/             # Riverpod state providers
│   └── sheets/                # Bottom sheets
├── repositories/              # Data access abstractions (where needed)
└── services/                  # Feature-specific services
```

Some older features (e.g. `client/`, `auth/`) keep pages and widgets at the feature root rather than under `presentation/`. Newer features follow the nested structure.

---

## State Management

The app uses **Flutter Riverpod 2.x** throughout.

| Provider type | Used for |
|---|---|
| `StateNotifierProvider` | Mutable state with logic (login, theme) |
| `NotifierProvider` | Simpler mutable state (user mode, theme toggle) |
| `FutureProvider` | Async data loading (app init, profile, business name) |
| `StateProvider` | Simple value state (tab index, view selection) |
| `Provider` | Singletons and computed values (ApiService, repositories) |

Async data is handled with `AsyncValue<T>` and `.when()` for loading / error / data states.

### Key global providers

| Provider | File | Purpose |
|---|---|---|
| `authProvider` | `core/providers/auth_provider.dart` | Supabase auth session |
| `themeProvider` | `core/providers/theme_provider.dart` | Light/dark/system theme (persisted) |
| `userModeProvider` | `core/providers/user_mode_provider.dart` | Business vs Client mode toggle |
| `localeProvider` | `core/providers/locale_provider.dart` | App locale (EN / ES) |
| `layoutProvider` | `core/providers/layout_provider.dart` | Layout shell state |
| `apiServiceProvider` | via `core/services/api_service.dart` | HTTP client singleton |

---

## Routing

Routing is handled by **GoRouter 17.x** (`lib/core/router/router.dart`).

**Key characteristics:**
- Auth guard via `redirect` callback watching `Supabase.instance.client.auth.onAuthStateChange`
- Role-based redirection: employees, business owners, and clients land on different routes
- Deep link support via `app_links` (`io.supabase.connek://` scheme for Stripe and password reset)
- Shell routes for the main app layout (`AppLayout`)

### Primary routes

| Path | Description |
|---|---|
| `/` | Entry — redirects based on auth state |
| `/login`, `/register` | Authentication |
| `/forgot-password`, `/reset-password`, `/confirm-phone` | Credential recovery |
| `/home` | Landing page |
| `/search` | Business/service discovery |
| `/client` | Client dashboard (sub-routes: overview, requests, booking, wallet, …) |
| `/business` | Business hub (multi-tab: clients, finances, leads, sales, services, admin) |
| `/office` | Greg AI and staff management |
| `/employee` | Employee dashboard |
| `/chat`, `/chat/:id`, `/new-chat` | Messaging |
| `/call`, `/call-history` | Calls |
| `/notifications` | Notification list |
| `/settings`, `/profile` | User settings |
| `/stripe-success` | Payment callback |

---

## Data Layer

### Backend integrations

**Supabase** (`supabase_flutter ^2.12.0`) is the primary backend:
- **Auth**: Email/password and OAuth (Google, Apple, Facebook)
- **Database**: Queries with Row Level Security (RLS)
- **Storage**: Image and video buckets
- **Realtime**: Live subscriptions where needed
- **Auth stream**: Used by GoRouter for reactive redirects

**Custom REST API** (`https://connek-dev-aa5f5db19836.herokuapp.com` by default):
- All calls go through `ApiService` (`core/services/api_service.dart`)
- JWT from Supabase is injected as `Authorization: Bearer <token>`
- Requests are queued when offline and replayed on reconnect (via `OfflineQueueService`)

### Environment configuration

Variables are loaded from `assets/env` (preferred) or `.env`:

```
SUPABASE_URL=...
SUPABASE_KEY=...
API_BASE_URL=...      # Falls back to the Heroku URL above
```

### Key services

| Service | File | Purpose |
|---|---|---|
| `ApiService` | `core/services/api_service.dart` | HTTP client with offline queue |
| `ConnectivityService` | `core/services/connectivity_service.dart` | Network status |
| `OfflineQueueService` | `core/services/offline_queue_service.dart` | Persist and replay failed requests |
| `NotificationService` | `core/services/notification_service.dart` | Push notification handling |
| `BiometricService` | `core/services/biometric_service.dart` | Face ID / Fingerprint |
| `SupabaseConfigService` | `core/services/supabase_config_service.dart` | Supabase initialization |

---

## UI Layer

### App shell

`AppLayout` (`core/widgets/layout.dart`) is the root shell widget for all authenticated pages. It provides:
- Adaptive header via `HeaderBuilder` and `AppHeader`
- Navigation menus: `PillMenuWidget` (clients), `BusinessMenuWidget`, `OfficeMenuWidget`
- Incoming call overlay (`IncomingCallOverlay`)
- Glass morphism background (`ModernGlass`)

### Design system (`lib/system_ui/`)

A custom component library built on top of **Shadcn UI** (`shadcn_ui ^0.45.1`) and **Material 3**:

- **Forms**: Inputs, selects, checkboxes, radios, switches, OTP, sliders, date pickers, text areas
- **Data display**: Cards, tables, avatars, badges, charts, carousels, accordions
- **Feedback**: Dialogs, toasts, bottom sheets, alerts, progress bars, skeletons, tooltips
- **Layout**: Buttons, grid, collapsible panels, scroll areas, separators
- **Navigation**: Tabs, menus, breadcrumbs, pagination

### Theming

- Three modes: **Light**, **Dark**, **System** — persisted in `SharedPreferences`
- Light: primary black, background `#F5F5F5`
- Dark: primary white, background `#121212`, surface `#1E1E1E`
- Typography: **Inter** and **LibreFranklin** via Google Fonts (preloaded at startup)
- Glass morphism via `ModernGlass` (BackdropFilter + blur + opacity)

### Responsive layout

- Desktop: split layouts, multi-column views
- Mobile: bottom sheets, full-screen modals, bottom navigation
- Adaptive padding and font sizes via media queries

---

## User Modes

The app supports three distinct roles, each with its own navigation shell:

| Mode | Entry route | Navigation |
|---|---|---|
| **Client** | `/client` | PillMenuWidget — Overview, Requests, Booking, Wallet, Bookmarks, Chat, Support |
| **Business** | `/business` | BusinessMenuWidget — Clients, Finances, Leads, Sales, Services, Admin |
| **Employee** | `/employee` | Simplified employee dashboard |

Business users also have access to `/office` for Greg AI and staff management.

Mode switching is managed by `userModeProvider` and enforced by the router's redirect logic.

---

## Key Dependencies

| Category | Package | Version |
|---|---|---|
| State management | `flutter_riverpod` | ^2.5.1 |
| Routing | `go_router` | ^17.0.1 |
| Backend | `supabase_flutter` | ^2.12.0 |
| Design system | `shadcn_ui` | ^0.45.1 |
| Fonts | `google_fonts` | ^6.3.3 |
| HTTP | `http` | ^1.6.0 |
| Calls | `flutter_webrtc` | ^1.2.1 |
| Maps | `flutter_map` | ^7.0.2 |
| Charts | `fl_chart` | ^1.1.1 |
| PDF | `pdf` + `printing` | ^3.11.3 / ^5.14.2 |
| Storage | `shared_preferences` | ^2.5.4 |
| Biometrics | `local_auth` | ^3.0.0 |
| Media | `image_picker`, `video_player`, `cached_network_image` | various |
| Notifications | `flutter_local_notifications` | ^18.0.1 |
| Env | `flutter_dotenv` | ^6.0.0 |
| Deep links | `app_links` | ^6.4.1 |
| i18n | `intl` + `flutter_localizations` | ^0.20.2 |

---

## Platform Support

| Platform | Notes |
|---|---|
| Android | Kotlin, Gradle Kotlin DSL |
| iOS | Swift, CocoaPods |
| macOS | Swift, Xcode |
| Windows | C++, CMake |
| Linux | C++, CMake |
| Web | `usePathUrlStrategy`, web font loading |

Generated plugin registrants for Windows, Linux, and macOS are auto-updated by Flutter tooling.

---

## Assets

```
assets/
├── images/               # Logos and graphics
├── videos/               # Video files
├── connek-icons/         # Custom icon set
├── lang/                 # i18n JSON files (en, es)
├── pdfs/                 # PDF documents
├── rive_animations/      # Rive animation files
├── audios/               # Audio files
├── jsons/                # Schema and data JSONs
├── fonts/                # Custom font files
└── environment_values/   # Environment configs
```
