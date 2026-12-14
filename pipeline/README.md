# InVolve event pipeline

Fetches events from four sources, normalizes them to the Firestore `events`
schema and upserts them with the Firebase Admin SDK (`set` with `merge: true`,
so re-runs update the same documents). Runs on a GitHub Actions cron and by hand.

| Source | Prefix | Category | Notes |
| --- | --- | --- | --- |
| NYC Council (Legistar) | `legistar-<EventId>` | civic | needs `LEGISTAR_TOKEN` |
| NYC Parks events | `parks-<guid>` | local-culture, or neighborhood for Parks' "Volunteer" tag | ~2 weeks, no key |
| Mobilize | `mobilize-<id>` | cause-action | NYC only, in-person only, next open timeslot |
| NYC permitted events | `permit-<event_id>-<start>` | local-culture / neighborhood | allowlist of public event types only |

Every document has `categoryId, title, org, location, description, startsAt`
(Firestore Timestamp), `url`, and `action` where the source has one.

## Run locally

Requires Node 20.12+.

```bash
cd pipeline
npm install
cp .env.example .env     # then fill it in (gitignored)
npm run sync             # fetch + write to Firestore
```

## Dry run (no credentials needed)

```bash
npm run dry-run                           # all sources, prints every normalized doc
node src/index.js --dry-run --source=parks --limit=5
node src/index.js --dry-run --verbose     # also list every skipped record
```

Dry-run never initializes Firebase and writes nothing. Legistar reports
"not configured" unless `LEGISTAR_TOKEN` is set.

Flags: `--source=legistar,parks,mobilize,permits`, `--days=30` (lookahead),
`--limit=N` (max docs per source), `--verbose`.

## Secrets

| Name | Where | What |
| --- | --- | --- |
| `FIREBASE_SERVICE_ACCOUNT` | GitHub repo secret / `.env` | Full service-account key JSON (Firebase console, Project settings, Service accounts, Generate new private key). |
| `GOOGLE_APPLICATION_CREDENTIALS` | `.env` only | Alternative for local use: path to the key file. |
| `LEGISTAR_TOKEN` | GitHub repo secret / `.env` | NYC Council Legistar API token. |

Set the GitHub ones under Settings, Secrets and variables, Actions. Never
commit keys or tokens; `.env` and service-account JSON files are gitignored.

## GitHub Actions

`.github/workflows/sync-events.yml` runs every 6 hours (UTC) and on manual
dispatch (with an optional dry-run checkbox). GitHub only runs scheduled
workflows from the default branch, so it starts firing once merged to `main`.
The job fails if any source fails or a write fails; other sources still run.
Exception: a Parks *fetch* failure is reported as `FAILED` but does not fail the job (`NON_FATAL_FETCH` in `src/index.js`). It was added because the old nycgovparks.org feed was blocked on GitHub-hosted runners by an AWS WAF / CloudFront "Human Verification" page. Parks now reads the NYC Open Data dataset `w3wp-dpdi`; remove the exception once that has run cleanly on Actions.

## Behavior to know about

- Times are interpreted as America/New_York and stored as UTC Timestamps.
- Skipped, and logged by reason: missing title, missing/invalid start time,
  already ended, cancelled (Parks), deferred (Legistar), outside NYC (Mobilize),
  ongoing exhibit, recurring series, duplicate listing.
- Each run reconciles every source against Firestore (`syncSource`):
  - Only new or changed docs are written (a `contentHash` is stored on each doc;
    `updatedAt` is set on write). Optional fields a source stops sending
    (`latitude`, `longitude`, `action`, `spots`, `url`) are deleted, not left stale.
  - Live docs inside the window the fetch covered that the source no longer returns
    (cancelled, postponed, deduped, filtered) are deleted.
  - Safety guards: nothing is deleted if the fetch was truncated (Mobilize API/page cap,
    or `--limit`), returned zero docs, or would remove more than 50% of a source's live
    docs. Rerun with `--force-reconcile` (or the workflow's checkbox) for an intended
    big cleanup, e.g. after changing filters.
- Legistar has no end time, so meetings are given a 2 hour duration (they would
  otherwise expire the minute they start).
- Parks: "Ongoing ..." exhibits are skipped and recurring series (same title and
  place) keep only their next date, so a weekly class is one card, not twenty.
- Identical listings within a source (same title, org, start and place) are deduped.
- Missing coordinates are geocoded for Parks (park name) and Mobilize (street address;
  private addresses get only the ZIP centroid).
- Tests: `npm test`.
