import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import '../models/events.dart';
import '../models/rsvp.dart';
import 'auth_service.dart';
import 'event_service.dart';
import 'my_rsvps_store.dart';
import 'reminder_planner.dart';

/// Phone notifications for events the user is going to. They're scheduled on
/// the phone itself, so they appear even when the app is closed and need no
/// server. See [planReminders] for when they're sent.
///
/// The schedule is refreshed when the app opens or comes back to the front,
/// and whenever the user's RSVPs change. If an event's time changes while the
/// app is closed, the reminder is corrected the next time the app is opened.
///
/// Only Android and iOS are supported; elsewhere this does nothing.
class ReminderService extends ChangeNotifier {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  static const _kEnabled = 'reminders_enabled';
  static const _kAsked = 'reminders_permission_asked';

  /// How long a looked-up event is reused, to keep Firestore reads low.
  static const _eventMaxAge = Duration(minutes: 30);

  /// Past RSVPs are still checked for this long, in case an event was postponed.
  static const _postponedWindow = Duration(days: 30);

  final _plugin = FlutterLocalNotificationsPlugin();
  final Map<String, ({Event? event, DateTime at})> _events = {};

  bool _ready = false;
  bool _enabled = true; // the user's choice in the app
  bool _permitted = false; // the phone's notification permission
  bool _asked = false; // whether we've already asked after an RSVP
  bool _syncing = false;
  bool _syncAgain = false;
  // Kept so the listener stays active for as long as the app runs.
  // ignore: unused_field
  AppLifecycleListener? _lifecycle;

  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// False if setup failed, in which case the setting is hidden.
  bool get isReady => _ready;

  /// True when reminders will really appear: turned on here and allowed by
  /// the phone.
  bool get isOn => _enabled && _permitted;

  // ── Setup ──────────────────────────────────────────────────────────────────

