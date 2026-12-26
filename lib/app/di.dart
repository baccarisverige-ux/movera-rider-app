import 'dart:async';
import 'package:movera_rider/features/saved_places/application/place_limit_notice.dart';
import 'package:movera_rider/core/api/account_refusals.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:movera_rider/core/realtime/call_events.dart';
import 'package:movera_rider/core/auth/biometric/biometric_platform.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/core/app_update/ride_live_signal.dart';
import 'package:movera_rider/features/calls/application/rider_trip_calls.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/core/config/rider_zones_controller.dart';
import 'package:movera_rider/app/legal_country.dart';
import 'package:movera_rider/core/content/rider_content_controller.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/app/lifecycle/app_lifecycle.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/config/pin_composition.dart';
import 'package:movera_rider/app/config/repository_composition.dart';
import 'package:movera_rider/app/config/transport_composition.dart';
import 'package:movera_rider/app/config/auth_composition.dart';
import 'package:movera_rider/app/config/wallet_composition.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/place_search.dart';
import 'package:movera_rider/core/logging/crash_reporter.dart';
import 'package:movera_rider/core/maps/google_map_provider.dart';
import 'package:movera_rider/core/maps/map_camera_controller.dart';
import 'package:movera_rider/core/maps/map_facade.dart';
import 'package:movera_rider/core/maps/map_lifecycle.dart';
import 'package:movera_rider/core/maps/marker_store.dart';
import 'package:movera_rider/core/maps/routing_service.dart';
import 'package:movera_rider/core/motion/motion_engine.dart';
import 'package:movera_rider/core/notifications/push_permission_gate.dart';
import 'package:movera_rider/core/notifications/firebase_push_service.dart';
import 'package:movera_rider/core/notifications/push_service.dart';
import 'package:movera_rider/core/observability/crash_report.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/core/observability/http_observability.dart';
import 'package:movera_rider/core/observability/observability.dart';
import 'package:movera_rider/core/payments/api_payment_gateway.dart';
import 'package:movera_rider/core/payments/mock_payment_gateway.dart';
import 'package:movera_rider/core/payments/payment_gateway.dart';
import 'package:movera_rider/core/permissions/permission_service.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/core/sockets/socket_client.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/destination/application/destination_controller.dart';
import 'package:movera_rider/features/destination/application/destination_session.dart';
import 'package:movera_rider/features/destination_search/application/destination_search_controller.dart';
import 'package:movera_rider/features/onboarding/application/onboarding_controller.dart';
import 'package:movera_rider/features/history/data/ride_history_repositories.dart';
import 'package:movera_rider/features/history/domain/ride_history_repository.dart';
import 'package:movera_rider/features/messages/data/api_trip_call.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/data/api_trip_messages.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/driver_arriving/application/driver_photo.dart';
import 'package:movera_rider/features/messages/domain/trip_call_transport.dart';
import 'package:movera_rider/features/messages/domain/trip_messages_transport.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/data/api_payment_method_repository.dart';
import 'package:movera_rider/features/payments/data/api_saved_cards_store.dart';
import 'package:movera_rider/features/payments/data/card_setup_repository.dart';
import 'package:movera_rider/features/vouchers/data/voucher_repository.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/local_payment_repository.dart';
import 'package:movera_rider/features/payments/data/consent_after_language.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/payment_repository.dart';
import 'package:movera_rider/features/pickup/application/pickup_session.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_walk.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/app_language_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/account_security_repository.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/data/api_scheduled_ride_rules_source.dart';
import 'package:movera_rider/features/reservations/data/config_scheduled_ride_rules_source.dart';
import 'package:movera_rider/features/reservations/data/disabled_reservation_repository.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/data/mock_reservation_dispatch.dart';
import 'package:movera_rider/features/reservations/data/switched_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/saved_places/application/saved_places_controller.dart';
import 'package:movera_rider/features/saved_places/data/server_saved_places.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/wallet/application/wallet_controller.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_history.dart';
import 'package:movera_rider/features/wallet/data/api_wallet_repository.dart';
import 'package:movera_rider/features/wallet/data/switched_wallet_repository.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/domain/wallet_ledger.dart';
import 'package:movera_rider/core/preview/preview_mode.dart';

