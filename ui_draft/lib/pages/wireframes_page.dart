import 'package:flutter/material.dart';
import '../models/category.dart';

// Low-fidelity wireframe sketches for every screen in the app.
// Each screen is drawn on a 220-wide canvas. Most are 440 tall; long
// scrolling pages (Welcome, Add, Profile) use a taller frame to show
// everything below the fold.

const double _frameW = 220;
const double _frameH = 440;
const double _navH = 50;

// Warm neutrals and accents matching AppColors in app_theme.dart.
const _stroke = Color(0xFFB8B3A8);
const _strokeLight = Color(0xFFDDD9D0);
const _fill = Color(0xFFEAE6DE);
const _fillDark = Color(0xFFD6D1C7);
const _fillMid = Color(0xFFF2EEE6);
const _ground = Color(0xFFF5F1EA);
const _canvas = Color(0xFFFDFAF4);
const _text = Color(0xFF4A4A46);
const _textLight = Color(0xFF8A8A84);
const _accent = Color(0xFF1B4D3E); // forest
const _accentLight = Color(0xFFE8F0ED);
const _amber = Color(0xFFC9631A);
const _purple = Color(0xFF5B3A8C);
const _blue = Color(0xFF1A5C8C);
const _userDot = Color(0xFF757575);
const _alert = Color(0xFFD93025);

EngagementCategory _cat(String id) => categoryById(id);

// ─── Drawing helpers ────────────────────────────────────────────────────────

class _Wire {
  final Canvas c;
  final double h; // frame height
  _Wire(this.c, this.h);

