export const CATEGORY_IDS = [
   "civic",
   "direct-service",
   "neighborhood",
   "cause-action",
   "local-culture",
   "mutual-aid",
];
const isNycCoord = (lat, lng) =>
   Number.isFinite(lat) &&
   Number.isFinite(lng) &&
   lat > 40.4 &&
   lat < 41.0 &&
   lng > -74.4 &&
   lng < -73.6;
/** Thrown when a source can't run because of missing configuration (e.g. a token). */
export class ConfigError extends Error {}

/**
 * Gathers the normalized documents and the skip log for one source.
 * `add` is the single place that enforces the schema rules, so every source
 * gets the same validation: category, title, start time, not already over.
 */
export class Collector {
   constructor(source, now) {
      this.source = source;
      this.now = now;
      this.fetched = 0;
      this.docs = new Map(); // id -> { id, data }
      this.skips = []; // { reason, ref }
      // Reconcile bookkeeping (see syncSource): docs in Firestore for this source that
      // start at or before `windowEnd` but are absent from `docs` get deleted, but only
      // when the fetch was `complete`. A source sets complete=false when it knows it
      // saw a truncated result (API cap, page cap) so a short fetch never deletes data.
      this.windowEnd = null; // Date; index.js falls back to now + --days
      this.complete = true;
   }

   skip(reason, ref = "") {
      this.skips.push({ reason, ref: String(ref) });
   }

   /** @returns {boolean} whether the document was accepted */
   add({
      id,
      categoryId,
      title,
      org,
      location,
      description,
      startsAt,
      endsAt,
      action,
      spots,
      url,
      latitude,
      longitude,
   }) {
      this.fetched++;
      const ref = `${id ?? "?"} ${title ?? ""}`.trim();
      if (!CATEGORY_IDS.includes(categoryId))
         throw new Error(`bad categoryId "${categoryId}" for ${ref}`);
      if (!title) return (this.skip("missing title", ref), false);
      if (!(startsAt instanceof Date) || Number.isNaN(startsAt.getTime())) {
         return (this.skip("missing/invalid start time", ref), false);
      }
      const end =
         endsAt instanceof Date && endsAt >= startsAt ? endsAt : startsAt;
      if (end < this.now) return (this.skip("past event", ref), false);
      if (this.docs.has(id))
         return (this.skip("duplicate id in feed", ref), false);

      const data = {
         categoryId,
         title,
         org: org ?? "",
         location: location ?? "",
         description: description ?? "",
         startsAt,
         endsAt: end,
         expiresAt: end,
      };
      if (action) data.action = action;
      if (Number.isFinite(spots)) data.spots = spots;
      if (url) data.url = url;
      if (isNycCoord(latitude, longitude)) {
         data.latitude = latitude;
         data.longitude = longitude;
      }
      this.docs.set(id, { id, data });
      return true;
   }

   /**
    * Drops documents that are the same event listed twice under different ids
    * (same title, organizer, start and place). Keeps the lowest id so the choice is
    * stable between runs; the dropped ones are logged like any other skip.
    */
   dedupe() {
      const norm = (s) => String(s ?? "").toLowerCase().replace(/\s+/g, " ").trim();
      const seen = new Map(); // key -> kept id
      const ids = [...this.docs.keys()].sort();
      for (const id of ids) {
         const { data } = this.docs.get(id);
         const key = [
            norm(data.title),
            data.startsAt.getTime(),
            norm(data.org),
            norm(data.location),
         ].join("|");
         if (seen.has(key)) {
            this.docs.delete(id);
            this.skip("duplicate listing", `${id} (same as ${seen.get(key)})`);
         } else seen.set(key, id);
      }
   }

   /** Counts per reason, most common first. */
   skipSummary() {
      const m = new Map();
      for (const s of this.skips) m.set(s.reason, (m.get(s.reason) ?? 0) + 1);
      return [...m].sort((a, b) => b[1] - a[1]);
   }
}
