/// # Connek UI — barrel del design system
///
/// **TODOS los componentes UI reutilizables viven en `componentes/`.**
/// Una sola línea de import te da acceso a todo el design system:
///
/// ```dart
/// import 'package:connek_frontend/core/ui/ui.dart';
/// ```
///
/// Y ya tenés acceso a:
///
/// - **componentes/widgets/** (40+) — shell de la app + componentes con
///   lógica de presentación: `AppLayout`, `AppHeaderWidget`,
///   `AppBottomSheet`, `AppDialog`, `AppPage`, `ConfirmDialog`,
///   `ConnekSheet`, `DsSafeScaffold`, `DsSafeArea`, `EmptySpace`,
///   `PremiumLoader`, `SwipeBackWrapper`, `ImageViewer`, `MapUi`,
///   `MarkdownText`, `NotificationBell`, `QuickActionsSheet`,
///   `GlassEffects`, `GlassFabButton`, `NeonCometEffect`,
///   `PortfolioViewer`, `RecentFilesList`, `SendWidget`,
///   `BiometricAuthGuard`, `StripeVerificationBanner`, etc.
///
/// - **componentes/moleculas/** (4+) — combinaciones de atomos:
///   `DsBigStatCard`, `DsMiniStatCard`, `DsLinkedCard`, `DsEmptyState`.
///
/// - **componentes/organismos/** (1+) — componentes complejos:
///   `DsCountToggle` + `DsToggleSide`.
///
/// - **componentes/{data_display,feedback,form,layout,navigation,utils}/**
///   shadcn-style port (42 archivos): typography, buttons, cards, badges,
///   avatars, charts, tables, accordions, carousels, tabs, breadcrumbs,
///   pagination, menus, inputs, OTP, sliders, radios, date pickers,
///   selects, dialogs, toasts.
///
/// - **Tokens visuales** (`core/theme/app_tokens.dart`): `AppPalette`,
///   `AppRadius`, `AppDurations`, `AppCurves`, `AppComponents`.
///
/// **Total: ~90 componentes reusables disponibles con 1 import.**
///
/// ## Reglas
///
/// 1. Cualquier componente UI reutilizable nuevo va a `componentes/`.
///    Subcarpeta según naturaleza: `widgets/` (con lógica),
///    `moleculas/` (combinaciones), `organismos/` (complejos).
/// 2. Si lo usás en 2+ features → va a `componentes/`. Si es exclusivo
///    de una feature → queda en `features/<x>/widgets/`.
/// 3. Naming: `Ds*` para atómicos/moléculas/organismos genéricos,
///    `App*` para shell, `Connek*` para helpers de sheet.
/// 4. SafeArea: usar `DsSafeScaffold` fuera del shell, `AppPage`
///    dentro del shell. **REGLA INVIOLABLE** (ver `core/ui/README.md`).
library;

// ── Theme tokens — paleta + spacing + radii + durations + curves ───
export 'package:connek_frontend/core/theme/app_tokens.dart';

// ── componentes/widgets — shell + componentes con logica ──────────

export 'componentes/widgets/action_button.dart';
export 'componentes/widgets/app_bottom_sheet.dart';
export 'componentes/widgets/app_dialog.dart';
export 'componentes/widgets/app_icon.dart';
export 'componentes/widgets/app_page.dart';
export 'componentes/widgets/app_popup_menu.dart';
export 'componentes/widgets/biometric_auth_guard.dart';
export 'componentes/widgets/category_badge.dart';
export 'componentes/widgets/confirm_dialog.dart';
export 'componentes/widgets/connek_sheet.dart';
export 'componentes/widgets/ds_safe_scaffold.dart';
export 'componentes/widgets/empty_space.dart';
export 'componentes/widgets/file_display_widget.dart';
export 'componentes/widgets/file_upload_widget.dart';
export 'componentes/widgets/glass_effects.dart';
export 'componentes/widgets/glass_fab_button.dart';
export 'componentes/widgets/header_builder.dart';
export 'componentes/widgets/image_viewer.dart';
export 'componentes/widgets/info_sheet.dart';
export 'componentes/widgets/invoice_card.dart';
export 'componentes/widgets/layout.dart';
export 'componentes/widgets/layout_provider.dart';
export 'componentes/widgets/map_ui.dart';
export 'componentes/widgets/markdown_text.dart';
export 'componentes/widgets/neon_comet_effect.dart';
export 'componentes/widgets/notification_bell.dart';
export 'componentes/widgets/page_top_clearance.dart';
export 'componentes/widgets/pdf_preview_page.dart';
export 'componentes/widgets/persisted_reorderable_grid.dart';
export 'componentes/widgets/picked_file_data.dart';
export 'componentes/widgets/pill_menu_widget.dart';
export 'componentes/widgets/portfolio_viewer.dart';
export 'componentes/widgets/premium_loader.dart';
export 'componentes/widgets/profile_shell.dart';
export 'componentes/widgets/quick_actions_fab.dart';
export 'componentes/widgets/quick_actions_sheet.dart';
export 'componentes/widgets/recent_files_list.dart';
export 'componentes/widgets/send_widget.dart';
export 'componentes/widgets/side_menu.dart';
export 'componentes/widgets/stripe_verification_banner.dart';
export 'componentes/widgets/swipe_back_wrapper.dart';
export 'componentes/widgets/texts.dart';

