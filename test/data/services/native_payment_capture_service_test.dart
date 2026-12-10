import 'package:cuadralo/data/services/native_payment_capture_service.dart';
import 'package:cuadralo/domain/entities/detected_expense_draft.dart';
import 'package:cuadralo/domain/entities/expense.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NativePaymentCaptureService.channelName);

  group('NativePaymentCaptureService', () {
    late NativePaymentCaptureService service;
    final List<MethodCall> recordedCalls = <MethodCall>[];

    setUp(() {
      recordedCalls.clear();
      service = NativePaymentCaptureService(channel: channel);
    });

    tearDown(() async {
      await service.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('consumeInitialDetectedExpense parses native payload on cold start',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        if (call.method ==
            NativePaymentCaptureService.consumeInitialDetectedExpenseMethod) {
          return <String, dynamic>{
            'id': 'pending-1',
            'merchant': 'Mercadona',
            'amount': 24.5,
            'currencyCode': 'EUR',
            'source': 'apple_pay',
            'detectedAt': '2026-11-26T17:30:00.000Z',
          };
        }
        return null;
      });

      final draft = await service.consumeInitialDetectedExpense();

      expect(draft, isNotNull);
      expect(draft!.id, 'pending-1');
      expect(draft.merchant, 'Mercadona');
      expect(draft.amount, 24.5);
      expect(draft.currencyCode, 'EUR');
      expect(draft.formattedAmount, '24,50 €');
      expect(draft.source, ExpenseSource.applePay);
      expect(draft.detectedAt, DateTime.utc(2026, 11, 26, 17, 30));
      expect(recordedCalls.single.method, 'consumeInitialDetectedExpense');
    });

    test('consumeInitialDetectedExpense returns null when channel is missing',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);

      final draft = await service.consumeInitialDetectedExpense();

      expect(draft, isNull);
    });

    test('onDetectedExpenseOpened emits draft when native invokes warm start',
        () async {
      service.initialize();

      final received = <DetectedExpenseDraft>[];
      final subscription = service.onDetectedExpenseOpened.listen(received.add);

      const codec = StandardMethodCodec();
      final encodedCall = codec.encodeMethodCall(
        const MethodCall(
          NativePaymentCaptureService.onDetectedExpenseOpenedMethod,
          <String, dynamic>{
            'id': 'pending-2',
            'merchant': 'Restaurante El Puerto',
            'amount': 68.4,
            'currencyCode': 'EUR',
            'source': 'apple_pay',
            'detectedAt': '2026-11-26T20:15:00.000Z',
          },
        ),
      );

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        NativePaymentCaptureService.channelName,
        encodedCall,
        (_) {},
      );

      expect(received, hasLength(1));
      expect(received.single.id, 'pending-2');
      expect(received.single.merchant, 'Restaurante El Puerto');
      expect(received.single.formattedAmount, '68,40 €');

      await subscription.cancel();
    });

    test('clearPendingExpense sends id to native store', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });

      await service.clearPendingExpense('pending-99');

      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.single.method, 'clearPendingExpense');
      expect(recordedCalls.single.arguments, <String, dynamic>{
        'id': 'pending-99',
      });
    });

    test('getPendingExpenses parses valid items sorted from newest to oldest',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        if (call.method ==
            NativePaymentCaptureService.getPendingExpensesMethod) {
          return <dynamic>[
            <String, dynamic>{
              'id': 'draft-old',
              'merchant': 'Panadería',
              'amount': 4.2,
              'currencyCode': 'EUR',
              'source': 'apple_pay',
              'detectedAt': '2026-11-30T10:00:00.000Z',
            },
            <String, dynamic>{
              'id': '',
              'merchant': 'Inválido',
              'amount': 10.0,
            },
            <String, dynamic>{
              'id': 'draft-newest',
              'merchant': 'Mercadona',
              'amount': 32.8,
              'currencyCode': 'EUR',
              'source': 'apple_pay',
              'detectedAt': '2026-11-30T15:30:00.000Z',
            },
            <String, dynamic>{
              'id': 'draft-middle',
              'merchant': 'Cafetería',
              'amount': 6.5,
              'currencyCode': 'EUR',
              'source': 'android_notification',
              'detectedAt': '2026-11-30T12:15:00.000Z',
            },
          ];
        }
        return null;
      });

      final drafts = await service.getPendingExpenses();

      expect(recordedCalls.single.method, 'getPendingExpenses');
      expect(
        drafts.map((d) => d.id).toList(),
        ['draft-newest', 'draft-middle', 'draft-old'],
      );
      expect(drafts.first.merchant, 'Mercadona');
      expect(drafts[1].source, ExpenseSource.androidNotification);
    });

    test('getPendingExpenses returns empty list when channel is missing',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);

      final drafts = await service.getPendingExpenses();

      expect(drafts, isEmpty);
    });

    test('clearAllPendingExpenses invokes native method safely', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        return null;
      });

      await service.clearAllPendingExpenses();

      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.single.method, 'clearAllPendingExpenses');
    });

    test('openShortcutsApp returns true when native opens shortcuts://',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        if (call.method == NativePaymentCaptureService.openShortcutsAppMethod) {
          return true;
        }
        return false;
      });

      final opened = await service.openShortcutsApp();

      expect(opened, isTrue);
      expect(recordedCalls.single.method, 'openShortcutsApp');
    });

    test('openShortcutsApp returns false safely when unavailable or missing',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);

      expect(await service.openShortcutsApp(), isFalse);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'UNAVAILABLE');
      });

      expect(await service.openShortcutsApp(), isFalse);
    });

    test(
        'isNotificationListenerEnabled returns native boolean and defaults to false safely',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        if (call.method ==
            NativePaymentCaptureService.isNotificationListenerEnabledMethod) {
          return true;
        }
        return false;
      });

      expect(await service.isNotificationListenerEnabled(), isTrue);
      expect(recordedCalls.single.method, 'isNotificationListenerEnabled');

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      expect(await service.isNotificationListenerEnabled(), isFalse);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'UNAVAILABLE');
      });
      expect(await service.isNotificationListenerEnabled(), isFalse);
    });

    test(
        'openNotificationListenerSettings returns true when Android settings open and handles errors safely',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recordedCalls.add(call);
        if (call.method ==
            NativePaymentCaptureService
                .openNotificationListenerSettingsMethod) {
          return true;
        }
        return false;
      });

      expect(await service.openNotificationListenerSettings(), isTrue);
      expect(recordedCalls.single.method, 'openNotificationListenerSettings');

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      expect(await service.openNotificationListenerSettings(), isFalse);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'UNAVAILABLE');
      });
      expect(await service.openNotificationListenerSettings(), isFalse);
    });

    test('parseDraft ignores invalid payloads and normalizes fallback values',
        () {
      expect(NativePaymentCaptureService.parseDraft(null), isNull);
      expect(
        NativePaymentCaptureService.parseDraft(<String, dynamic>{
          'id': '',
          'merchant': 'Café',
          'amount': 3.2,
        }),
        isNull,
      );
      expect(
        NativePaymentCaptureService.parseDraft(<String, dynamic>{
          'id': 'pending-zero',
          'merchant': 'Café',
          'amount': 0,
        }),
        isNull,
      );

      final normalized = NativePaymentCaptureService.parseDraft(
        <String, dynamic>{
          'id': 'pending-fallback',
          'merchant': '   ',
          'amount': '12.35',
          'currencyCode': 'usd',
          'source': 'desconocido',
        },
      );

      expect(normalized, isNotNull);
      expect(normalized!.merchant, 'Comercio desconocido');
      expect(normalized.amount, 12.35);
      expect(normalized.currencyCode, 'USD');
      expect(normalized.formattedAmount, '12,35 \$');
      expect(normalized.source, ExpenseSource.applePay);
    });
  });
}