class AppScope {
  AppScope._(this.environment)
    : flags = FeatureFlags.forEnvironment(environment),
      maps = GoogleMapProvider(),
      mapLifecycle = MapLifecycleController(),
      markers = MarkerStore(),
      motion = MotionEngine(),
      ride = RideSession(),
      // Contract v0.18.25: an admin preview runs on its read-only token.
      tokens = PreviewMode.current.active
          ? PreviewTokenStore(PreviewMode.current.token!)
          : SecureTokenStore(),
      realtime = RealtimeConnection(),
      wallet = WalletLedger(),
      lifecycle = AppLifecycleObserver(),
      permissions = PermissionService(),
      search = PlaceSearchService(),
      location = LocationRepository(),
      crashes = const CrashReporter(),
      pickup = PickupSession(),
      destination = DestinationSession(),
      booking = BookingCoordinator() {
    _endChatsWhenNoRide();
    // Job 19: any 403 account_suspended shows the blocked screen.
    AccountRefusals.onRefused = RiderModeration.onRefused;
    LocationRepository.mayAsk = () =>
        !RiderModeration.current.value.blocksRiding;
    ServerSavedPlaces.onTooMany = showPlaceLimitNotice;
    ServerSavedPlaces.onRefused = showPlaceRefusedNotice;
    AccountRefusals.blocked = () => RiderModeration.current.value.blocksRiding;
    api = ApiClient(
      env: environment,
      tokens: tokens,
      onSessionExpired: () async {
        // The live ride snapshot is deliberately kept: the ride goes on
        // server-side, and after the rider signs back in enterMoveraApp
        // resumes it and the server re-validates it. The rider's other
        // data stays too: the same rider usually signs back in, and when a
        // different one does, AuthController wipes it first
        // (UserDataWipe.enterSessionAs). Sign-out wipes everything.
        await LocationRepository.clearLastGoodFix();
        // rider-u201: the microphone does not stay on behind Sign in.
        await SafetyController.stopRecordingForSessionExpiry();
        // Sign in becomes the root gate's child so the gate survives. The
        // screen is registered from app.dart so DI never imports
        // presentation (ARCH-17).
        // v0.18.5 legal: no re-accept screen over Sign in.
        AppScope.instance.legal.signedOut();
        AppScope.showSignInOnSessionExpired?.call();
      },
    );
    paymentGateway = environment.allowsMockTransport
        ? MockPaymentGateway()
        : ApiPaymentGateway(api: api);
    push = environment.allowsMockTransport
        ? NoopPushService()
        : FirebasePushService(api: api, environment: environment);
    // v0.18.189 (contract.json#biometricSignIn): Face ID sign-in on a live
    // iPhone / Android build (never the web, the mock demo or a preview).
    if (!environment.allowsMockTransport &&
        !PreviewMode.current.active &&
        !kIsWeb) {
      BiometricSignIn.instance ??= BiometricSignIn(
        api: api,
        device: LocalAuthDevice(),
        // Fable review 2026-12-02 (A1): Android behind a per-use Keystore key.
        vault: defaultTargetPlatform == TargetPlatform.android
            ? AndroidKeystoreVault()
            : SecureBiometricVault(),
        prefs: SecureBiometricPrefs(),
        accessToken: tokens.readAccess,
        // Fable review 2026-12-02 (A6): the masked number on every enrol.
        currentPhone: () async {
          final phone = (await api.get('/api/v1/rider/profile'))['phone'];
          return phone is String ? phone : null;
        },
      );
      // The install id goes on the next SMS / Apple / Google sign-in (S1).
      unawaited(BiometricSignIn.instance!.installId());
      if (defaultTargetPlatform == TargetPlatform.android) {
        unawaited(
          BiometricSignIn.instance!.migrateVault(
            dropLegacy: AndroidKeystoreVault.dropLegacy,
          ),
        );
      }
    }

    if (environment.isReleaseLike) {
      // Contract v0.16.0 (owner 2026-10-29, "Add automatic and add this in
      // term and condition"): crash reports go out on their own, with the
      // rider's token when signed in, like every other call.
      final version = CrashReport.splitVersion(appVersion);
      final sink = HttpObservabilitySink(
        baseUrl: environment.apiBaseUrl,
        app: 'rider',
        appVersion: version.version,
        build: version.build,
        platform: CrashReport.platformName(),
        accessToken: tokens.readAccess,
        // Load time (audit F8): routine lines wait for the first screen
        // (bootstrap releases them shortly after its first frame).
        holdRoutineAtStart: true,
      );
      observabilitySink = sink;
      Observability.configure(
        loggerSink: sink,
        analyticsSink: sink,
        crashSink: sink,
      );
    }

    // ARCH-6 / ARCH-7: rider-facing repositories. Demo/dev keep the
    // device-only ones; release builds get the server-backed ones, and a
    // feature with no server side yet is switched off by its flag and gets a
    // fail-closed stand-in. RepositoryComposition below enforces it.
    final release = environment.isReleaseLike;
    // Fix job 6 (owner 2026-11-04 "Turn it on", contract v0.18.28): release
    // builds read the wallet from the server, one balance per currency.
    // Owner 2026-11-10 "Yes, fix": built always and switched per call, so
    // an admin switch takes effect mid-session (no restart).
    walletBalances = !release
        ? LocalWalletRepository()
        : SwitchedWalletRepository(
            on: ApiWalletRepository(api: api),
            off: const DisabledWalletRepository(),
            isOn: () => flags.wallet,
          );
    // BQ-V41 = BQ-V20 (owner G12 Q5, rule R2): release builds read the
    // wallet history from the server's ledger (GET /wallet/entries); the
    // demo keeps the device's own ledger.
    walletHistory = release
        ? ApiWalletHistory(api: api)
        : LedgerWalletHistory(wallet);
    // Contract v0.18.17 Book later (owner 2026-11-03): release builds book
    // later on the server. Book later switched off: the fail-closed
    // stand-in (kept for that case).
    // Owner 2026-11-10 "Yes, fix": on release builds both sides exist and
    // the admin switch (ServerFeatures via flags) picks one per call.
    reservationRepository = release
        ? SwitchedReservationRepository(
            on: ApiReservationRepository(
              api: api,
              categoryLabel: (id) => catalog.labelOf(id) ?? id,
              cardName: (brand) => savedCards.byMethodBrand(brand)?.displayName,
            ),
            off: DisabledReservationRepository(),
            isOn: () => flags.scheduledRides || flags.bookingLater,
          )
        : LocalReservationRepository();
    // Fable plan step 16 (owner order): no in-app card form; demo, dev and
    // test builds show one fixed fake saved card. Payment screens D-1:
    // release reads the rider's cards from the server while the zone offers
    // card (no rows, no error otherwise).
    savedCardsStore = !release
        ? const DemoSavedCardsStore()
        : ApiSavedCardsStore(
            api: api,
            cardOffered: () async =>
                (await _servedConfig()).paymentStatus('card') == 'available',
          );
    if (release) {
      final methods = ApiPaymentMethodRepository(api: api);
      payments = methods;
      defaultPayment = methods;
      // rider-r4-7: a server trip names only its categoryId; the
      // catalog the rider sees names it.
      rideHistory = ApiRideHistoryRepository(
        api: api,
        categoryLabel: (id) => catalog.labelOf(id),
      );
      activeTrips = ApiActiveTripRepository(
        api: api,
        categoryLabel: (id) => catalog.labelOf(id),
        onTrip: (trip) => ride.observeKind(trip),
      );
    } else {
      payments = LocalPaymentRepository();
      defaultPayment = const PrefsDefaultPaymentStore();
      rideHistory = const LocalRideHistoryRepository();
      activeTrips = const DeviceOnlyActiveTripRepository();
    }
    reservations = ReservationController(
      store: reservationRepository,
      environment: environment,
      // Simulated scheduled-ride dispatch: mock-transport builds only.
      mockDispatch: environment.allowsMockTransport
          ? MockReservationDispatch()
          : null,
      // Admin-set cancel window, late fee and driver reveal. Only asked for
      // where Book for later is on.
      // v0.18.32 (bookedRideSeen.rulesSource): on the live wire the rules
      // come from the rider config; the demo's mock still answers the old
      // route.
      // Always built: the switch can turn on mid-session.
      rulesSource: api.contractWire
          ? ConfigScheduledRideRulesSource(_servedConfig)
          : ApiScheduledRideRulesSource(api),
      // X3: reservation cancel fees per category from the rider config.
      // Owner 2026-11-10 (R10 #3): on the live wire only the server's
      // document (never the built-in sample); the demo keeps the seed.
      config: api.contractWire ? null : SeedRiderConfigRepository.seed,
      configLoader: _servedConfig,
    );
    // FLOW-7: the name, language and consents go to the server; the device
    // copy is the cache. With the mock transport the in-process mock
    // answers, so a demo rider sees no difference.
    profile = ProfileController(store: SyncedProfileRepository(api: api))
      ..reportLanguageOf(language);

    accountSecurity = AccountSecurityController(
      repository: AccountSecurityRepository(api: api),
      // Audit M3: the server has no /account/security yet (demo only).
      built: environment.allowsMockTransport,
      // G21: live, the phone and e-mail come from GET /rider/profile.
      readsRiderProfile: !environment.allowsMockTransport,
    );

    geocoding = AppGeocoding(
      api: api,
      allowPublicReverseFallback: environment.allowsMockTransport,
    );
    // uat-r1: the demo's in-process transport knows no roads; on the web
    // demo the road line comes from a public router (as reverse geocoding
    // does above). Release builds never reach it.
    routing = RoutingService(
      api: api,
      allowPublicRoadFallback: environment.allowsMockTransport,
    );
    RoutingService.defaultProvider ??= () => AppScope.instance.routing;
    quotes = ApiQuoteRepository(api: api);
    // R-O2: the transports report the trip's projection version, which
    // the rider's commands send back as `expectedVersion`.
    // The constant first, or the demo's feed stays in a release build.
    rideRealtime = AppEnv.demoBinary && environment.allowsMockTransport
        ? MockRideRealtime(
            api: api,
            connection: realtime,
            onProjectionVersion: ride.observeProjectionVersion,
          )
        : ApiRideRealtime(
            api: api,
            connection: realtime,
            onProjectionVersion: ride.observeProjectionVersion,
          );
    sockets = SocketClient(realtime);
    camera = MapCameraController(maps);
    destinationSearch = DestinationSearchController(search, api: api);
    map = MapFacade(
      provider: maps,
      camera: camera,
      markers: markers,
      lifecycle: mapLifecycle,
      routing: routing,
    );

    PinComposition.validate(
      environment: environment,
      usesMockPinIssuance: api.usesMockTransport,
    );
    TransportComposition.validate(
      environment: environment,
      api: api,
      realtime: rideRealtime,
      paymentGateway: paymentGateway,
      push: push,
      emergencyDialer: emergencyDialer,
      logger: Observability.logger,
      analytics: Observability.analytics,
      crashes: Observability.crashes,
    );
    AuthComposition.validate(environment);
    WalletComposition.validate(
      environment: environment,
      usesLocalBalanceSource:
          flags.wallet && walletBalances is! ServerBackedRepository,
    );
    RepositoryComposition.validate(
      environment: environment,
      surfaces: [
        RepositorySurface(
          'wallet',
          implementation: walletBalances,
          enabled: flags.wallet,
        ),
        RepositorySurface(
          'reservations',
          implementation: reservationRepository,
          enabled: flags.scheduledRides || flags.bookingLater,
        ),
        RepositorySurface(
          'savedCards',
          implementation: savedCardsStore,
          enabled: flags.savedCards,
        ),
        RepositorySurface('paymentMethods', implementation: payments),
        RepositorySurface('defaultPayment', implementation: defaultPayment),
        RepositorySurface('rideHistory', implementation: rideHistory),
        RepositorySurface(
          'walletHistory',
          implementation: walletHistory,
          enabled: flags.wallet,
        ),
        RepositorySurface('activeTrip', implementation: activeTrips),
        RepositorySurface('profile', implementation: profile.repository),
      ],
    );
  }

