import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../app_theme.dart';
import '../services/link_safety.dart';

/// A plain-language walkthrough of voting in New York, for people who have
/// never done it. Short steps, no jargon, and links only to official sites
/// (all on the [LinkSafety] allowlist).
///
/// Rules and deadlines change, so the page never states an election date and
/// points people to the official sites to confirm.
class VotingGuidePage extends StatelessWidget {
  const VotingGuidePage({super.key});

  static void _goBack(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/profile');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Header(onBack: () => _goBack(context)),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Reassurance(),
                    const SizedBox(height: 20),
                    for (var i = 0; i < kVotingSteps.length; i++) ...[
                      _StepCard(number: i + 1, step: kVotingSteps[i]),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 8),
                    _sectionLabel('QUESTIONS NEW VOTERS ASK'),
                    const SizedBox(height: 10),
                    for (final f in kVotingFaqs) _FaqTile(faq: f),
                    const SizedBox(height: 16),
                    Text(
                      'Voting rules and deadlines can change. Always confirm the latest details with the Board of Elections. This guide covers New York.',
                      style: GoogleFonts.outfit(fontSize: 11, color: AppColors.inkMuted, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Content ────────────────────────────────────────────────────────────────

class VotingLink {
  final String label;
  final String url;
  const VotingLink(this.label, this.url);
}

class VotingStep {
  final String title;
  final String summary;
  final List<String> bullets;
  final VotingLink? link;
  const VotingStep({required this.title, required this.summary, this.bullets = const [], this.link});
}

class VotingFaq {
  final String question;
  final String answer;
  const VotingFaq(this.question, this.answer);
}

const kVotingSteps = <VotingStep>[
  VotingStep(
    title: 'Check if you’re already registered',
    summary: 'It takes about a minute, and you might already be set.',
    bullets: [
      'Look up your name with the state’s voter lookup tool.',
      'Moved or changed your name since you last voted? Re-register, because your registration is tied to your address.',
    ],
    link: VotingLink('Check my registration', 'https://voterlookup.elections.ny.gov/'),
  ),
  VotingStep(
    title: 'Register if you’re not',
    summary: 'You can register online, by mail, or in person.',
    bullets: [
      'You can register if you are a U.S. citizen, live in New York, and will be 18 by Election Day. You can sign up at 16 or 17 and your registration will be ready when you turn 18.',
      'Online registration uses a New York driver license or non-driver ID. No ID? Print and mail the paper form instead.',
      'There is a deadline before each election, about 10 days ahead. Don’t wait until the last week.',
    ],
    link: VotingLink('How to register', 'https://vote.nyc/page/register-vote'),
  ),
  VotingStep(
    title: 'Watch your mail',
    summary: 'The Board of Elections sends you proof that you’re registered.',
    bullets: [
      'Look for a voter registration card or notice, usually a few weeks after you register. Keep it somewhere easy to find.',
      'Nothing after a few weeks? Check your registration again (step 1) and make sure the address is right.',
      'Mail about your poll site or election information can look like junk. Open it.',
    ],
  ),
  VotingStep(
    title: 'Find where to go and when',
    summary: 'You vote at an assigned poll site near your home.',
    bullets: [
      'Enter your address to see your poll site. Early voting sites can be different from your Election Day site.',
      'Election Day polls are open 6 a.m. to 9 p.m. If you are in line by 9 p.m., you can vote.',
      'Early voting lasts about nine days before the election, so you have plenty of chances.',
    ],
    link: VotingLink('Find my poll site', 'https://findmypollsite.vote.nyc/'),
  ),
  VotingStep(
    title: 'Bring what you need',
    summary: 'Usually you only need yourself.',
    bullets: [
      'Most returning voters do not need to show ID in New York.',
      'First-time voters are sometimes asked for ID, so bring one to be safe: a photo ID, or a bank statement, utility bill or government check that shows your name and address.',
      'Bring your voter card if you have it. It’s helpful but not required.',
    ],
  ),
  VotingStep(
    title: 'At the poll site',
    summary: 'Here’s what actually happens.',
    bullets: [
      'Walk up to the check-in table and tell a poll worker your name and address. They find you in the book and ask you to sign.',
      'You get a paper ballot. Take it to a privacy booth and fill in the oval next to each choice.',
      'Feed the ballot into the scanner. That’s it. Nobody sees how you voted.',
      'You never have to fill in every race. Skip any you’re unsure about and the rest still count.',
    ],
  ),
];

const kVotingFaqs = <VotingFaq>[
  VotingFaq(
    'What if my name isn’t on the list?',
    'Ask for an affidavit ballot. Poll workers must give you one. It’s counted once officials confirm you’re registered, so you won’t be turned away empty-handed.',
  ),
  VotingFaq(
    'What if I make a mistake on my ballot?',
    'Tell a poll worker before you scan it. You can get a new ballot, so don’t worry about getting it perfect on the first try.',
  ),
  VotingFaq(
    'Can I ask for help?',
    'Yes. Poll workers can explain the process, and you can bring someone you trust into the booth to help you. Interpreters and accessible voting machines are available.',
  ),
  VotingFaq(
    'Do I have to know every candidate?',
    'No. Many people look up their ballot ahead of time, but you can skip anything you don’t want to vote on. Your choices are private.',
  ),
  VotingFaq(
    'Can I vote if I can’t make it on Election Day?',
    'Yes. Use early voting, or ask for an absentee ballot by mail. The state elections site explains the options.',
  ),
];

const _officialSite = VotingLink('More at the NYS Board of Elections', 'https://elections.ny.gov/');

// ─── Pieces ─────────────────────────────────────────────────────────────────

Widget _sectionLabel(String text) => Text(
      text,
      style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1.2, color: AppColors.inkMuted),
    );

BoxDecoration _card() => BoxDecoration(
      color: AppColors.canvas,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    );

class _Header extends StatelessWidget {
  final VoidCallback onBack;
  const _Header({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.canvas,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 16, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onBack,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.chevron_left, size: 22, color: AppColors.inkMid),
                  const SizedBox(width: 2),
                  Text('Back',
                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.inkMid)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('VOTING GUIDE',
              style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1.4, color: AppColors.amber)),
          const SizedBox(height: 6),
          RichText(
            text: TextSpan(
              style: GoogleFonts.fraunces(fontSize: 28, fontWeight: FontWeight.w300, height: 1.2, color: AppColors.ink),
              children: const [
                TextSpan(text: 'Voting, '),
                TextSpan(text: 'step by step', style: TextStyle(fontStyle: FontStyle.italic, fontWeight: FontWeight.w400)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Reassurance extends StatelessWidget {
  const _Reassurance();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.forestLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        'Voting is simpler than it looks, and everyone at the poll site was a first-timer once. '
        'Here are six small steps. You can do them one at a time, and you can ask for help at any point.',
        style: GoogleFonts.outfit(fontSize: 14, height: 1.5, color: AppColors.forest),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int number;
  final VotingStep step;
  const _StepCard({required this.number, required this.step});

  @override
  Widget build(BuildContext context) {
    final link = step.link;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _card(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: AppColors.forest, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text('$number',
                style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(step.title,
                      style: GoogleFonts.fraunces(fontSize: 18, fontWeight: FontWeight.w400, height: 1.25, color: AppColors.ink)),
                ),
                const SizedBox(height: 4),
                Text(step.summary,
                    style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w500, height: 1.4, color: AppColors.inkMid)),
                const SizedBox(height: 10),
                for (final b in step.bullets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 7, right: 10),
                          child: Container(
                              width: 5, height: 5, decoration: BoxDecoration(color: AppColors.amber, shape: BoxShape.circle)),
                        ),
                        Expanded(
                          child: Text(b, style: GoogleFonts.outfit(fontSize: 13, height: 1.5, color: AppColors.inkMid)),
                        ),
                      ],
                    ),
                  ),
                if (link != null) ...[
                  const SizedBox(height: 6),
                  FilledButton.icon(
                    onPressed: () => LinkSafety.open(context, link.url),
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: Text(link.label),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: Colors.white,
                      textStyle: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  final VotingFaq faq;
  const _FaqTile({required this.faq});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: _card(),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            iconColor: AppColors.forest,
            collapsedIconColor: AppColors.inkMuted,
            title: Text(faq.question,
                style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
            children: [
              Text(faq.answer, style: GoogleFonts.outfit(fontSize: 13, height: 1.5, color: AppColors.inkMid)),
              if (faq.question.contains('Election Day?')) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => LinkSafety.open(context, _officialSite.url),
                  child: Text(_officialSite.label,
                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.forest)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
