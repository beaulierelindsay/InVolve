import 'package:flutter_test/flutter_test.dart';
import 'package:involve/models/events.dart';

void main() {
  final now = DateTime(2026, 11, 15, 14, 0);

  test('no date never counts as started', () {
    expect(eventHasStarted(null, now: now), isFalse);
  });

  test('timed event starts at its start time', () {
    expect(eventHasStarted(DateTime(2026, 11, 15, 14, 1), now: now), isFalse);
    expect(eventHasStarted(DateTime(2026, 11, 15, 14, 0), now: now), isTrue);
    expect(eventHasStarted(DateTime(2026, 11, 15, 9, 30), now: now), isTrue);
  });

  test('date-only event stays open for the whole day', () {
    expect(eventHasStarted(DateTime(2026, 11, 15), now: now), isFalse);
    expect(eventHasStarted(DateTime(2026, 11, 14), now: now), isTrue);
  });
}