  static final instance = AppScope._(AppEnv.current);

  /// Navigation to Sign in after a forced sign-out, registered by the app
  /// shell ([registerSessionExpiredNavigation] in app.dart).
  static void Function()? showSignInOnSessionExpired;

  /// Uses the exact production composition root without replacing individual
  /// dependencies by hand. Phase 72 CI exercises this factory directly.
  static AppScope composeForEnvironment(AppEnv environment) =>
      AppScope._(environment);

  final AppEnv environment;
  final GoogleMapProvider maps;
  final MapLifecycleController mapLifecycle;
  final MarkerStore markers;
  late final MapCameraController camera;
  late final MapFacade map;
  final MotionEngine motion;
  final RideSession ride;
  late final ApiClient api;

  /// AIRPORT-TERMINAL (contract v0.18.224): the enabled airports and their
  /// terminal points and airlines.
  late final AirportRepository airports = AirportRepository(get: api.get);
  final TokenStore tokens;
  final RealtimeConnection realtime;
  late final SocketClient sockets;
  late final QuoteRepository quotes;
  late final PaymentRepository payments;
  late final DefaultPaymentStore defaultPayment;
  late final WalletBalanceRepository walletBalances;

  /// The rider's wallet history (BQ-V41): the server's on live.
  late final WalletHistorySource walletHistory;
  late final ReservationRepository reservationRepository;

