import { Collector } from "../lib/collector.js";
import { fetchJson } from "../lib/http.js";
import { cleanText, truncate } from "../lib/text.js";
import { parseNyLocalIso } from "../lib/time.js";
import geocode from "../lib/geocode.js";

const ENDPOINT = "https://data.cityofnewyork.us/resource/w3wp-dpdi.json";

/** Parks' own "Volunteer" tag = stewardship work (cleanups, plantings). Everything else is programming. */
function categoryFor(categories) {
   return /(^|\|)\s*Volunteer\s*(\||$)/i.test(categories ?? "")
      ? "neighborhood"
      : "local-culture";
}

export async function mapParks(e, collector) {
   const id = `parks-${e.guid}`;
   const title = cleanText(e.title);

   if (/^ongoing\b/i.test(title)) {
      return (
         collector.fetched++,
         collector.skip("ongoing exhibit/program", `${id} ${title}`)
      );
   }
   if (/^cancel+ed\b/i.test(title)) {
      return (
         collector.fetched++,
         collector.skip("cancelled", `${id} ${title}`)
      );
   }
   const tags = cleanText(e.categories)
      .split("|")
      .map((s) => s.trim())
      .filter(Boolean);
   const description =
      cleanText(e.description) ||
      (tags.length
         ? `Free NYC Parks event: ${tags.join(", ")}.`
         : "Free NYC Parks event.");
   const link = e.link?.url
      ? String(e.link.url).replace(/^http:\/\//, "https://")
      : undefined;
   let [lat, lng] = String(e.coordinates ?? "")
      .split(",")
      .map((s) => parseFloat(s));
   // Some records have no coordinates: fall back to geocoding the park's name.
   // Only after the skips above, and only when the dataset gave us nothing usable
   // (the Collector rejects non-NYC values, so bad ones are retried here too).
   const startsAt = parseNyLocalIso(e.starttime);
   if (
      startsAt &&
      !(
         Number.isFinite(lat) &&
         Number.isFinite(lng) &&
         lat > 40.4 &&
         lat < 41 &&
         lng > -74.4 &&
         lng < -73.6
      )
   ) {
      const place = cleanText(e.parknames) || cleanText(e.location);
      const geo = place && (await geocode(`${place}, New York, NY`));
      if (geo) ({ latitude: lat, longitude: lng } = geo);
   }
   collector.add({
      id,
      categoryId: categoryFor(e.categories),
      title,
      org: "NYC Parks",
      location: cleanText(e.location) || cleanText(e.parknames),
      description: truncate(description, 600),
      startsAt,
      endsAt: parseNyLocalIso(e.endtime),
      action: e.registration_url?.url ? "Register" : undefined,
      url: link,
      latitude: lat,
      longitude: lng,
   });
}

const DIAG_HEADERS = [
   "server",
   "via",
   "x-cache",
   "x-amz-cf-id",
   "x-amz-cf-pop",
   "content-type",
   "allow",
   "location",
];

async function logParksHttpError(res, { attempt, url }) {
   const headers = Object.fromEntries(
      DIAG_HEADERS.filter((h) => res.headers.has(h)).map((h) => [
         h,
         res.headers.get(h),
      ]),
   );
   let body = "";
   try {
      body = (await res.text()).slice(0, 500).replace(/\s+/g, " ").trim();
   } catch (err) {
      body = `<unreadable: ${err.message}>`;
   }
   console.error(
      `[parks-diag] attempt=${attempt + 1} status=${res.status} statusText=${JSON.stringify(res.statusText)} ` +
         `requested=${url} finalUrl=${res.url ? new URL(res.url).origin + new URL(res.url).pathname : ""} ` +
         `redirected=${res.redirected}\n[parks-diag] headers=${JSON.stringify(headers)}\n[parks-diag] body=${JSON.stringify(body)}`,
   );
}

/**
 * Parks lists a weekly class as one record per date, so ~3/4 of the feed is the same
 * handful of series repeated. Keep only the next occurrence of each (same title and
 * place); the rest reappear automatically once the earlier one has passed.
 */
export function collapseSeries(collector) {
   const key = (d) =>
      `${d.title}|${d.location}`.toLowerCase().replace(/\s+/g, " ");
   const next = new Map(); // key -> { id, startsAt }
   for (const [id, { data }] of collector.docs) {
      const k = key(data);
      const cur = next.get(k);
      if (!cur || data.startsAt < cur.startsAt)
         next.set(k, { id, startsAt: data.startsAt });
   }
   for (const [id, { data }] of [...collector.docs]) {
      const keep = next.get(key(data)).id;
      if (keep !== id) {
         collector.docs.delete(id);
         collector.skip(
            "recurring series (next occurrence kept)",
            `${id} ${data.title}`,
         );
      }
   }
}

export async function fetchParks({ now }) {
   const url = new URL(ENDPOINT);
   url.searchParams.set("$limit", "5000");
   const items = await fetchJson(url.toString(), {
      onHttpError: logParksHttpError,
   });
   if (!Array.isArray(items)) throw new Error("Parks: expected a JSON array");
   const c = new Collector("parks", now);
   for (const e of items) await mapParks(e, c);
   collapseSeries(c);
   c.dedupe();
   // The dataset is one fixed window and we read all of it, so coverage ends at the
   // last start time it contains (not now + --days).
   const starts = items
      .map((e) => parseNyLocalIso(e.starttime))
      .filter(Boolean);
   if (starts.length) c.windowEnd = new Date(Math.max(...starts));
   return c;
}
