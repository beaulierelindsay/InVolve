import '../models/events.dart';
import 'coordinates.dart';
import 'distance.dart';

/// How far from the user an event can be and still count as "nearby".
/// Shared by the Explore map and the welcome page so their numbers agree.
const nearbyRadiusMiles = 25.0;

/// Events that can be placed on the map and lie within [nearbyRadiusMiles]
/// of the user. When the user's location is unknown, every event with
/// coordinates counts.
List<Event> nearbyEvents(Iterable<Event> events, {double? userLat, double? userLng}) {
  final hasUser = hasValidCoordinates(userLat, userLng);
  return events
      .where((e) => hasValidCoordinates(e.latitude, e.longitude))
      .where((e) =>
          !hasUser || distanceInMiles(userLat!, userLng!, e.latitude!, e.longitude!) <= nearbyRadiusMiles)
      .toList();
}

/// The welcome page's "What's happening nearby" numbers: nearby events that
/// haven't started yet and begin within the next 7 days, in total and per
/// category.
class NearbyStats {
  final int thisWeek;
  final Map<String, int> _byCategory;
  const NearbyStats._(this.thisWeek, this._byCategory);

  static const window = Duration(days: 7);

  /// How many of this week's nearby events are in [categoryId].
  int inCategory(String categoryId) => _byCategory[categoryId] ?? 0;

  factory NearbyStats.from(Iterable<Event> events, {double? userLat, double? userLng, DateTime? now}) {
    final t = now ?? DateTime.now();
    final end = t.add(window);
    final week = nearbyEvents(events, userLat: userLat, userLng: userLng).where((e) {
      final s = e.startsAt;
      return s != null && !eventHasStarted(s, now: t) && s.isBefore(end);
    }).toList();
    final byCategory = <String, int>{};
    for (final e in week) {
      byCategory[e.categoryId] = (byCategory[e.categoryId] ?? 0) + 1;
    }
    return NearbyStats._(week.length, byCategory);
  }
}
