import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/events.dart';
import 'auth_service.dart';
import 'my_rsvps_store.dart';
import 'rsvp_service.dart';

enum UpdateKind { startingSoon, newGuests }

/// One item in the profile's Updates card.
class AppUpdate {
  final UpdateKind kind;
  final String eventId;
  final String title; // event title
  final String message; // "Starts in 45 min", "3 new RSVPs"
  const AppUpdate({required this.kind, required this.eventId, required this.title, required this.message});
}

/// In-app notifications behind the red dot on the You tab:
/// - an event the user is going to starts within [startingSoonWindow]
/// - someone new RSVP'd to an event the user hosts
///
/// Each item goes away once it has been looked at: starting-soon items when
/// Your plans is opened, new guests when that event's guest list is opened,
/// or all at once with [markAllSeen]. What has been seen is remembered per
/// account on this device.
class NotificationsStore extends ChangeNotifier {
  NotificationsStore._() {
    MyRsvpsStore.instance.addListener(_recompute);
    _onUser(AuthService.instance.currentUser);
    AuthService.instance.changes.listen(_onUser);
    // "Starting soon" depends on the clock, so check again every minute.
    Timer.periodic(const Duration(minutes: 1), (_) => _recompute());
  }
  static final NotificationsStore instance = NotificationsStore._();

  /// How far ahead an event counts as "starting soon".
  static const startingSoonWindow = Duration(hours: 24);

  bool _started = false;
  String? _uid;
  StreamSubscription<List<({String eventId, String eventTitle, DateTime? createdAt})>>? _guestSub;
  List<({String eventId, String eventTitle, DateTime? createdAt})> _guests = const [];

  // Seen state, saved per account.
  int _baselineMs = 0; // RSVPs from before this device first ran this are not "new"
  Map<String, int> _guestsSeenMs = {}; // eventId -> newest RSVP time already seen
  Set<String> _soonSeen = {}; // eventIds whose "starting soon" was seen

  List<AppUpdate> _items = const [];
  String _signature = '';

  /// Unseen updates: starting soon first (soonest at the top), then guests.
  List<AppUpdate> get items => _items;
  bool get hasUnseen => _items.isNotEmpty;

  // ── Account ────────────────────────────────────────────────────────────────

  Future<void> _onUser(User? user) async {
    final uid = (user == null || user.isAnonymous) ? null : user.uid;
    // userChanges() also fires on profile edits; only react to a new account.
    if (_started && uid == _uid) return;
    _started = true;
    _uid = uid;
    await _guestSub?.cancel();
    _guestSub = null;
    _guests = const [];
    _guestsSeenMs = {};
    _soonSeen = {};
    _recompute();
    if (uid == null) return;

    await _load(uid);
    if (_uid != uid) return; // signed out or switched while loading
    _guestSub = RsvpService.instance.watchMyGuests().listen(
      (guests) {
        _guests = guests;
        _recompute();
      },
      onError: (Object err) => debugPrint('NotificationsStore: could not load guests ($err)'),
    );
    _recompute();
  }

  String _key(String uid) => 'notif_seen_v1_$uid';