  void rect(double x, double y, double w, double h,
      {Color fill = _fill, double rx = 3, Color? stroke, double sw = 0.8}) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(rx));
    c.drawRRect(r, Paint()..color = fill);
    if (stroke != null) {
      c.drawRRect(r, Paint()..color = stroke..style = PaintingStyle.stroke..strokeWidth = sw);
    }
  }

  void box(double x, double y, double w, double h, {Color fill = _fill, double rx = 3}) =>
      rect(x, y, w, h, fill: fill, rx: rx, stroke: _stroke);

  /// White card with a light border, the app's standard container.
  void card(double x, double y, double w, double h, {double rx = 8}) =>
      rect(x, y, w, h, fill: _canvas, rx: rx, stroke: _strokeLight);

  void line(double x1, double y1, double x2, double y2, {Color color = _stroke, double sw = 0.7}) =>
      c.drawLine(Offset(x1, y1), Offset(x2, y2), Paint()..color = color..strokeWidth = sw);

  void bar(double x, double y, double w, {double h = 5, Color fill = _fillDark}) =>
      rect(x, y, w, h, fill: fill, rx: 2);

  void circle(double cx, double cy, double r, {Color fill = _fill, Color? stroke, double sw = 0.8}) {
    c.drawCircle(Offset(cx, cy), r, Paint()..color = fill);
    if (stroke != null) {
      c.drawCircle(Offset(cx, cy), r, Paint()..color = stroke..style = PaintingStyle.stroke..strokeWidth = sw);
    }
  }

  /// [y] is the text baseline, matching SVG `<text>` behavior.
  void text(String t, double x, double y,
      {double size = 7,
      Color color = _text,
      FontWeight weight = FontWeight.normal,
      TextAlign align = TextAlign.center,
      double spacing = 0,
      bool italic = false}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              fontSize: size,
              color: color,
              fontWeight: weight,
              letterSpacing: spacing,
              fontStyle: italic ? FontStyle.italic : FontStyle.normal)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = align == TextAlign.center ? x - tp.width / 2 : (align == TextAlign.end ? x - tp.width : x);
    tp.paint(c, Offset(dx, y - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
  }

  /// Small uppercase section label (e.g. "MY INTERESTS").
  void label(String t, double x, double y, {Color color = _textLight}) =>
      text(t, x, y, size: 5.5, color: color, align: TextAlign.start, weight: FontWeight.w600, spacing: 0.8);

  /// Text link in the accent color.
  void link(String t, double x, double y, {TextAlign align = TextAlign.end, double size = 6.5}) =>
      text(t, x, y, size: size, color: _accent, weight: FontWeight.w600, align: align);

  /// Filled button with centered label.
  void button(String t, double x, double y, double w, double h, {Color fill = _accent, double size = 7.5}) {
    rect(x, y, w, h, fill: fill, rx: 7);
    text(t, x + w / 2, y + h / 2 + size * 0.35, size: size, color: Colors.white, weight: FontWeight.w600);
  }

  /// Outlined button with centered label.
  void outlineButton(String t, double x, double y, double w, double h, {Color color = _accent, double size = 6.5}) {
    rect(x, y, w, h, fill: _canvas, rx: 7, stroke: color);
    text(t, x + w / 2, y + h / 2 + size * 0.35, size: size, color: color, weight: FontWeight.w600);
  }

  /// Text input with placeholder.
  void input(String hint, double x, double y, double w, {double h = 20}) {
    rect(x, y, w, h, fill: _canvas, rx: 6, stroke: _strokeLight);
    text(hint, x + 8, y + h / 2 + 2.3, size: 6, color: _textLight, align: TextAlign.start);
  }

  /// Rounded category pill (badge or chip).
  void pill(EngagementCategory cat, double x, double y, {double size = 5.5}) {
    final w = 12 + cat.shortLabel.length * size * 0.55;
    rect(x, y, w, size + 6, fill: cat.lightColor, rx: (size + 6) / 2);
    text(cat.shortLabel, x + w / 2, y + size + 2, size: size, color: cat.color, weight: FontWeight.w600);
  }

  /// Bookmark glyph.
  void bookmark(double x, double y, {bool filled = false}) {
    final p = Path()
      ..moveTo(x, y)
      ..lineTo(x + 8, y)
      ..lineTo(x + 8, y + 10)
      ..lineTo(x + 4, y + 7)
      ..lineTo(x, y + 10)
      ..close();
    c.drawPath(p, Paint()..color = filled ? _accent : _canvas);
    c.drawPath(p, Paint()..color = filled ? _accent : _stroke..style = PaintingStyle.stroke..strokeWidth = 0.8);
  }

  /// Amber eyebrow + serif title, the header every tab page uses.
  void header(String title, {required String eyebrow, String? italicTail, double y = 20, double height = 50}) {
    rect(0, y, _frameW, height, fill: _canvas, rx: 0);
    line(0, y + height, _frameW, y + height, color: _strokeLight, sw: 0.8);
    text(eyebrow.toUpperCase(), 16, y + 18, size: 5.5, color: _amber, align: TextAlign.start, spacing: 1, weight: FontWeight.w600);
    _serifTitle(title, italicTail, 16, y + 36, size: 12);
  }

  void _serifTitle(String title, String? italicTail, double x, double y, {double size = 12}) {
    final tp = TextPainter(
      text: TextSpan(
        style: TextStyle(fontSize: size, color: const Color(0xFF1A1A18), fontWeight: FontWeight.w300, fontFamily: 'serif'),
        children: [
          TextSpan(text: title),
          if (italicTail != null)
            TextSpan(text: italicTail, style: const TextStyle(fontStyle: FontStyle.italic, fontWeight: FontWeight.w400)),
        ],
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(x, y - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
  }

  void backLink(double y) {
    text('‹ Back', 16, y, size: 7, color: _text, align: TextAlign.start, weight: FontWeight.w500);
  }

  /// Bottom tab bar. [active] is the tab index; the You tab can show the
  /// red unseen-updates dot.
  void bottomNav(int active, {bool updatesDot = false}) {
    const tabs = ['Feed', 'Explore', 'Add', 'Saved', 'You'];
    final y = h - _navH;
    final tw = _frameW / tabs.length;
    rect(0, y, _frameW, _navH, fill: _canvas, rx: 0);
    line(0, y, _frameW, y, color: _strokeLight, sw: 1);
    for (var i = 0; i < tabs.length; i++) {
      final on = i == active;
      final cx = i * tw + tw / 2;
      if (i == 2) {
        circle(cx, y + 13, 7, fill: on ? _accent : _canvas, stroke: on ? _accent : _textLight);
        text('+', cx, y + 16, size: 9, color: on ? Colors.white : _textLight, weight: FontWeight.w600);
      } else {
        rect(cx - 7, y + 6, 14, 14, fill: on ? _accent : _fillMid, rx: 3);
      }
      if (i == 4 && updatesDot) circle(cx + 7, y + 7, 3, fill: _alert, stroke: _canvas, sw: 1);
      text(tabs[i], cx, y + 30, size: 5.5, color: on ? _accent : _textLight, weight: on ? FontWeight.w600 : FontWeight.normal);
      if (on) rect(cx - 6, y + 34, 12, 2, fill: _accent, rx: 1);
    }
  }

  /// Feed-style event card. Returns nothing; draws at [y] with height 92.
  void eventCard(double y, EngagementCategory cat,
      {String action = "I'm going", bool going = false, bool saved = false, String count = '12 going'}) {
    card(16, y, 188, 92, rx: 10);
    pill(cat, 24, y + 8);
    if (going) {
      rect(24 + 14 + cat.shortLabel.length * 3.0 + 4, y + 8, 30, 11.5, fill: _blue.withValues(alpha: 0.12), rx: 6);
      text('✓ Going', 24 + 14 + cat.shortLabel.length * 3.0 + 19, y + 16, size: 5, color: _blue, weight: FontWeight.w600);
    }
    text(count, 178, y + 16, size: 5.5, color: _textLight, align: TextAlign.end);
    bookmark(186, y + 8, filled: saved);
    bar(24, y + 27, 130, h: 7);
    bar(24, y + 38, 70, h: 4, fill: _strokeLight);
    bar(24, y + 47, 156, h: 4, fill: _strokeLight);
    bar(24, y + 54, 120, h: 4, fill: _strokeLight);
    text('📅', 24, y + 79, size: 5.5, align: TextAlign.start);
    bar(33, y + 74.5, 46, h: 4, fill: _strokeLight);
    text('📍', 86, y + 79, size: 5.5, align: TextAlign.start);
    bar(95, y + 74.5, 30, h: 4, fill: _strokeLight);
    button(action, 148, y + 68, 48, 16, fill: cat.color, size: 5.5);
  }

  /// Fake street map with markers for Explore and the Welcome preview.
  void map(double x, double y, double w, double hgt, {double rx = 0}) {
    rect(x, y, w, hgt, fill: const Color(0xFFE9EEE4), rx: rx);
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, hgt), Radius.circular(rx)));
    // a park and some water
    rect(x + w * 0.55, y + hgt * 0.15, w * 0.25, hgt * 0.22, fill: const Color(0xFFD3E4C8), rx: 4);
    rect(x - 4, y + hgt * 0.78, w * 0.5, hgt * 0.4, fill: const Color(0xFFCFE0EC), rx: 10);
    // streets
    for (var i = 1; i < 6; i++) {
      line(x, y + hgt * i / 6, x + w, y + hgt * i / 6 + 8, color: Colors.white, sw: 2);
    }
    for (var i = 1; i < 5; i++) {
      line(x + w * i / 5, y, x + w * i / 5 - 10, y + hgt, color: Colors.white, sw: 2);
    }
    line(x, y + hgt * 0.1, x + w, y + hgt * 0.9, color: const Color(0xFFF4E3B5), sw: 3);
    c.restore();
  }

  void marker(double cx, double cy, Color color, {double r = 4.5}) =>
      circle(cx, cy, r, fill: color, stroke: Colors.white, sw: 1.5);
}

