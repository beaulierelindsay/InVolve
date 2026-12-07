import assert from 'node:assert/strict';
import { existsSync, readFileSync, unlinkSync, writeFileSync } from 'node:fs';
import { after, test } from 'node:test';
import { Collector } from '../src/lib/collector.js';
import { contentHash, planSync, syncSource } from '../src/lib/firestore.js';
import { cleanText, stripMarkdown, truncate, unshout } from '../src/lib/text.js';
import { nyWallClockToDate, parseClock, parseNyLocalIso } from '../src/lib/time.js';
import { mapLegistar } from '../src/sources/legistar.js';
import { isNycZip, mapMobilize } from '../src/sources/mobilize.js';
import { collapseSeries, mapParks } from '../src/sources/parks.js';
import { mapPermit, permitDocId } from '../src/sources/permits.js';
import { LEGISTAR, MOBILIZE, PARK, PERMIT } from './fixtures.js';

const NOW = new Date('2026-10-12T12:00:00Z');
// Mappers may be async (Legistar/Permits geocode), so always await them.
const run = async (fn, rec, ...rest) => {
  const c = new Collector('t', NOW);
  await fn(rec, c, ...rest);
  return c;
};
// For mappers that geocode (Legistar, permits), which are async.
const runAsync = async (fn, rec, ...rest) => {
  const c = new Collector('t', NOW);
  await fn(rec, c, ...rest);
  return c;
};

// Keep the suite offline and independent of the committed geocode cache: serve one canned
// geocoder answer (250 Broadway), fail everything else (-> null). geocode() persists hits to
// geocode-cache.json, so restore that file when the suite finishes.
const CACHE_FILE = new URL('../src/lib/geocode-cache.json', import.meta.url);
const cacheBefore = existsSync(CACHE_FILE) ? readFileSync(CACHE_FILE) : null;
after(() => {
  if (cacheBefore) writeFileSync(CACHE_FILE, cacheBefore);
  else if (existsSync(CACHE_FILE)) unlinkSync(CACHE_FILE);
});
globalThis.fetch = async (url) => {
  const canned = (coords) => ({ ok: true, json: async () => ({ features: [{ geometry: { coordinates: coords } }] }) });
  if (String(url).includes('250%20Broadway')) return canned([-74.007842, 40.712988]);
  if (String(url).includes('Moynihan')) return canned([-73.9937, 40.7506]);
  if (String(url).includes('Test%20Park')) return canned([-73.95, 40.7]);
  if (String(url).startsWith('https://geosearch.planninglabs.nyc/v2/search?size=1&text=11120')) return canned([-73.91, 40.81]);
  throw new Error('network disabled in tests');
};
const inNyc = (d) => d.latitude > 40.4 && d.latitude < 41.0 && d.longitude > -74.4 && d.longitude < -73.6;

test('NY wall clock -> UTC across DST', () => {
  assert.equal(nyWallClockToDate(2026, 10, 6, 13, 30).toISOString(), '2026-10-06T17:30:00.000Z'); // EDT
  assert.equal(nyWallClockToDate(2026, 11, 3, 13, 30).toISOString(), '2026-11-03T18:30:00.000Z'); // EST
  assert.equal(nyWallClockToDate(2026, 3, 8, 12, 0).toISOString(), '2026-03-08T16:00:00.000Z'); // day DST starts
  assert.equal(parseNyLocalIso('2026-10-15T16:00:00.000').toISOString(), '2026-10-15T20:00:00.000Z');
});

test('clock parsing', () => {
  assert.deepEqual(parseClock('1:30 PM'), { h: 13, m: 30 });
  assert.deepEqual(parseClock('12:00 am'), { h: 0, m: 0 });
  assert.deepEqual(parseClock('0:00 am'), { h: 0, m: 0 });
  assert.deepEqual(parseClock('12:15 pm'), { h: 12, m: 15 });
  assert.equal(parseClock(null), null);
  assert.equal(parseClock('TBD'), null);
});

test('text helpers', () => {
  assert.equal(cleanText('NYC Parks&#8217; Pitch In &amp; Pick Up&nbsp;'), 'NYC Parks’ Pitch In & Pick Up');
  assert.equal(cleanText('&amp;#8217;'), '’');
  assert.equal(stripMarkdown('**Bold** [link](http://x.y)'), 'Bold link');
  assert.equal(unshout('EAST  149 STREET between MORRIS AVENUE'), 'East  149 Street between Morris Avenue');
  assert.equal(unshout('Union Square Greenmarket'), 'Union Square Greenmarket');
  assert.ok(truncate('word '.repeat(300), 100).length <= 100);
});

