import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../services/auth_service.dart';
import '../services/preferences_store.dart';
import '../services/location_service.dart';
import '../models/category.dart';
import '../models/events.dart';
import '../services/event_service.dart';
import '../utils/coordinates.dart';
import '../utils/nearby_stats.dart';
import '../widgets/nearby_map_preview.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final _locationController = TextEditingController();
  String _confirmedLocation = PreferencesStore.instance.prefs.locationLabel;
  bool _locationSet = false;
  bool _locating = false;
  String? _locationError;

  // Live events for the "What's happening nearby" tiles. Null until the
  // first snapshot arrives (or if it fails), so the tiles show a dash
  // rather than a misleading 0.
  StreamSubscription<List<Event>>? _eventsSub;
  List<Event>? _events;

  @override
  void initState() {
    super.initState();
    _eventsSub = EventService().watchEvents().listen(
      (events) {
        if (mounted) setState(() => _events = events);
      },
      onError: (Object err) => debugPrint('WelcomePage: could not load events ($err)'),
    );
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h >= 17) return 'Good evening';
    if (h >= 12) return 'Good afternoon';
    return 'Good morning';
  }

  Future<void> _confirmLocation() async {
    final label = _locationController.text.trim();
    if (_locating || label.isEmpty) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      await LocationService.instance.setManualLocation(label);
      await PreferencesStore.instance.setLocation(label);
      if (!mounted) return;
      setState(() {
        _confirmedLocation = label;
        _locationSet = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locationError =
            'Could not find that location. Try a city or ZIP code.';
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      await LocationService.instance.getUserLocation();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _locationError =
            'Could not get your location. Enter a city or ZIP code below.';
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  void dispose() {
    _eventsSub?.cancel();
    _locationController.dispose();
    super.dispose();
  }

  /// First word of the display name, else the start of the email.
  String _firstName(User u) {
    final display = u.displayName?.trim();
    if (display != null && display.isNotEmpty) {
      return display.split(RegExp(r'\s+')).first;
    }
    final email = u.email ?? '';
    final local = email.contains('@') ? email.split('@').first : '';
    return local.isEmpty
        ? 'friend'
        : '${local[0].toUpperCase()}${local.substring(1)}';
  }

  /// "Welcome," for a brand-new account, "Welcome back," for returning ones.
  bool _isNewAccount(User u) {
    final created = u.metadata.creationTime;
    final last = u.metadata.lastSignInTime;
    return created != null &&
        last != null &&
        last.difference(created).inMinutes.abs() < 2;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.instance.changes,
      initialData: AuthService.instance.currentUser,
      builder: (context, snap) {
        final u = snap.data;
        // Anonymous sessions count as guests.
        return _buildPage(context, (u != null && !u.isAnonymous) ? u : null);
      },
    );
  }

  Widget _buildPage(BuildContext context, User? user) {
    final hasInterests = PreferencesStore.instance.prefs.hasInterests;
    final signedIn = user != null;

    final intro = !signedIn
        ? 'Find civic meetings, volunteer work and local events near you. No account needed to browse.'
        : hasInterests
            ? "Here's what's happening near you."
            : "Let's set your neighborhood so we can find what's happening near you.";

    final primaryLabel = signedIn
        ? (hasInterests ? "See what's happening →" : 'Set my interests →')
        : 'Continue as guest →';

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.forest,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.location_on,
                        color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'InVolve',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 36),

              // Greeting label
              Text(
                _greeting.toUpperCase(),
                style: GoogleFonts.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.5,
                  color: AppColors.amber,
                ),
              ),
              const SizedBox(height: 8),

              // Welcome heading
              RichText(
                text: TextSpan(
                  style: GoogleFonts.fraunces(
                    fontSize: 36,
                    fontWeight: FontWeight.w300,
                    color: AppColors.ink,
                    height: 1.2,
                  ),
                  children: [
                    TextSpan(
                      text: user == null
                          ? 'Welcome to\n'
                          : (_isNewAccount(user)
                              ? 'Welcome,\n'
                              : 'Welcome back,\n'),
                    ),
                    TextSpan(
                      text: user == null ? 'InVolve.' : '${_firstName(user)}.',
                      style: const TextStyle(
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                intro,
                style: GoogleFonts.outfit(
                    fontSize: 14, color: AppColors.inkMid, height: 1.6),
              ),

              // Guests are offered an account; signed-in users skip this.
              if (!signedIn) ...[
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'HAVE AN ACCOUNT?',
                        style: GoogleFonts.outfit(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.2,
                            color: AppColors.inkMuted),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sign in or create one to add events and follow their review. Or continue as a guest below.',
                        style: GoogleFonts.outfit(
                            fontSize: 12, height: 1.5, color: AppColors.inkMid),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => context.push('/signin'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: BorderSide(color: AppColors.forest),
                            foregroundColor: AppColors.forest,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: Text('Sign in or create account',
                              style: GoogleFonts.outfit(
                                  fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // Live map preview; tapping it opens Explore.
              NearbyMapPreview(
                events: _events,
                locationLabel: _confirmedLocation,
                onTap: () => context.go('/explore'),
              ),

              const SizedBox(height: 16),

              // Location card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'YOUR NEIGHBORHOOD',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        color: AppColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _locating ? null : _useCurrentLocation,
                        icon: const Icon(Icons.my_location),
                        label: const Text('Use my current location'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _locationController,
                            onSubmitted: (_) => _confirmLocation(),
                            decoration: const InputDecoration(
                              hintText: 'Enter city, ZIP, or neighborhood…',
                            ),
                            style: GoogleFonts.outfit(
                                fontSize: 13, color: AppColors.ink),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _locating ? null : _confirmLocation,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 14),
                          ),
                          child: Text(_locating ? 'Locating…' : 'Set'),
                        ),
                      ],
                    ),
                    if (_locationError != null) ...[
                      const SizedBox(height: 8),
                      Text(_locationError!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ],
                    if (_locationSet) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.forestLight,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle,
                                size: 14, color: AppColors.forest),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Location set to $_confirmedLocation',
                                style: GoogleFonts.outfit(
                                  fontSize: 11,
                                  color: AppColors.forest,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Nearby stats
              Text(
                "WHAT'S HAPPENING NEARBY",
                style: GoogleFonts.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 10),
              _NearbyStatsRow(events: _events),
              const SizedBox(height: 24),

              // Primary action depends on who is here and what is already set up
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () =>
                      context.go(hasInterests ? '/feed' : '/interests'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(
                    primaryLabel,
                    style: GoogleFonts.outfit(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (!hasInterests) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => context.go('/feed'),
                    child: Text(
                      'Skip for now',
                      style: GoogleFonts.outfit(
                          fontSize: 14, color: AppColors.inkMid),
                    ),
                  ),
                ),
              ],
              if (!signedIn) ...[
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    'You can sign in any time from the You tab.',
                    style: GoogleFonts.outfit(
                        fontSize: 11, color: AppColors.inkMuted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Nearby tiles plus a caption saying what they count: a total for the
/// week, then one tile per category in the user's interests (Volunteer and
/// Civic when none are picked). Uses the same "nearby" rule as the Explore
/// map. Rebuilds when interests change, and on every page rebuild, so it
/// also picks up a newly set location.
class _NearbyStatsRow extends StatelessWidget {
  final List<Event>? events;
  const _NearbyStatsRow({required this.events});

  static const _defaultCategories = [CategoryIds.directService, CategoryIds.civic];
  static const _perRow = 3;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: PreferencesStore.instance,
      builder: (context, _) {
        final lat = LocationService.instance.latitude;
        final lng = LocationService.instance.longitude;
        final list = events;
        final stats = list == null ? null : NearbyStats.from(list, userLat: lat, userLng: lng);
        String show(int? n) => n?.toString() ?? '–';

        // In the app's usual category order, not the order they were picked.
        final chosen = PreferencesStore.instance.prefs.categoryIds;
        final categories = chosen.isEmpty
            ? _defaultCategories.map(categoryById).toList()
            : allCategories.where((c) => chosen.contains(c.id)).toList();

        final tiles = <Widget>[
          _StatTile(count: show(stats?.thisWeek), label: 'Events\nthis week', color: AppColors.ink),
          for (final c in categories)
            _StatTile(count: show(stats?.inCategory(c.id)), label: '${c.shortLabel}\nevents', color: c.color),
        ];

        final area = hasValidCoordinates(lat, lng)
            ? 'Within ${nearbyRadiusMiles.round()} mi of you'
            : 'All areas · set your location to narrow it down';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < tiles.length; i += _perRow) ...[
              if (i > 0) const SizedBox(height: 8),
              Row(
                children: [
                  for (var j = i; j < i + _perRow; j++) ...[
                    if (j > i) const SizedBox(width: 8),
                    // Empty slots keep tiles in a short last row the same width.
                    j < tiles.length ? tiles[j] : const Expanded(child: SizedBox()),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
                chosen.isEmpty
                    ? 'Next 7 days · $area · pick interests to choose these'
                    : 'Next 7 days · $area · based on your interests',
                style: GoogleFonts.outfit(fontSize: 11, color: AppColors.inkMuted)),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  final String count;
  final String label;
  final Color color;
  const _StatTile(
      {required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: GoogleFonts.fraunces(
                  fontSize: 28, fontWeight: FontWeight.w600, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: GoogleFonts.outfit(
                  fontSize: 10, color: AppColors.inkMuted, height: 1.3),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
