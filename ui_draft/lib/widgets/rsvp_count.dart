import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../models/events.dart';
import '../models/rsvp.dart';

/// "12 going" with a people icon. Takes no space until the event reaches
/// [kRsvpCountMinToShow] RSVPs.
class RsvpCount extends StatelessWidget {
  final Event event;
  final double fontSize;
  const RsvpCount({super.key, required this.event, this.fontSize = 11});

  @override
  Widget build(BuildContext context) {
    final label = rsvpCountLabel(event);
    if (label == null) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.people_outline, size: fontSize + 2, color: AppColors.inkMuted),
        const SizedBox(width: 4),
        Text(label, style: GoogleFonts.outfit(fontSize: fontSize, color: AppColors.inkMuted)),
      ],
    );
  }
}