test('legistar maps like Event.fromLegistar', async () => {
  const c = new Collector('legistar', new Date('2026-10-01T12:00:00Z'));
  await mapLegistar(LEGISTAR, c);
  const [{ id, data }] = c.docs.values();
  assert.equal(id, 'legistar-22615');
  assert.equal(data.categoryId, 'civic');
  assert.equal(data.title, 'Subcommittee on Zoning and Franchises');
  assert.equal(data.startsAt.toISOString(), '2026-10-06T17:30:00.000Z');
  assert.equal(data.action, 'View agenda');
  assert.equal(data.description, 'VOTE');
  assert.equal(data.url, LEGISTAR.EventInSiteURL);
  // Legistar has no end time: assume 2h so the meeting is not deleted the minute it starts.
  assert.equal(data.endsAt.toISOString(), '2026-10-06T19:30:00.000Z');
  assert.deepEqual(data.expiresAt, data.endsAt);
  // 250 Broadway is a known place: geocoded (stubbed here) and carried through as coordinates.
  assert.equal(data.latitude, 40.712988);
  assert.equal(data.longitude, -74.007842);
});

test('legistar: fallback description, deferred, missing time', async () => {
  const future = { ...LEGISTAR, EventDate: '2026-10-20T00:00:00', EventComment: null };
  const ok = await run(mapLegistar, future);
  assert.match([...ok.docs.values()][0].data.description, /^Public meeting of the Subcommittee/);
  assert.equal((await run(mapLegistar, { ...future, EventAgendaStatusName: 'Deferred' })).skips[0].reason, 'deferred (postponed)');
  assert.equal((await run(mapLegistar, { ...future, EventTime: null })).skips[0].reason, 'missing/invalid start time');
  assert.equal((await run(mapLegistar, { ...LEGISTAR })).skips[0].reason, 'past event');
});

test('parks: entities decoded, volunteer => neighborhood, https url', async () => {
  const [{ id, data }] = (await run(mapParks, PARK)).docs.values();
  assert.equal(id, 'parks-2235141');
  assert.equal(data.title, 'NYC Parks’ Pitch In & Pick Up');
  assert.equal(data.org, 'NYC Parks');
  assert.equal(data.categoryId, 'neighborhood');
  assert.equal(data.location, 'Bartow-Pell Mansion Museum (in Pelham Bay Park)');
  assert.equal(data.startsAt.toISOString(), '2026-10-13T15:00:00.000Z');
  assert.equal(data.endsAt.toISOString(), '2026-10-13T16:30:00.000Z');
  assert.deepEqual(data.expiresAt, data.endsAt);
  assert.equal(data.description, 'Hike with the Rangers. Bring water.');
  assert.equal(data.url, 'https://www.nycgovparks.org/events/2026/10/13/pitch-in');
  assert.equal(data.action, undefined);
  assert.equal(data.latitude, 40.87860095);
  assert.equal(data.longitude, -73.81100043);
});

test('parks: cancelled, past, and registration action', async () => {
  assert.equal((await run(mapParks, { ...PARK, title: 'CANCELED: Zumba' })).skips[0].reason, 'cancelled');
  const past = { ...PARK, starttime: '2026-10-01T11:00:00.000', endtime: '2026-10-01T12:30:00.000' };
  assert.equal((await run(mapParks, past)).skips[0].reason, 'past event');
  const reg = { ...PARK, registration_url: { url: 'https://x.y/register' }, categories: 'Yoga' };
  const [{ data }] = (await run(mapParks, reg)).docs.values();
  assert.equal(data.action, 'Register');
  assert.equal(data.categoryId, 'local-culture');
  const [{ data: none }] = (await run(mapParks, { ...PARK, registration_url: null })).docs.values();
  assert.equal(none.action, undefined);
});

test('parks: coordinates parsing, missing or invalid coordinates keep the event', async () => {
  for (const coordinates of [undefined, null, '', 'not, numbers', '0.0, 0.0', '34.0, -118.2']) {
    const c = await run(mapParks, { ...PARK, coordinates });
    assert.equal(c.docs.size, 1, String(coordinates));
    const [{ data }] = c.docs.values();
    assert.equal(data.latitude, undefined, String(coordinates));
    assert.equal(data.longitude, undefined, String(coordinates));
  }
  const multi = { ...PARK, coordinates: '40.7500, -73.9900; 40.8000, -73.9500' };
  const [{ data }] = (await run(mapParks, multi)).docs.values();
  assert.equal(data.latitude, 40.75);
  assert.equal(data.longitude, -73.99);
});

