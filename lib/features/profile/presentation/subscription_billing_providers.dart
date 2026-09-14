import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/paywall/subscription_status_utils.dart';
import '../../auth/presentation/auth_providers.dart';

const String _subscriptionProductIdEnvKey =
    'GOOGLE_PLAY_SUBSCRIPTION_PRODUCT_ID';
const String _subscriptionBasePlanIdEnvKey =
    'GOOGLE_PLAY_SUBSCRIPTION_BASE_PLAN_ID';
const String _packageNameEnvKey = 'GOOGLE_PLAY_PACKAGE_NAME';
const String _appStoreProductIdEnvKey = 'APP_STORE_SUBSCRIPTION_PRODUCT_ID';
const String _appStorePeriodLabelEnvKey = 'APP_STORE_SUBSCRIPTION_PERIOD_LABEL';
const String _androidPackageName = 'com.seerahpod.app';

bool get _isAppleStorePlatform {
  return defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
}

bool get _isGooglePlayPlatform {
  return defaultTargetPlatform == TargetPlatform.android;
}

String get _storeName {
  return _isAppleStorePlatform ? 'App Store' : 'Google Play';
}

String get subscriptionStoreName => _storeName;

String get fallbackPremiumPlanPeriodLabel {
  if (_isAppleStorePlatform) {
    final configured =
        (dotenv.env[_appStorePeriodLabelEnvKey] ?? '').trim().toLowerCase();
    if (configured.isNotEmpty) {
      return configured;
    }
  }
  return 'month';
}

String get fallbackPremiumPlanTitle {
  final period = fallbackPremiumPlanPeriodLabel;
  final suffix = period.isEmpty
      ? ''
      : ' ${period[0].toUpperCase()}${period.substring(1)}ly';
  return 'Seerah Pod Premium$suffix';
}

String get fallbackPremiumPlanPriceText {
  return 'Price set in $subscriptionStoreName / $fallbackPremiumPlanPeriodLabel';
}

String get premiumSubscriptionProductId {
  if (_isAppleStorePlatform) {
    final configured = (dotenv.env[_appStoreProductIdEnvKey] ?? '').trim();
    if (configured.isNotEmpty) {
      return configured;
    }
  }
  return (dotenv.env[_subscriptionProductIdEnvKey] ?? '').trim();
}

String get premiumSubscriptionBasePlanId {
  return (dotenv.env[_subscriptionBasePlanIdEnvKey] ?? '').trim();
}

String get premiumSubscriptionPackageName {
  final configured = (dotenv.env[_packageNameEnvKey] ?? '').trim();
  if (configured.isNotEmpty) {
    return configured;
  }
  return _androidPackageName;
}

enum BillingEntitlementSource {
  none,
  googlePlay,
  appStore,
  backend,
}

class BillingPurchaseRecord {
  final DateTime timestamp;
  final String label;
  final String amount;
  final String status;

  const BillingPurchaseRecord({
    required this.timestamp,
    required this.label,
    required this.amount,
    required this.status,
  });
}

class SubscriptionBillingState {
  final bool isLoading;
  final bool isStoreAvailable;
  final bool isPurchasing;
  final bool isRestoring;
  final bool isPurchasePending;
  final ProductDetails? product;
  final bool hasActiveEntitlement;
  final bool isCancellationPending;
  final BillingEntitlementSource entitlementSource;
  final DateTime? renewalDate;
  final DateTime? lastUpdatedAt;
  final String? statusMessage;
  final String? error;
  final String? debugMessage;
  final List<BillingPurchaseRecord> purchaseRecords;
  final String? backendProductId;
  final String? backendPackageName;

  const SubscriptionBillingState({
    required this.isLoading,
    required this.isStoreAvailable,
    required this.isPurchasing,
    required this.isRestoring,
    required this.isPurchasePending,
    required this.product,
    required this.hasActiveEntitlement,
    required this.isCancellationPending,
    required this.entitlementSource,
    required this.renewalDate,
    required this.lastUpdatedAt,
    required this.statusMessage,
    required this.error,
    required this.debugMessage,
    required this.purchaseRecords,
    required this.backendProductId,
    required this.backendPackageName,
  });

  factory SubscriptionBillingState.initial() {
    return const SubscriptionBillingState(
      isLoading: false,
      isStoreAvailable: false,
      isPurchasing: false,
      isRestoring: false,
      isPurchasePending: false,
      product: null,
      hasActiveEntitlement: false,
      isCancellationPending: false,
      entitlementSource: BillingEntitlementSource.none,
      renewalDate: null,
      lastUpdatedAt: null,
      statusMessage: null,
      error: null,
      debugMessage: null,
      purchaseRecords: [],
      backendProductId: null,
      backendPackageName: null,
    );
  }

