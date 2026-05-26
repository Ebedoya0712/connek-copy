# Style audit — Connek

Archivos `.dart` analizados (excluyendo tokens): **676**
- Hex inline distintos: **476** | total ocurrencias: **4371**
- Tokens `AppPalette.*` distintos: **28** | total ocurrencias: **341**
- `Colors.*` literal: **11** distintos | total: **5753**
- Clusters detectados (RGB distance < 30): **115**

## 1. Tokens `AppPalette.*` en uso

| Token | Refs | Archivos |
|---|---:|---:|
| `AppPalette.red500` | 54 | 23 |
| `AppPalette.green500` | 46 | 14 |
| `AppPalette.blue500` | 41 | 9 |
| `AppPalette.white` | 32 | 6 |
| `AppPalette.neutral500` | 24 | 7 |
| `AppPalette.amber500` | 21 | 11 |
| `AppPalette.black` | 18 | 4 |
| `AppPalette.neutral400` | 17 | 7 |
| `AppPalette.purple600` | 16 | 4 |
| `AppPalette.neutral800` | 10 | 4 |
| `AppPalette.neutral600` | 10 | 7 |
| `AppPalette.navy900` | 6 | 2 |
| `AppPalette.blue600` | 5 | 5 |
| `AppPalette.neutral700` | 5 | 5 |
| `AppPalette.neutral900` | 5 | 2 |
| `AppPalette.neutral100` | 5 | 5 |
| `AppPalette.green600` | 4 | 4 |
| `AppPalette.neutral200` | 4 | 4 |
| `AppPalette.navy800` | 3 | 1 |
| `AppPalette.red400` | 3 | 1 |
| `AppPalette.neutral300` | 2 | 2 |
| `AppPalette.blue50` | 2 | 2 |
| `AppPalette.blue100` | 2 | 2 |
| `AppPalette.neutral50` | 2 | 2 |
| `AppPalette.blue400` | 1 | 1 |
| `AppPalette.purple800` | 1 | 1 |
| `AppPalette.purple950` | 1 | 1 |
| `AppPalette.purple900` | 1 | 1 |

## 2. `Colors.*` literal de Flutter en uso

Estos también violan la regla del design system. Deben mapearse a `CkColors`.

| `Colors.X` | Refs | Archivos |
|---|---:|---:|
| `Colors.white` | 3198 | 329 |
| `Colors.black` | 1167 | 227 |
| `Colors.grey` | 1022 | 168 |
| `Colors.red` | 208 | 76 |
| `Colors.green` | 48 | 22 |
| `Colors.blue` | 40 | 19 |
| `Colors.amber` | 34 | 16 |
| `Colors.orange` | 29 | 19 |
| `Colors.purple` | 5 | 4 |
| `Colors.teal` | 1 | 1 |
| `Colors.indigo` | 1 | 1 |

## 3. Clusters hex propuestos para `CkColors`

Cada cluster agrupa hex con distancia RGB < 30. El centroide es el promedio ponderado por frecuencia. El nombre es una sugerencia heurística — tú decides el nombre final del token en el Figma.

