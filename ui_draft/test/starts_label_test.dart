import 'package:flutter_test/flutter_test.dart';
import 'package:involve/services/notifications_store.dart';

void main() {
  final now = DateTime(2026, 11, 16, 14, 0);

  test('under an hour counts down in minutes', () {
    expect(startsLabel(DateTime(2026, 11, 16, 14, 45), now), 'Starts in 45 min');
    expect(startsLabel(DateTime(2026, 11, 16, 14, 0, 30), now), 'Starts in 1 min');
  });

  test('later today and tomorrow show the time', () {
    expect(startsLabel(DateTime(2026, 11, 16, 18, 30), now), 'Starts today at 6:30 PM');
    expect(startsLabel(DateTime(2026, 11, 17, 9, 5), now), 'Starts tomorrow at 9:05 AM');
  });

  test('date-only events say the day', () {
    expect(startsLabel(DateTime(2026, 11, 16), now), 'Happening today');
    expect(startsLabel(DateTime(2026, 11, 17), now), 'Tomorrow');
  });
}
