# Auth, Accounts, Profile & Business Provider Architecture

## Provider Dependency Graph

```
Supabase.auth.onAuthStateChange
         │
         v
┌─────────────────────────────────────────────┐
│  authStateProvider (StreamProvider)          │
│  Raw auth stream from Supabase              │
├─────────────────────────────────────────────┤
│  ├─► currentUserProvider    → User?         │
│  │     └─► isLoggedInProvider → bool        │
│  │                                          │
│  └─► ref.listen() in AccountsNotifier       │
│       on signedOut → state = AsyncData(null)│
└──────────────────┬──────────────────────────┘
                   │
                   v
┌──────────────────────────────────────────────────────────┐
│  accountsProvider (AsyncNotifierProvider<AccountsData?>) │
│  SINGLE SOURCE OF TRUTH for all account state            │
│                                                          │
│  build():                                                │
│    1. Supabase: client table → resolve client_id         │
│    2. API: GET /clients/accounts?client_id=X             │
│    3. API: GET /staff/my → enrich staff_ids              │
│                                                          │
│  State: AsyncLoading | AsyncData(null) | AsyncData({     │
│    clientId: int                                         │
│    businessId: int?    ← set for owner AND staff mode    │
│    employeeId: int?    ← set only in staff mode          │
│    isStaff: bool       ← true in staff mode              │
│    businesses: []      ← owned businesses                │
│    businessesStaff: [] ← staff positions (with staff_id) │
│  })                                                      │
│                                                          │
│  Mutations (local, no API):                              │
│    selectClient()    → bizId=null, empId=null, staff=F   │
│    selectBusiness(X) → bizId=X,    empId=null, staff=F   │
│    selectEmployee(E,B) → bizId=B,  empId=E,   staff=T   │
│    refresh()         → re-runs build()                   │
└───────────┬──────────────────────────────────────────────┘
            │
            │ .valueOrNull
            │
    ┌───────┴────────────────────────────────────────┐
    │          DERIVED PROVIDERS (all synchronous)    │
    │                                                 │
    │  clientIdProvider ──────────────── int?          │
    │  businessIdProvider ────────────── int?          │
    │  isBusinessModeProvider ────────── bool          │
    │    (bizId!=null && empId==null)                  │
    │  isStaffModeProvider ───────────── bool          │
    │    (empId!=null)                                 │
    │  activeEmployeeIdProvider ──────── int?          │
    │  activeBusinessProvider ────────── BusinessMini? │
    │    (lookup bizId in businesses[])                │
    │  userBusinessesProvider ────────── List<Biz>     │
    │  userStaffBusinessesProvider ──── List<Staff>    │
    │  isBusinessAccountActiveProvider ─ bool [compat] │
    │    (same as isBusinessModeProvider)              │
    │  userModeProvider ──────────────── bool [compat] │
    │    (delegates to isBusinessModeProvider)         │
    └───────┬─────────────────────────────────────────┘
            │
            │ watches accountsProvider
            │
    ┌───────┴─────────────────────────────────────────┐
    │  profileProvider (AsyncNotifierProvider)         │
    │                                                  │
    │  build():                                        │
    │    accounts = ref.watch(accountsProvider)         │
    │    if null → return null                          │
    │    Supabase: SELECT * FROM client                 │
    │              WHERE id = accounts.clientId         │
    │    → resolve photo URL from storage               │
    │                                                  │
    │  State: UserProfile (personal data only)          │
    │    id, userId, firstName, lastName, email,        │
    │    phone, photoId, bannerUrl, images, dob         │
    │    (NO business fields)                           │
    └───────┬──────────────────────────────────────────┘
            │
            │ watches profileProvider + activeBusinessProvider
            │
    ┌───────┴─────────────────────────────────────────┐
    │  businessProvider (AsyncNotifierProvider)        │
    │                                                  │
    │  build():                                        │
    │    profile = ref.watch(profileProvider)           │
    │    bizId  = ref.read(activeBusinessProvider)?.id  │
    │    API: GET /business/full/{bizId}                │
    │    → loads employees, services, leads, etc.       │
    │                                                  │
    │  State: BusinessDashboardData                     │
    │    full business profile, employees, services,    │
    │    leads, bookings, events, etc.                  │
    └──────────────────────────────────────────────────┘
```

## Startup Sequence

```
main()
  │
  v
appInitProvider ─── load .env, init Supabase, preload fonts
  │                 [shows PremiumLoadingScreen]
  v
ConnekApp.build()
  │
  ├── ref.watch(accountsProvider)  ← eagerly initializes accounts
  ├── ref.listen(authStateProvider) ← nav guards (signedOut → /login)
  │
  v
accountsProvider.build() runs async:
  │
  ├── 1. ref.listen(authStateProvider) ← sign-out clears state
  │
  ├── 2. Supabase query: client table
  │      user_id → client_id
  │      (auto-creates record if first login)
  │
  ├── 3. API: GET /clients/accounts?client_id=X  [8s timeout]
  │      → AccountsData { clientId, businessId, businesses[], businessesStaff[] }
  │
  └── 4. API: GET /staff/my  [5s timeout, if has staff positions]
         → enrich businessesStaff with real staff_ids
  │
  v
state = AsyncData(AccountsData)
  │
  ├── derived providers rebuild (clientId, businessId, etc.)
  ├── profileProvider rebuilds → fetches personal profile from Supabase
  └── businessProvider rebuilds → fetches full business data from API
```

## Account Switching

```
User taps account in bottom sheet
         │
    ┌────┴──────────┬────────────────┐
    │               │                │
    v               v                v
selectClient()  selectBusiness(X)  selectEmployee(E, B)
    │               │                │
    v               v                v
accountsProvider.state = AsyncData(copyWith(
  ┌──────────────┬───────────────┬──────────────────┐
  │ CLIENT       │ BUSINESS      │ EMPLOYEE         │
  │ bizId: null  │ bizId: X      │ bizId: B         │
  │ empId: null  │ empId: null   │ empId: E         │
  │ staff: false │ staff: false  │ staff: true      │
  └──────┬───────┴───────┬───────┴──────┬───────────┘
         │               │              │
         v               v              v
  All derived providers rebuild automatically
         │               │              │
         v               v              v
  Router navigates:
  /client/*       /business/*    /employee/dashboard/*
```

## Data Flow: What Watches What

```
authStateProvider
  │
  v
accountsProvider ◄─────────────────── ConnekApp (eagerly)
  │
  ├── profileProvider
  │     │
  │     └── bottom sheet (name, photo, email)
  │         business provider (profile.id → owner lookup)
  │
  ├── activeBusinessProvider
  │     │
  │     └── business provider (bizId → full profile)
  │         booking service (which biz to fetch for)
  │         call page, chat page (identity resolution)
  │         invoice sheet (logo, business name)
  │
  ├── userBusinessesProvider
  │     │
  │     └── bottom sheet (business tiles)
  │         sell page (business list)
  │
  ├── userStaffBusinessesProvider
  │     │
  │     └── bottom sheet (staff tiles)
  │
  ├── isBusinessModeProvider / userModeProvider
  │     │
  │     └── layout (sidebar identity, nav items)
  │         router (redirect guards)
  │         chat, call, search (mode-specific behavior)
  │
  └── isStaffModeProvider / activeEmployeeIdProvider
        │
        └── router (employee routing guard)
            employee session provider
            employee home page
```
