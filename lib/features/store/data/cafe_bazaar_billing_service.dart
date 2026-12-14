import 'dart:async';
import 'dart:io';

import 'package:flutter_poolakey/flutter_poolakey.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CafeBazaarBillingService {
  CafeBazaarBillingService._();

  static final CafeBazaarBillingService instance = CafeBazaarBillingService._();

  static const String rsaPublicKey = 'MIHNMA0GCSqGSIb3DQEBAQUAA4G7ADCBtwKBrwDPFJkDUxOYCeaiHOegF6zFVOBx4VWxpWUyx74+ZiNn3lrNB2rhk7p3VvA4XLZuDC6p+A0cPP7yok3ckCqkjwaNah8bOUlQ7J6VI3zwVo+Ktu355S80T+PtgXfqxHBi8OssLWZqUaeZKvlXFqiNz7RdQ4gOE3oXnD1W0nGpF2mXVSXGivgYu7qqGC6LaptIaHEvokYsJ+TwsZSRaZUw0speJDLMwIj54GpkMCYAUj0CAwEAAQ==';
  static const String packageName = 'ir.alishams.quiz_arena';

  bool _connected = false;
  Future<void>? _connecting;

  bool get isConfigured => rsaPublicKey.trim().isNotEmpty;

  Future<void> connect() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('پرداخت درون‌برنامه‌ای بازار فقط روی اندروید فعال است.');
    }
    if (!isConfigured) {
      throw StateError('کلید عمومی کافه‌بازار هنوز در تنظیمات برنامه قرار نگرفته است.');
    }
    if (_connected) return;
    if (_connecting != null) return _connecting!;

    final completer = Completer<void>();
    var attemptActive = true;
    _connecting = () async {
      try {
        // flutter_poolakey reports connection state through callbacks.
        // Do not await its MethodChannel connect Future.
        final request = FlutterPoolakey.connect(
          rsaPublicKey,
          onSucceed: () {
            if (!attemptActive) return;
            _connected = true;
            if (!completer.isCompleted) completer.complete();
          },
          onFailed: () {
            if (!attemptActive) return;
            if (!completer.isCompleted) {
              completer.completeError(StateError('اتصال به کافه‌بازار برقرار نشد.'));
            }
          },
          onDisconnected: () {
            _connected = false;
            if (attemptActive && !completer.isCompleted) {
              completer.completeError(StateError('اتصال به کافه‌بازار پیش از تکمیل قطع شد.'));
            } else {
              _connecting = null;
            }
          },
        );

        unawaited(request.catchError((Object error, StackTrace stackTrace) {
          if (attemptActive && !completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        }));

        await completer.future.timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw TimeoutException(
            'پاسخی از سرویس پرداخت کافه‌بازار دریافت نشد.',
          ),
        );
      } catch (_) {
        attemptActive = false;
        _connected = false;
        _connecting = null;
        rethrow;
      }
    }();
  }

  Future<List<SkuDetails>> getSkuDetails(List<String> skus) async {
    await connect();
    return FlutterPoolakey.getInAppSkuDetails(skus);
  }

  Future<Map<String, dynamic>> purchaseAndVerify(String sku) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) throw StateError('برای خرید ابتدا وارد حساب کاربری شو.');

    await connect();
    final purchase = await FlutterPoolakey.purchase(
      sku,
      payload: 'qa-user:${user.id}',
    );

    // The trusted Edge Function validates with Bazaar, consumes the purchase
    // server-side, and only then credits the wallet. Never consume on-device.
    final response = await client.functions.invoke(
      'cafebazaar-verify-purchase',
      body: {
        'sku': purchase.productId,
        'purchaseToken': purchase.purchaseToken,
        'originalJson': purchase.originalJson,
        'dataSignature': purchase.dataSignature,
      },
    );

    if (response.status < 200 || response.status >= 300) {
      throw StateError('تأیید و تکمیل پرداخت در سرور انجام نشد: ${response.data}');
    }

    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> recoverPendingPurchases() async {
    await connect();
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;

    // First recover server-recorded purchases that may already have been
    // consumed by Bazaar before a network interruption prevented wallet credit.
    try {
      await client.functions.invoke(
        'cafebazaar-verify-purchase',
        body: {'recoverPending': true},
      );
    } catch (_) {
      // Continue with Bazaar's locally available unconsumed purchases.
    }

    final pending = await FlutterPoolakey.getAllPurchasedProducts();
    for (final purchase in pending) {
      try {
        await client.functions.invoke(
          'cafebazaar-verify-purchase',
          body: {
            'sku': purchase.productId,
            'purchaseToken': purchase.purchaseToken,
            'originalJson': purchase.originalJson,
            'dataSignature': purchase.dataSignature,
          },
        );
      } catch (_) {
        // Keep the purchase unconsumed at Bazaar; retry on the next visit.
      }
    }
  }

  Future<void> disconnect() async {
    if (!_connected) return;
    try {
      await FlutterPoolakey.disconnect();
    } finally {
      _connected = false;
      _connecting = null;
    }
  }
}
