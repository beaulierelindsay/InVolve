import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/events.dart';
import 'auth_service.dart';

/// Did the user organize the event themselves, or find it somewhere else?
/// Reviewers verify the two differently, so it's stored with the submission.
enum SubmissionType { hosted, found }

/// Where a submission is in the review process. Reviewers change the
/// `status` field in the Firebase console; the app only displays it.
enum SubmissionStatus { pending, approved, rejected }

/// What a user fills in on the Add screen.
class EventSubmission {
  final SubmissionType type;
  final String title;
  final String categoryId; // must be a CategoryIds value
  final String org;
  final String location;
  final String description;
  final String url; // already normalized, or '' if none
  final DateTime startsAt;
  final bool hasTime; // false = date only

  /// Hosted events only: collect RSVPs in the app, optionally capped, with
  /// up to [maxRsvpQuestions] short-answer questions for attendees.
  final bool rsvpRequired;
  final int? capacity;
  final List<String> rsvpQuestions;

  static const maxRsvpQuestions = 3;

  const EventSubmission({
    required this.type,
    required this.title,
    required this.categoryId,
    required this.org,
    required this.location,
    required this.description,
    required this.url,
    required this.startsAt,
    required this.hasTime,
    this.rsvpRequired = false,
    this.capacity,
    this.rsvpQuestions = const [],
  });

  /// Field names match the `events` collection, so an approved submission can
  /// be copied over with only the review fields removed.
  ///
  /// When approving a hosted event that has `rsvpRequired: true`, reviewers
  /// must (1) create the event document with the SAME id as the submission,
  /// (2) copy `submitterUid` into a `hostUid` field, and (3) set
  /// `rsvpCount: 0`. The host's attendee list looks the event up by that id.
  Map<String, dynamic> toFirestore(String submitterUid) => {
        'title': title,
        'categoryId': categoryId,
        'org': org,
        'location': location,
        'description': description,
        'url': url,
        'startsAt': Timestamp.fromDate(startsAt),
        'hasTime': hasTime,
        if (type == SubmissionType.hosted && rsvpRequired) ...{
          'rsvpRequired': true,
          if (capacity != null) 'capacity': capacity,
          'rsvpQuestions': rsvpQuestions,
        },
        'submissionType': type.name,
        'submitterUid': submitterUid,
        'status': SubmissionStatus.pending.name,
        'submittedAt': FieldValue.serverTimestamp(),
      };
}

/// One of the signed-in user's own submissions, as shown in "Your submissions".
class MySubmission {
  final String id;
  final String title;
  final String categoryId;
  final DateTime submittedAt;
  final SubmissionStatus status;

  /// True for a hosted event that collects RSVPs in the app. Once approved,
  /// the host can open its attendee list.
  final bool collectsRsvps;

  /// When the event itself happens; null if the submission has no readable date.
  final DateTime? startsAt;

  /// False when only the day is known (no time of day).
  final bool hasTime;

  const MySubmission({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.submittedAt,
    required this.status,
    this.collectsRsvps = false,
    this.startsAt,
    this.hasTime = true,
  });

  /// True once the event has started (date-only events: once that day is over).
  bool hasPassed({DateTime? now}) => eventHasStarted(startsAt, now: now);

  /// The event's date for display, e.g. 'Thu, Sep 24 · 7:00 PM'; null if unknown.
  String? get dateLabel {
    final d = startsAt;
    return d == null ? null : formatEventDate(d, hasTime: hasTime && hasTimeOfDay(d));
  }
}

class SubmissionService {
  SubmissionService._();
  static final SubmissionService instance = SubmissionService._();

  /// Sends the submission for review. Throws [StateError] if nobody is signed
  /// in, and another error if it can't be saved.
  Future<void> submit(EventSubmission s) async {
    final user = AuthService.instance.currentUser;
    if (user == null || user.isAnonymous) throw StateError('Sign in required');

    await FirebaseFirestore.instance
        .collection('submissions')
        .add(s.toFirestore(user.uid))
        // Offline, Firestore writes wait forever; fail so the user is told.
        .timeout(const Duration(seconds: 12));
  }

  /// Deletes every submission the signed-in user has sent. Used when they
  /// delete their account. Events that were already approved and copied into
  /// the public feed are not affected (they hold no personal details).
  Future<void> deleteAllMine() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    final db = FirebaseFirestore.instance;

    final snapshot = await db
        .collection('submissions')
        .where('submitterUid', isEqualTo: user.uid)
        .get()
        .timeout(const Duration(seconds: 15));

    // Firestore batches hold up to 500 writes; stay well under.
    const chunk = 400;
    for (var i = 0; i < snapshot.docs.length; i += chunk) {
      final batch = db.batch();
      for (final doc in snapshot.docs.skip(i).take(chunk)) {
        batch.delete(doc.reference);
      }
      await batch.commit().timeout(const Duration(seconds: 15));
    }
  }

  /// The signed-in user's own submissions, newest first, updating live when a
  /// reviewer changes a status. Empty if nobody is signed in.
  Stream<List<MySubmission>> watchMine() {
    final user = AuthService.instance.currentUser;
    if (user == null) return Stream.value(const []);

    return FirebaseFirestore.instance
        .collection('submissions')
        .where('submitterUid', isEqualTo: user.uid)
        .snapshots()
        .map((snapshot) {
      final items = <MySubmission>[];
      for (final doc in snapshot.docs) {
        try {
          final d = doc.data();
          items.add(MySubmission(
            id: doc.id,
            title: d['title'] as String? ?? 'Untitled event',
            categoryId: d['categoryId'] as String? ?? '',
            // Null briefly after sending, until the server stamps the time.
            submittedAt: (d['submittedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
            status: SubmissionStatus.values.firstWhere(
              (s) => s.name == d['status'],
              orElse: () => SubmissionStatus.pending,
            ),
            collectsRsvps: d['submissionType'] == SubmissionType.hosted.name && d['rsvpRequired'] == true,
            startsAt: (d['startsAt'] as Timestamp?)?.toDate(),
            hasTime: d['hasTime'] as bool? ?? true,
          ));
        } catch (err) {
          debugPrint('SubmissionService: skipping unreadable submission ${doc.id} ($err)');
        }
      }
      // Sorted here, so no Firestore composite index is needed.
      items.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
      return items;
    });
  }

  /// Returns a cleaned-up http(s) link, or null if it isn't a usable web link.
  /// Accepts "example.org/page" and adds https://.
  static String? normalizeUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return null;
    if (!s.contains('://')) s = 'https://$s';
    final uri = Uri.tryParse(s);
    if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) return null;
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    if (uri.userInfo.isNotEmpty) return null;
    return s;
  }
}