  SubscriptionBillingState copyWith({
    bool? isLoading,
    bool? isStoreAvailable,
    bool? isPurchasing,
    bool? isRestoring,
    bool? isPurchasePending,
    ProductDetails? product,
    bool setProductNull = false,
    bool? hasActiveEntitlement,
    bool? isCancellationPending,
    BillingEntitlementSource? entitlementSource,
    DateTime? renewalDate,
    bool clearRenewalDate = false,
    DateTime? lastUpdatedAt,
    String? statusMessage,
    bool clearStatusMessage = false,
    String? error,
    bool clearError = false,
    String? debugMessage,
    bool clearDebugMessage = false,
    List<BillingPurchaseRecord>? purchaseRecords,
    String? backendProductId,
    String? backendPackageName,
    bool clearBackendProductId = false,
    bool clearBackendPackageName = false,
  }) {
    return SubscriptionBillingState(
      isLoading: isLoading ?? this.isLoading,
      isStoreAvailable: isStoreAvailable ?? this.isStoreAvailable,
      isPurchasing: isPurchasing ?? this.isPurchasing,
      isRestoring: isRestoring ?? this.isRestoring,
      isPurchasePending: isPurchasePending ?? this.isPurchasePending,
      product: setProductNull ? null : (product ?? this.product),
      hasActiveEntitlement: hasActiveEntitlement ?? this.hasActiveEntitlement,
      isCancellationPending:
          isCancellationPending ?? this.isCancellationPending,
      entitlementSource: entitlementSource ?? this.entitlementSource,
      renewalDate: clearRenewalDate ? null : (renewalDate ?? this.renewalDate),
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      statusMessage:
          clearStatusMessage ? null : (statusMessage ?? this.statusMessage),
      error: clearError ? null : (error ?? this.error),
      debugMessage:
          clearDebugMessage ? null : (debugMessage ?? this.debugMessage),
      purchaseRecords: purchaseRecords ?? this.purchaseRecords,
      backendProductId: clearBackendProductId
          ? null
          : (backendProductId ?? this.backendProductId),
      backendPackageName: clearBackendPackageName
          ? null
          : (backendPackageName ?? this.backendPackageName),
    );
  }
}