  /// rider-u124: Book for later can book in this build. Off where it is
  /// composed with the fail-closed stand-in (staging/production, flags
  /// off), so its entry points say so at once instead of running the
  /// whole scheduling flow first.
  bool get bookLaterAvailable => switch (reservationRepository) {
    final SwitchedReservationRepository r => r.switchedOn,
    final r => r is! FeatureOffRepository,
  };
  late final SavedCardsStore savedCardsStore;
  late final RideHistoryRepository rideHistory;
  late final ActiveTripRepository activeTrips;
  late final PaymentGateway paymentGateway;
  final WalletLedger wallet;
  final AppLifecycleObserver lifecycle;
  final PermissionService permissions;
  final PlaceSearchService search;
  final LocationRepository location;
  late final AppGeocoding geocoding;
  late final PushService push;
  final CrashReporter crashes;
  final PickupSession pickup;
  final DestinationSession destination;
  final BookingCoordinator booking;
  late final DestinationSearchController destinationSearch;
  late final RoutingService routing;
  // Not final: tests put the live transport in place of the demo one.
  late RideRealtime rideRealtime;
  late final ReservationController reservations;
  late final ProfileController profile;
  late final AccountSecurityController accountSecurity;

  // Phase 138: these default-construct their own dependencies internally
  // (several read AppScope.instance themselves), so each is declared as a
  // lazy `late final` field initializer rather than built eagerly in the
  // constructor above - AppScope.instance is not yet bound while this
  // constructor is still running, so a screen reading one of these before
  // that assignment completes would otherwise hit it uninitialized. Nothing
  // does that in practice (screens read AppScope.instance.x from their own
  // initState, always after app startup), so this only matters for
  // correctness under construction order, not normal use.
  late final AuthController auth = AuthController();
  // The contract wire (movera-server) has no tips yet: none are offered.
  late final RideCompleteController rideComplete = RideCompleteController(
    // v0.18.10: movera-server takes tips (POST /trips/{id}/tip).
    tipsOnServer: true,
  );
  late final WalletController walletController = WalletController(
    balances: walletBalances,
    // rider-u232: the Payments tab's default is the one Select Ride uses.
    defaultPayment: defaultPayment,
  );
  late final SavedPlacesController savedPlaces = SavedPlacesController();

