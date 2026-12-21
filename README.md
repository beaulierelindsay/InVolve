# InVolve

**One app for finding ways to get involved in your community.**

InVolve is a mobile app that gathers local civic events, volunteer opportunities and community causes in one place, personalized by location and interests. Information about how to get involved is often scattered, and InVolve brings it together so people can find an event and act on it. It was built for a computer science capstone course.

Team: Lindsay Beauliere, Jamie-Lee Chery, Michelle Fronda

## Contents

- [Features](#features)
- [How it works](#how-it-works)
- [Repository structure](#repository-structure)
- [Requirements](#requirements)
- [Dependencies](#dependencies)
- [Installation and setup](#installation-and-setup)
- [Running the app](#running-the-app)
- [Using the app](#using-the-app)
- [Running tests](#running-tests)
- [Data](#data)
- [Data sources](#data-sources)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [Future improvements](#future-improvements)
- [Contact](#contact)

## Features

- Personalized feed ranked by interests and location
- Explore map with color-coded event pins
- Event details with a link to the official page
- Saved events, event reminders and a "Your plans" list
- RSVPs (reply to say you will attend)
- Hosting: submit an event, collect RSVPs and view a guest list
- Voting guide with step-by-step help
- Sign in with a verified email, or browse as a guest
- Account deletion that removes the user's RSVPs and submissions

## How it works

1. A data pipeline, scheduled with GitHub Actions every six hours, collects events from outside sources, converts them to one format, finds their coordinates and writes them to Cloud Firestore.
2. Firestore stores events, submissions and RSVPs. Security rules control who can read and change them.
3. The Flutter app reads live data from Firestore. Ranking, filtering and reminders run on the device.

## Repository structure

| Folder | What it contains |
| --- | --- |
| `involve/` | The Flutter app and the Firestore security rules (`firestore_rules.txt`) |
| `involve/lib/pages/` | App screens |
| `involve/lib/services/` | Sign-in, event, RSVP, location and reminder logic |
| `involve/lib/models/` | Data models |
| `involve/lib/utils/` and `involve/lib/widgets/` | Shared helpers and interface components |
| `involve/test/` | App tests |
| `pipeline/` | Node.js scripts that fetch events and write them to Firestore |
| `.github/workflows/` | Scheduled sync workflow |

## Requirements

- Git
- Flutter SDK (includes Dart)
- Google Chrome, or a Mac with Xcode to run the macOS or iOS app
- Node.js and npm, for the data pipeline (see the workflow file for the version used)
- A Firebase project with Authentication and Cloud Firestore
- A NYC Council Legistar API key, for Council meetings

## Dependencies

App packages include `firebase_core`, `firebase_auth`, `cloud_firestore`, `maplibre_gl`, `go_router`, `geolocator`, `geocoding`, `shared_preferences`, `url_launcher` and `flutter_local_notifications`. The full list and versions are in `involve/pubspec.yaml` and `involve/pubspec.lock`.

Pipeline packages are listed in `pipeline/package.json`.

## Installation and setup

### 1. Clone the repository

```bash
git clone https://github.com/beaulierelindsay/InVolve.git
cd InVolve
```

### 2. Set up Firebase

1. Create a project in the [Firebase console](https://console.firebase.google.com).
2. Under Authentication, enable **Email/Password** sign-in.
3. Create a Cloud Firestore database.
4. Copy the contents of `involve/firestore_rules.txt` into Firestore → Rules and publish.
5. Install the Firebase CLI and FlutterFire CLI, then connect the app to your project:

```bash
npm install -g firebase-tools
firebase login
dart pub global activate flutterfire_cli
cd involve
flutterfire configure
```

### 3. Install the app packages

From the `involve/` folder:

```bash
flutter pub get
```

### 4. Set up the data pipeline

```bash
cd ../pipeline
npm install
```

The pipeline needs two local files that are not stored in the repository:

- `firebase_service_acc.json`: in the Firebase console, go to Project settings → Service accounts and generate a new private key.
- `.env`: holds private settings, including `LEGISTAR_TOKEN`. Request a key from the [NYC Council API page](https://council.nyc.gov/legislation/api).

Never commit either file.

Run `npm run` to list the available scripts, which are defined in `pipeline/package.json`.

To run the sync automatically in your own copy of the repository, add the credentials used in `.github/workflows/` under Settings → Secrets and variables → Actions.

## Running the app

```bash
cd involve
flutter run -d chrome
```

To run on a Mac instead, use `flutter run -d macos`. Run `flutter devices` to see other available devices.

## Using the app

1. Continue as a guest, or create an account and verify your email.
2. Use your current location or enter a neighborhood.
3. Pick your interests.
4. Browse the Feed or the Explore map.
5. Open an event to save it, RSVP or visit its official page.
6. Use Add to submit an event for review.

**Reviewing submissions:** new submissions have the status `pending`. A project administrator changes the status to `approved` in Firestore, and the next sync publishes the event.

## Running tests

App tests:

```bash
cd involve
flutter test
```

Pipeline tests:

```bash
cd pipeline
npm test
```

## Data

InVolve stores its data in Cloud Firestore, a document database. Data is organized as collections that contain documents, and each document contains fields.

### Collections

| Collection | What it holds |
| --- | --- |
| `events` | Events shown in the feed and on the map |
| `submissions` | Events that users submit, before and after review |
| `rsvps` | One document for each user's RSVP to an event |

### `events`

Document ID: an identifier made from the source and the event.

| Field | Type | Definition |
| --- | --- | --- |
| `title` | string | Name of the event |
| `categoryId` | string | Category identifier, for example `civic`, `direct-service`, `local-culture` |
| `description` | string | Short description. May be empty |
| `org` | string | Organization running the event. May be empty |
| `location` | string | Place name or address. May be empty |
| `startsAt` | timestamp | Start date and time |
| `endsAt` | timestamp | End date and time. Optional |
| `expiresAt` | timestamp | When the event stops showing in the feed. Optional |
| `hasTime` | boolean | `true` if the event has a start time, `false` if only a date is known |
| `url` | string | Link to the official page. Optional |
| `action` | string | Text on the feed card button, for example "RSVP". Optional |
| `latitude`, `longitude` | number | Map position. Optional. Events with missing or invalid coordinates are skipped on the map |
| `hostUid` | string | User identifier (UID) of the host. Present only for events hosted in InVolve |
| `rsvpRequired` | boolean | `true` if RSVPs are collected in the app. Needs `hostUid` to take effect |
| `capacity` | number | Maximum number of RSVPs. Optional |
| `rsvpCount` | number | Current number of RSVPs. Defaults to 0 |
| `rsvpQuestions` | list of strings | Extra questions the host asks guests. Optional |

### `submissions`

| Field | Type | Definition |
| --- | --- | --- |
| `title`, `categoryId`, `description`, `org`, `location`, `startsAt`, `hasTime`, `url` |  | Same meaning as in `events` |
| `submissionType` | string | `hosted` (created and run by the submitter) or `found` (an existing event the submitter shared) |
| `status` | string | `pending` (waiting for review) or `approved` |
| `submitterUid` | string | User identifier (UID) of the person who submitted it |
| `submittedAt` | timestamp | When it was submitted |
| `rsvpRequired`, `capacity`, `rsvpQuestions` |  | Same meaning as in `events`. Used for hosted submissions |

### `rsvps`

Document ID: `<uid>_<eventId>`, so each user has at most one RSVP per event.

| Field | Type | Definition |
| --- | --- | --- |
| `uid` | string | User identifier (UID) of the guest |
| `eventId` | string | ID of the event |
| `eventTitle` | string | Title of the event when the RSVP was made |
| `categoryId` | string | Category of the event |
| `startsAt` | timestamp | Start of the event |
| `source` | string | Where the event came from, for example `permit` |
| `createdAt` | timestamp | When the RSVP was made |
| `shareWithOrganizer` | boolean | Whether the guest agreed to share details with an outside organizer |
| `forwardStatus` | string | Status of sharing with an organizer, for example `none` or `sent` |
| `hostUid` | string | UID of the host. Present for hosted events |

Empty strings and missing optional fields both mean "no value".

## Data sources

| Source | Content | Link |
| --- | --- | --- |
| NYC Council (Legistar) | Public meetings and hearings | https://webapi.legistar.com |
| NYC Open Data: Parks | NYC Parks events | https://opendata.cityofnewyork.us |
| NYC Open Data: permitted events | Events with city permits | https://opendata.cityofnewyork.us |
| Mobilize | Volunteer and civic actions | https://www.mobilize.us |
| NYC GeoSearch | Coordinates for addresses | https://geosearch.planninglabs.nyc |
| OpenFreeMap | Map tiles (not event data) | https://openfreemap.org |

User-submitted events are reviewed before they appear in the feed.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| Many "undefined" errors in the editor | Run `flutter pub get` and restart the Dart analysis server |
| Legistar returns `403 Forbidden` | Check that your API key is current and set as `LEGISTAR_TOKEN` |
| No events in the app | Run the pipeline and check the `events` collection in Firestore |

## Known limitations

- Coverage is limited to New York City
- There is no dedicated source for volunteer opportunities yet
- Outside links are checked against a trusted-domain list, without further scanning

## Future improvements

- Expand beyond New York City to the rest of New York State and nearby New Jersey
- Add a source for volunteer opportunities
- Add warnings or link checking for outside links

## Contact

Questions or ideas for collaboration are welcome. Please open an issue in this repository.
