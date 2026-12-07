import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../models/events.dart';
import '../models/rsvp.dart';
import '../services/auth_service.dart';
import '../services/reminder_service.dart';
import '../services/rsvp_service.dart';

/// What to tell the user when saving or cancelling an RSVP fails. Only real
/// connection problems are blamed on the connection; anything else (like a
/// security-rules refusal) says so, and the exact error goes to the debug log.
String rsvpErrorMessage(Object err, {bool cancelling = false}) {
  debugPrint('RSVP ${cancelling ? 'cancel' : 'save'} failed: $err');
  final offline = err is TimeoutException ||
      (err is FirebaseException && (err.code == 'unavailable' || err.code == 'deadline-exceeded'));
  if (offline) {
    return cancelling
        ? "Couldn't cancel. Check your connection and try again."
        : "Couldn't save your RSVP. Check your connection and try again.";
  }
  if (err is FirebaseException && err.code == 'permission-denied') {
    return cancelling
        ? "This RSVP can't be cancelled right now."
        : "RSVPs aren't available for this event right now.";
  }
  return 'Something went wrong. Please try again.';
}

/// Asks before cancelling an RSVP, with wording that matches who already has
/// the user's details. Returns true if they confirmed.
Future<bool> confirmCancelRsvp(BuildContext context, Rsvp rsvp) async {
  final shared = rsvp.shareWithOrganizer && rsvp.forwardStatus == 'sent';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.canvas,
      surfaceTintColor: Colors.transparent,
      title: Text('Cancel your RSVP?',
          style: GoogleFonts.fraunces(fontSize: 20, fontWeight: FontWeight.w400, color: AppColors.ink)),
      content: Text(
        shared
            ? 'This removes it from InVolve. Your details were already sent to the organizer, so contact them to cancel there too.'
            : rsvp.hostUid != null
                ? 'This takes you off the guest list and removes your details from it.'
                : 'This removes the event from your plans.',
        style: GoogleFonts.outfit(fontSize: 13, height: 1.5, color: AppColors.inkMid),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cancel RSVP')),
      ],
    ),
  );
  return ok == true;
}

/// The RSVP control on the event details page.
///
/// - Guests see "Sign in to RSVP" (an RSVP belongs to an account).
/// - Internal events (all of them while kOrganizerForwardingEnabled is false):
///   one tap, nothing personal collected, with a plain note saying so.
/// - Organizer events: opens a short form with an explicit consent checkbox.
/// - Hosted events (hosted through InVolve with RSVPs turned on): the same
///   form, plus the host's own questions. The host reads it in the app.
class RsvpButton extends StatefulWidget {
  final Event event;
  final Color color;
  const RsvpButton({super.key, required this.event, required this.color});

  @override
  State<RsvpButton> createState() => _RsvpButtonState();
}

class _RsvpButtonState extends State<RsvpButton> {
  bool _busy = false;
  Stream<Rsvp?>? _stream;
  String? _streamUid;

