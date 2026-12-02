import 'dart:convert';

import '../models/events.dart';
import 'notifications_store.dart' show startsLabel;

/// What the planner needs to know about an event the user is going to.
typedef ReminderEvent = ({String id, String title, DateTime? startsAt});

/// iOS keeps at most 64 scheduled notifications per app. Staying a little
/// under leaves room for other kinds later.
const int kMaxReminders = 60;

/// Events with no start time are reminded at this hour on the day itself.
const int kAllDayReminderHour = 9;

/// One notification to show on the phone at [at].
class Reminder {
  final int id;
  final String eventId;
  final String title;
  final String body;
  final DateTime at;

  const Reminder({
    required this.id,
    required this.eventId,
    required this.title,
    required this.body,
    required this.at,
  });

  /// Saved with the notification: says which event to open when it's tapped,
  /// and (through `at`) whether a scheduled reminder is still at the right time.
  String get payload =>
      jsonEncode({'type': 'eventReminder', 'eventId': eventId, 'at': at.millisecondsSinceEpoch});
}

/// The event id in a reminder's payload, or null if it isn't a reminder.
String? eventIdFromPayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final d = jsonDecode(payload);
    if (d is! Map || d['type'] != 'eventReminder') return null;
    final id = d['eventId'];
    return id is String && id.isNotEmpty ? id : null;
  } on FormatException {
    return null;
  }
}

/// Works out the reminders for [events]:
/// - events with a start time: the same time the day before, and an hour before
/// - events with only a date: [kAllDayReminderHour] on the day
///
/// `schedule` holds the ones still to come, soonest first, up to [limit].
/// `keep` holds the payloads of every reminder that may stay scheduled. That
/// includes ones that are already due but whose event hasn't started, because
/// Android can deliver reminders late and they shouldn't be cancelled first.
({List<Reminder> schedule, Set<String> keep}) planReminders(
  Iterable<ReminderEvent> events, {
  required DateTime now,
  int limit = kMaxReminders,
}) {
  final upcoming = <Reminder>[];
  final keep = <String>{};

  for (final e in events) {
    final s = e.startsAt;
    if (s == null || eventHasStarted(s, now: now)) continue;

    final times = hasTimeOfDay(s)
        ? {
            // Calendar days, not 24 hours, so clock changes don't shift it.
            'day': DateTime(s.year, s.month, s.day - 1, s.hour, s.minute),
            'hour': s.subtract(const Duration(hours: 1)),
          }
        : {'allDay': DateTime(s.year, s.month, s.day, kAllDayReminderHour)};

    times.forEach((kind, at) {
      final reminder = Reminder(
        id: _stableId('${e.id}|$kind'),
        eventId: e.id,
        title: e.title,
        body: startsLabel(s, at),
        at: at,
      );
      if (at.isAfter(now)) {
        upcoming.add(reminder);
      } else {
        keep.add(reminder.payload);
      }
    });
  }

  upcoming.sort((a, b) => a.at.compareTo(b.at));
  final schedule = upcoming.take(limit).toList();
  keep.addAll(schedule.map((r) => r.payload));
  return (schedule: schedule, keep: keep);
}

/// A notification id that is the same every time the app runs, so scheduling
/// a reminder again replaces the old one. (String.hashCode isn't guaranteed
/// to stay the same between runs.) This is 32-bit FNV-1a, kept positive.
int _stableId(String key) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(key)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