  Future<void> _load(String uid) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key(uid));
      if (raw == null) {
        // First run for this account: don't flag every past RSVP as new.
        _baselineMs = DateTime.now().millisecondsSinceEpoch;
        await _save();
        return;
      }
      final d = jsonDecode(raw) as Map<String, dynamic>;
      _baselineMs = (d['baseline'] as num?)?.toInt() ?? 0;
      _guestsSeenMs = {
        for (final e in (d['guests'] as Map<String, dynamic>? ?? const {}).entries)
          if (e.value is num) e.key: (e.value as num).toInt(),
      };
      _soonSeen = {for (final id in (d['soon'] as List? ?? const [])) if (id is String) id};
    } catch (err) {
      debugPrint('NotificationsStore: could not read seen state ($err)');
      _baselineMs = DateTime.now().millisecondsSinceEpoch;
    }
  }

  Future<void> _save() async {
    final uid = _uid;
    if (uid == null) return;
    // Forget "starting soon" ids for events the user no longer has plans for.
    final rsvps = MyRsvpsStore.instance;
    if (rsvps.loaded) {
      final ids = {for (final r in rsvps.all) r.eventId};
      _soonSeen.removeWhere((id) => !ids.contains(id));
    }
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        _key(uid),
        jsonEncode({'baseline': _baselineMs, 'guests': _guestsSeenMs, 'soon': _soonSeen.toList()}),
      );
    } catch (err) {
      debugPrint('NotificationsStore: could not save seen state ($err)');
    }
  }

  // ── Marking as seen ────────────────────────────────────────────────────────

  /// Call when Your plans is shown.
  void markStartingSoonSeen() {
    final ids = _items.where((i) => i.kind == UpdateKind.startingSoon).map((i) => i.eventId);
    if (ids.isEmpty) return;
    _soonSeen.addAll(ids);
    _recompute();
    _save();
  }

  /// Call when the guest list for [eventId] is shown. Uses the newest RSVP's
  /// server time, not the device clock, so a wrong phone clock can't hide or
  /// repeat anything.
  void markGuestsSeen(String eventId) {
    final id = RsvpService.cleanEventId(eventId);
    final newest = _newestGuestMs(id);
    if (newest == null || newest <= (_guestsSeenMs[id] ?? 0)) return;
    _guestsSeenMs[id] = newest;
    _recompute();
    _save();
  }

  void markAllSeen() {
    _soonSeen.addAll(_items.where((i) => i.kind == UpdateKind.startingSoon).map((i) => i.eventId));
    for (final id in {for (final g in _guests) g.eventId}) {
      final newest = _newestGuestMs(id);
      if (newest != null) _guestsSeenMs[id] = max(newest, _guestsSeenMs[id] ?? 0);
    }
    _recompute();
    _save();
  }

  int? _newestGuestMs(String eventId) {
    int? newest;
    for (final g in _guests) {
      final at = g.createdAt?.millisecondsSinceEpoch;
      if (g.eventId == eventId && at != null && (newest == null || at > newest)) newest = at;
    }
    return newest;
  }

  // ── Working out what's unseen ──────────────────────────────────────────────

  void _recompute() {
    final now = DateTime.now();
    final items = <AppUpdate>[];

    if (_uid != null) {
      for (final r in MyRsvpsStore.instance.upcoming) {
        final s = r.startsAt;
        if (s == null || _soonSeen.contains(r.eventId)) continue;
        if (s.difference(now) > startingSoonWindow) continue;
        items.add(AppUpdate(
          kind: UpdateKind.startingSoon,
          eventId: r.eventId,
          title: r.eventTitle,
          message: startsLabel(s, now),
        ));
      }

      final newByEvent = <String, ({String title, int count})>{};
      for (final g in _guests) {
        final at = g.createdAt?.millisecondsSinceEpoch;
        if (at == null) continue;
        if (at <= max(_baselineMs, _guestsSeenMs[g.eventId] ?? 0)) continue;
        final prev = newByEvent[g.eventId];
        newByEvent[g.eventId] = (title: g.eventTitle, count: (prev?.count ?? 0) + 1);
      }
      for (final e in newByEvent.entries) {
        items.add(AppUpdate(
          kind: UpdateKind.newGuests,
          eventId: e.key,
          title: e.value.title,
          message: e.value.count == 1 ? '1 new RSVP' : '${e.value.count} new RSVPs',
        ));
      }
    }

    // Only rebuild listeners when something visible changed.
    final signature = items.map((i) => '${i.kind.name}|${i.eventId}|${i.message}').join('\n');
    if (signature == _signature) return;
    _signature = signature;
    _items = items;
    notifyListeners();
  }
}

/// "Starts in 45 min", "Starts today at 6:00 PM", "Tomorrow" and so on.
@visibleForTesting
String startsLabel(DateTime s, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(s.year, s.month, s.day);
  final isToday = day == today;
  if (!hasTimeOfDay(s)) return isToday ? 'Happening today' : 'Tomorrow';
  final mins = s.difference(now).inMinutes;
  if (mins < 60) return 'Starts in ${max(1, mins)} min';
  final hour = s.hour % 12 == 0 ? 12 : s.hour % 12;
  final time = '$hour:${s.minute.toString().padLeft(2, '0')} ${s.hour < 12 ? 'AM' : 'PM'}';
  return isToday ? 'Starts today at $time' : 'Starts tomorrow at $time';
}