class _ScreenPainter extends CustomPainter {
  final void Function(_Wire w) draw;
  const _ScreenPainter(this.draw);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _ground);
    draw(_Wire(canvas, size.height));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── Screens ────────────────────────────────────────────────────────────────

// Guest view of /welcome. Signed-in users see "Welcome back, Name." and no
// account card; with interests set, the button reads "See what's happening →".
void _welcome(_Wire w) {
  w.circle(25, 37, 8, fill: _accent);
  w.text('●', 25, 40, size: 6, color: Colors.white);
  w.text('InVolve', 37, 40, size: 8, color: const Color(0xFF1A1A18), weight: FontWeight.w600, align: TextAlign.start);

  w.text('GOOD MORNING', 16, 64, size: 5.5, color: _amber, align: TextAlign.start, spacing: 1.2, weight: FontWeight.w600);
  w._serifTitle('Welcome to', null, 16, 82, size: 16);
  w._serifTitle('', 'InVolve.', 16, 101, size: 16);
  w.bar(16, 110, 180, h: 4, fill: _strokeLight);
  w.bar(16, 117, 130, h: 4, fill: _strokeLight);

  // Account invitation (guests only)
  w.card(16, 130, 188, 62);
  w.label('HAVE AN ACCOUNT?', 24, 143);
  w.bar(24, 149, 156, h: 4, fill: _strokeLight);
  w.bar(24, 156, 110, h: 4, fill: _strokeLight);
  w.outlineButton('Sign in or create account', 24, 166, 172, 18);

  // Live map preview → Explore
  w.map(16, 202, 188, 96, rx: 8);
  w.rect(16, 202, 188, 96, fill: Colors.transparent, rx: 8, stroke: _strokeLight);
  w.marker(60, 230, _accent);
  w.marker(120, 245, _purple);
  w.marker(150, 222, _accent);
  w.marker(95, 268, _blue);
  w.marker(104, 248, _userDot, r: 4);
  w.rect(24, 278, 118, 13, fill: _canvas, rx: 6.5, stroke: _strokeLight);
  w.text('Brooklyn · tap to explore the map →', 83, 287, size: 5, color: _text);

  // Location card
  w.card(16, 308, 188, 80);
  w.label('YOUR NEIGHBORHOOD', 24, 321);
  w.outlineButton('◎  Use my current location', 24, 328, 172, 18);
  w.input('Enter city, ZIP, or neighborhood…', 24, 354, 132);
  w.button('Set', 160, 354, 36, 20, size: 6.5);

  // Nearby stats
  w.label("WHAT'S HAPPENING NEARBY", 16, 402);
  final tiles = [('8', 'Events\nthis week', const Color(0xFF1A1A18)), ('3', 'Volunteer\nevents', _amber), ('2', 'Civic\nevents', _accent)];
  for (var i = 0; i < 3; i++) {
    final x = 16.0 + i * 64;
    w.card(x, 408, 60, 44, rx: 7);
    w.text(tiles[i].$1, x + 30, 428, size: 13, color: tiles[i].$3, weight: FontWeight.w600);
    final lines = tiles[i].$2.split('\n');
    w.text(lines[0], x + 30, 438, size: 5, color: _textLight);
    w.text(lines[1], x + 30, 445, size: 5, color: _textLight);
  }
  w.text('Next 7 days · Within 5 mi of you · pick interests to choose these', 16, 462, size: 4.8, color: _textLight, align: TextAlign.start);

  w.button('Continue as guest →', 16, 474, 188, 28, size: 8);
  w.text('Skip for now', 110, 518, size: 7, color: _text);
  w.text('You can sign in any time from the You tab.', 110, 534, size: 5.5, color: _textLight);
}

