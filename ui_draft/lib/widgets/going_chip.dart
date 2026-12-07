import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../models/events.dart';
import '../services/my_rsvps_store.dart';

/// A small "Going" tag for event cards. It shows only when the signed-in user
/// has RSVP'd and the event hasn't started yet. Otherwise it takes no space.
class GoingChip extends StatelessWidget {
  final Event event;
  const GoingChip({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    final store = MyRsvpsStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (!store.isGoing(event) || event.hasStarted) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: AppColors.forestLight, borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, size: 12, color: AppColors.forest),
              const SizedBox(width: 4),
              Text('Going',
                  style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.forest)),
            ],
          ),
        );
      },
    );
  }
}