test('parks: missing start time is skipped, missing end falls back to start, missing link and location', async () => {
  assert.equal((await run(mapParks, { ...PARK, starttime: undefined })).skips[0].reason, 'missing/invalid start time');
  const [{ data }] = (await run(mapParks, { ...PARK, endtime: undefined, link: undefined, location: '' })).docs.values();
  assert.deepEqual(data.endsAt, data.startsAt);
  assert.deepEqual(data.expiresAt, data.startsAt);
  assert.equal(data.url, undefined);
  assert.equal(data.location, 'Pelham Bay Park');
});

test('mobilize: next slot, markdown stripped, location', async () => {
  const [{ id, data }] = (await run(mapMobilize, MOBILIZE, NOW)).docs.values();
  assert.equal(id, 'mobilize-1057268');
  assert.equal(data.categoryId, 'cause-action');
  assert.equal(data.startsAt.getTime(), 1792256400 * 1000);
  assert.equal(data.org, 'No Kings');
  assert.equal(data.description, 'Join us in Chelsea to get out the vote!');
  assert.equal(data.location, 'Moynihan Station, New York, NY');
  assert.equal(data.url, MOBILIZE.browser_url);
});

test('mobilize: filters and private addresses', async () => {
  const nj = { ...MOBILIZE, location: { ...MOBILIZE.location, region: 'NJ', postal_code: '07030' } };
  assert.equal((await run(mapMobilize, nj, NOW)).skips[0].reason, 'outside NYC');
  assert.equal((await run(mapMobilize, { ...MOBILIZE, is_virtual: true }, NOW)).skips[0].reason, 'virtual / no location');
  const priv = { ...MOBILIZE, address_visibility: 'PRIVATE', location: { ...MOBILIZE.location, venue: 'This event’s address is private. Sign up for more details' } };
  const [{ data }] = (await run(mapMobilize, priv, NOW)).docs.values();
  assert.equal(data.location, 'Address shared after sign-up (New York, NY 10001)');
  const noSlots = { ...MOBILIZE, timeslots: [{ start_date: 1, end_date: 2, is_full: false }] };
  assert.equal((await run(mapMobilize, noSlots, NOW)).skips[0].reason, 'missing/invalid start time');
});

test('NYC zip ranges', () => {
  for (const z of ['10001', '11215', '10301', '10458', '11375', '11694']) assert.ok(isNycZip(z), z);
  for (const z of ['07030', '11550', '10601', '11001', '', undefined]) assert.ok(!isNycZip(z), String(z));
});

test('permits: id includes start (event_id repeats), mapping', async () => {
  assert.equal(permitDocId(PERMIT), 'permit-911516-20261013T0800');
  const [{ data }] = (await run(mapPermit, PERMIT)).docs.values();
  assert.equal(data.categoryId, 'local-culture');
  assert.equal(data.startsAt.toISOString(), '2026-10-13T12:00:00.000Z');
  assert.equal(data.location, 'East 149 Street between Morris Avenue and Park Avenue, Bronx');
  assert.equal(data.url, undefined);
  assert.equal(data.endsAt.toISOString(), '2026-10-13T22:00:00.000Z');
  assert.deepEqual(data.expiresAt, data.endsAt);
  // This fixture's address has no geocode result (stub fails -> null): coordinates are omitted, not zeroed.
  assert.equal(data.latitude, undefined);
  assert.equal(data.longitude, undefined);
  assert.equal((await run(mapPermit, { ...PERMIT, event_type: 'Special Event' })).skips[0].reason, 'event_type not allowlisted (Special Event)');
  // Already ended (by end time, even though it started earlier): skipped before any geocoding.
  const ended = { ...PERMIT, start_date_time: '2026-10-12T06:00:00.000', end_date_time: '2026-10-12T07:00:00.000' };
  assert.equal((await run(mapPermit, ended)).skips[0].reason, 'event already ended');
});