| # | Nombre sugerido | Centroide | Peso | Miembros |
|---:|---|---|---:|---|
| 1 | `neutral.900/black` | `#191C24` | 788 | #1A1D21 (125), #1A1D23 (61), #1A1A2E (36), #1C1F26 (33), #1A1A1A (28), #1F2937 (27), … (+115) |
| 2 | `accent.violet/indigo` | `#6465F2` | 493 | #6366F1 (468), #6B4EFF (16), #6C63FF (6), #7C5CFF (3) |
| 3 | `neutral.white` | `#F1F2F5` | 402 | #F3F4F6 (35), #E5E7EB (24), #F1F5F9 (22), #F8FAFC (20), #FAFAFA (20), #E4E4E7 (17), … (+82) |
| 4 | `primary.blue` | `#3A82F4` | 345 | #3B82F6 (230), #2F80ED (56), #4285F4 (55), #297DFF (2), #3E8EFF (2) |
| 5 | `feedback.error` | `#F04545` | 307 | #EF4444 (281), #FF5252 (14), #EF5350 (4), #EA4335 (2), #FF4B4B (1), #F43F5E (1), … (+4) |
| 6 | `feedback.success` | `#22C65F` | 237 | #22C55E (211), #25D366 (25), #1FC16B (1) |
| 7 | `feedback.success` | `#10B781` | 221 | #10B981 (198), #10A37F (23) |
| 8 | `warning/amber` | `#F59F0B` | 209 | #F59E0B (195), #F9AB00 (5), #EAB308 (4), #F9A825 (4), #FB8C00 (1) |
| 9 | `accent.violet/indigo` | `#8C5CF6` | 188 | #8B5CF6 (183), #A855F7 (5) |
| 10 | `accent.violet/indigo` | `#969DAB` | 101 | #9CA3AF (25), #8B92A1 (24), #94A3B8 (20), #A1A1AA (17), #8896A6 (7), #9AA0A6 (3), … (+3) |
| 11 | `accent.violet/indigo` | `#6B7180` | 91 | #6B7280 (43), #71717A (20), #64748B (18), #6B6B6B (4), #5A5A7A (3), #717182 (2), … (+1) |
| 12 | `primary.blue` | `#363946` | 75 | #374151 (20), #3F3F46 (10), #252D45 (9), #4A2C40 (6), #3D4046 (5), #363B42 (4), … (+15) |
| 13 | `primary.blue` | `#2260E8` | 68 | #2563EB (48), #1D4ED8 (13), #1877F2 (3), #1D6BFF (2), #1A73E8 (1), #1A56DB (1) |
| 14 | `neutral.900/black` | `#060609` | 67 | #09090B (23), #000000 (9), #0A0A0A (8), #020617 (6), #0B0B0E (2), #010101 (2), … (+14) |
| 15 | `primary.blue` | `#4F46E5` | 57 | #4F46E5 (55), #4B39EF (1), #515BD4 (1) |
| 16 | `feedback.success` | `#15A24B` | 55 | #16A34A (48), #0F9D58 (6), #009245 (1) |
| 17 | `primary.blue` | `#0DABE2` | 51 | #0EA5E9 (30), #06B6D4 (17), #1DA1F2 (2), #23B6E6 (2) |
| 18 | `accent.pink` | `#EC4899` | 45 | #EC4899 (45) |
| 19 | `feedback.success` | `#14B8A6` | 43 | #14B8A6 (43) |
| 20 | `accent.violet/indigo` | `#7E3AED` | 43 | #7C3AED (40), #9333EA (3) |
| 21 | `primary.blue` | `#0D70FE` | 34 | #1573FF (21), #0063FB (9), #007AFF (3), #0A84FF (1) |
| 22 | `feedback.success` | `#02D39A` | 27 | #02D39A (25), #02D39A (1), #02D39A (1) |
| 23 | `neutral.700` | `#51545F` | 26 | #52525B (17), #4B5563 (6), #5D5D6C (1), #57636C (1), #475569 (1) |
| 24 | `warning/amber` | `#F97417` | 21 | #F97316 (20), #F58529 (1) |
| 25 | `primary.blue` | `#4E88CB` | 21 | #4F87C9 (18), #4A8FD6 (2), #4A90D9 (1) |
| 26 | `feedback.success` | `#06946A` | 20 | #059669 (17), #0D8C6D (2), #128C7E (1) |
| 27 | `accent.violet/indigo` | `#818BF8` | 19 | #818CF8 (18), #7C7EF5 (1) |
| 28 | `feedback.success` | `#4ADE80` | 16 | #4ADE80 (16) |
| 29 | `primary.blue` | `#0386BF` | 14 | #0284C7 (6), #0891B2 (4), #0077B5 (2), #0088CC (2) |
| 30 | `feedback.success` | `#0E5B40` | 14 | #065F46 (3), #166534 (3), #14532D (3), #075E54 (2), #134E4A (1), #064E3B (1), … (+1) |
| 31 | `warning/amber` | `#FBBF25` | 12 | #FBBF24 (10), #FACC15 (1), #FBB03B (1) |
| 32 | `accent.pink` | `#DE2975` | 12 | #DB2777 (7), #E1306C (3), #DD2A7B (1), #ED1E79 (1) |
| 33 | `accent.violet/indigo` | `#60A5FA` | 11 | #60A5FA (11) |
| 34 | `neutral.800` | `#2C3036` | 10 | #2C3036 (10) |
| 35 | `feedback.success` | `#00FFCC` | 10 | #00FFCC (10) |
| 36 | `feedback.error` | `#DA2626` | 10 | #DC2626 (9), #C62828 (1) |
| 37 | `feedback.success` | `#129288` | 9 | #0D9488 (4), #249689 (3), #008888 (2) |
| 38 | `primary.blue` | `#3498DB` | 8 | #3498DB (8) |
| 39 | `neutral.300` | `#B5B6BA` | 8 | #B4B4B4 (4), #B8B7C2 (1), #B0B6C0 (1), #ADB5BD (1), #C0C0C0 (1) |
| 40 | `primary.blue` | `#243686` | 8 | #1E3A8A (3), #312E81 (2), #1E4D7B (1), #2E3192 (1), #1A2980 (1) |
| 41 | `primary.blue` | `#132552` | 8 | #12325A (3), #0D1C4D (2), #1E1B4B (2), #0F2650 (1) |
| 42 | `warning/amber` | `#D97706` | 7 | #D97706 (7) |
| 43 | `feedback.error` | `#B45309` | 7 | #B45309 (7) |
| 44 | `feedback.success` | `#84CC16` | 6 | #84CC16 (6) |
| 45 | `accent.pink` | `#FF9966` | 6 | #FF9966 (6) |
| 46 | `accent.violet/indigo` | `#94C7FC` | 6 | #93C5FD (3), #90CAF9 (2), #9FC7FF (1) |
| 47 | `feedback.error` | `#FF0000` | 5 | #FF0000 (5) |
| 48 | `feedback.error` | `#98174B` | 5 | #9D174D (4), #831843 (1) |
| 49 | `accent.pink` | `#FE6265` | 5 | #FF5E62 (4), #F87171 (1) |
| 50 | `feedback.success` | `#00C853` | 4 | #00C853 (4) |
| 51 | `accent.violet/indigo` | `#A78BFA` | 4 | #A78BFA (4) |
| 52 | `feedback.success` | `#3AAA52` | 4 | #34A853 (3), #4CAF50 (1) |
| 53 | `feedback.error` | `#8E3A0F` | 4 | #92400E (2), #78350F (1), #9A3412 (1) |
| 54 | `feedback.success` | `#34D399` | 3 | #34D399 (3) |
| 55 | `feedback.success` | `#052E16` | 3 | #052E16 (3) |
| 56 | `warning/amber` | `#FFD700` | 3 | #FFD700 (3) |
| 57 | `primary.blue` | `#003E9E` | 3 | #003FA1 (2), #003D99 (1) |
| 58 | `feedback.error` | `#C5175C` | 3 | #BE185D (2), #D4145A (1) |
| 59 | `warning/amber` | `#FFFD00` | 3 | #FFFC00 (2), #FFFF00 (1) |
| 60 | `accent.violet/indigo` | `#DB44F4` | 3 | #D946EF (2), #DF40FF (1) |

