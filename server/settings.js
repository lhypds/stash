import fs from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import { STORES } from "./stores.js";
import { isValidIpRule, ipInList } from "./utils/ip.js";

const DATA_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "data");
const settingsFile = (username) => path.join(DATA_DIR, "users", username, "settings.json");

// Search engines behind the "apps" and "skills" stores, individually
// toggleable so e.g. Google Play results can be turned off without hiding the
// App Store too.
const SEARCH_ENGINES = ["app_store", "google_play", "skills_dot_sh"];

const DEFAULT_SETTINGS = {
  stores: Object.fromEntries(Object.keys(STORES).map((s) => [s, true])),
  search: Object.fromEntries(SEARCH_ENGINES.map((k) => [k, true])),
  // Hide nsfw items. On (the default), they're never listed; off, they are —
  // from anywhere, or only from safeIPs when useSafeIPs is on.
  hideNsfw: true,
  // Narrow where nsfw items are listed to safeIPs: on, a viewer at any other
  // address never sees them, whatever hideNsfw says. Off, hideNsfw alone decides.
  useSafeIPs: false,
  // The only addresses nsfw items are listed from while useSafeIPs is on, as IP
  // literals or CIDR ranges. Ignored while useSafeIPs is off.
  safeIPs: [],
  // The password the account is signed into with, as it was typed. Empty means
  // one has still to be chosen, which is what the first step of signing in reads
  // it as, and what an account opened before there were passwords has.
  // Plain text, deliberately. There is no reset link and no address on file to
  // send one to: whoever forgets theirs writes to the administrator (see
  // VITE_ADMIN_EMAIL), who reads this field and sets a new one — and a hash would
  // make that the one thing the administrator cannot do.
  password: "",
};

// settings.safeIPs as a list of rules: trimmed, with blanks and non-strings
// dropped. A rule that doesn't parse is deliberately *kept* — it never matches
// either way, and kept, the user can still see the typo in the settings editor
// instead of wondering why an address that should see nsfw items doesn't.
const readSafeIPs = (value) =>
  Array.isArray(value)
    ? value.filter((rule) => typeof rule === "string").map((rule) => rule.trim()).filter(Boolean)
    : [];

export async function userExists(username) {
  try {
    await fs.access(settingsFile(username));
    return true;
  } catch {
    return false;
  }
}

// Load a user's settings, normalized to the current shape: defaults filled in,
// the password coerced to a valid type, and the store map rebuilt from the
// known stores so renamed/removed keys don't linger. Rewrites the file when
// normalization changed anything, and creates it for a brand-new user.
export async function ensureSettings(username) {
  let existing = null;
  try {
    existing = JSON.parse(await fs.readFile(settingsFile(username), "utf8"));
  } catch {
    existing = null;
  }
  // Three older shapes are settled here, so the first read of an old file tidies
  // it. isLocked and a second password were the stash lock, which is gone — an
  // account is got into with the password below and there is nothing further to
  // bolt — and while that lock held the shorter name, the login password was
  // written as loginPassword. A file carrying both keys means the login one is
  // loginPassword; one carrying only `password` has already been through here.
  // The third is the nsfw toggle, which used to be written the other way round
  // as `nsfw` (true meaning shown): it carries over as its opposite, unless the
  // file already has a hideNsfw to go by.
  const carried = { ...(existing || {}) };
  delete carried.isLocked;
  delete carried.loginPassword;
  delete carried.nsfw;
  let hideNsfw =
    typeof existing?.hideNsfw === "boolean" ? existing.hideNsfw : typeof existing?.nsfw === "boolean" ? !existing.nsfw : true;
  // safeIPs used to be an exception to hiding — nsfw items hidden, except from
  // those addresses — where it is now a limit on showing, switched on by
  // useSafeIPs. A file from before useSafeIPs that hid them with addresses
  // listed keeps what it did: shown, but only from those addresses.
  let useSafeIPs = existing?.useSafeIPs;
  if (typeof useSafeIPs !== "boolean") {
    useSafeIPs = hideNsfw && readSafeIPs(existing?.safeIPs).length > 0;
    if (useSafeIPs) hideNsfw = false;
  }
  const password = existing?.loginPassword ?? existing?.password;
  const merged = {
    ...DEFAULT_SETTINGS,
    ...carried,
    password: typeof password === "string" ? password : "",
    stores: Object.fromEntries(Object.keys(STORES).map((s) => [s, existing?.stores?.[s] ?? true])),
    search: Object.fromEntries(SEARCH_ENGINES.map((k) => [k, existing?.search?.[k] ?? true])),
    hideNsfw,
    useSafeIPs,
    safeIPs: readSafeIPs(existing?.safeIPs),
  };
  if (JSON.stringify(merged) !== JSON.stringify(existing)) await writeSettings(username, merged);
  return merged;
}

// Persist a settings object verbatim (caller is responsible for its shape).
export async function writeSettings(username, settings) {
  const file = settingsFile(username);
  await fs.mkdir(path.dirname(file), { recursive: true });
  await fs.writeFile(file, JSON.stringify(settings, null, 2) + "\n");
}

// Whether nsfw items should be listed for a viewer at `ip`. hideNsfw on means
// they never are. Off, they're listed — from anywhere, or with useSafeIPs on
// only from one of settings.safeIPs, so a stash that's fine to open at home
// stays clean on the office network without flipping the toggle back and
// forth. Anything but an explicit hideNsfw false hides, so a missing or stray
// value fails closed.
export function nsfwVisibleFrom(settings, ip) {
  if (settings?.hideNsfw !== false) return false;
  if (settings?.useSafeIPs !== true) return true;
  return ipInList(ip, readSafeIPs(settings?.safeIPs));
}

// Whether a settings object's safeIPs is one this server can act on — used to
// reject a bad rule as it's saved instead of quietly dropping it on the next
// read. Absent is fine; present has to be an array of usable rules.
export const safeIPsAcceptable = (value) =>
  value === undefined || (Array.isArray(value) && value.every((rule) => typeof rule === "string" && isValidIpRule(rule)));

// Constant-time comparison for the login password.
export function passwordsMatch(a, b) {
  const left = Buffer.from(String(a));
  const right = Buffer.from(String(b));
  return left.length === right.length && crypto.timingSafeEqual(left, right);
}