test('collector: end clamped to start, expiresAt = endsAt, NYC-only coordinates', () => {
  const base = { id: 'x', categoryId: 'civic', title: 't', startsAt: new Date('2026-10-13T15:00:00Z') };
  const add = (extra) => {
    const c = new Collector('t', NOW);
    c.add({ ...base, ...extra });
    return c.docs.get('x').data;
  };
  const noEnd = add({});
  assert.deepEqual(noEnd.endsAt, base.startsAt);
  assert.deepEqual(noEnd.expiresAt, base.startsAt);
  const badEnd = add({ endsAt: new Date('2026-10-13T14:00:00Z') }); // before start
  assert.deepEqual(badEnd.endsAt, base.startsAt);
  const good = add({ endsAt: new Date('2026-10-13T17:00:00Z'), latitude: 40.7, longitude: -74.0 });
  assert.equal(good.endsAt.toISOString(), '2026-10-13T17:00:00.000Z');
  assert.deepEqual(good.expiresAt, good.endsAt);
  assert.equal(good.latitude, 40.7);
  const far = add({ latitude: 34.0, longitude: -118.2 }); // outside NYC
  assert.equal(far.latitude, undefined);
  assert.equal(far.longitude, undefined);
});

const doc = (id, extra = {}) => ({
  id,
  data: {
    categoryId: 'local-culture',
    title: id,
    startsAt: new Date('2026-10-13T15:00:00Z'),
    endsAt: new Date('2026-10-13T16:30:00Z'),
    expiresAt: new Date('2026-10-13T16:30:00Z'),
    ...extra,
  },
});
const docMap = (...ds) => new Map(ds.map((d) => [d.id, d]));
const live = (hash = 'x', startsAt = '2026-10-13T15:00:00Z') => ({
  hash,
  startsAt: new Date(startsAt),
  expiresAt: new Date('2026-10-14T00:00:00Z'),
});
const WINDOW_END = new Date('2026-11-01T00:00:00Z');

test('contentHash is stable across key order and changes with content', () => {
  const a = doc('a').data;
  const reordered = Object.fromEntries(Object.entries(a).reverse());
  assert.equal(contentHash(a), contentHash(reordered));
  assert.notEqual(contentHash(a), contentHash({ ...a, title: 'other' }));
  assert.notEqual(contentHash(a), contentHash({ ...a, latitude: 40.7 }));
});

test('planSync: writes only new/changed docs', () => {
  const a = doc('parks-1'), b = doc('parks-2'), c = doc('parks-3');
  const existing = new Map([
    ['parks-1', live(contentHash(a.data))], // unchanged
    ['parks-2', live('stale-hash')], // changed
  ]);
  const plan = planSync(existing, docMap(a, b, c), { now: NOW, windowEnd: WINDOW_END });
  assert.equal(plan.unchanged, 1);
  assert.deepEqual(plan.toWrite.map((d) => d.id), ['parks-2', 'parks-3']);
  assert.equal(plan.toWrite[0].hash, contentHash(b.data));
  assert.deepEqual(plan.toDelete, []);
});

test('planSync: deletes live docs inside the window that the source dropped', () => {
  const keep = doc('parks-1');
  const existing = new Map([
    ['parks-1', live(contentHash(keep.data))],
    ['parks-gone', live()], // cancelled / postponed upstream
    ['parks-later', live('x', '2026-12-25T15:00:00Z')], // beyond the covered window: not judged
    ['parks-ended', { ...live(), expiresAt: new Date('2026-10-01T00:00:00Z') }], // cleanup's job
    ['parks-legacy', { hash: undefined, startsAt: null, expiresAt: null }], // no usable dates: left alone
  ]);
  const plan = planSync(existing, docMap(keep), { now: NOW, windowEnd: WINDOW_END });
  assert.deepEqual(plan.toDelete, ['parks-gone']);
  assert.equal(plan.deleteBlocked, null);
});

test('planSync: guards stop a bad fetch from wiping data', () => {
  const ids = Array.from({ length: 20 }, (_, i) => `parks-${i}`);
  const existing = new Map(ids.map((id) => [id, live()]));
  const few = docMap(doc('parks-0'), doc('parks-1'));
  const opts = { now: NOW, windowEnd: WINDOW_END };
  // Truncated fetch: never delete.
  const trunc = planSync(existing, few, { ...opts, complete: false });
  assert.deepEqual(trunc.toDelete, []);
  assert.match(trunc.deleteBlocked, /truncated/);
  // Empty fetch: never delete.
  assert.match(planSync(existing, new Map(), opts).deleteBlocked, /no documents/);
  // Deleting 18 of 20 (>50%) is blocked unless forced.
  const big = planSync(existing, few, opts);
  assert.deepEqual(big.toDelete, []);
  assert.equal(big.wouldDelete, 18);
  assert.match(big.deleteBlocked, /--force-reconcile/);
  assert.equal(planSync(existing, few, { ...opts, force: true }).toDelete.length, 18);
  // A small, ordinary cleanup goes through.
  const most = docMap(...ids.slice(0, 18).map((id) => doc(id)));
  assert.deepEqual(planSync(existing, most, opts).toDelete, ['parks-18', 'parks-19']);
});