void _signIn(_Wire w) {
  w.backLink(38);
  w.text('WELCOME BACK', 16, 66, size: 5.5, color: _amber, align: TextAlign.start, spacing: 1.2, weight: FontWeight.w600);
  w._serifTitle('Sign in', null, 16, 86, size: 16);
  w.bar(16, 96, 170, h: 4, fill: _strokeLight);
  w.bar(16, 103, 100, h: 4, fill: _strokeLight);
  w.input('Email', 16, 120, 188, h: 26);
  w.input('Password', 16, 154, 188, h: 26);
  w.link('Forgot password?', 204, 194, size: 6);
  w.button('Sign in', 16, 206, 188, 28, size: 8);
  w.link('New here? Create an account', 110, 256, align: TextAlign.center);
  w.text('Create mode adds a First name field', 110, 300, size: 5.5, color: _textLight, italic: true);
  w.text('and the title becomes "Join InVolve".', 110, 309, size: 5.5, color: _textLight, italic: true);
}

void _stepAppBar(_Wire w, int step) {
  w.rect(0, 20, _frameW, 30, fill: _canvas, rx: 0);
  w.line(0, 50, _frameW, 50, color: _strokeLight);
  w.text('‹', 16, 40, size: 11, color: _text, align: TextAlign.start);
  w.rect(70, 32, step == 1 ? 14 : 5, 5, fill: _accent, rx: 2.5);
  w.rect(step == 1 ? 87 : 78, 32, step == 2 ? 14 : 5, 5, fill: step == 2 ? _accent : _fillDark, rx: 2.5);
  w.text('Step $step of 2', 106, 37.5, size: 6, color: _textLight, align: TextAlign.start);
}

void _bottomCta(_Wire w, String label, {bool back = false}) {
  w.rect(0, 396, _frameW, 44, fill: _canvas, rx: 0);
  w.line(0, 396, _frameW, 396, color: _strokeLight);
  if (back) w.text('← Back', 74, 421, size: 6.5, color: _text, align: TextAlign.end);
  w.button(label, 84, 406, 120, 24, size: 6.5);
}

void _interestsStep1(_Wire w) {
  _stepAppBar(w, 1);
  w.text('GETTING INVOLVED STARTS HERE', 16, 66, size: 5.5, color: _amber, align: TextAlign.start, spacing: 1, weight: FontWeight.w600);
  w._serifTitle('What kind of work', null, 16, 84, size: 14);
  w._serifTitle('', 'calls to you?', 16, 101, size: 14);
  w.bar(16, 109, 172, h: 4, fill: _strokeLight);
  w.bar(16, 116, 120, h: 4, fill: _strokeLight);
  for (var i = 0; i < 3; i++) {
    final cat = allCategories[i];
    final y = 128.0 + i * 92;
    final on = i < 2; // sample: first two selected
    w.rect(16, y, 188, 84, fill: on ? cat.lightColor : _canvas, rx: 9, stroke: on ? cat.color : _strokeLight, sw: on ? 1.3 : 0.8);
    w.rect(24, y + 8, 18, 18, fill: cat.color.withValues(alpha: 0.15), rx: 5);
    if (on) {
      w.circle(192, y + 17, 6, fill: cat.color);
      w.text('✓', 192, y + 19.5, size: 6.5, color: Colors.white);
    } else {
      w.circle(192, y + 17, 6, fill: _canvas, stroke: _stroke);
    }
    w.text(cat.label, 24, y + 38, size: 7, color: on ? cat.color : const Color(0xFF1A1A18), weight: FontWeight.w600, align: TextAlign.start);
    w.text(cat.tagline, 24, y + 47, size: 5.5, color: _textLight, align: TextAlign.start);
    w.bar(24, y + 52, 160, h: 3, fill: _strokeLight);
    w.bar(24, y + 58, 120, h: 3, fill: _strokeLight);
    for (var j = 0; j < 3; j++) {
      w.rect(24 + j * 46.0, y + 66, 42, 10, fill: on ? cat.color.withValues(alpha: 0.1) : _fillMid, rx: 5);
    }
  }
  _bottomCta(w, 'Continue with 2 interests →');
}

void _interestsStep2(_Wire w) {
  _stepAppBar(w, 2);
  w.text('ONE MORE THING', 16, 66, size: 5.5, color: _amber, align: TextAlign.start, spacing: 1, weight: FontWeight.w600);
  w._serifTitle('How often can you', null, 16, 84, size: 14);
  w._serifTitle('', 'show up?', 16, 101, size: 14);
  w.bar(16, 109, 160, h: 4, fill: _strokeLight);
  const options = [
    ('Drop-in', 'One-time, when I can'),
    ('Occasional', 'A few times a month'),
    ('Regular', 'Weekly or ongoing'),
  ];
  for (var i = 0; i < options.length; i++) {
    final y = 124.0 + i * 50;
    final on = i == 1; // sample selection
    w.rect(16, y, 188, 42, fill: on ? _accentLight : _canvas, rx: 9, stroke: on ? _accent : _strokeLight, sw: on ? 1.3 : 0.8);
    w.text(options[i].$1, 28, y + 18, size: 8, color: on ? _accent : const Color(0xFF1A1A18), weight: FontWeight.w600, align: TextAlign.start);
    w.text(options[i].$2, 28, y + 30, size: 6, color: _textLight, align: TextAlign.start);
    w.circle(190, y + 21, 6, fill: on ? _accent : _canvas, stroke: on ? _accent : _stroke);
    if (on) w.text('✓', 190, y + 23.5, size: 6.5, color: Colors.white);
  }
  w.card(16, 284, 188, 50);
  w.label('YOUR SELECTED INTERESTS', 24, 298);
  w.pill(allCategories[0], 24, 306, size: 6);
  w.pill(allCategories[1], 70, 306, size: 6);
  _bottomCta(w, 'Find events near me →', back: true);
}