// ── componentes/moleculas — combinaciones de atomos ────────────────

export 'componentes/moleculas/ds_action_list_card.dart';
export 'componentes/moleculas/ds_empty_state.dart';
export 'componentes/moleculas/ds_option_row.dart';
export 'componentes/moleculas/ds_error_state.dart';
export 'componentes/moleculas/ds_linked_card.dart';
export 'componentes/moleculas/ds_page_header.dart';
export 'componentes/moleculas/ds_section_header.dart';
export 'componentes/moleculas/ds_service_card.dart';
export 'componentes/moleculas/ds_stat_card.dart';
export 'componentes/moleculas/ds_stats_bar.dart';

// ── componentes/widgets/home — componentes especificos del home ─────

export 'componentes/widgets/home/home_hero.dart';

// ── componentes/widgets/business — componentes del business overview ─

export 'componentes/widgets/business/activity_log_item.dart';
export 'componentes/widgets/business/contact_badge.dart';
export 'componentes/widgets/business/earnings_summary_card.dart';
export 'componentes/widgets/business/expandable_contact_card.dart';
export 'componentes/widgets/business/gradient_stat_card.dart';
export 'componentes/widgets/business/lead_row_item.dart';
export 'componentes/widgets/business/quick_actions_row.dart';
export 'componentes/widgets/business/weekly_earnings_chart.dart';

// ── componentes/widgets/details — building blocks de detail pages ───

export 'componentes/widgets/details/bottom_action_bar.dart';
export 'componentes/widgets/details/contact_hero.dart';
export 'componentes/widgets/details/info_tile.dart';

// ── componentes/widgets/client — componentes del lado buy/cliente ──

export 'componentes/widgets/client/client_action_card.dart';
export 'componentes/widgets/client/transaction_row.dart';

// ── componentes/organismos — componentes complejos ─────────────────

export 'componentes/organismos/ds_count_toggle.dart';
export 'componentes/organismos/ds_filter_chips.dart';
export 'componentes/organismos/ds_tab_pills.dart';
export 'componentes/widgets/details/profile_hero.dart';

// ── componentes/{shadcn-style port} ───────────────────────────────
//
// Typography (AppText + headings + body + caption + label + code),
// buttons, cards, badges, avatars, charts, tables, accordions,
// carousels, tabs, breadcrumbs, pagination, menus, inputs, OTP,
// sliders, radios, date pickers, selects, dialogs, toasts.

export 'componentes/typography.dart';

// data_display
export 'componentes/data_display/accordions.dart';
export 'componentes/data_display/avatars.dart';
export 'componentes/data_display/badges.dart';
export 'componentes/data_display/cards.dart';
export 'componentes/data_display/carousels.dart';
export 'componentes/data_display/charts.dart';
export 'componentes/data_display/tables.dart';

// feedback
export 'componentes/feedback/alerts.dart';
export 'componentes/feedback/dialogs.dart';
export 'componentes/feedback/hover_cards.dart';
export 'componentes/feedback/popovers.dart';
export 'componentes/feedback/progress.dart';
export 'componentes/feedback/sheets.dart';
export 'componentes/feedback/skeletons.dart';
export 'componentes/feedback/toasts.dart';
export 'componentes/feedback/tooltips.dart';

// form
export 'componentes/form/checkboxes.dart';
export 'componentes/form/date_pickers.dart';
export 'componentes/form/inputs.dart';
export 'componentes/form/labels.dart';
export 'componentes/form/otp.dart';
export 'componentes/form/radios.dart';
export 'componentes/form/selects.dart';
export 'componentes/form/sliders.dart';
export 'componentes/form/switches.dart';
export 'componentes/form/text_areas.dart';

// layout
export 'componentes/layout/aspect_ratio.dart';
export 'componentes/layout/back_button.dart';
export 'componentes/layout/buttons.dart';
export 'componentes/layout/collapsible.dart';
export 'componentes/layout/grid.dart';
export 'componentes/layout/resizable.dart';
export 'componentes/layout/scroll_areas.dart';
export 'componentes/layout/separators.dart';

// navigation
export 'componentes/navigation/breadcrumbs.dart';
export 'componentes/navigation/menu_items.dart';
export 'componentes/navigation/menus.dart';
export 'componentes/navigation/pagination.dart';
export 'componentes/navigation/tabs.dart';

// utils
export 'componentes/utils/theme_toggle.dart';
