import 'package:flutter_test/flutter_test.dart';
import 'package:involve/services/reminder_planner.dart';

void main() {
  final now = DateTime(2026, 11, 16, 14, 0);

  ReminderEvent event(DateTime? startsAt, {String id = 'e1'}) =>
      (id: id, title: 'Park cleanup', startsAt: startsAt);

  test('timed events get a reminder the day before and an hour before', () {
    final plan = planReminders([event(DateTime(2026, 11, 20, 18, 30))], now: now);
    expect(plan.schedule.map((r) => r.at), [DateTime(2026, 11, 19, 18, 30), DateTime(2026, 11, 20, 17, 30)]);
    expect(plan.schedule.map((r) => r.body), ['Starts tomorrow at 6:30 PM', 'Starts today at 6:30 PM']);
  });

  test('an hour before a just-after-midnight event is the night before', () {
    final plan = planReminders([event(DateTime(2026, 11, 20, 0, 30))], now: now);
    expect(plan.schedule.last.at, DateTime(2026, 11, 19, 23, 30));
    expect(plan.schedule.last.body, 'Starts tomorrow at 12:30 AM');
  });

  test('date-only events get one reminder at 9 AM that day', () {
    final plan = planReminders([event(DateTime(2026, 11, 20))], now: now);
    expect(plan.schedule.single.at, DateTime(2026, 11, 20, 9));
    expect(plan.schedule.single.body, 'Happening today');
  });

  test('started and undated events get nothing', () {
    final plan = planReminders([event(now), event(DateTime(2026, 11, 15, 9)), event(null)], now: now);
    expect(plan.schedule, isEmpty);
    expect(plan.keep, isEmpty);
  });

  test('a due reminder is not scheduled again but may still be delivered late', () {
    final plan = planReminders([event(DateTime(2026, 11, 16, 18))], now: now);
    expect(plan.schedule.single.at, DateTime(2026, 11, 16, 17));
    expect(plan.keep, hasLength(2));
    expect(plan.keep, contains(plan.schedule.single.payload));
  });

  test('a moved event keeps its ids, and its old reminders are dropped', () {
    final before = planReminders([event(DateTime(2026, 11, 20, 18))], now: now);
    final after = planReminders([event(DateTime(2026, 11, 21, 18))], now: now);
    expect(after.schedule.map((r) => r.id), before.schedule.map((r) => r.id));
    expect(after.keep.intersection(before.keep), isEmpty);
  });

  test('only the soonest reminders are kept when there are too many', () {
    final events = [for (var i = 40; i >= 1; i--) event(DateTime(2026, 11, 17 + i, 18), id: 'e$i')];
    final plan = planReminders(events, now: now);
    expect(plan.schedule, hasLength(kMaxReminders));
    expect(plan.keep, hasLength(kMaxReminders));
    expect(plan.schedule.first.eventId, 'e1');
    expect(plan.schedule.map((r) => r.id).toSet(), hasLength(kMaxReminders));
    expect(plan.schedule.every((r) => r.id >= 0 && r.id <= 0x7fffffff), isTrue);
  });

  test('the event id can be read back from a payload', () {
    final r = planReminders([event(DateTime(2026, 11, 20, 18), id: 'legistar-1')], now: now).schedule.first;
    expect(eventIdFromPayload(r.payload), 'legistar-1');
    for (final bad in [null, '', 'not json', '[]', '{"type":"other","eventId":"x"}']) {
      expect(eventIdFromPayload(bad), isNull);
    }
  });
}