  /// BASE B13 (contract v0.18.32 §47): saved places on the server; null on
  /// the demo / mock transport, where the phone copy is all there is.
  late final ServerSavedPlaces? savedPlacesServer = api.contractWire
      ? ServerSavedPlaces(api: api)
      : null;

  /// The app language: the rider's choice, else the zone default (Q48).
  late final AppLanguageController language = AppLanguageController();

  /// v0.18.115 (BQ-V21): the entrance chips follow the pickup zone's
  /// `booking.pickupSpots.on` (default on).
  late final PickupSpotsController pickupSpots = PickupSpotsController(
    entrancesOn: (at) => PickupSpotsController.entrancesOnFrom(riderConfig)(at),
  );

  /// The way to walk on Set pickup (contract 0.18.257): null until the
  /// server's call is there, then no line and no minutes are shown.
  PickupWalk? pickupWalk;
  late final SupportController support = SupportController();
  late final OnboardingController onboarding = OnboardingController();
  late final DestinationController destinationMemory = DestinationController();
  late final RideSelectionRepository rideCatalog = RideSelectionRepository();

  /// Ride categories from the server (admin panel), with cache and built-in
  /// fallbacks. Loaded at bootstrap and again when Select Ride opens.
  late final RideCatalogController catalog = RideCatalogController(
    api: api,
    // L-a R1/R3: on a live build never the built-in seed's catalog.
    configSource: api.contractWire ? _servedConfig : null,
  );