test('syncSource: hashed writes, deletes dropped optional fields, deletes stale docs', async () => {
  const sets = [], dels = [];
  let commits = 0;
  const DELETE = Symbol('delete');
  const stored = [
    { id: 'parks-0', v: { contentHash: 'old', startsAt: { toDate: () => new Date('2026-10-13T15:00:00Z') }, expiresAt: { toDate: () => new Date('2026-10-14T00:00:00Z') } } },
    { id: 'parks-gone', v: { contentHash: 'old', startsAt: { toDate: () => new Date('2026-10-13T15:00:00Z') }, expiresAt: { toDate: () => new Date('2026-10-14T00:00:00Z') } } },
  ];
  let range;
  const col = {
    where(_f, op, v) { (range ??= {})[op] = v; return col; },
    select() { return col; },
    get: async () => ({ docs: stored.map((d) => ({ id: d.id, data: () => d.v })) }),
    doc: (id) => ({ id }),
  };
  const db = {
    collection: () => col,
    batch: () => ({ set: (ref, data, opts) => sets.push({ ref, data, opts }), delete: (ref) => dels.push(ref.id), commit: async () => { commits++; } }),
  };
  const client = {
    db,
    Timestamp: { fromDate: (d) => ({ ts: d.toISOString() }) },
    FieldValue: { serverTimestamp: () => 'SERVER_TS', delete: () => DELETE },
    FieldPath: { documentId: () => '__name__' },
  };
  const res = await syncSource(client, { prefix: 'parks-', docs: docMap(doc('parks-0')), now: NOW, windowEnd: WINDOW_END });
  assert.deepEqual(range, { '>=': 'parks-', '<': 'parks.' }); // ID-prefix range query
  assert.deepEqual(res, { written: 1, unchanged: 0, deleted: 1, deleteBlocked: null });
  assert.deepEqual(dels, ['parks-gone']);
  assert.equal(commits, 1);
  const [{ data, opts }] = sets;
  assert.deepEqual(opts, { merge: true });
  assert.deepEqual(data.startsAt, { ts: '2026-10-13T15:00:00.000Z' });
  assert.deepEqual(data.expiresAt, { ts: '2026-10-13T16:30:00.000Z' });
  assert.equal(data.contentHash, contentHash(doc('parks-0').data));
  assert.equal(data.updatedAt, 'SERVER_TS');
  // Optional fields the source did not provide are removed, not left stale.
  for (const f of ['latitude', 'longitude', 'action', 'spots', 'url']) assert.equal(data[f], DELETE, f);
});

test('syncSource batches large writes', async () => {
  let commits = 0;
  const col = { where: () => col, select: () => col, get: async () => ({ docs: [] }), doc: (id) => ({ id }) };
  const db = { collection: () => col, batch: () => ({ set() {}, delete() {}, commit: async () => { commits++; } }) };
  const client = { db, Timestamp: { fromDate: (d) => d }, FieldValue: { serverTimestamp: () => 0, delete: () => 0 }, FieldPath: { documentId: () => '' } };
  const docs = docMap(...Array.from({ length: 850 }, (_, i) => doc(`parks-${i}`)));
  const res = await syncSource(client, { prefix: 'parks-', docs, now: NOW, windowEnd: WINDOW_END });
  assert.equal(res.written, 850);
  assert.equal(commits, 3);
});

test('collector.dedupe keeps the lowest id of identical listings only', () => {
  const c = new Collector('t', NOW);
  const base = { categoryId: 'cause-action', title: 'Phone bank', org: 'X', location: 'Bronx', startsAt: new Date('2026-10-13T15:00:00Z') };
  c.add({ ...base, id: 'm-2' });
  c.add({ ...base, id: 'm-1', title: ' phone  BANK ' }); // same event, messy text
  c.add({ ...base, id: 'm-3', location: 'Queens' }); // different place: a different event
  c.dedupe();
  assert.deepEqual([...c.docs.keys()].sort(), ['m-1', 'm-3']);
  assert.equal(c.skips[0].reason, 'duplicate listing');
});

