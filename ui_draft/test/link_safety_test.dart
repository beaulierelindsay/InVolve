import 'package:flutter_test/flutter_test.dart';
import 'package:involve/services/link_safety.dart';

void main() {
  test('trusted source domains pass, including subdomains', () {
    for (final url in [
      'https://nyc.legistar.com/MeetingDetail.aspx?LEGID=1',
      'https://www.mobilize.us/mobilize/event/1/',
      'https://www.nycgovparks.org/events/2026/12/05/zumba',
      'https://nycgovparks.org/events/x',
      'https://vote.nyc/page/register-vote',
      'https://findmypollsite.vote.nyc/',
      'https://voterlookup.elections.ny.gov/',
      'https://elections.ny.gov/',
    ]) {
      expect(LinkSafety.parse(url), isNotNull, reason: url);
    }
  });

  test('lookalikes, userinfo and non-https are rejected', () {
    for (final url in [
      'http://www.nycgovparks.org/events/x',
      'https://nycgovparks.org.evil.example/x',
      'https://evilnycgovparks.org/x',
      'https://www.nycgovparks.org@evil.example/x',
      'javascript:alert(1)',
    ]) {
      expect(LinkSafety.parse(url), isNull, reason: url);
    }
  });
}
