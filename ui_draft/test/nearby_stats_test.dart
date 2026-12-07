import 'package:flutter_test/flutter_test.dart';
import 'package:involve/models/category.dart';
import 'package:involve/models/events.dart';
import 'package:involve/utils/nearby_stats.dart';

final now = DateTime(2026, 12, 2, 12, 0);
// Times Square; the user stands here.
const userLat = 40.758, userLng = -73.9855;

Event ev(String id, String cat, DateTime? at, {double? lat = 40.75, double? lng = -73.99}) => Event(
      id: id,
      categoryId: cat,
      title: id,
      org: '',
      date: '',
      startsAt: at,
      action: '',
      description: '',
      latitude: lat,
      longitude: lng,
    );

void main() {
  test('counts upcoming nearby events in the next 7 days, by category', () {
    final events = [
      ev('civic', CategoryIds.civic, DateTime(2026, 12, 3, 18)),
      ev('volunteer', CategoryIds.directService, DateTime(2026, 12, 5, 9)),
      ev('culture', CategoryIds.localCulture, DateTime(2026, 12, 8, 19)),
      ev('started', CategoryIds.civic, DateTime(2026, 12, 2, 9)), // earlier today
      ev('too-late', CategoryIds.civic, DateTime(2026, 12, 10, 9)),
      ev('no-date', CategoryIds.civic, null),
      ev('no-coords', CategoryIds.civic, DateTime(2026, 12, 3, 18), lat: null, lng: null),
      ev('boston', CategoryIds.directService, DateTime(2026, 12, 3, 18), lat: 42.36, lng: -71.06),
    ];
    final s = NearbyStats.from(events, userLat: userLat, userLng: userLng, now: now);
    expect(s.thisWeek, 3);
    expect(s.inCategory(CategoryIds.directService), 1);
    expect(s.inCategory(CategoryIds.civic), 1);
    expect(s.inCategory(CategoryIds.localCulture), 1);
    expect(s.inCategory(CategoryIds.mutualAid), 0);
  });

  test('without a user location, every mappable event counts', () {
    final events = [
      ev('nyc', CategoryIds.civic, DateTime(2026, 12, 3, 18)),
      ev('boston', CategoryIds.civic, DateTime(2026, 12, 3, 18), lat: 42.36, lng: -71.06),
    ];
    expect(NearbyStats.from(events, now: now).inCategory(CategoryIds.civic), 2);
  });

  test('a date-only event today still counts', () {
    final s = NearbyStats.from([ev('today', CategoryIds.civic, DateTime(2026, 12, 2))], now: now);
    expect(s.thisWeek, 1);
  });
}