  Future<RiderAppConfig> _servedConfig() {
    final config = riderConfig;
    return config is ApiRiderConfigRepository
        ? config.currentServed()
        : config.current();
  }

  /// Plan job 6: the zone the per-profile default was last checked in.
  String? _defaultsZoneId;

  String? servedZoneOf(RiderAppConfig config) {
    final repository = riderConfig;
    return repository is ApiRiderConfigRepository
        ? repository.servedZoneIdOf(config)
        : null;
  }

  /// RiderAppConfig (contract §6): on the contract wire the server's
  /// (`GET /rider/config`, refreshed on `config_published`, last good kept,
  /// built-in seed when never reached); the demo keeps the local seed.
  late RiderConfigRepository riderConfig = api.contractWire
      ? ApiRiderConfigRepository(api: api)
      : const SeedRiderConfigRepository();

  /// Zones (contract v0.11.0 §21): the server's open zones from
  /// `GET /rider/zones` on the contract wire (kept on the device, read
  /// again on `config_published` doc zones); the demo keeps its samples.
  late final RiderZonesController zones = RiderZonesController(
    api: api.contractWire ? api : null,
  );

  /// Content (contract v0.10.0 §19): banners, Help, Legal and app versions
  /// from `GET /rider/content` on the contract wire; the demo keeps its
  /// local content (none).
  late final RiderContentController content = RiderContentController(
    api: api.contractWire ? api : null,
    onTrip: RideSnapshotStore.rideLive,
  );

  /// v0.18.154 P16c (contract.json#appUpdate.apps): "a ride is live" for
  /// the minimum-version block: ride screens mounted (also the booked-ride
  /// live screen and the after-ride screens), the saved snapshot, and at
  /// start the stored ride or the server's active trip; unknown = live.
  late final RideLiveSignal rideLive = RideLiveSignal.instance = RideLiveSignal(
    snapshotLive: RideSnapshotStore.rideLive,
    storedLive: () async {
      final stored = await RideSnapshotStore.read();
      return stored != null && !stored.status.isTerminal;
    },
    serverLive: () async => await activeTrips.fetchActive() != null,
  );

  /// Terms of use and privacy policy (contract v0.18.5 `legal`, owner G1-B2):
  /// `GET /legal/{country}` on the contract wire, also before sign-in.
  /// v0.18.5 chat.appStorage: when no ride is live any more (the trip
  /// ended or was cleared), every chat held in memory is emptied.
  static void _endChatsWhenNoRide() {
    var wasLive = RideSnapshotStore.rideLive.value;
    RideSnapshotStore.rideLive.addListener(() {
      final live = RideSnapshotStore.rideLive.value;
      if (wasLive && !live) {
        MessagesRepository.endAllRides();
        // G2-D3: the driver's photo is not kept after the trip.
        DriverPhotos.clear();
      }
      wasLive = live;
    });
  }