void _feed(_Wire w) {
  w.header("What's happening ", eyebrow: 'Brooklyn, NY', italicTail: 'near you');
  // Pinned chips row + search button
  w.rect(0, 70, _frameW, 26, fill: _canvas, rx: 0);
  w.line(0, 96, _frameW, 96, color: _strokeLight);
  const chips = [('For you', 34.0), ('All', 20.0), ('Civic', 26.0), ('Volunteer', 40.0), ('Stew…', 30.0)];
  var cx = 16.0;
  for (var i = 0; i < chips.length; i++) {
    final on = i == 0;
    final fade = i == chips.length - 1;
    w.rect(cx, 76, chips[i].$2, 14,
        fill: on ? _accent : _ground.withValues(alpha: fade ? 0.4 : 1),
        rx: 7,
        stroke: on ? null : _strokeLight.withValues(alpha: fade ? 0.3 : 1),
        sw: 0.7);
    w.text(chips[i].$1, cx + chips[i].$2 / 2, 85.5, size: 5.5, color: on ? Colors.white : _text.withValues(alpha: fade ? 0.3 : 1));
    cx += chips[i].$2 + 5;
  }
  w.rect(184, 74, 20, 18, fill: _ground, rx: 6, stroke: _strokeLight);
  w.text('⌕', 194, 87, size: 9, color: _text);

  w.eventCard(104, _cat(CategoryIds.directService), going: true, saved: true);
  w.eventCard(204, _cat(CategoryIds.civic), action: 'I plan to attend', count: '4 going');
  w.eventCard(304, _cat(CategoryIds.neighborhood));
  w.bottomNav(0);
}

void _eventDetails(_Wire w) {
  final cat = _cat(CategoryIds.neighborhood);
  w.rect(0, 20, _frameW, 104, fill: _canvas, rx: 0);
  w.line(0, 124, _frameW, 124, color: _strokeLight);
  w.backLink(36);
  w.pill(cat, 16, 50, size: 6);
  w.text('14 going · 6 spots left', 204, 58.5, size: 5.5, color: _textLight, align: TextAlign.end);
  w._serifTitle('Prospect Park', null, 16, 84, size: 15);
  w._serifTitle('cleanup day', null, 16, 102, size: 15);
  w.bar(16, 110, 80, h: 4, fill: _strokeLight);

  for (var i = 0; i < 2; i++) {
    final x = 16.0 + i * 96;
    w.card(x, 134, 92, 44);
    w.label(i == 0 ? 'WHEN' : 'WHERE', x + 8, 147);
    w.bar(x + 8, 153, 64, h: 6);
    w.bar(x + 8, 164, 40, h: 4, fill: _strokeLight);
  }
  w.card(16, 186, 188, 46);
  w.label('SUMMARY', 24, 199);
  for (var i = 0; i < 3; i++) {
    w.bar(24, 205.0 + i * 7, i == 2 ? 100 : 168, h: 4, fill: _strokeLight);
  }
  w.card(16, 240, 188, 64);
  w.text('What to expect', 24, 254, size: 7, weight: FontWeight.w600, align: TextAlign.start, color: const Color(0xFF1A1A18));
  for (var i = 0; i < 3; i++) {
    final y = 262.0 + i * 13;
    w.text(['9:00', '9:30', '11:00'][i], 24, y + 6, size: 5.5, color: cat.color, weight: FontWeight.w600, align: TextAlign.start);
    w.bar(48, y + 1, 90, h: 4);
    w.bar(48, y + 7, 60, h: 3, fill: _strokeLight);
  }
  w.bar(18, 312, 180, h: 3, fill: _strokeLight);
  w.bar(18, 318, 120, h: 3, fill: _strokeLight);
  w.button("I'm going", 16, 328, 188, 24, fill: cat.color, size: 7.5);
  w.outlineButton('View official page  ↗', 16, 358, 188, 22, color: _text);
  w.bottomNav(0);
}