test('parks: ongoing exhibits are skipped; recurring series collapse to the next date', async () => {
  assert.equal((await run(mapParks, { ...PARK, title: 'Ongoing Museum Exhibit: Voices' })).skips[0].reason, 'ongoing exhibit/program');
  const c = new Collector('parks', NOW);
  const at = (guid, day, extra = {}) => mapParks({ ...PARK, guid, title: 'Zumba', starttime: `2026-10-${day}T11:00:00.000`, endtime: `2026-10-${day}T12:00:00.000`, ...extra }, c);
  await at('3', '20');
  await at('1', '13');
  await at('2', '14', { location: 'Another Rec Center' }); // same title, other place: its own series
  collapseSeries(c);
  assert.deepEqual([...c.docs.keys()].sort(), ['parks-1', 'parks-2']);
  assert.equal(c.skips.at(-1).reason, 'recurring series (next occurrence kept)');
});

test('parks: geocodes the park name when the dataset has no coordinates', async () => {
  const [{ data }] = (await run(mapParks, { ...PARK, coordinates: null, parknames: 'Test Park' })).docs.values();
  assert.equal(data.latitude, 40.7);
  assert.equal(data.longitude, -73.95);
});

test('mobilize: geocodes a missing pin; private addresses only get the ZIP centroid', async () => {
  const [{ data }] = (await run(mapMobilize, MOBILIZE, NOW)).docs.values();
  assert.equal(data.latitude, 40.7506); // street address geocoded
  const bronx = { ...MOBILIZE, address_visibility: 'PRIVATE', location: { ...MOBILIZE.location, venue: 'Address is private', address_lines: ['12 Secret St'], postal_code: '11120' } };
  const [{ data: priv }] = (await run(mapMobilize, bronx, NOW)).docs.values();
  assert.equal(priv.latitude, 40.81); // from "11120, New York, NY", never the street
  const given = { ...MOBILIZE, location: { ...MOBILIZE.location, location: { latitude: 40.6, longitude: -73.9 } } };
  assert.equal([...(await run(mapMobilize, given, NOW)).docs.values()][0].data.latitude, 40.6); // theirs wins
});

test('getDb rejects missing / malformed credentials without touching the network', async () => {
  const { getDb, hasCredentials } = await import('../src/lib/firestore.js');
  assert.equal(hasCredentials({}), false);
  await assert.rejects(getDb({}), /No Firebase credentials/);
  await assert.rejects(getDb({ FIREBASE_SERVICE_ACCOUNT: '{nope' }), /not valid JSON/);
});

// ── Approved submissions ────────────────────────────────────────────────────

const ts = (iso) => ({ toDate: () => new Date(iso) }); // Firestore Timestamp stand-in
const SUBMISSION = {
  title: '  Park cleanup ',
  categoryId: 'neighborhood',
  org: 'Friends of the Park',
  location: 'Central Park',
  description: 'Bring gloves.',
  url: '',
  startsAt: ts('2026-10-20T14:00:00Z'),
  hasTime: true,
  submissionType: 'hosted',
  submitterUid: 'host1',
  status: 'approved',
  rsvpRequired: true,
  capacity: 25,
  rsvpQuestions: ['Dietary needs?', '  ', 'T-shirt size?'],
};

test('submissions: approved hosted event maps with host and RSVP fields', async () => {
  const { mapSubmission } = await import('../src/sources/submissions.js');
  const { id, data } = mapSubmission('sub123', SUBMISSION, NOW);
  assert.equal(id, 'sub123'); // same id as the submission, so the guest list finds it
  assert.equal(data.title, 'Park cleanup');
  assert.equal(data.hostUid, 'host1');
  assert.equal(data.rsvpRequired, true);
  assert.equal(data.capacity, 25);
  assert.deepEqual(data.rsvpQuestions, ['Dietary needs?', 'T-shirt size?']);
  assert.equal(data.startsAt.toISOString(), '2026-10-20T14:00:00.000Z');
  assert.equal(data.expiresAt.toISOString(), '2026-10-20T17:00:00.000Z'); // +3h for timed
  assert.equal(data.url, undefined); // empty link left out
  assert.equal('rsvpCount' in data, false); // the writer decides, so re-syncs never reset it
  // never copied: review/personal fields
  for (const k of ['submitterUid', 'status', 'submittedAt', 'submissionType']) assert.equal(k in data, false);
});

