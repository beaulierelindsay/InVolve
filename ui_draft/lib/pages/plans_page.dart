import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../models/category.dart';
import '../models/events.dart';
import '../models/rsvp.dart';
import '../services/event_service.dart';
import '../services/my_rsvps_store.dart';
import '../services/notifications_store.dart';
import '../services/rsvp_service.dart';
import '../widgets/rsvp_button.dart';

/// "Your plans": every event the user RSVP'd to. Upcoming events come first
/// (soonest at the top) and can be cancelled here. Events that have already
/// started are listed underneath, greyed out, for the record.
///
/// Reached from the "Events going" stat on the profile: context.push('/profile/plans').
class PlansPage extends StatefulWidget {
  const PlansPage({super.key});

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  // Seeing this page counts as seeing every "starting soon" update, including
  // ones that come due while it's open.
  void _markSeen() => NotificationsStore.instance.markStartingSoonSeen();

  @override
  void initState() {
    super.initState();
    NotificationsStore.instance.addListener(_markSeen);
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
  }

  @override
  void dispose() {
    NotificationsStore.instance.removeListener(_markSeen);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.chevron_left, color: AppColors.inkMid),
          onPressed: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('YOUR RSVPS',
                style: GoogleFonts.outfit(
                    fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1.4, color: AppColors.amber)),
            RichText(
              text: TextSpan(
                style: GoogleFonts.fraunces(fontSize: 22, fontWeight: FontWeight.w300, color: AppColors.ink),
                children: const [
                  TextSpan(text: 'Your '),
                  TextSpan(text: 'plans', style: TextStyle(fontStyle: FontStyle.italic, fontWeight: FontWeight.w400)),
                ],
              ),
            ),
          ],
        ),
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Divider(height: 1, color: AppColors.border)),
      ),
      body: ListenableBuilder(
        listenable: MyRsvpsStore.instance,
        builder: (context, _) {
          final store = MyRsvpsStore.instance;
          if (!store.loaded) return const Center(child: CircularProgressIndicator());
          final upcoming = store.upcoming;
          final past = store.past;
          if (upcoming.isEmpty && past.isEmpty) return const _EmptyState();

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              _SectionLabel('UPCOMING'),
              if (upcoming.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Nothing coming up. Find something in your feed.',
                      style: GoogleFonts.outfit(fontSize: 12, color: AppColors.inkMuted)),
                ),
              for (final r in upcoming) ...[
                _PlanCard(rsvp: r, key: ValueKey(r.eventId)),
                const SizedBox(height: 12),
              ],
              if (past.isNotEmpty) ...[
                const SizedBox(height: 12),
                _SectionLabel('PAST'),
                for (final r in past) ...[
                  _PlanCard(rsvp: r, key: ValueKey(r.eventId)),
                  const SizedBox(height: 12),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Text(text,
            style: GoogleFonts.outfit(
                fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1.2, color: AppColors.inkMuted)),
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: AppColors.forestLight, borderRadius: BorderRadius.circular(18)),
              child: Icon(Icons.event_available_outlined, size: 26, color: AppColors.forest),
            ),
            const SizedBox(height: 16),
            Text('No plans yet',
                style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink)),
            const SizedBox(height: 6),
            Text(
              "Tap \"I'm going\" on an event and it shows up here.",
              style: GoogleFonts.outfit(fontSize: 12, color: AppColors.inkMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: () => context.go('/feed'),
              child: Text('Browse events',
                  style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.forest)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatefulWidget {
  final Rsvp rsvp;
  const _PlanCard({super.key, required this.rsvp});

  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> {
  bool _busy = false;

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// The RSVP only keeps a summary of the event, so load the full event to
  /// open its details page.
  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final event = await EventService().getEvent(widget.rsvp.eventId);
      if (!mounted) return;
      if (event == null) {
        _toast('This event is no longer listed.');
      } else {
        context.push('/feed/event', extra: event);
      }
    } catch (_) {
      _toast("Couldn't open this event. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (!await confirmCancelRsvp(context, widget.rsvp)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await RsvpService.instance.cancelRsvp(widget.rsvp);
      _toast('Removed from your plans.');
    } catch (err) {
      _toast(rsvpErrorMessage(err, cancelling: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rsvp;
    final past = r.hasStarted;
    final category = allCategories.where((c) => c.id == r.categoryId).firstOrNull;
    final when = r.startsAt == null ? 'Date to be announced' : formatEventDate(r.startsAt!, hasTime: hasTimeOfDay(r.startsAt!));

    return Opacity(
      opacity: past ? 0.6 : 1,
      child: Material(
        color: AppColors.canvas,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : _open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (category != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration:
                              BoxDecoration(color: category.lightColor, borderRadius: BorderRadius.circular(20)),
                          child: Text(category.shortLabel,
                              style: GoogleFonts.outfit(
                                  fontSize: 11, fontWeight: FontWeight.w600, color: category.color)),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Text(r.eventTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.calendar_today_outlined, size: 12, color: AppColors.inkMuted),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(when,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.outfit(fontSize: 11, color: AppColors.inkMuted)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (!past)
                  TextButton(
                    onPressed: _cancel,
                    child: Text('Cancel',
                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.inkMid)),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(Icons.chevron_right, size: 18, color: AppColors.inkMuted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