void _explore(_Wire w, {bool selected = false}) {
  w.header('Explore the ', eyebrow: 'Brooklyn, NY', italicTail: 'map');
  w.map(0, 71, _frameW, _contentBottom(w) - 71);
  const markers = [
    (50.0, 140.0, _accent), (120.0, 160.0, _purple), (160.0, 120.0, _accent),
    (78.0, 230.0, _purple), (150.0, 260.0, _blue), (40.0, 300.0, _purple), (180.0, 200.0, _accent),
  ];
  for (final m in markers) {
    w.marker(m.$1, m.$2, m.$3);
  }
  w.marker(110, 205, _userDot, r: 4.5);
  if (selected) w.circle(120, 160, 8, fill: Colors.transparent, stroke: _accent, sw: 1.2);

  // Floating count chip
  w.rect(58, 82, 104, 16, fill: _canvas, rx: 8, stroke: _strokeLight);
  w.circle(68, 90, 2.5, fill: _amber);
  w.text('12 events near you', 74, 92.5, size: 6, color: _text, align: TextAlign.start, weight: FontWeight.w500);

  if (!selected) {
    w.card(16, 324, 52, 56, rx: 6);
    const items = [('You', _userDot), ('Going', _blue), ('For you', _accent), ('Nearby', _purple)];
    for (var i = 0; i < items.length; i++) {
      final y = 336.0 + i * 12;
      w.marker(25, y - 2, items[i].$2, r: 3);
      w.text(items[i].$1, 32, y, size: 5.5, align: TextAlign.start);
    }
  } else {
    w.rect(16, 300, 188, 80, fill: _canvas, rx: 9, stroke: _strokeLight);
    w._serifTitle('Tenant rights workshop', null, 26, 318, size: 9);
    w.text('Sat, Dec 12 · 2:00 PM', 26, 330, size: 6, color: _amber, weight: FontWeight.w500, align: TextAlign.start);
    w.bar(26, 335, 110, h: 4, fill: _strokeLight);
    w.button('View details', 26, 348, 64, 20, size: 6.5);
    w.text('✕', 194, 314, size: 7, color: _textLight);
  }
  w.bottomNav(1);
}

double _contentBottom(_Wire w) => w.h - _navH;

void _exploreSelected(_Wire w) => _explore(w, selected: true);

// Signed-in view of /create. Guests see a "Sign in to add events" card instead.
void _addEvent(_Wire w) {
  w.header('Add an ', eyebrow: 'Share with your community', italicTail: 'event');
  var y = 82.0;

  // Hosted / found toggle
  w.rect(16, y, 188, 22, fill: _canvas, rx: 8, stroke: _strokeLight);
  w.rect(18, y + 2, 91, 18, fill: _accent, rx: 6);
  w.text("I'm organizing it", 63.5, y + 13.5, size: 6.5, color: Colors.white, weight: FontWeight.w600);
  w.text('I found it', 156.5, y + 13.5, size: 6.5, color: _text);
  w.text("You're hosting or running this event.", 16, y + 32, size: 5.5, color: _textLight, align: TextAlign.start);
  y += 42;

  void field(String label, String hint, {String? note, double h = 20}) {
    w.text(label, 16, y, size: 6.5, weight: FontWeight.w600, align: TextAlign.start, color: const Color(0xFF1A1A18));
    if (note != null) w.text(note, 18 + label.length * 3.6, y, size: 5.5, color: _textLight, align: TextAlign.start);
    w.input(hint, 16, y + 5, 188, h: h);
    y += h + 18;
  }

  field('Event name', 'e.g. Neighborhood cleanup');

  w.text('Category', 16, y, size: 6.5, weight: FontWeight.w600, align: TextAlign.start, color: const Color(0xFF1A1A18));
  var cx = 16.0;
  var cy = y + 6;
  for (var i = 0; i < allCategories.length; i++) {
    final cat = allCategories[i];
    final cw = 14 + cat.shortLabel.length * 3.3;
    if (cx + cw > 204) {
      cx = 16;
      cy += 16;
    }
    final on = i == 2;
    w.rect(cx, cy, cw, 12, fill: on ? cat.color : _canvas, rx: 6, stroke: on ? null : _strokeLight);
    w.text(cat.shortLabel, cx + cw / 2, cy + 8.5, size: 5.5, color: on ? Colors.white : _text, weight: FontWeight.w500);
    cx += cw + 5;
  }
  y = cy + 28;

  w.text('When', 16, y, size: 6.5, weight: FontWeight.w600, align: TextAlign.start, color: const Color(0xFF1A1A18));
  w.input('📅  Pick a date', 16, y + 5, 112);
  w.input('🕑  Add time', 132, y + 5, 72);
  y += 38;

  field('Where', 'Address or place name', note: 'optional');
  field('Your group or organization', 'e.g. Park Alliance', note: 'optional');
  field('Details', 'What should people know?', note: 'optional', h: 40);
  field('Link', 'https://…', note: 'optional');

  // RSVP settings
  w.text('RSVPs', 16, y, size: 6.5, weight: FontWeight.w600, align: TextAlign.start, color: const Color(0xFF1A1A18));
  w.text('optional', 42, y, size: 5.5, color: _textLight, align: TextAlign.start);
  w.card(16, y + 5, 188, 62);
  w.text('Collect RSVPs in InVolve', 24, y + 18, size: 6.5, weight: FontWeight.w600, align: TextAlign.start);
  w.bar(24, y + 23, 120, h: 3, fill: _strokeLight);
  w.rect(178, y + 12, 18, 10, fill: _accent, rx: 5);
  w.circle(191, y + 17, 3.5, fill: Colors.white);
  w.input('Spots available (blank = no limit)', 24, y + 32, 172, h: 14);
  w.text('+ Add a question', 24, y + 60, size: 5.5, color: _accent, weight: FontWeight.w600, align: TextAlign.start);
  y += 78;

  w.button('Submit for review', 16, y, 188, 26, size: 7.5);
  y += 34;
  w.bar(16, y, 186, h: 3, fill: _strokeLight);
  w.bar(16, y + 6, 140, h: 3, fill: _strokeLight);
  y += 18;

  // Your submissions
  w.card(16, y, 188, 74);
  w.label('YOUR SUBMISSIONS', 24, y + 13);
  final rows = [('Under review', _accentLight, _accent, false), ('Approved', _accent, Colors.white, true)];
  for (var i = 0; i < rows.length; i++) {
    final ry = y + 22 + i * 26.0;
    w.bar(24, ry, 96, h: 5);
    w.bar(24, ry + 8, 60, h: 3, fill: _strokeLight);
    if (rows[i].$4) w.text('View attendees →', 24, ry + 20, size: 5, color: _accent, weight: FontWeight.w600, align: TextAlign.start);
    w.rect(148, ry - 1, 48, 11, fill: rows[i].$2, rx: 5.5);
    w.text(rows[i].$1, 172, ry + 6.5, size: 5, color: rows[i].$3, weight: FontWeight.w600);
  }
  w.bottomNav(2);
}