  /// Rebuilds the Firestore listener only when the signed-in user changes.
  Stream<Rsvp?> _streamFor(User user) {
    if (_streamUid != user.uid || _stream == null) {
      _streamUid = user.uid;
      _stream = RsvpService.instance.watch(widget.event);
    }
    return _stream!;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _rsvp() async {
    final event = widget.event;
    final mode = rsvpModeFor(event);
    OrganizerDetails? details;
    if (mode != RsvpMode.internal) {
      details = await showModalBottomSheet<OrganizerDetails>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.canvas,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => _DetailsSheet(event: event),
      );
      if (details == null) return; // dismissed
    }
    setState(() => _busy = true);
    try {
      await RsvpService.instance.rsvp(event, details: details);
      _toast(switch (mode) {
        RsvpMode.internal => 'Added to your plans.',
        RsvpMode.organizer => 'Saved. We\'ll pass your details to the organizer.',
        RsvpMode.hosted => "You're on the list. The host can see your RSVP in InVolve.",
      });
      unawaited(ReminderService.instance.askAfterRsvp());
    } on RsvpFullException {
      _toast('Sorry, this event is full.');
    } on RsvpClosedException {
      _toast("This event isn't taking RSVPs in the app anymore.");
    } catch (err) {
      _toast(rsvpErrorMessage(err));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(Rsvp rsvp) async {
    if (!await confirmCancelRsvp(context, rsvp)) return;
    setState(() => _busy = true);
    try {
      await RsvpService.instance.cancel(widget.event);
    } catch (err) {
      _toast(rsvpErrorMessage(err, cancelling: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  ButtonStyle get _filled => ElevatedButton.styleFrom(
        backgroundColor: widget.color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      );

  Widget _label(String text) =>
      Text(text, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600));

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final note = rsvpNoteFor(event);

    return StreamBuilder<User?>(
      stream: AuthService.instance.changes,
      initialData: AuthService.instance.currentUser,
      builder: (context, authSnap) {
        final user = authSnap.data;
        final signedIn = user != null && !user.isAnonymous;
        final started = event.hasStarted;

        if (!signedIn && started) return _startedButton(null);
        if (!signedIn) {
          return _wrap(
            ElevatedButton(
              onPressed: () => context.push('/signin'),
              style: _filled,
              child: _label('Sign in to ${rsvpLabelFor(event).toLowerCase()}'),
            ),
            note,
          );
        }

        return StreamBuilder<Rsvp?>(
          stream: _streamFor(user),
          builder: (context, snap) {
            final rsvp = snap.data;
            // Once the event has begun, RSVPs are closed: no new ones, and no
            // cancelling (a hosted event's guest list should stay as it was).
            if (started) return _startedButton(rsvp);
            if (rsvp != null) {
              return _wrap(
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _cancel(rsvp),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: widget.color,
                    side: BorderSide(color: widget.color),
                    padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.check_circle, size: 18),
                  label: _label(
                      eventSource(event) == 'legistar' ? "You're planning to attend" : "You're going"),
                ),
                'Tap to cancel.',
              );
            }
            if (event.isHostedRsvp && event.isFull) {
              return _wrap(
                ElevatedButton(onPressed: null, style: _filled, child: _label('This event is full')),
                null,
              );
            }
            return _wrap(
              ElevatedButton(
                onPressed: (_busy || snap.connectionState == ConnectionState.waiting) ? null : _rsvp,
                style: _filled,
                child: _busy
                    ? const SizedBox(
                        height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : _label(rsvpLabelFor(event)),
              ),
              note,
            );
          },
        );
      },
    );
  }

  /// Greyed-out button for an event that has already started. If the user
  /// had RSVP'd, it says so, so the record of their plans isn't lost.
  Widget _startedButton(Rsvp? rsvp) {
    final legistar = eventSource(widget.event) == 'legistar';
    final text = rsvp == null
        ? 'This event has started'
        : (legistar ? 'You planned to attend' : 'You were going');
    return _wrap(
      ElevatedButton.icon(
        onPressed: null,
        style: _filled,
        icon: Icon(rsvp == null ? Icons.schedule : Icons.check_circle, size: 18),
        label: _label(text),
      ),
      rsvp == null ? 'RSVPs close once an event begins.' : null,
    );
  }

  Widget _wrap(Widget button, String? note) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          button,
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(note,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(fontSize: 11, height: 1.5, color: AppColors.inkMuted)),
            ),
        ],
      );
}

/// Contact form for RSVPs that someone else will read: hosted events (read by
/// the host in InVolve) and organizer-forwarded events (only reachable when
/// kOrganizerForwardingEnabled is true). Phone is optional, and text messages
/// are never opted into by default.
class _DetailsSheet extends StatefulWidget {
  final Event event;
  const _DetailsSheet({required this.event});

  @override
  State<_DetailsSheet> createState() => _DetailsSheetState();
}

