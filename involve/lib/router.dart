import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'pages/welcome_page.dart';
import 'pages/interests_page.dart';
import 'pages/main_shell.dart';
import 'pages/feed_page.dart';
import 'pages/explore_page.dart';
import 'pages/create_event_page.dart';
import 'pages/saved_page.dart';
import 'pages/profile_page.dart';
import 'pages/plans_page.dart';
import 'pages/wireframes_page.dart';
import 'pages/voting_guide_page.dart';
import 'pages/event_details_page.dart';
import 'pages/event_link_page.dart';
import 'models/events.dart';
import 'pages/sign_in_page.dart';

final _shellNavigatorKey = GlobalKey<NavigatorState>();

/// The address of an event's page when only its id is known.
String eventLocation(String eventId) =>
    '/event/${Uri.encodeComponent(eventId)}';

final router = GoRouter(
  initialLocation: '/welcome',
  routes: [
    GoRoute(
      path: '/welcome',
      builder: (context, state) => const WelcomePage(),
    ),
    GoRoute(
      path: '/interests',
      builder: (context, state) => const InterestsPage(),
    ),
    // Dev-only wireframe gallery. Kept out of release builds.
    if (kDebugMode)
      GoRoute(
        path: '/wireframes',
        builder: (context, state) => const WireframesPage(),
      ),
    ShellRoute(
      navigatorKey: _shellNavigatorKey,
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(
          path: '/feed',
          builder: (context, state) => const FeedPage(),
          routes: [
            // Event details: context.push('/feed/event', extra: event)
            GoRoute(
              path: 'event',
              builder: (context, state) => EventDetailsPage(
                event: state.extra is Event ? state.extra as Event : null,
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/explore',
          builder: (context, state) {
            final focus = state.extra is Event ? state.extra as Event : null;
            return ExplorePage(key: ValueKey(focus?.id), focus: focus);
          },
        ),
        // An event by id, for reminders: context.push(eventLocation(id))
        GoRoute(
          path: '/event/:id',
          builder: (context, state) {
            final id = state.pathParameters['id']!;
            return EventLinkPage(key: ValueKey(id), eventId: id);
          },
        ),
        GoRoute(
            path: '/vote',
            builder: (context, state) => const VotingGuidePage()),
        GoRoute(
            path: '/create',
            builder: (context, state) => const CreateEventPage()),
        GoRoute(
            path: '/signin', builder: (context, state) => const SignInPage()),
        GoRoute(path: '/saved', builder: (context, state) => const SavedPage()),
        GoRoute(
          path: '/profile',
          builder: (context, state) => const ProfilePage(),
          routes: [
            // Events the user RSVP'd to: context.push('/profile/plans')
            GoRoute(
                path: 'plans', builder: (context, state) => const PlansPage()),
          ],
        ),
      ],
    ),
  ],
);