void _saved(_Wire w) {
  w.header('Saved ', eyebrow: 'Your list', italicTail: 'events');
  final cats = [_cat(CategoryIds.directService), _cat(CategoryIds.civic), _cat(CategoryIds.neighborhood)];
  for (var i = 0; i < cats.length; i++) {
    final y = 82.0 + i * 76;
    w.card(16, y, 188, 68, rx: 10);
    w.pill(cats[i], 24, y + 8);
    w.bookmark(186, y + 8, filled: true);
    w.bar(24, y + 27, 130, h: 7);
    w.bar(24, y + 38, 70, h: 4, fill: _strokeLight);
    w.text('📅', 24, y + 57, size: 5.5, align: TextAlign.start);
    w.bar(33, y + 52.5, 46, h: 4, fill: _strokeLight);
    w.text('📍', 86, y + 57, size: 5.5, align: TextAlign.start);
    w.bar(95, y + 52.5, 30, h: 4, fill: _strokeLight);
  }
  w.text('Empty state: "Nothing saved yet"', 110, 330, size: 5.5, color: _textLight, italic: true);
  w.text('+ bookmark icon and hint', 110, 339, size: 5.5, color: _textLight, italic: true);
  w.bottomNav(3);
}

// Signed-in view of /profile. Guests see Saved + Interests stats only and an
// "Account · Sign in or create account" card.
void _profile(_Wire w) {
  w.rect(0, 20, _frameW, 50, fill: _canvas, rx: 0);
  w.line(0, 70, _frameW, 70, color: _strokeLight);
  w.circle(36, 45, 15, fill: _accent);
  w.text('J', 36, 49.5, size: 12, color: Colors.white, weight: FontWeight.w600);
  w.text('Jordan', 58, 43, size: 9, weight: FontWeight.w600, align: TextAlign.start, color: const Color(0xFF1A1A18));
  w.text('Member since Mar 2026 · Brooklyn, NY', 58, 53, size: 5.5, color: _textLight, align: TextAlign.start);

  var y = 80.0;
  // Updates
  w.card(16, y, 188, 56);
  w.label('UPDATES', 24, y + 13);
  w.link('Mark all read', 196, y + 13, size: 5.5);
  for (var i = 0; i < 2; i++) {
    final ry = y + 22 + i * 16.0;
    w.circle(27, ry + 4, 2.5, fill: _alert);
    w.bar(34, ry, 100, h: 4);
    w.bar(34, ry + 6, 130, h: 3, fill: _strokeLight);
    w.text('›', 196, ry + 7, size: 8, color: _textLight, align: TextAlign.end);
  }
  y += 64;

  // Stats
  const stats = [('4', 'Saved\nevents'), ('2', 'Events\ngoing'), ('3', 'Events\nsubmitted'), ('1', 'Events\napproved')];
  for (var i = 0; i < stats.length; i++) {
    final x = 16.0 + i * 48;
    w.card(x, y, 44, 40, rx: 7);
    w.text(stats[i].$1, x + 22, y + 18, size: 12, color: _accent, weight: FontWeight.w600);
    final lines = stats[i].$2.split('\n');
    w.text(lines[0], x + 22, y + 28, size: 4.8, color: _textLight);
    w.text(lines[1], x + 22, y + 34, size: 4.8, color: _textLight);
  }
  w.text('↑ tap "going" for Your plans', 64, y + 48, size: 4.8, color: _textLight, italic: true);
  y += 56;

  // Account
  w.card(16, y, 188, 46);
  w.label('SIGNED IN AS', 24, y + 13);
  w.link('Edit name', 196, y + 13, size: 5.5);
  w.bar(24, y + 19, 110, h: 6);
  w.link('Your submissions', 24, y + 38, align: TextAlign.start, size: 5.5);
  y += 54;

  // Hosting
  w.card(16, y, 188, 42);
  w.label("EVENTS YOU'RE HOSTING", 24, y + 13);
  w.bar(24, y + 21, 100, h: 5);
  w.bar(24, y + 29, 50, h: 3, fill: _strokeLight);
  w.text('5 going ›', 196, y + 26, size: 5.5, color: _accent, weight: FontWeight.w600, align: TextAlign.end);
  y += 50;

  // Reminders
  w.card(16, y, 188, 34);
  w.text('Event reminders', 24, y + 14, size: 6.5, weight: FontWeight.w600, align: TextAlign.start);
  w.bar(24, y + 20, 130, h: 3, fill: _strokeLight);
  w.rect(178, y + 11, 18, 10, fill: _accent, rx: 5);
  w.circle(191, y + 16, 3.5, fill: Colors.white);
  y += 42;

  // Interests
  w.card(16, y, 188, 42);
  w.label('MY INTERESTS', 24, y + 13);
  w.link('Edit', 196, y + 13, size: 5.5);
  w.pill(allCategories[0], 24, y + 20, size: 5.5);
  w.pill(allCategories[1], 64, y + 20, size: 5.5);
  y += 50;

  // Location
  w.card(16, y, 188, 34);
  w.label('LOCATION', 24, y + 13);
  w.text('Brooklyn, NY', 24, y + 25, size: 7, weight: FontWeight.w600, align: TextAlign.start);
  w.link('Change', 196, y + 20, size: 5.5);
  y += 42;

  w.outlineButton('Sign out', 16, y, 188, 22, color: _textLight);
  w.text('Delete account', 110, y + 36, size: 6, color: const Color(0xFFB3261E));
  w.bottomNav(4, updatesDot: true);
}