class _DetailsSheetState extends State<_DetailsSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _first;
  late final TextEditingController _last;
  late final TextEditingController _email;
  final _phone = TextEditingController();
  final _zip = TextEditingController();
  late final List<TextEditingController> _answers;
  bool _consent = false;
  bool _showConsentError = false;

  bool get _hosted => rsvpModeFor(widget.event) == RsvpMode.hosted;
  List<String> get _questions => _hosted ? widget.event.rsvpQuestions : const [];

  @override
  void initState() {
    super.initState();
    final user = AuthService.instance.currentUser;
    final parts = (user?.displayName ?? '').trim().split(RegExp(r'\s+'));
    _first = TextEditingController(text: parts.first);
    _last = TextEditingController(text: parts.length > 1 ? parts.sublist(1).join(' ') : '');
    _email = TextEditingController(text: user?.email ?? '');
    _answers = [for (final _ in _questions) TextEditingController()];
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _email, _phone, _zip, ..._answers]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _org => widget.event.org.isEmpty ? (_hosted ? 'the host' : 'the organizer') : widget.event.org;
  String get _consentText => _hosted
      ? 'I agree to share my name, email, phone number (if provided)${_questions.isEmpty ? '' : ' and answers'} with $_org through InVolve for this event.'
      : 'I agree to share my name, email, ZIP code and phone number (if provided) with $_org so they can register me for this event.';

  void _submit() {
    final valid = _form.currentState!.validate();
    setState(() => _showConsentError = !_consent);
    if (!valid || !_consent) return;
    Navigator.pop(
      context,
      OrganizerDetails(
        givenName: _first.text,
        familyName: _last.text,
        email: _email.text,
        phone: _phone.text,
        postalCode: _hosted ? '' : _zip.text,
        consentText: _consentText,
        answers: [
          for (var i = 0; i < _questions.length; i++) (question: _questions[i], answer: _answers[i].text),
        ],
      ),
    );
  }

  InputDecoration _dec(String hint) => InputDecoration(
        labelText: hint,
        filled: true,
        fillColor: AppColors.ground,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppColors.border)),
      );

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Your details',
                  style: GoogleFonts.fraunces(fontSize: 22, fontWeight: FontWeight.w400, color: AppColors.ink)),
              const SizedBox(height: 6),
              Text(_hosted ? 'Only $_org can see these.' : '$_org needs these to register you.',
                  style: GoogleFonts.outfit(fontSize: 13, color: AppColors.inkMuted)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: TextFormField(controller: _first, decoration: _dec('First name'), validator: _required)),
                const SizedBox(width: 10),
                Expanded(child: TextFormField(controller: _last, decoration: _dec('Last name'), validator: _required)),
              ]),
              const SizedBox(height: 10),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: _dec('Email'),
                validator: (v) => (v == null || !v.contains('@') || !v.contains('.')) ? 'Enter a valid email' : null,
              ),
              if (!_hosted) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _zip,
                  keyboardType: TextInputType.number,
                  decoration: _dec('ZIP code'),
                  validator: (v) => RegExp(r'^\d{5}$').hasMatch((v ?? '').trim()) ? null : 'Enter a 5-digit ZIP',
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: _dec('Phone (optional)'),
              ),
              const SizedBox(height: 4),
              Text("We won't sign you up for text messages.",
                  style: GoogleFonts.outfit(fontSize: 11, color: AppColors.inkMuted)),
              for (var i = 0; i < _questions.length; i++) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _answers[i],
                  maxLength: 300,
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _dec(_questions[i]).copyWith(counterText: ''),
                  validator: _required,
                ),
              ],
              const SizedBox(height: 14),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(_consentText, style: GoogleFonts.outfit(fontSize: 12, height: 1.5, color: AppColors.inkMid)),
              ),
              if (_showConsentError && !_consent)
                Text('Please agree to continue.',
                    style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFFB3261E))),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.forest,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Confirm RSVP', style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