test('submissions: found events have no host; RSVPs-off has no RSVP settings', async () => {
  const { mapSubmission } = await import('../src/sources/submissions.js');
  const found = mapSubmission('f1', { ...SUBMISSION, submissionType: 'found', url: 'https://x.org' }, NOW).data;
  assert.equal(found.hostUid, undefined);
  assert.equal(found.rsvpRequired, undefined);
  assert.equal(found.url, 'https://x.org');
  const off = mapSubmission('h2', { ...SUBMISSION, rsvpRequired: undefined, capacity: undefined, rsvpQuestions: undefined }, NOW).data;
  assert.equal(off.hostUid, 'host1');
  assert.equal(off.rsvpRequired, false);
  assert.equal(off.capacity, undefined);
  assert.equal(off.rsvpQuestions, undefined);
});

test('submissions: skips pending, bad, and past ones; date-only lasts the day', async () => {
  const { mapSubmission } = await import('../src/sources/submissions.js');
  assert.deepEqual(mapSubmission('a', { ...SUBMISSION, status: 'pending' }, NOW), { skip: 'not approved' });
  assert.deepEqual(mapSubmission('b', { ...SUBMISSION, categoryId: 'nope' }, NOW), { skip: 'bad category' });
  assert.deepEqual(mapSubmission('c', { ...SUBMISSION, title: '  ' }, NOW), { skip: 'missing title' });
  assert.deepEqual(mapSubmission('d', { ...SUBMISSION, startsAt: null }, NOW), { skip: 'missing/invalid start time' });
  assert.deepEqual(mapSubmission('e', { ...SUBMISSION, startsAt: ts('2026-10-12T08:00:00Z') }, NOW), { skip: 'past event' });
  // Date-only, started 10h before NOW: still listed until the day is over.
  const dateOnly = mapSubmission('f', { ...SUBMISSION, hasTime: false, startsAt: ts('2026-10-12T02:00:00Z') }, NOW);
  assert.equal(dateOnly.data.hasTime, false);
  assert.equal(dateOnly.data.expiresAt.toISOString(), '2026-10-13T02:00:00.000Z');
});

test('publishApprovedSubmissions: merges, adds rsvpCount only for new events', async () => {
  const { publishApprovedSubmissions } = await import('../src/lib/firestore.js');
  const { mapSubmission } = await import('../src/sources/submissions.js');
  const subs = {
    newOne: SUBMISSION,
    existing: { ...SUBMISSION, title: 'Renamed cleanup' },
    old: { ...SUBMISSION, startsAt: ts('2026-01-01T12:00:00Z') },
  };
  let queried;
  const sets = [];
  const db = {
    collection: (name) => ({
      where: (field, op, value) => {
        queried = { name, field, op, value };
        return {
          get: async () => ({
            docs: Object.entries(subs).map(([id, d]) => ({ id, data: () => d })),
          }),
        };
      },
      doc: (id) => ({ name, id }),
    }),
    getAll: async (...refs) => refs.map((r) => ({ exists: r.id === 'existing' })),
    batch: () => ({
      set: (ref, data, opts) => sets.push({ ref, data, opts }),
      commit: async () => {},
    }),
  };
  const Timestamp = { fromDate: (d) => ({ ts: d.toISOString() }) };
  const { published, skips } = await publishApprovedSubmissions({ db, Timestamp }, mapSubmission, NOW);

  assert.deepEqual(queried, { name: 'submissions', field: 'status', op: '==', value: 'approved' });
  assert.equal(published, 2);
  assert.deepEqual(skips, [{ reason: 'past event', ref: 'old' }]);
  const byId = Object.fromEntries(sets.map((s) => [s.ref.id, s]));
  assert.equal(byId.newOne.ref.name, 'events');
  assert.deepEqual(byId.newOne.opts, { merge: true });
  assert.equal(byId.newOne.data.rsvpCount, 0);
  assert.equal('rsvpCount' in byId.existing.data, false); // keeps the people already going
  assert.equal(byId.existing.data.title, 'Renamed cleanup');
  assert.deepEqual(byId.newOne.data.expiresAt, { ts: '2026-10-20T17:00:00.000Z' });
});