_… 55 clusters adicionales omitidos por brevedad._

## 4. Top 30 hex individuales más usados

| Hex | Refs | Archivos donde aparece (top 3) |
|---|---:|---|
| `#6366F1` | 468 | lib/core/push/push_service.dart, lib/core/ui/componentes/moleculas/ds_service_card.dart, lib/core/ui/componentes/widgets/action_button.dart |
| `#EF4444` | 281 | lib/core/ui/componentes/moleculas/ds_error_state.dart, lib/core/ui/componentes/widgets/business/earnings_summary_card.dart, lib/core/ui/componentes/widgets/business/expandable_contact_card.dart |
| `#3B82F6` | 230 | lib/core/ui/componentes/widgets/business/weekly_earnings_chart.dart, lib/core/ui/componentes/widgets/recent_files_list.dart, lib/features/_dev/sentry_test_page.dart |
| `#22C55E` | 211 | lib/core/ui/componentes/widgets/layout.dart, lib/features/auth/register_page.dart, lib/features/booking/views/booking_details_page.dart |
| `#10B981` | 198 | lib/core/ui/componentes/widgets/business/contact_badge.dart, lib/core/ui/componentes/widgets/business/earnings_summary_card.dart, lib/core/ui/componentes/widgets/client/transaction_row.dart |
| `#F59E0B` | 195 | lib/core/ui/componentes/widgets/business/contact_badge.dart, lib/core/ui/componentes/widgets/recent_files_list.dart, lib/core/ui/componentes/widgets/stripe_verification_banner.dart |
| `#8B5CF6` | 183 | lib/core/ui/componentes/moleculas/ds_service_card.dart, lib/core/ui/componentes/widgets/action_button.dart, lib/core/ui/componentes/widgets/business/contact_badge.dart |
| `#1A1D21` | 125 | lib/core/ui/componentes/moleculas/ds_empty_state.dart, lib/core/ui/componentes/moleculas/ds_error_state.dart, lib/core/ui/componentes/moleculas/ds_linked_card.dart |
| `#1A1D23` | 61 | lib/core/ui/componentes/moleculas/ds_empty_state.dart, lib/core/ui/componentes/moleculas/ds_linked_card.dart, lib/core/ui/componentes/moleculas/ds_stat_card.dart |
| `#2F80ED` | 56 | lib/features/call/presentation/pages/call_history_page.dart, lib/features/call/presentation/widgets/interactive_remote_view.dart, lib/features/chat/presentation/pages/chat_chats_page.dart |
| `#4285F4` | 55 | lib/core/ui/componentes/widgets/layout.dart, lib/features/booking/models/booking_model.dart, lib/features/booking/widgets/booking_job_updates_widget.dart |
| `#4F46E5` | 55 | lib/core/ui/componentes/widgets/header_builder.dart, lib/features/auth/login_page.dart, lib/features/auth/register_page.dart |
| `#16A34A` | 48 | lib/core/ui/componentes/widgets/layout.dart, lib/features/booking/views/booking_details_page.dart, lib/features/buy/pages/client_request_details_page.dart |
| `#2563EB` | 48 | lib/core/ui/componentes/widgets/app_dialog.dart, lib/core/ui/componentes/widgets/header_builder.dart, lib/core/ui/componentes/widgets/notification_bell.dart |
| `#EC4899` | 45 | lib/features/buy/pages/business_profile/widgets/luci_call_button.dart, lib/features/buy/presentation/sheets/quick_booking_sheet.dart, lib/features/call/presentation/pages/incoming_call_overlay.dart |
| `#14B8A6` | 43 | lib/features/buy/views/bookmarks/client_bookmarks_page.dart, lib/features/chat/presentation/pages/chat_page.dart, lib/features/chat/presentation/widgets/chat_attachment_panel.dart |
| `#6B7280` | 43 | lib/features/buy/views/booking/client_booking_page.dart, lib/features/buy/views/requests/client_requests_page.dart, lib/features/buy/widgets/client_booking_calendar.dart |
| `#7C3AED` | 40 | lib/features/booking/views/booking_details_page.dart, lib/features/call/presentation/pages/call_page.dart, lib/features/chat/presentation/pages/modern_chat_demo.dart |
| `#1A1A2E` | 36 | lib/core/ui/componentes/widgets/recent_files_list.dart, lib/features/booking/views/booking_details_page.dart, lib/features/buy/pages/business_profile/events_tab.dart |
| `#F3F4F6` | 35 | lib/core/ui/componentes/moleculas/ds_empty_state.dart, lib/core/ui/componentes/moleculas/ds_linked_card.dart, lib/core/ui/componentes/moleculas/ds_stat_card.dart |
| `#1C1F26` | 33 | lib/core/ui/componentes/widgets/map_ui.dart, lib/core/ui/componentes/widgets/send_widget.dart, lib/features/booking/views/booking_details_page.dart |
| `#0EA5E9` | 30 | lib/features/chat/presentation/pages/greg_chat_page.dart, lib/features/chat/presentation/pages/marketing_chat_page.dart, lib/features/chat/presentation/widgets/modern_chat_input.dart |
| `#1A1A1A` | 28 | lib/features/assistant/presentation/widgets/assistant_overlay.dart, lib/features/auth/register_page.dart, lib/features/booking/views/booking_details_page.dart |
| `#1F2937` | 27 | lib/features/call/presentation/pages/call_page.dart, lib/features/chat/presentation/widgets/modern_chat_input.dart, lib/features/discover/discover_page.dart |
| `#111827` | 25 | lib/features/buy/views/wallet/widgets/deposit_sheet.dart, lib/features/call/presentation/pages/call_page.dart, lib/features/discover/discover_page.dart |
| `#9CA3AF` | 25 | lib/features/chat/presentation/widgets/modern_chat_input.dart, lib/features/discover/discover_page.dart, lib/features/home/presentation/widgets/home_feed_card.dart |
| `#0F172A` | 25 | lib/features/auth/login_page.dart, lib/features/call/presentation/pages/call_page.dart, lib/features/call/presentation/pages/incoming_call_overlay.dart |
| `#25D366` | 25 | lib/features/booking/views/booking_details_page.dart, lib/features/office/assets/assets_page.dart, lib/features/office/pages/whatsapp_setup_page.dart |
| `#02D39A` | 25 | lib/features/sell/presentation/views/dashboard/business_dashboard_financial_chart.dart, lib/features/sell/presentation/views/finances/add_manual_transaction_dialog.dart, lib/features/sell/presentation/views/finances/business_accounting_page.dart |
| `#8B92A1` | 24 | lib/core/ui/componentes/moleculas/ds_empty_state.dart, lib/core/ui/componentes/moleculas/ds_error_state.dart, lib/core/ui/componentes/moleculas/ds_linked_card.dart |

