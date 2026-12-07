import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/events.dart';
import '../models/rsvp.dart';
import 'auth_service.dart';
import 'rsvp_service.dart';

/// The signed-in user's RSVPs, kept live in one place.
///
/// Feed cards, the profile stat and Your plans all read from here, so the
/// app keeps a single Firestore listener instead of one per card. It follows
/// the signed-in account: signing out empties it, and signing in starts a
/// fresh listener for the new user.
class MyRsvpsStore extends ChangeNotifier {
  MyRsvpsStore._() {
    _onUser(AuthService.instance.currentUser);
    AuthService.instance.changes.listen(_onUser);
  }
  static final MyRsvpsStore instance = MyRsvpsStore._();

  StreamSubscription<List<Rsvp>>? _sub;
  String? _uid;
  List<Rsvp> _rsvps = const [];
  Set<String> _ids = const {};
  bool _loaded = false;
  bool _loadFailed = false;

  /// all RSVPs, soonest event first (no-date events last)
  List<Rsvp> get all => _rsvps;

  /// false until the first answer from Firestore arrives
  bool get loaded => _loaded;

  /// true when the RSVPs couldn't be loaded, so an empty list doesn't mean
  /// the user has none
  bool get loadFailed => _loadFailed;

  /// RSVPs for events that haven't started yet (and ones with no date),
  /// soonest first
  List<Rsvp> get upcoming => _rsvps.where((r) => !r.hasStarted).toList();

  /// RSVPs for events that have already started, most recent first
  List<Rsvp> get past => _rsvps.where((r) => r.hasStarted).toList().reversed.toList();

  bool isGoing(Event event) => _ids.contains(RsvpService.cleanEventId(event.id));

  void _onUser(User? user) {
    final uid = (user == null || user.isAnonymous) ? null : user.uid;
    // userChanges() also fires on profile edits; only react to a new account.
    if (uid == _uid && (_sub != null || uid == null)) return;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _set(const [], loaded: uid == null);
    if (uid == null) return;
    _sub = RsvpService.instance.watchMine().listen(
      (items) => _set(items, loaded: true),
      onError: (Object err) {
        debugPrint('MyRsvpsStore: could not load RSVPs ($err)');
        _set(const [], loaded: true, failed: true);
      },
    );
  }

  void _set(List<Rsvp> items, {required bool loaded, bool failed = false}) {
    _rsvps = items;
    _ids = {for (final r in items) r.eventId};
    _loaded = loaded;
    _loadFailed = failed;
    notifyListeners();
  }
}
