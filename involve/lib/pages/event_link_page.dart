import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../models/events.dart';
import '../services/event_service.dart';
import 'event_details_page.dart';

/// Opens an event when only its id is known, such as from a tapped reminder.
/// Loads the event, then shows the usual details page (which also handles
/// events that no longer exist).
class EventLinkPage extends StatefulWidget {
  final String eventId;
  const EventLinkPage({super.key, required this.eventId});

  @override
  State<EventLinkPage> createState() => _EventLinkPageState();
}

class _EventLinkPageState extends State<EventLinkPage> {
  late Future<Event?> _event = EventService().getEvent(widget.eventId);

  void _retry() => setState(() {
        _event = EventService().getEvent(widget.eventId);
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Event?>(
      future: _event,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: AppColors.ground,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) return _LoadError(onRetry: _retry);
        return EventDetailsPage(event: snap.data);
      },
    );
  }
}

class _LoadError extends StatelessWidget {
  final VoidCallback onRetry;
  const _LoadError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final action = GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.forest);
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text("Couldn't open this event. Check your connection and try again.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(fontSize: 14, color: AppColors.inkMid)),
              const SizedBox(height: 14),
              TextButton(onPressed: onRetry, child: Text('Try again', style: action)),
              TextButton(
                onPressed: () => context.canPop() ? context.pop() : context.go('/feed'),
                child: Text('Go back', style: action),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