## 5. Propuesta de paleta derivada (`CkColors`)

Dart sugerido — copiar/pegar al `ck_tokens.dart` después de validar nombres:

```dart
class CkColors {
  CkColors._();
  static const Color neutral900Orblack1 = Color(0xFF191C24); // peso=788
  static const Color accentvioletOrindigo2 = Color(0xFF6465F2); // peso=493
  static const Color neutralwhite3 = Color(0xFFF1F2F5); // peso=402
  static const Color primaryblue4 = Color(0xFF3A82F4); // peso=345
  static const Color feedbackerror5 = Color(0xFFF04545); // peso=307
  static const Color feedbacksuccess6 = Color(0xFF22C65F); // peso=237
  static const Color feedbacksuccess7 = Color(0xFF10B781); // peso=221
  static const Color warningOramber8 = Color(0xFFF59F0B); // peso=209
  static const Color accentvioletOrindigo9 = Color(0xFF8C5CF6); // peso=188
  static const Color accentvioletOrindigo10 = Color(0xFF969DAB); // peso=101
  static const Color accentvioletOrindigo11 = Color(0xFF6B7180); // peso=91
  static const Color primaryblue12 = Color(0xFF363946); // peso=75
  static const Color primaryblue13 = Color(0xFF2260E8); // peso=68
  static const Color neutral900Orblack14 = Color(0xFF060609); // peso=67
  static const Color primaryblue15 = Color(0xFF4F46E5); // peso=57
  static const Color feedbacksuccess16 = Color(0xFF15A24B); // peso=55
  static const Color primaryblue17 = Color(0xFF0DABE2); // peso=51
  static const Color accentpink18 = Color(0xFFEC4899); // peso=45
  static const Color feedbacksuccess19 = Color(0xFF14B8A6); // peso=43
  static const Color accentvioletOrindigo20 = Color(0xFF7E3AED); // peso=43
  static const Color primaryblue21 = Color(0xFF0D70FE); // peso=34
  static const Color feedbacksuccess22 = Color(0xFF02D39A); // peso=27
  static const Color neutral70023 = Color(0xFF51545F); // peso=26
  static const Color warningOramber24 = Color(0xFFF97417); // peso=21
  static const Color primaryblue25 = Color(0xFF4E88CB); // peso=21
}
```
