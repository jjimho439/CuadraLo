import 'package:cuadralo/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SplitCalculator', () {
    test('calculates equal shares including payer (N + 1) returning N shares',
        () {
      final shares = SplitCalculator.calculateEqualShares(
        totalAmount: 60.0,
        debtorCount: 2,
        includePayer: true,
      );

      expect(shares, [20.0, 20.0]);
    });

    test('rounds equal shares safely with payer included for non-exact totals',
        () {
      final shares = SplitCalculator.calculateEqualShares(
        totalAmount: 10.0,
        debtorCount: 2,
        includePayer: true,
      );

      expect(shares, [3.33, 3.33]);
    });

    test('distributes remaining cents exactly when payer is excluded', () {
      final shares = SplitCalculator.calculateEqualShares(
        totalAmount: 10.0,
        debtorCount: 3,
        includePayer: false,
      );

      expect(shares, [3.34, 3.33, 3.33]);
      final sum = shares.fold<double>(0.0, (a, b) => a + b);
      expect(sum, closeTo(10.0, 0.0001));
    });

    test('validates exact amounts within total', () {
      final result = SplitCalculator.validateExactAmounts(
        totalAmount: 50.0,
        debtorAmounts: [15.50, 12.25],
      );

      expect(result.isValid, isTrue);
      expect(result.assignedTotal, closeTo(27.75, 0.001));
      expect(result.remainingAmount, closeTo(22.25, 0.001));
      expect(result.errorMessage, isNull);
    });

    test('rejects exact amounts whose sum exceeds total', () {
      final result = SplitCalculator.validateExactAmounts(
        totalAmount: 30.0,
        debtorAmounts: [20.0, 15.0],
      );

      expect(result.isValid, isFalse);
      expect(result.assignedTotal, closeTo(35.0, 0.001));
      expect(result.errorMessage, contains('supera el total'));
    });

    test('rejects exact amounts when any debtor has zero or null amount', () {
      final result = SplitCalculator.validateExactAmounts(
        totalAmount: 30.0,
        debtorAmounts: [10.0, null],
      );

      expect(result.isValid, isFalse);
      expect(result.errorMessage, contains('mayor que 0'));
    });
  });

  group('PhoneNumberNormalizer', () {
    test('normalizes Spanish 9-digit numbers with +34 prefix', () {
      expect(PhoneNumberNormalizer.normalize('600 11 22 33'), '+34600112233');
      expect(PhoneNumberNormalizer.normalize('712-345-678'), '+34712345678');
    });

    test('normalizes international numbers starting with + or 00', () {
      expect(PhoneNumberNormalizer.normalize('+34 611 222 333'), '+34611222333');
      expect(PhoneNumberNormalizer.normalize('0034 611 222 333'), '+34611222333');
      expect(PhoneNumberNormalizer.normalize('+44 (20) 7946 0958'), '+442079460958');
    });

    test('returns null for empty or invalid input', () {
      expect(PhoneNumberNormalizer.normalize(null), isNull);
      expect(PhoneNumberNormalizer.normalize('   '), isNull);
      expect(PhoneNumberNormalizer.normalize('---'), isNull);
    });
  });
}
