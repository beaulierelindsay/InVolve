import 'package:flutter_test/flutter_test.dart';
import 'package:involve/models/events.dart';
import 'package:involve/models/rsvp.dart';

Event _event(String id, int count) => Event(
      id: id,
      categoryId: 'civic',
      title: 't',
      org: '',
      date: '',
      action: '',
      description: '',
      rsvpCount: count,
    );

void main() {
  test('count is hidden below the threshold', () {
    expect(rsvpCountLabel(_event('mobilize-1', 0)), isNull);
    expect(rsvpCountLabel(_event('mobilize-1', kRsvpCountMinToShow - 1)), isNull);
  });

  test('count shows at and above the threshold', () {
    expect(rsvpCountLabel(_event('mobilize-1', kRsvpCountMinToShow)), '$kRsvpCountMinToShow going');
    expect(rsvpCountLabel(_event('mobilize-1', 42)), '42 going');
  });

  test('public meetings use "plan to attend"', () {
    expect(rsvpCountLabel(_event('legistar-9', 12)), '12 plan to attend');
  });
}