class SubscriptionBillingController
    extends StateNotifier<SubscriptionBillingState> {
  final Ref _ref;
  final InAppPurchase _billing;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSubscription;
  bool _initialized = false;
  String? _lastScopedUserId;
  final Set<String> _silentRestoreAttemptedUserIds = <String>{};

  SubscriptionBillingController(this._ref)
      : _billing = InAppPurchase.instance,
        super(SubscriptionBillingState.initial()) {
    _lastScopedUserId = _currentUserId();
    _ref.listen<AuthState>(authControllerProvider, (previous, next) {
      _handleAuthScopeChange(next);
    });
    _purchaseSubscription = _billing.purchaseStream.listen(
      (purchases) {
        unawaited(_processPurchaseUpdates(purchases));
      },
      onDone: () {
        _purchaseSubscription?.cancel();
      },
      onError: (Object err) {
        state = state.copyWith(
          isPurchasing: false,
          isRestoring: false,
          isPurchasePending: false,
          error: 'Purchase stream failed: $err',
        );
      },
    );
    unawaited(initialize());
  }

  String? _normalizeUserId(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) {
      return null;
    }
    return value;
  }

  String? _currentUserId() {
    return _normalizeUserId(_ref.read(authControllerProvider).user?.id);
  }

  void _clearUserScopedBillingState() {
    state = state.copyWith(
      hasActiveEntitlement: false,
      isCancellationPending: false,
      entitlementSource: BillingEntitlementSource.none,
      clearRenewalDate: true,
      purchaseRecords: const [],
      isPurchasing: false,
      isRestoring: false,
      isPurchasePending: false,
      clearStatusMessage: true,
      clearError: true,
      clearBackendProductId: true,
      clearBackendPackageName: true,
    );
  }

  void _syncAuthScope() {
    final currentUserId = _currentUserId();
    if (currentUserId == _lastScopedUserId) {
      return;
    }
    _lastScopedUserId = currentUserId;
    _clearUserScopedBillingState();
  }

  void _handleAuthScopeChange(AuthState authState) {
    final currentUserId = _normalizeUserId(authState.user?.id);
    if (currentUserId == _lastScopedUserId) {
      return;
    }
    _lastScopedUserId = currentUserId;
    _clearUserScopedBillingState();
    if (currentUserId != null &&
        (authState.accessToken?.trim().isNotEmpty ?? false)) {
      unawaited(refresh(showLoading: false, forceGoogleRefresh: true));
    }
  }

  @override
  void dispose() {
    _purchaseSubscription?.cancel();
    super.dispose();
  }

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    await refresh(showLoading: true, forceGoogleRefresh: true);
  }

  Future<void> refresh({
    bool showLoading = false,
    bool forceGoogleRefresh = false,
  }) async {
    _syncAuthScope();

    if (showLoading) {
      state = state.copyWith(
        isLoading: true,
        clearError: true,
        debugMessage: _buildBillingDebugMessage(
          phase: 'Checking $_storeName availability',
        ),
      );
    }

    try {
      final available = await _billing.isAvailable();
      state = state.copyWith(
        isStoreAvailable: available,
        isLoading: false,
      );

      if (!available) {
        state = state.copyWith(
          setProductNull: true,
          clearStatusMessage: true,
          debugMessage: _buildBillingDebugMessage(
            phase: 'Store unavailable',
            storeAvailable: available,
          ),
          lastUpdatedAt: DateTime.now(),
        );
        return;
      }

      await _syncEntitlementFromStoreAtStartup();
      await _queryProduct();
      await _fetchSubscriptionStatusFromBackend(
        forceRevokeWhenInactive: true,
        forceGoogleRefresh: forceGoogleRefresh && _isGooglePlayPlatform,
        forceAppleRefresh: forceGoogleRefresh && _isAppleStorePlatform,
      );
      await _attemptSilentRestoreOnStartup();
      state = state.copyWith(lastUpdatedAt: DateTime.now());
    } catch (err) {
      state = state.copyWith(
        isLoading: false,
        debugMessage: _buildBillingDebugMessage(
          phase: 'Refresh failed',
          errorText: err.toString(),
        ),
        error: err.toString(),
      );
    }
  }

  Future<void> _queryProduct() async {
    final expectedProductId = premiumSubscriptionProductId;
    debugPrint(
      '[Billing] Querying $_storeName product id: $expectedProductId',
    );
    state = state.copyWith(
      debugMessage: _buildBillingDebugMessage(
        phase: 'Querying product',
        storeAvailable: state.isStoreAvailable,
        requestedProductId: expectedProductId,
      ),
    );
    if (expectedProductId.isEmpty) {
      final envKey = _isAppleStorePlatform
          ? _appStoreProductIdEnvKey
          : _subscriptionProductIdEnvKey;
      state = state.copyWith(
        setProductNull: true,
        debugMessage: _buildBillingDebugMessage(
          phase: 'Missing product id',
          storeAvailable: state.isStoreAvailable,
          requestedProductId: expectedProductId,
        ),
        error: 'Missing $envKey in app .env. '
            'Set the exact $_storeName subscription product id and refresh.',
      );
      return;
    }
    final response = await _billing.queryProductDetails({expectedProductId});
    final returnedProductIds =
        response.productDetails.map((p) => p.id).join(', ');
    final notFoundProductIds = response.notFoundIDs.join(', ');
    final responseError = response.error;
    debugPrint(
      '[Billing] Product query result: products=$returnedProductIds '
      'notFound=$notFoundProductIds error=${_formatIapError(responseError)}',
    );

    if (responseError != null) {
      // Keep raw error in debugMessage only — never surface store error strings
      // directly to users; they are technical and triggered Apple review rejections.
      state = state.copyWith(
        debugMessage: _buildBillingDebugMessage(
          phase: 'Product query error',
          storeAvailable: state.isStoreAvailable,
          requestedProductId: expectedProductId,
          returnedProductIds: returnedProductIds,
          notFoundProductIds: notFoundProductIds,
          errorText: _formatIapError(responseError),
          inferredStoreKitConfigActive: _isAppleStorePlatform ? false : null,
        ),
        statusMessage: 'Unable to load subscription details. Please try again.',
      );
      return;
    }

    if (response.notFoundIDs.isNotEmpty || response.productDetails.isEmpty) {
      final ids = response.notFoundIDs.isNotEmpty
          ? response.notFoundIDs.join(', ')
          : expectedProductId;
      state = state.copyWith(
        setProductNull: true,
        debugMessage: _buildBillingDebugMessage(
          phase: 'Product not found',
          storeAvailable: state.isStoreAvailable,
          requestedProductId: expectedProductId,
          returnedProductIds: returnedProductIds,
          notFoundProductIds: ids,
          inferredStoreKitConfigActive: _isAppleStorePlatform ? false : null,
        ),
        statusMessage: 'Subscription not available right now. Please try again later.',
      );
      return;
    }

    final matchingProducts = response.productDetails
        .where((p) => p.id == expectedProductId)
        .toList(growable: false);
    final preferredBasePlanId = premiumSubscriptionBasePlanId;
    ProductDetails? preferredProduct;
    if (matchingProducts.isNotEmpty && preferredBasePlanId.isNotEmpty) {
      for (final candidate in matchingProducts) {
        final basePlanId = subscriptionProductBasePlanId(candidate);
        if (basePlanId != null && basePlanId == preferredBasePlanId) {
          preferredProduct = candidate;
          break;
        }
      }
    }
    final product = preferredProduct ??
        (matchingProducts.isNotEmpty
            ? matchingProducts.first
            : response.productDetails.first);

    state = state.copyWith(
      product: product,
      debugMessage: _buildBillingDebugMessage(
        phase: 'Product loaded',
        storeAvailable: state.isStoreAvailable,
        requestedProductId: expectedProductId,
        returnedProductIds: returnedProductIds,
        inferredStoreKitConfigActive: _isAppleStorePlatform ? true : null,
      ),
      clearError: true,
      clearStatusMessage: true,
    );
  }

  Future<void> buyPremium() async {
    _syncAuthScope();

    if (state.isPurchasing || state.isPurchasePending) {
      return;
    }

    ProductDetails? product = state.product;
    if (product == null) {
      await _queryProduct();
      product = state.product;
    }

    if (product == null) {
      state = state.copyWith(
        error:
            'Premium plan is not available. Pull to refresh and verify $_storeName product setup.',
      );
      return;
    }

    state = state.copyWith(
      isPurchasing: true,
      clearError: true,
      clearStatusMessage: true,
    );

    try {
      final purchaseParam = PurchaseParam(productDetails: product);
      await _billing.buyNonConsumable(purchaseParam: purchaseParam);
    } catch (err) {
      state = state.copyWith(
        isPurchasing: false,
        isPurchasePending: false,
        error: 'Failed to start purchase: $err',
      );
    }
  }

  Future<void> restorePurchases() async {
    _syncAuthScope();

    if (state.isRestoring) {
      return;
    }
    state = state.copyWith(
      isRestoring: true,
      clearError: true,
      clearStatusMessage: true,
    );
    try {
      await _billing.restorePurchases();
    } catch (err) {
      state = state.copyWith(
        isRestoring: false,
        error: 'Failed to restore purchases: $err',
      );
    }
  }

  Future<void> _attemptSilentRestoreOnStartup() async {
    final userId = _currentUserId();
    if (userId == null) {
      return;
    }
    if (_silentRestoreAttemptedUserIds.contains(userId)) {
      return;
    }
    if (!state.isStoreAvailable) {
      return;
    }
    if (state.hasActiveEntitlement || state.isRestoring || state.isPurchasing) {
      return;
    }

    _silentRestoreAttemptedUserIds.add(userId);
    try {
      await _billing.restorePurchases();
    } catch (_) {
      // Ignore silent restore failures on startup.
    }
  }

  Future<void> _syncEntitlementFromStoreAtStartup() async {
    if (!state.isStoreAvailable || state.hasActiveEntitlement) {
      return;
    }

    final expectedProductId = premiumSubscriptionProductId;
    if (expectedProductId.isEmpty) {
      return;
    }

    try {
      final androidAddition =
          _billing.getPlatformAddition<InAppPurchaseAndroidPlatformAddition?>();
      if (androidAddition == null) {
        return;
      }

      final response = await androidAddition.queryPastPurchases();
      if (response.error != null) {
        return;
      }

      final hasOwnedSubscription = response.pastPurchases.any((purchase) {
        final isMatchingProduct = purchase.productID == expectedProductId;
        final isActivePurchase = purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored;
        return isMatchingProduct && isActivePurchase;
      });
      final matchingPurchases = response.pastPurchases.where((purchase) {
        final isMatchingProduct = purchase.productID == expectedProductId;
        final isActivePurchase = purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored;
        return isMatchingProduct && isActivePurchase;
      }).toList(growable: false);
      final hasAutoRenewingSubscription = matchingPurchases
          .any((purchase) => purchase.billingClientPurchase.isAutoRenewing);
      final hasCanceledSubscription = matchingPurchases
          .any((purchase) => !purchase.billingClientPurchase.isAutoRenewing);
      final cancellationPending =
          hasCanceledSubscription && !hasAutoRenewingSubscription;

      if (!hasOwnedSubscription) {
        state = state.copyWith(
          hasActiveEntitlement: false,
          isCancellationPending: false,
          entitlementSource: BillingEntitlementSource.none,
          clearRenewalDate: true,
        );
        return;
      }

      state = state.copyWith(
        hasActiveEntitlement: true,
        isCancellationPending: cancellationPending,
        entitlementSource: BillingEntitlementSource.googlePlay,
        clearError: true,
        clearStatusMessage: true,
      );

      final purchaseForBackend = matchingPurchases.firstWhere(
        (purchase) => purchase.billingClientPurchase.isAutoRenewing,
        orElse: () => matchingPurchases.first,
      );
      await _verifyPurchaseWithBackendIfPossible(purchaseForBackend);
    } catch (_) {
      // Ignore startup entitlement sync failures and continue normal flow.
    }
  }

  Future<void> _processPurchaseUpdates(List<PurchaseDetails> purchases) async {
    _syncAuthScope();

    if (purchases.isEmpty) {
      state = state.copyWith(
        isPurchasing: false,
        isRestoring: false,
        isPurchasePending: false,
      );
      return;
    }

    for (final purchase in purchases) {
      await _handlePurchaseUpdate(purchase);
    }
  }

  Future<void> _handlePurchaseUpdate(PurchaseDetails purchase) async {
    final statusName = purchase.status.name;

    if (purchase.status == PurchaseStatus.pending) {
      _addPurchaseRecord(
        purchase: purchase,
        status: 'Pending',
      );
      state = state.copyWith(
        isPurchasePending: true,
        isPurchasing: false,
        statusMessage: 'Purchase is pending confirmation from $_storeName.',
      );
    } else if (purchase.status == PurchaseStatus.error) {
      final alreadyOwned = _isAlreadyOwnedPurchaseError(purchase.error);
      if (alreadyOwned) {
        state = state.copyWith(
          isPurchasing: false,
          isRestoring: false,
          isPurchasePending: false,
          clearError: true,
          clearStatusMessage: true,
        );
        await restorePurchases();
        return;
      }

      _addPurchaseRecord(
        purchase: purchase,
        status: 'Failed',
      );
      state = state.copyWith(
        isPurchasing: false,
        isRestoring: false,
        isPurchasePending: false,
        error: purchase.error?.message ?? 'Purchase failed.',
      );
    } else if (purchase.status == PurchaseStatus.purchased ||
        purchase.status == PurchaseStatus.restored) {
      final canceledOnStore = purchase is GooglePlayPurchaseDetails &&
          !purchase.billingClientPurchase.isAutoRenewing;
      if (canceledOnStore) {
        _addPurchaseRecord(
          purchase: purchase,
          status: 'Canceled',
        );
        state = state.copyWith(
          isPurchasing: false,
          isRestoring: false,
          isPurchasePending: false,
          hasActiveEntitlement: true,
          isCancellationPending: true,
          entitlementSource: BillingEntitlementSource.googlePlay,
          clearError: true,
          statusMessage:
              'Subscription canceled. Premium stays active until period end.',
        );
        await _fetchSubscriptionStatusFromBackend(
          forceRevokeWhenInactive: false,
        );
        if (purchase.pendingCompletePurchase) {
          await _billing.completePurchase(purchase);
        }
        return;
      }

      final verifiedByBackend =
          await _verifyPurchaseWithBackendIfPossible(purchase);

      _addPurchaseRecord(
        purchase: purchase,
        status:
            purchase.status == PurchaseStatus.restored ? 'Restored' : 'Paid',
      );

      state = state.copyWith(
        isPurchasing: false,
        isRestoring: false,
        isPurchasePending: false,
        hasActiveEntitlement: true,
        isCancellationPending: false,
        entitlementSource: verifiedByBackend
            ? BillingEntitlementSource.backend
            : (_isAppleStorePurchase(purchase)
                ? BillingEntitlementSource.appStore
                : BillingEntitlementSource.googlePlay),
        clearError: true,
        statusMessage: verifiedByBackend
            ? 'Premium active and verified by backend.'
            : 'Premium active on device (awaiting backend verification).',
      );

      await _fetchSubscriptionStatusFromBackend();
    } else {
      final canceled = statusName == 'canceled';
      _addPurchaseRecord(
        purchase: purchase,
        status: canceled ? 'Canceled' : 'Updated',
      );
      state = state.copyWith(
        isPurchasing: false,
        isRestoring: false,
        isPurchasePending: false,
        statusMessage: canceled
            ? 'Purchase was canceled.'
            : 'Purchase update received: $statusName',
      );
    }

    if (purchase.pendingCompletePurchase) {
      await _billing.completePurchase(purchase);
    }
  }

  static bool _isAlreadyOwnedPurchaseError(IAPError? error) {
    if (error == null) {
      return false;
    }
    final code = error.code.trim().toLowerCase();
    final message = error.message.trim().toLowerCase();
    return code.contains('already') ||
        code.contains('owned') ||
        message.contains('already') ||
        message.contains('owned');
  }

  void _addPurchaseRecord({
    required PurchaseDetails purchase,
    required String status,
  }) {
    final timestamp = _parsePurchaseTime(purchase.transactionDate);
    final amount = state.product?.price ?? purchase.productID;
    final next = [
      BillingPurchaseRecord(
        timestamp: timestamp,
        label: state.product?.title.trim().isNotEmpty == true
            ? state.product!.title
            : purchase.productID,
        amount: amount,
        status: status,
      ),
      ...state.purchaseRecords,
    ];

    state = state.copyWith(
      purchaseRecords: next.take(8).toList(growable: false),
    );
  }

  static DateTime _parsePurchaseTime(String? transactionDate) {
    final ms = int.tryParse((transactionDate ?? '').trim());
    if (ms == null) {
      return DateTime.now();
    }
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<bool> _verifyPurchaseWithBackendIfPossible(
      PurchaseDetails purchase) async {
    _syncAuthScope();

    final accessToken = _ref.read(authControllerProvider).accessToken;
    if (accessToken == null || accessToken.trim().isEmpty) {
      return false;
    }

    final serverToken =
        (purchase.verificationData.serverVerificationData).trim();
    final localToken = (purchase.verificationData.localVerificationData).trim();
    final purchaseToken = serverToken.isNotEmpty ? serverToken : localToken;
    if (purchaseToken.isEmpty) {
      return false;
    }

    try {
      final payload = _isAppleStorePurchase(purchase)
          ? await _ref.read(authApiProvider).verifyAppleBilling(
                accessToken: accessToken,
                signedTransactionInfo: purchaseToken,
                productId: purchase.productID,
                transactionId: purchase.purchaseID,
                source: purchase.verificationData.source,
              )
          : await _ref.read(authApiProvider).verifyGoogleBilling(
                accessToken: accessToken,
                purchaseToken: purchaseToken,
                productId: purchase.productID,
                packageName: premiumSubscriptionPackageName,
              );

      final isActive = subscriptionStatusIsActive(payload);
      final isCancellationPending = _payloadIsCancellationPending(payload);
      if (isActive) {
        state = state.copyWith(
          hasActiveEntitlement: true,
          isCancellationPending:
              state.isCancellationPending || isCancellationPending,
          entitlementSource: BillingEntitlementSource.backend,
        );
      }
      return isActive;
    } catch (_) {
      return false;
    }
  }

  Future<void> _fetchSubscriptionStatusFromBackend({
    bool forceRevokeWhenInactive = false,
    bool forceGoogleRefresh = false,
    bool forceAppleRefresh = false,
  }) async {
    _syncAuthScope();

    final accessToken = _ref.read(authControllerProvider).accessToken;
    if (accessToken == null || accessToken.trim().isEmpty) {
      return;
    }

    try {
      final payload = await _ref.read(authApiProvider).getSubscriptionStatus(
            accessToken: accessToken,
            forceGoogleRefresh: forceGoogleRefresh,
            forceAppleRefresh: forceAppleRefresh,
          );

      final isActive = subscriptionStatusIsActive(payload);
      final isPaywallLocked = subscriptionStatusIsPaywallLocked(payload);
      final isCancellationPending = _payloadIsCancellationPending(payload);
      final renewalDate = _extractRenewalDate(payload);
      final shouldRevoke =
          !isActive && (forceRevokeWhenInactive || isPaywallLocked);
      final nextHasEntitlement =
          isActive ? true : (shouldRevoke ? false : state.hasActiveEntitlement);
      final nextCancellationPending = nextHasEntitlement
          ? (state.isCancellationPending || isCancellationPending)
          : false;

      state = state.copyWith(
        hasActiveEntitlement: nextHasEntitlement,
        isCancellationPending: nextCancellationPending,
        backendProductId: _extractSubscriptionProductId(payload),
        backendPackageName: _extractSubscriptionPackageName(payload),
        entitlementSource: isActive
            ? BillingEntitlementSource.backend
            : (shouldRevoke
                ? BillingEntitlementSource.none
                : state.entitlementSource),
        renewalDate: renewalDate,
      );
    } catch (_) {
      // Endpoint may not be available in all environments yet.
    }
  }

  Future<bool> openSubscriptionManagement({
    bool genericOnly = false,
  }) async {
    await _fetchSubscriptionStatusFromBackend(
      forceGoogleRefresh: _isGooglePlayPlatform,
      forceAppleRefresh: _isAppleStorePlatform,
    );

    if (_isAppleStorePlatform) {
      final appStoreSubscriptionsUri =
          Uri.parse('itms-apps://apps.apple.com/account/subscriptions');
      final webSubscriptionsUri =
          Uri.parse('https://apps.apple.com/account/subscriptions');
      final candidates = <Uri>[
        if (!genericOnly) appStoreSubscriptionsUri,
        webSubscriptionsUri,
      ];
      for (final uri in candidates) {
        try {
          final launched =
              await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (launched) {
            state = state.copyWith(clearError: true);
            return true;
          }
        } catch (_) {}
      }
      state = state.copyWith(
        error: 'Unable to open App Store subscription management.',
      );
      return false;
    }

    final productId = (state.backendProductId ?? '').trim().isNotEmpty
        ? (state.backendProductId ?? '').trim()
        : ((state.product?.id ?? '').trim().isNotEmpty
            ? (state.product?.id ?? '').trim()
            : premiumSubscriptionProductId);
    final packageName = (state.backendPackageName ?? '').trim().isNotEmpty
        ? (state.backendPackageName ?? '').trim()
        : premiumSubscriptionPackageName;
    final baseUri =
        Uri.parse('https://play.google.com/store/account/subscriptions');
    final manageMarketSpecificUri =
        (!genericOnly && productId.isNotEmpty && packageName.isNotEmpty)
            ? Uri.parse(
                'market://subscriptions?sku=$productId&package=$packageName')
            : null;
    final manageMarketPackageUri = (!genericOnly && packageName.isNotEmpty)
        ? Uri.parse('market://subscriptions?package=$packageName')
        : null;
    final manageWebSpecificUri =
        (!genericOnly && productId.isNotEmpty && packageName.isNotEmpty)
            ? baseUri.replace(
                queryParameters: {
                  'sku': productId,
                  'package': packageName,
                },
              )
            : null;
    final manageWebPackageUri = (!genericOnly && packageName.isNotEmpty)
        ? baseUri.replace(
            queryParameters: {
              'package': packageName,
            },
          )
        : null;
    final appListingWebUri = packageName.isNotEmpty
        ? Uri.parse(
            'https://play.google.com/store/apps/details?id=$packageName')
        : null;
    final appListingMarketUri = packageName.isNotEmpty
        ? Uri.parse('market://details?id=$packageName')
        : null;
    final candidates = <Uri>[
      if (manageMarketSpecificUri != null) manageMarketSpecificUri,
      if (manageMarketPackageUri != null) manageMarketPackageUri,
      if (manageWebSpecificUri != null) manageWebSpecificUri,
      if (manageWebPackageUri != null) manageWebPackageUri,
      baseUri,
      if (appListingWebUri != null) appListingWebUri,
      if (appListingMarketUri != null) appListingMarketUri,
    ];

    for (final uri in candidates) {
      final isWeb = uri.scheme == 'https' || uri.scheme == 'http';
      final isPlayWeb = isWeb &&
          (uri.host == 'play.google.com' ||
              uri.host.endsWith('.play.google.com'));
      final modes = isWeb
          ? (isPlayWeb
              ? const <LaunchMode>[
                  LaunchMode.externalNonBrowserApplication,
                  LaunchMode.externalApplication,
                  LaunchMode.platformDefault,
                ]
              : const <LaunchMode>[
                  LaunchMode.externalNonBrowserApplication,
                  LaunchMode.externalApplication,
                  LaunchMode.platformDefault,
                  LaunchMode.inAppBrowserView,
                ])
          : const <LaunchMode>[
              LaunchMode.externalNonBrowserApplication,
              LaunchMode.externalApplication,
              LaunchMode.platformDefault,
            ];

      for (final mode in modes) {
        try {
          final launched = await launchUrl(uri, mode: mode);
          if (launched) {
            state = state.copyWith(clearError: true);
            return true;
          }
        } catch (_) {}
      }
    }

    state = state.copyWith(
      error: 'Unable to open subscription management.',
    );
    return false;
  }

  static bool _isAppleStorePurchase(PurchaseDetails purchase) {
    final source = purchase.verificationData.source.trim().toLowerCase();
    return source.contains('app_store') ||
        source.contains('storekit') ||
        (_isAppleStorePlatform && !source.contains('google'));
  }

  static bool _truthy(dynamic raw) {
    if (raw is bool) {
      return raw;
    }
    if (raw is num) {
      return raw != 0;
    }
    final value = (raw ?? '').toString().trim().toLowerCase();
    if (value.isEmpty) {
      return false;
    }
    return value == 'true' || value == '1' || value == 'yes';
  }

  static bool _payloadIsCancellationPending(Map<String, dynamic> payload) {
    final candidates = <Map<String, dynamic>>[
      payload,
      if (payload['subscription'] is Map<String, dynamic>)
        (payload['subscription'] as Map<String, dynamic>),
    ];

    for (final map in candidates) {
      if (_truthy(map['is_canceled']) ||
          _truthy(map['is_cancelled']) ||
          _truthy(map['cancel_at_period_end']) ||
          _truthy(map['will_cancel']) ||
          _truthy(map['cancellation_pending']) ||
          _truthy(map['is_cancellation_pending'])) {
        return true;
      }

      final status = (map['status'] ?? '').toString().trim().toLowerCase();
      if (status == 'canceled' || status == 'cancelled') {
        return true;
      }

      if (map.containsKey('is_auto_renewing') &&
          map['is_auto_renewing'] != null &&
          !_truthy(map['is_auto_renewing']) &&
          subscriptionStatusIsActive(payload)) {
        return true;
      }
      if (map.containsKey('auto_renewing') &&
          map['auto_renewing'] != null &&
          !_truthy(map['auto_renewing']) &&
          subscriptionStatusIsActive(payload)) {
        return true;
      }
      if (map.containsKey('autoRenewing') &&
          map['autoRenewing'] != null &&
          !_truthy(map['autoRenewing']) &&
          subscriptionStatusIsActive(payload)) {
        return true;
      }
    }

    return false;
  }

  static String? _extractSubscriptionProductId(Map<String, dynamic> payload) {
    final candidates = <Map<String, dynamic>>[
      payload,
      if (payload['subscription'] is Map<String, dynamic>)
        (payload['subscription'] as Map<String, dynamic>),
    ];
    for (final map in candidates) {
      final value = (map['provider_product_id'] ?? map['product_id'] ?? '')
          .toString()
          .trim();
      if (value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  static String? _extractSubscriptionPackageName(Map<String, dynamic> payload) {
    final candidates = <Map<String, dynamic>>[
      payload,
      if (payload['subscription'] is Map<String, dynamic>)
        (payload['subscription'] as Map<String, dynamic>),
    ];
    for (final map in candidates) {
      final value = (map['provider_package_name'] ?? map['package_name'] ?? '')
          .toString()
          .trim();
      if (value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  static DateTime? _extractRenewalDate(Map<String, dynamic> payload) {
    final candidates = <dynamic>[
      payload['ends_at'],
      payload['expires_at'],
      payload['renewal_date'],
    ];

    final subscription = payload['subscription'];
    if (subscription is Map<String, dynamic>) {
      candidates.add(subscription['ends_at']);
      candidates.add(subscription['expires_at']);
      candidates.add(subscription['renewal_date']);
    }

    for (final raw in candidates) {
      final parsed = DateTime.tryParse((raw ?? '').toString());
      if (parsed != null) {
        return parsed;
      }
    }
    return null;
  }
}

final subscriptionBillingControllerProvider = StateNotifierProvider<
    SubscriptionBillingController, SubscriptionBillingState>(
  (ref) => SubscriptionBillingController(ref),
);

String? subscriptionProductBasePlanId(ProductDetails? product) {
  if (product is! GooglePlayProductDetails) {
    return null;
  }
  final index = product.subscriptionIndex;
  final offers = product.productDetails.subscriptionOfferDetails;
  if (index == null || offers == null || index < 0 || index >= offers.length) {
    return null;
  }
  final value = offers[index].basePlanId.trim();
  return value.isEmpty ? null : value;
}

String? subscriptionProductBillingPeriodIso(ProductDetails? product) {
  if (product is! GooglePlayProductDetails) {
    return null;
  }
  final index = product.subscriptionIndex;
  final offers = product.productDetails.subscriptionOfferDetails;
  if (index == null || offers == null || index < 0 || index >= offers.length) {
    return null;
  }
  final phases = offers[index].pricingPhases;
  if (phases.isEmpty) {
    return null;
  }
  final value = phases.first.billingPeriod.trim();
  return value.isEmpty ? null : value;
}

String subscriptionProductPeriodLabel(ProductDetails? product) {
  final iso =
      (subscriptionProductBillingPeriodIso(product) ?? '').trim().toUpperCase();
  if (iso.isEmpty && _isAppleStorePlatform) {
    final configured =
        (dotenv.env[_appStorePeriodLabelEnvKey] ?? '').trim().toLowerCase();
    return configured.isEmpty ? 'billing cycle' : configured;
  }
  switch (iso) {
    case 'P1Y':
      return 'year';
    case 'P1M':
      return 'month';
    case 'P1W':
      return 'week';
    case 'P1D':
      return 'day';
    default:
      return 'billing cycle';
  }
}

String subscriptionProductPriceText(ProductDetails? product) {
  final price = product?.price;
  if (price == null || price.trim().isEmpty) {
    return fallbackPremiumPlanPriceText;
  }
  return '$price / ${subscriptionProductPeriodLabel(product)}';
}

String _formatIapError(IAPError? error) {
  if (error == null) {
    return '';
  }

  final details = error.details == null ? '' : ' details=${error.details}';
  return 'source=${error.source} code=${error.code} '
      'message=${error.message}$details';
}

String _buildBillingDebugMessage({
  required String phase,
  bool? storeAvailable,
  String? requestedProductId,
  String? returnedProductIds,
  String? notFoundProductIds,
  String? errorText,
  bool? inferredStoreKitConfigActive,
}) {
  final lines = <String>[
    'Billing debug',
    'phase: $phase',
    'platform: ${defaultTargetPlatform.name}',
    'store: $_storeName',
  ];

  if (storeAvailable != null) {
    lines.add('store available: $storeAvailable');
  }
  if (requestedProductId != null) {
    lines.add('requested product id: $requestedProductId');
  }
  if (returnedProductIds != null) {
    lines.add(
      'returned products: ${returnedProductIds.trim().isEmpty ? '(none)' : returnedProductIds}',
    );
  }
  if (notFoundProductIds != null) {
    lines.add(
      'not found ids: ${notFoundProductIds.trim().isEmpty ? '(none)' : notFoundProductIds}',
    );
  }
  if (inferredStoreKitConfigActive != null) {
    lines.add(
      'StoreKit config selected: cannot be read by app; inferred ${inferredStoreKitConfigActive ? 'YES' : 'NO'} from product response',
    );
  }
  if (errorText != null && errorText.trim().isNotEmpty) {
    lines.add('error: $errorText');
  }

  final message = lines.join('\n');
  debugPrint('[Billing] $message');
  return message;
}
