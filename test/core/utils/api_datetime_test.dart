import 'package:flutter_test/flutter_test.dart';
import 'package:y4pido_app/core/utils/api_datetime.dart';

void main() {
  test('normalizes offset timestamps to UTC', () {
    final parsed = parseApiInstant('2026-09-06T17:45:00-03:00');

    expect(parsed, DateTime.utc(2026, 9, 6, 20, 45));
    expect(parsed!.isUtc, isTrue);
  });

  test('rejects timestamps without an explicit offset', () {
    expect(parseApiInstant('2026-09-06T17:45:00'), isNull);
  });

  test('normalizes DateTime values received from adapters', () {
    expect(
      parseApiInstant(DateTime(2026, 9, 6, 17, 45)),
      DateTime.utc(2026, 9, 6, 20, 45),
    );
  });
}
