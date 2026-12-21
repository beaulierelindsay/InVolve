import '../models/events.dart';
import '../services/my_rsvps_store.dart';
import '../services/preferences_store.dart';
import '../services/saved_events_store.dart';

/// How an event's dot is colored on a map. Declared in drawing order: later
/// kinds are drawn on top.
enum MarkerKind { other, forYou, going }

const userDotColor = '#757575'; // gray
const otherEventColor = '#5B3A8C'; // purple: nearby, not for you
const forYouColor = '#1B4D3E'; // forest green: matches your interests
const goingColor = '#1A5C8C'; // blue: you signed up / saved

MarkerKind markerKindOf(Event e) {
  final prefs = PreferencesStore.instance.prefs;
  return markerKindForState(
    going: MyRsvpsStore.instance.isGoing(e) ||
        SavedEventsStore.instance.isSaved(e.id),
    forYou: prefs.hasInterests && prefs.categoryIds.contains(e.categoryId),
  );
}

MarkerKind markerKindForState({required bool going, required bool forYou}) {
  if (going) return MarkerKind.going;
  if (forYou) return MarkerKind.forYou;
  return MarkerKind.other;
}

String markerColor(MarkerKind k) => switch (k) {
      MarkerKind.going => goingColor,
      MarkerKind.forYou => forYouColor,
      MarkerKind.other => otherEventColor,
    };

/// [events] sorted so that drawing them in order stacks going on top.
List<Event> inDrawingOrder(List<Event> events) => [...events]
  ..sort((a, b) => markerKindOf(a).index.compareTo(markerKindOf(b).index));
