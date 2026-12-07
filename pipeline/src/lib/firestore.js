import { createHash } from "node:crypto";
import { existsSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { ConfigError } from "./collector.js";

const PIPELINE_DIR = fileURLToPath(new URL("../../", import.meta.url));

/** A relative key path in .env means "relative to pipeline/", whatever the cwd is. */
function resolveKeyPath(p) {
   const abs = resolve(PIPELINE_DIR, p);
   if (!existsSync(abs))
      throw new ConfigError(
         `GOOGLE_APPLICATION_CREDENTIALS file not found: ${abs}`,
      );
   return abs;
}

const BATCH_SIZE = 400; // Firestore's limit is 500 writes per batch

/** True when some form of Admin credentials is configured (no network). */
export function hasCredentials(env = process.env) {
   return Boolean(
      env.FIREBASE_SERVICE_ACCOUNT || env.GOOGLE_APPLICATION_CREDENTIALS,
   );
}

/**
 * Initialises the Admin SDK from FIREBASE_SERVICE_ACCOUNT (the key's JSON) or,
 * failing that, GOOGLE_APPLICATION_CREDENTIALS (path to the key file).
 * firebase-admin is imported lazily so --dry-run never loads it.
 */
export async function getDb(env = process.env) {
   if (!hasCredentials(env)) {
      throw new ConfigError(
         "No Firebase credentials: set FIREBASE_SERVICE_ACCOUNT (JSON) or GOOGLE_APPLICATION_CREDENTIALS (file path)",
      );
   }
   const [
      { initializeApp, cert, applicationDefault, getApps },
      { getFirestore, Timestamp, FieldValue, FieldPath },
   ] = await Promise.all([
      import("firebase-admin/app"),
      import("firebase-admin/firestore"),
   ]);
   if (!getApps().length) {
      if (env.FIREBASE_SERVICE_ACCOUNT) {
         let key;
         try {
            key = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT);
         } catch {
            throw new ConfigError("FIREBASE_SERVICE_ACCOUNT is not valid JSON");
         }
         initializeApp({ credential: cert(key) });
      } else {
         process.env.GOOGLE_APPLICATION_CREDENTIALS = resolveKeyPath(
            env.GOOGLE_APPLICATION_CREDENTIALS,
         );
         initializeApp({ credential: applicationDefault() });
      }
   }
   return { db: getFirestore(), Timestamp, FieldValue, FieldPath };
}

// Fields a source may legitimately stop providing. With set(merge) an absent field
// is left untouched, so a coordinate or link that disappears upstream would live on
// in Firestore forever; these are explicitly deleted when the source omits them.
const OPTIONAL_FIELDS = ["latitude", "longitude", "action", "spots", "url"];

/** Stable fingerprint of what the pipeline would write; lets unchanged docs be skipped. */
export function contentHash(data) {
   const stable = Object.keys(data)
      .sort()
      .map((k) => [k, data[k] instanceof Date ? data[k].toISOString() : data[k]]);
   return createHash("sha1").update(JSON.stringify(stable)).digest("hex");
}

/**
 * Pure planning step: what to write and what to delete for one source.
 * @param existing Map<id, {hash, startsAt: Date|null, expiresAt: Date|null}>  docs already in Firestore
 * @param docs     Map<id, {id, data}>  what the source returned this run
 * @returns {{toWrite, unchanged, toDelete, deleteBlocked}}
 */
export function planSync(existing, docs, { now, windowEnd, complete = true, maxDeleteFraction = 0.5, force = false }) {
   const toWrite = [];
   let unchanged = 0;
   for (const doc of docs.values()) {
      const hash = contentHash(doc.data);
      if (existing.get(doc.id)?.hash === hash) unchanged++;
      else toWrite.push({ ...doc, hash });
   }

   // Delete only docs that are live, inside the span this fetch actually covered, and
   // missing from it. Already-ended docs are deleteExpiredEvents' job.
   const inWindow = [...existing].filter(
      ([, e]) =>
         e.expiresAt && e.expiresAt >= now && e.startsAt && e.startsAt <= windowEnd,
   );
   const toDelete = inWindow.filter(([id]) => !docs.has(id)).map(([id]) => id);

   let deleteBlocked = null;
   if (toDelete.length) {
      if (!complete) deleteBlocked = "fetch was truncated or limited";
      else if (!docs.size) deleteBlocked = "source returned no documents";
      else if (
         !force &&
         toDelete.length > 5 &&
         toDelete.length > inWindow.length * maxDeleteFraction
      )
         deleteBlocked = `would delete ${toDelete.length} of ${inWindow.length} live docs (> ${maxDeleteFraction * 100}%); rerun with --force-reconcile if that is expected`;
   }
   return { toWrite, unchanged, toDelete: deleteBlocked ? [] : toDelete, deleteBlocked, wouldDelete: toDelete.length };
}