void _plans(_Wire w) {
  w.rect(0, 20, _frameW, 46, fill: _canvas, rx: 0);
  w.line(0, 66, _frameW, 66, color: _strokeLight);
  w.text('‹', 14, 48, size: 12, color: _text, align: TextAlign.start);
  w.text('YOUR RSVPS', 30, 38, size: 5.5, color: _amber, align: TextAlign.start, spacing: 1, weight: FontWeight.w600);
  w._serifTitle('Your ', 'plans', 30, 56, size: 12);

  void planCard(double y, EngagementCategory cat, {bool past = false}) {
    final a = past ? 0.55 : 1.0;
    w.rect(16, y, 188, 56, fill: _canvas, rx: 10, stroke: _strokeLight.withValues(alpha: a));
    w.pill(cat, 24, y + 8);
    w.bar(24, y + 25, 120, h: 6, fill: _fillDark.withValues(alpha: a));
    w.text('📅', 24, y + 46, size: 5.5, align: TextAlign.start);
    w.bar(33, y + 41.5, 60, h: 4, fill: _strokeLight.withValues(alpha: a));
    if (past) {
      w.text('›', 196, y + 32, size: 9, color: _textLight, align: TextAlign.end);
    } else {
      w.text('Cancel', 196, y + 31, size: 6, color: _text, weight: FontWeight.w600, align: TextAlign.end);
    }
  }

  w.label('UPCOMING', 16, 84);
  planCard(92, _cat(CategoryIds.directService));
  planCard(156, _cat(CategoryIds.civic));
  w.label('PAST', 16, 236);
  planCard(244, _cat(CategoryIds.neighborhood), past: true);
  w.bottomNav(4);
}

// ─── Page layout ────────────────────────────────────────────────────────────

class _Screen {
  final String label;
  final String route;
  final void Function(_Wire) draw;
  final double height;
  const _Screen(this.label, this.route, this.draw, {this.height = _frameH});
}

final _screens = <_Screen>[
  _Screen('Welcome · guest', '/welcome', _welcome, height: 550),
  _Screen('Sign in', '/signin', _signIn),
  _Screen('Interests · Step 1', '/interests', _interestsStep1),
  _Screen('Interests · Step 2', '/interests', _interestsStep2),
  _Screen('Feed', '/feed', _feed),
  _Screen('Event details', '/feed/event', _eventDetails),
  _Screen('Explore', '/explore', _explore),
  _Screen('Explore · pin tapped', '/explore', _exploreSelected),
  _Screen('Add event · signed in', '/create', _addEvent, height: 690),
  _Screen('Saved', '/saved', _saved),
  _Screen('Profile · signed in', '/profile', _profile, height: 560),
  _Screen('Your plans', '/profile/plans', _plans),
];

class WireframesPage extends StatelessWidget {
  const WireframesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(40, 56, 40, 24),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF1E293B)))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      const Text('App Wireframes',
                          style: TextStyle(color: Color(0xFFF1F5F9), fontSize: 22, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 16),
                      Text('${_screens.length} screens',
                          style: const TextStyle(color: Color(0xFF475569), fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text('Low-fidelity structural overview · not linked to live routes · tall frames scroll in the app',
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(48, 52, 48, 80),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 48,
                  runSpacing: 48,
                  children: [for (final s in _screens) _PhoneFrame(screen: s)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhoneFrame extends StatelessWidget {
  final _Screen screen;
  const _PhoneFrame({required this.screen});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: _frameW,
          height: screen.height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _ground,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF334155), width: 2),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 32, offset: const Offset(0, 8)),
            ],
          ),
          child: Stack(
            children: [
              CustomPaint(size: Size(_frameW, screen.height), painter: _ScreenPainter(screen.draw)),
              Positioned(
                top: 10,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 52,
                    height: 6,
                    decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(screen.label,
            style: const TextStyle(color: Color(0xFFF1F5F9), fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
        const SizedBox(height: 2),
        Text(screen.route,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 10, fontFamily: 'monospace')),
      ],
    );
  }
}