  /// Call once after Firebase is ready. [onOpenEvent] runs when a reminder is
  /// tapped while the app is running. Returns the event to open if tapping a
  /// reminder is what launched the app. Never asks for permission, and never
  /// throws, so a notification problem can't stop the app from starting.
  Future<String?> init({required void Function(String eventId) onOpenEvent}) async {
    if (!isSupported || _ready) return null;
    try {
      final sp = await SharedPreferences.getInstance();
      _enabled = sp.getBool(_kEnabled) ?? true;
      _asked = sp.getBool(_kAsked) ?? false;

      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          // Permission is asked for after the first RSVP, not at launch.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestSoundPermission: false,
            requestBadgePermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final id = eventIdFromPayload(response.payload);
          if (id != null) onOpenEvent(id);
        },
      );
      _ready = true;
      MyRsvpsStore.instance.addListener(sync);
      _lifecycle = AppLifecycleListener(onResume: sync);
      unawaited(sync());

      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp != true) return null;
      return eventIdFromPayload(launch?.notificationResponse?.payload);
    } catch (err) {
      debugPrint('ReminderService: setup failed ($err)');
      return null;
    }
  }

  // ── Permission and setting ─────────────────────────────────────────────────

  /// Call after an RSVP is saved. Asks for permission the first time only, so
  /// the request comes when reminders are useful and never nags.
  Future<void> askAfterRsvp() async {
    if (!_ready || !_enabled || _asked) return;
    await _guard('could not ask for permission', () async {
      await _requestPermission();
      await sync();
    });
  }

  /// Turns reminders on, asking the phone for permission if needed. Returns
  /// false if notifications are blocked in the phone's settings.
  Future<bool> turnOn() async {
    if (!_ready) return false;
    await _guard('could not turn on', () async {
      await _setEnabled(true);
      await _requestPermission();
    });
    unawaited(sync());
    return _permitted;
  }

  Future<void> turnOff() async {
    if (!_ready) return;
    await _guard('could not turn off', () => _setEnabled(false));
    await sync();
  }

  /// Opens this app's notification settings on the phone.
  Future<void> openPhoneSettings() =>
      _guard('could not open settings', () => _plugin.openAppNotificationSettings());

  Future<void> _setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_kEnabled, value);
  }

  Future<void> _requestPermission() async {
    _asked = true;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_kAsked, true);
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } else {
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);
    }
    await _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    final bool? allowed;
    if (defaultTargetPlatform == TargetPlatform.android) {
      allowed = await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.areNotificationsEnabled();
    } else {
      final options = await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.checkPermissions();
      allowed = options?.isEnabled;
    }
    if (_permitted == (allowed ?? false)) return;
    _permitted = allowed ?? false;
    notifyListeners();
  }

  // ── Scheduling ─────────────────────────────────────────────────────────────

  /// Makes the phone's scheduled reminders match the user's RSVPs. Only one
  /// runs at a time; a call during a sync makes it run once more afterwards.
  Future<void> sync() async {
    if (!_ready) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    do {
      _syncAgain = false;
      await _guard('could not update reminders', _syncOnce);
    } while (_syncAgain);
    _syncing = false;
  }

  Future<void> _syncOnce() async {
    await _refreshPermission();

    final user = AuthService.instance.currentUser;
    if (user == null || user.isAnonymous) {
      // Also clears reminders already on screen, so the next person to use
      // this phone doesn't see them.
      await _plugin.cancelAll();
      return;
    }
    if (!isOn) {
      await _plugin.cancelAllPendingNotifications();
      return;
    }

    // Until the RSVPs have really loaded, an empty list doesn't mean there are
    // none, so leave what's scheduled alone.
    final store = MyRsvpsStore.instance;
    if (!store.loaded || store.loadFailed) return;

    final now = DateTime.now();
    final events = await _currentEvents(store.all, now);
    if (_syncAgain) return; // something changed while loading; start over

    final plan = planReminders(events, now: DateTime.now());
    for (final p in await _plugin.pendingNotificationRequests()) {
      // Leave any other kind of notification alone.
      if (eventIdFromPayload(p.payload) == null) continue;
      if (!plan.keep.contains(p.payload)) await _plugin.cancel(id: p.id);
    }
    for (final r in plan.schedule) {
      if (_syncAgain) return;
      if (!r.at.isAfter(DateTime.now())) continue; // came due during this sync
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        payload: r.payload,
        // Reminders are one-time, so the exact moment in UTC is all that's
        // needed. No time zone lookup is required.
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'event_reminders',
            'Event reminders',
            channelDescription: 'Reminders for events you plan to go to',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        // "Inexact" may arrive a little late, but needs no special permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// RSVPs keep a copy of the event's title and time from when the user
  /// RSVP'd, so look up the current ones. Removed events are left out. If an
  /// event can't be loaded (offline, for example), the RSVP's copy is used.
  Future<List<ReminderEvent>> _currentEvents(List<Rsvp> rsvps, DateTime now) async {
    final cutoff = now.subtract(_postponedWindow);
    final relevant = rsvps.where((r) => r.startsAt == null || r.startsAt!.isAfter(cutoff)).toList();
    final ids = {for (final r in relevant) r.eventId};
    _events.removeWhere((id, _) => !ids.contains(id));

    final results = await Future.wait(relevant.map((r) async {
      final ReminderEvent saved = (id: r.eventId, title: r.eventTitle, startsAt: r.startsAt);
      try {
        var entry = _events[r.eventId];
        if (entry == null || now.difference(entry.at) > _eventMaxAge) {
          entry = (event: await EventService().getEvent(r.eventId), at: now);
          _events[r.eventId] = entry;
        }
        final e = entry.event;
        return e == null ? null : (id: r.eventId, title: e.title, startsAt: e.startsAt);
      } catch (err) {
        debugPrint('ReminderService: using saved details for ${r.eventId} ($err)');
        return saved;
      }
    }));
    return results.nonNulls.toList();
  }

  Future<void> _guard(String problem, Future<void> Function() action) async {
    try {
      await action();
    } catch (err) {
      debugPrint('ReminderService: $problem ($err)');
    }
  }
}