function toPayload({ data, hash }, { Timestamp, FieldValue }) {
   const payload = {
      ...data,
      startsAt: Timestamp.fromDate(data.startsAt),
      endsAt: Timestamp.fromDate(data.endsAt),
      expiresAt: Timestamp.fromDate(data.expiresAt),
      contentHash: hash,
      updatedAt: FieldValue.serverTimestamp(),
   };
   for (const f of OPTIONAL_FIELDS) if (!(f in data)) payload[f] = FieldValue.delete();
   return payload;
}

async function commitInBatches(db, ops) {
   for (let i = 0; i < ops.length; i += BATCH_SIZE) {
      const batch = db.batch();
      for (const op of ops.slice(i, i + BATCH_SIZE)) op(batch);
      await batch.commit();
   }
}

/** The docs already stored for one source, found by document-ID prefix ("parks-"). */
async function loadExisting({ db, FieldPath }, prefix) {
   const end = prefix.slice(0, -1) + String.fromCharCode(prefix.charCodeAt(prefix.length - 1) + 1);
   const snap = await db
      .collection("events")
      .where(FieldPath.documentId(), ">=", prefix)
      .where(FieldPath.documentId(), "<", end)
      .select("contentHash", "startsAt", "expiresAt")
      .get();
   return new Map(
      snap.docs.map((d) => {
         const v = d.data();
         return [d.id, { hash: v.contentHash, startsAt: v.startsAt?.toDate?.() ?? null, expiresAt: v.expiresAt?.toDate?.() ?? null }];
      }),
   );
}

/**
 * Brings one source's documents in Firestore in line with this run:
 *   - writes only new/changed docs (content hash), deleting optional fields the source dropped
 *   - deletes live docs in the covered window that the source no longer returns
 *     (cancelled, postponed, deduped, filtered out), with safety guards (see planSync)
 */
export async function syncSource(client, { prefix, docs, now, windowEnd, complete = true, force = false }) {
   const existing = await loadExisting(client, prefix);
   const plan = planSync(existing, docs, { now, windowEnd, complete, force });
   const { db } = client;
   await commitInBatches(db, [
      ...plan.toWrite.map((doc) => (batch) =>
         batch.set(db.collection("events").doc(doc.id), toPayload(doc, client), { merge: true })),
      ...plan.toDelete.map((id) => (batch) => batch.delete(db.collection("events").doc(id))),
   ]);
   return {
      written: plan.toWrite.length,
      unchanged: plan.unchanged,
      deleted: plan.toDelete.length,
      deleteBlocked: plan.deleteBlocked,
   };
}

export async function deleteExpiredEvents({ db, Timestamp }, now = new Date()) {
   const snapshot = await db
      .collection("events")
      .where("expiresAt", "<", Timestamp.fromDate(now))
      .get();

   let deleted = 0;

   for (let i = 0; i < snapshot.docs.length; i += BATCH_SIZE) {
      const batch = db.batch();

      for (const doc of snapshot.docs.slice(i, i + BATCH_SIZE)) {
         batch.delete(doc.ref);
      }

      await batch.commit();
      deleted += Math.min(BATCH_SIZE, snapshot.docs.length - i);
   }

   return deleted;
}

/**
 * Copies approved submissions into `events` (same document id). Existing
 * events are merged so the RSVP count is kept; new ones start at rsvpCount 0.
 * `map` is mapSubmission from sources/submissions.js.
 * @returns {{published: number, skips: {reason: string, ref: string}[]}}
 */
export async function publishApprovedSubmissions(
   { db, Timestamp },
   map,
   now = new Date(),
) {
   const snapshot = await db
      .collection("submissions")
      .where("status", "==", "approved")
      .get();

   const skips = [];
   const docs = [];
   for (const doc of snapshot.docs) {
      const out = map(doc.id, doc.data(), now);
      if (out.skip) skips.push({ reason: out.skip, ref: doc.id });
      else docs.push(out);
   }

   let published = 0;
   for (let i = 0; i < docs.length; i += BATCH_SIZE) {
      const chunk = docs.slice(i, i + BATCH_SIZE);
      const refs = chunk.map(({ id }) => db.collection("events").doc(id));
      const existing = await db.getAll(...refs);
      const batch = db.batch();
      chunk.forEach(({ data }, j) => {
         const payload = {
            ...data,
            startsAt: Timestamp.fromDate(data.startsAt),
            endsAt: Timestamp.fromDate(data.endsAt),
            expiresAt: Timestamp.fromDate(data.expiresAt),
         };
         if (!existing[j].exists) payload.rsvpCount = 0;
         batch.set(refs[j], payload, { merge: true });
      });
      await batch.commit();
      published += chunk.length;
   }
   return { published, skips };
}
