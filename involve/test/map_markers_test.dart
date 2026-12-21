import 'package:flutter_test/flutter_test.dart';
import 'package:involve/utils/map_markers.dart';

void main() {
  test('RSVP markers use the going color ahead of interest matches', () {
    expect(
      markerKindForState(going: true, forYou: true),
      MarkerKind.going,
    );
  });
}