  late final RiderLegalController legal = RiderLegalController(
    api: api.contractWire ? api : null,
    onTrip: RideSnapshotStore.rideLive,
    country: riderLegalCountry,
    zoneId: riderLegalZoneId,
    account: () => UserDataWipe.sessionRider(tokens),
  );

  /// Saved cards (the demo: one fixed fake card, [DemoSavedCardsStore]).
  late final SavedCardsController savedCards = SavedCardsController(
    store: savedCardsStore,
  );

  /// Payment screens D-V: POST /rider/vouchers/redeem.
  late final VoucherRepository vouchers = ApiVoucherRepository(api: api);

  /// Payment screens D-3: the card check (setup-intent) and the card save.
  late final CardSetupRepository cardSetup = CardSetupAfterLanguage(
    ApiCardSetupRepository(api: api),
    profile.languageReported,
  );

  /// D-4b: GET /rider/wallet-agreement, the text the rider agrees to.
  late final WalletAgreementRepository walletAgreements =
      WalletAgreementAfterLanguage(
        ApiWalletAgreementRepository(api: api),
        profile.languageReported,
      );

  /// Payment screens D-1 / D-2: the rider's default payment method per
  /// profile (`GET / PUT /rider/payment-defaults`; an older server's 404 →
  /// today's single default). Cards that could not be read are never taken
  /// as removed.
  late final ProfilePaymentDefaultController profilePaymentDefaults =
      ProfilePaymentDefaultController(
        repository: ApiProfilePaymentDefaultsRepository(api: api),
        legacy: defaultPayment,
        offer: (method) async {
          try {
            final config = await _servedConfig();
            _defaultsZoneId = servedZoneOf(config);
            return methodOfferIn(config, method);
          } catch (_) {
            _defaultsZoneId = null;
            return MethodOffer.unknown;
          }
        },
        offerZoneId: () => _defaultsZoneId,
        cards: () => cardsForDefaults(savedCards, savedCardsStore),
      );

  /// Contract v0.5.4: the trip chat (`/trips/{tripId}/messages`) on the
  /// live wire. The demo's mock transport has no chat server, so there it
  /// is null and Chat stays read-only as before.
  late final TripMessagesTransport? tripMessages = api.contractWire
      ? _withChatStream(ApiTripMessages(api: api))
      : null;

  /// v0.18.56 §78 `chat.stream`: the trip stream's `message` events feed
  /// the chat and its unread badge (the 3 s / 10 s polls are gone).
  static ApiTripMessages _withChatStream(ApiTripMessages transport) {
    RideMessageEvents.sink = MessagesController.ingestStreamMessage;
    return transport;
  }

  /// Contract v0.13.0 §22: masked calls (`POST /trips/{tripId}/call`) on
  /// the live wire; the demo has none and says calls are not available.
  late final TripCallTransport? tripCall = api.contractWire
      ? _withCalls(ApiTripCall(api: api))
      : null;

  /// v0.18.38 §62 (fix job 8): the in-app calls hub on the live wire.
  static ApiTripCall _withCalls(ApiTripCall transport) {
    // The trip stream's call events go to the hub; app.dart opens the call
    // screen for a driver's call (owner G15: both sides call).
    final hub = RiderTripCalls.instance ??= RiderTripCalls(api: transport);
    RideCallEvents.sink = hub.receive;
    return transport;
  }

  /// The in-app explanation in front of the OS notification prompt.
  late final PushPermissionGate pushPermission = PushPermissionGate(
    push: push,
    enabled: !environment.allowsMockTransport,
  );
  late final RiderPromotionController promotion = RiderPromotionController(api);
  HttpObservabilitySink? observabilitySink;

  /// Per flavor (ARCH-6 / ARCH-7): release switches off the features whose
  /// data still lives only on this device.
  FeatureFlags flags;

  EmergencyDialer get emergencyDialer => EmergencyCallService.shared.dialer;

  void disposeForTest() {
    rideRealtime.dispose();
    realtime.dispose();
    observabilitySink?.dispose();
    if (environment.isReleaseLike) Observability.reset();
  }
}
