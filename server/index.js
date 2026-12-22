import express from "express";
import fs from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";
import { Readable } from "node:stream";
import { fileURLToPath } from "node:url";
import { ZipArchive } from "archiver";
import sharp from "sharp";
import { ProxyAgent, setGlobalDispatcher } from "undici";
import { captureFullPage } from "./utils/screenshot.js";
import {
  STORES,
  SHOT_STORES,
  ITEM_ID_RE,
  UA,
  urlStoreFor,
  isBlockedHost,
  isNsfwUrl,
  searchSources,
  analyzeSource,
  unanalyzedItem,
  backfillSkillMeta,
  noteTitle,
  saveNoteImage,
  noteImages,
  MAX_NOTE_IMAGES,
} from "./stores.js";
import {
  ensureSettings,
  writeSettings,
  passwordsMatch,
  userExists,
  nsfwVisibleFrom,
  safeIPsAcceptable,
} from "./settings.js";
import { clientIp } from "./utils/ip.js";
import { aiEnabled, generateNoteAI } from "../src/ai/index.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");
const DATA_DIR = path.join(ROOT, "data");
const DIST_DIR = path.join(ROOT, "dist");

// Load .env (KEY=value lines); variables already set in the environment win
try {
  for (const line of (await fs.readFile(path.join(ROOT, ".env"), "utf8")).split("\n")) {
    const m = line.match(/^\s*([A-Za-z_]\w*)\s*=\s*(.*?)\s*$/);
    if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^(['"])(.*)\1$/, "$2");
  }
} catch { }

const PORT = process.env.PORT || 3001;
const DEV = process.env.NODE_ENV !== "production";

// Route every outbound fetch (source analysis, icon downloads, ...) through a
// proxy — e.g. a residential one — when the host's own IP gets bot-gated by
// sites like Instagram/X (data-center IPs are far more likely to hit their
// login-wall than a residential IP). Unset by default: no proxy.
if (process.env.PROXY_URL) setGlobalDispatcher(new ProxyAgent(process.env.PROXY_URL));

const USERNAME_RE =
  /^[a-z0-9_\p{Script_Extensions=Han}\p{Script_Extensions=Hiragana}\p{Script_Extensions=Katakana}\p{Script_Extensions=Hangul}-]{1,32}$/u;
// And one of those characters has to be a letter. Digits, dashes and underscores
// on their own make an account number rather than a name: a purely numeric one
// reads as an id everywhere it turns up — in a path, in a shared link, at the top
// of somebody's stash. A letter in any of the scripts the pattern above allows
// counts, so this rules out 12345 without ruling out 李明.
//
// Only the two places a name is claimed ask for it — opening an account and the
// first step of signing into one. app.param holds every route to USERNAME_RE, and
// putting this there too would turn an account already on disk into one nobody can
// reach rather than turning a new name away.
const USERNAME_LETTER_RE =
  /[a-z\p{Script_Extensions=Han}\p{Script_Extensions=Hiragana}\p{Script_Extensions=Katakana}\p{Script_Extensions=Hangul}]/u;
const missingLetter = (username) => !USERNAME_LETTER_RE.test(username);

// What a login password has to be. Unlike a username it is nobody's address and
// nothing links to it, so the only rules are the two that stop it being a mistake:
// long enough to be a choice, short enough to have been typed on purpose.
const PASSWORD_MIN = 4;
const PASSWORD_MAX = 64;

// A password as sent, or nothing where what arrived could not be one. Kept exactly
// as it was typed — no trimming, no case folding — because a space on the end of a
// password is a character of it. Null rather than a thrown error because both
// callers answer the same way, and a usable password is never the empty string.
function usablePassword(value) {
  const password = typeof value === "string" ? value : "";
  if (password.length < PASSWORD_MIN || password.length > PASSWORD_MAX) return null;
  return password;
}

const userDir = (username) => path.join(DATA_DIR, "users", username);
const storeDir = (username, store) => path.join(userDir(username), "stores", store);
const itemDir = (username, store, itemId) => path.join(storeDir(username, store), itemId);

async function readJson(file, fallback) {
  try {
    return JSON.parse(await fs.readFile(file, "utf8"));
  } catch {
    return fallback;
  }
}

async function writeJson(file, value) {
  await fs.mkdir(path.dirname(file), { recursive: true });
  await fs.writeFile(file, JSON.stringify(value, null, 2) + "\n");
}

// Whether an item counts as nsfw: flagged by hand (the NS box), or from a
// platform that is nothing else (see isNsfwUrl). The source settles it on its
// own, so the box reads ticked for such an item and unticking it doesn't take.
const isNsfwItem = (item) => item?.nsfw === true || isNsfwUrl(item?.url);

// An analyzed result with the NS box pre-ticked when its source is an nsfw
// platform — and its `related` card (a video's channel) likewise — so it is
// stashed flagged whether or not the store picker is opened on the way.
function withNsfwFlag(result) {
  if (!result || typeof result !== "object") return result;
  const flagged = isNsfwItem(result) ? { ...result, nsfw: true } : result;
  return flagged.related ? { ...flagged, related: withNsfwFlag(flagged.related) } : flagged;
}

// A note's image files in the order they were attached. `imageFiles` is written
// by notes that can hold several; an older one has only its iconFile.
const noteImageFiles = (record) =>
  Array.isArray(record.imageFiles) && record.imageFiles.length ? record.imageFiles : record.iconFile ? [record.iconFile] : [];

function withIconUrl(username, record) {
  const base = `/data/users/${encodeURIComponent(username)}/stores/${record.store}/${record.itemId}`;
  return {
    ...record,
    // Derived as well as stored, so an item stashed from an nsfw platform
    // before the flag was set for it automatically still reads as flagged.
    nsfw: isNsfwItem(record),
    // A note's image keeps the name it was attached with (see noteImageName),
    // which can hold spaces or non-ASCII; every other store's is generated and
    // encodes to itself.
    iconUrl: record.iconFile ? `${base}/${encodeURIComponent(record.iconFile)}` : null,
    // Every image a note carries, the first of them being its iconFile. Only
    // notes have this; one written before notes took several has just the one.
    ...(record.kind === "note" && { imageUrls: noteImageFiles(record).map((f) => `${base}/${encodeURIComponent(f)}`) }),
    screenshotUrl: record.screenshotFile ? `${base}/${encodeURIComponent(record.screenshotFile)}` : null,
  };
}

// Downloads a source-supplied icon/thumbnail URL into the item's own
// directory, named by content-type. Some CDNs (e.g. one of Pornhub's two
// image edges) 403 hotlinked fetches unless the Referer matches the site the
// image belongs to, so it's sent when the source URL's origin is known.
async function downloadIcon(dir, imageBase, iconUrl, sourceUrl) {
  try {
    const headers = { "User-Agent": UA };
    if (typeof sourceUrl === "string" && /^https?:\/\//.test(sourceUrl)) headers.Referer = new URL(sourceUrl).origin + "/";
    const r = await fetch(iconUrl, { headers });
    if (!r.ok) return null;
    const type = r.headers.get("content-type") || "";
    const buf = Buffer.from(await r.arrayBuffer());

    // Vector/favicon formats don't benefit from raster re-encoding; keep as-is
    if (type.includes("svg") || type.includes("icon")) {
      const file = `${imageBase}.${type.includes("svg") ? "svg" : "ico"}`;
      await fs.writeFile(path.join(dir, file), buf);
      return file;
    }

    try {
      const file = `${imageBase}.webp`;
      // autoOrient before encoding: webp carries no EXIF Orientation tag, so a
      // source image that only *asks* to be rotated has to be rotated for real.
      await sharp(buf, { animated: true }).autoOrient().webp({ quality: 80 }).toFile(path.join(dir, file));
      return file;
    } catch {
      // Not a decodable raster image (or an unsupported format): keep the original bytes
      const ext = type.includes("png") ? "png" : type.includes("gif") ? "gif" : "jpg";
      const file = `${imageBase}.${ext}`;
      await fs.writeFile(path.join(dir, file), buf);
      return file;
    }
  } catch (err) {
    console.error("icon download failed:", err.message);
    return null;
  }
}

// Fire-and-forget: stashing responds immediately, the screenshot lands later
function captureInBackground(username, store, itemId, url) {
  const dir = itemDir(username, store, itemId);
  const file = "screenshot.webp";
  captureFullPage(url, path.join(dir, file))
    .then(async () => {
      const jsonFile = path.join(dir, "item.json");
      const record = await readJson(jsonFile, null);
      // record is null if the item was deleted mid-capture
      if (record) {
        const { screenshotFailed, ...rest } = record;
        await writeJson(jsonFile, { ...rest, screenshotFile: file });
      }
    })
    .catch(async (err) => {
      console.error("screenshot failed:", err.message);
      // Recorded, so the detail view can say so instead of "Capturing…" for
      // ever; a refresh clears it and tries again.
      const jsonFile = path.join(dir, "item.json");
      const record = await readJson(jsonFile, null);
      if (record && !record.screenshotFile) await writeJson(jsonFile, { ...record, screenshotFailed: true });
    });
}

// Adds an AI title and comment to a note record; the AI title becomes its name.
async function withNoteAI(username, record) {
  const dir = itemDir(username, record.store, record.itemId);
  const imagePaths = noteImageFiles(record).map((f) => path.join(dir, f));
  const ai = await generateNoteAI({ text: record.note, imagePaths });
  return { ...record, ai, name: ai.title || record.name };
}

/* ---------- app ---------- */

const app = express();
// A written note can carry inlined images (data: URLs, since there's no
// multipart parser here), so its own route gets a much larger body limit:
// room for MAX_NOTE_IMAGES of them at full size, base64 adding a third each.
// Registered first: the general parser below skips a body already parsed.
app.use("/api/users/:username/notes", express.json({ limit: "100mb" }), (err, req, res, next) => {
  // Keep a rejected body an API-shaped error rather than express's HTML page,
  // so the client can tell the user what actually went wrong.
  if (err?.type === "entity.too.large") return res.status(413).json({ error: "image too large", code: "IMAGE_TOO_LARGE" });
  next(err);
});
app.use(express.json());

// What req.ip resolves to behind a reverse proxy. Left at the default `true`,
// express trusts the whole X-Forwarded-For chain, so req.ip is its leftmost
// entry — which the client writes. That's fine for the coarse rate limiter
// below, but settings.safeIPs gates nsfw items on it, so a deployment using
// safeIPs should pin the number of proxies actually in front of this server
// (nginx alone: TRUST_PROXY=1) and req.ip then comes from that hop instead.
// Also accepts "false" or an IP/subnet list, per express's own setting.
const trustProxy = process.env.TRUST_PROXY;
app.set(
  "trust proxy",
  trustProxy === undefined || trustProxy === "" || trustProxy === "true"
    ? true
    : trustProxy === "false"
      ? false
      : /^\d+$/.test(trustProxy)
        ? Number(trustProxy)
        : trustProxy,
);

// Login sessions are deliberately kept server-side so the password never has
// to live in localStorage. A restart signs everyone out, and the sign-in form
// is what a browser whose session has gone comes back to.
const SESSION_COOKIE = "stash_session";
const SESSION_AGE_MS = 30 * 24 * 60 * 60 * 1000;
const sessions = new Map();

function cookieValue(req, name) {
  const prefix = `${name}=`;
  const part = String(req.headers.cookie || "")
    .split(";")
    .map((value) => value.trim())
    .find((value) => value.startsWith(prefix));
  if (!part) return null;
  try {
    return decodeURIComponent(part.slice(prefix.length));
  } catch {
    return null;
  }
}

function currentSession(req) {
  const token = cookieValue(req, SESSION_COOKIE);
  const session = token ? sessions.get(token) : null;
  if (!session) return null;
  if (session.expiresAt <= Date.now()) {
    sessions.delete(token);
    return null;
  }
  return { token, ...session };
}

function startSession(username, req, res) {
  const token = crypto.randomBytes(32).toString("base64url");
  sessions.set(token, { username, expiresAt: Date.now() + SESSION_AGE_MS });
  res.cookie(SESSION_COOKIE, token, {
    httpOnly: true,
    sameSite: "lax",
    secure: req.secure,
    maxAge: SESSION_AGE_MS,
    path: "/",
  });
}

function clearSession(req, res) {
  const session = currentSession(req);
  if (session) sessions.delete(session.token);
  res.clearCookie(SESSION_COOKIE, { httpOnly: true, sameSite: "lax", secure: req.secure, path: "/" });
}

function requireOwner(req, res, next) {
  const session = currentSession(req);
  if (!session || session.username !== req.params.username) {
    return res.status(401).json({ error: "login required", code: "LOGIN_REQUIRED" });
  }
  req.session = session;
  next();
}

// Coarse per-IP fixed-window limiter for the outbound-fetch endpoints. Sized so
// a single paste (up to MAX_URLS analyze calls at once) is fine, but a script
// hammering them isn't. In-memory, so it resets on restart and is per-process.
const rateHits = new Map();
function rateLimit(windowMs, max) {
  return (req, res, next) => {
    const now = Date.now();
    const ip = req.ip || req.socket?.remoteAddress || "?";
    const rec = rateHits.get(ip);
    if (!rec || now - rec.start >= windowMs) {
      rateHits.set(ip, { start: now, count: 1 });
    } else if (rec.count >= max) {
      return res.status(429).json({ error: "too many requests" });
    } else {
      rec.count++;
    }
    // Opportunistic cleanup so the map can't grow without bound
    if (rateHits.size > 5000) {
      for (const [k, v] of rateHits) if (now - v.start >= windowMs) rateHits.delete(k);
    }
    next();
  };
}
const analyzeLimiter = rateLimit(60000, 120);

app.param("username", (req, res, next, username) => {
  if (!USERNAME_RE.test(username)) return res.status(400).json({ error: "invalid username" });
  next();
});
app.param("store", (req, res, next, store) => {
  if (!STORES[store]) return res.status(400).json({ error: "invalid store" });
  next();
});
app.param("itemId", (req, res, next, itemId) => {
  if (!ITEM_ID_RE.test(itemId)) return res.status(400).json({ error: "invalid itemId" });
  next();
});

app.get("/api/search", analyzeLimiter, async (req, res) => {
  const term = String(req.query.term || "").trim();
  const store = req.query.store;
  const country = /^[a-z]{2}$/.test(req.query.country || "") ? req.query.country : "us";
  if (STORES[store]?.type !== "search") return res.status(400).json({ error: "invalid store" });
  if (!term) return res.json({ results: [] });

  // Search is usable while logged out, so an anonymous caller just gets every
  // engine on; a logged-in searcher's own settings.json trims theirs down.
  const session = currentSession(req);
  const searchSettings = session ? (await ensureSettings(session.username)).search : undefined;

  try {
    res.json({ results: await searchSources(store, term, country, searchSettings) });
  } catch (err) {
    console.error("search failed:", err.message);
    res.status(502).json({ error: "search failed" });
  }
});

app.get("/api/analyze", analyzeLimiter, async (req, res) => {
  const raw = String(req.query.url || "").trim();
  const country = /^[a-z]{2}$/.test(req.query.country || "") ? req.query.country : "us";
  let url;
  try {
    url = new URL(raw);
    if (!/^https?:$/.test(url.protocol)) throw new Error("bad protocol");
  } catch {
    return res.status(400).json({ error: "invalid url" });
  }
  if (isBlockedHost(url.hostname)) return res.status(400).json({ error: "invalid url" });

  // The universal analyser sends store=auto (or nothing) and lets the host
  // decide; an explicit store still pins the analyzer for direct callers
  let store = req.query.store;
  if (!store || store === "auto") store = urlStoreFor(url.href);
  const type = STORES[store]?.type;
  if (type !== "url" && type !== "search") return res.status(400).json({ error: "invalid store" });

  try {
    res.json({ result: withNsfwFlag(await analyzeSource(url.href, store, country)) });
  } catch (err) {
    // A link we can't read is still a link worth keeping: hand back a bare
    // Page carrying the URL itself, so the paste ends in a stashable card
    // instead of an error (see unanalyzedItem).
    console.error("analyze failed:", err.message);
    res.json({ result: withNsfwFlag(unanalyzedItem(url.href)) });
  }
});

// The only hosts we currently ever hand back as a post's `video` (see
// analyzePost's X and Instagram handling) — kept as an allowlist so this
// can't turn into an open fetch-anything proxy. Instagram's CDN hostname
// varies by edge node (e.g. scontent-itm1-1.cdninstagram.com), so it's
// matched by domain suffix rather than an exact set like twimg.com's is.
const VIDEO_PROXY_HOSTS = new Set(["video.twimg.com"]);
const VIDEO_PROXY_HOST_SUFFIXES = [".cdninstagram.com", ".fbcdn.net"];
const isAllowedVideoProxyHost = (hostname) =>
  VIDEO_PROXY_HOSTS.has(hostname) || VIDEO_PROXY_HOST_SUFFIXES.some((suffix) => hostname.endsWith(suffix));

// video.twimg.com 403s a request whose Referer isn't twitter.com/x.com; a
// <video> tag always sends the page's own Referer and (unlike <img>) has no
// referrerpolicy attribute a browser will honor. Proxying through our own
// origin sidesteps that — this server's fetch sends no Referer at all.
app.get("/api/video-proxy", analyzeLimiter, async (req, res) => {
  let target;
  try {
    target = new URL(String(req.query.url || ""));
  } catch {
    return res.status(400).end();
  }
  if (target.protocol !== "https:" || !isAllowedVideoProxyHost(target.hostname)) {
    return res.status(400).end();
  }
  try {
    const headers = { "User-Agent": UA };
    if (req.headers.range) headers.Range = req.headers.range;
    const upstream = await fetch(target, { headers });
    if (!upstream.ok && upstream.status !== 206) throw new Error(`fetch ${upstream.status}`);
    res.status(upstream.status);
    for (const h of ["content-type", "content-length", "content-range", "accept-ranges", "cache-control"]) {
      const v = upstream.headers.get(h);
      if (v) res.setHeader(h, v);
    }
    if (upstream.body) Readable.fromWeb(upstream.body).pipe(res);
    else res.end();
  } catch (err) {
    console.error("video proxy failed:", err.message);
    if (!res.headersSent) res.status(502).end();
  }
});

// Opening an account, which is also signing into it: the name and the password it
// will be got into with arrive together, from the second screen of the same
// two-step form an existing account is signed in through, and the session follows
// because confirming a new name is the whole of signing up.
app.post("/api/users/:username", async (req, res) => {
  const { username } = req.params;
  if (missingLetter(username)) {
    return res.status(400).json({ error: "username needs a letter", code: "USERNAME_NO_LETTER" });
  }
  const password = usablePassword(req.body?.password);
  if (!password) {
    return res
      .status(400)
      .json({ error: `password must be ${PASSWORD_MIN}–${PASSWORD_MAX} characters`, code: "PASSWORD_INVALID" });
  }
  if (await userExists(username)) {
    return res.status(409).json({ error: "username taken", code: "USER_EXISTS" });
  }
  const settings = await ensureSettings(username);
  await writeSettings(username, { ...settings, password });
  startSession(username, req, res);
  res.json({ ok: true, username });
});

// What signing in here will ask for, which is the first of its two steps and hands
// out nothing: whether the name is an account at all — a name nobody has used is
// more often a typo than a new person, so it comes back as USER_NOT_FOUND for the
// browser to ask about before the POST above opens it — and whether that account
// has a password yet, since one opened before there were passwords has its chosen
// by the next sign-in that reaches it rather than checked.
app.get("/api/users/:username/login", async (req, res) => {
  const { username } = req.params;
  if (missingLetter(username)) {
    return res.status(400).json({ error: "username needs a letter", code: "USERNAME_NO_LETTER" });
  }
  if (!(await userExists(username))) {
    return res.status(404).json({ error: "user not found", code: "USER_NOT_FOUND" });
  }
  const settings = await ensureSettings(username);
  res.json({ username, hasPassword: Boolean(settings.password) });
});

// And the second step, which is the one that hands a session out. A name that is
// not an account is no longer signed in by being typed: it is created by the POST
// above, with a password, or it is a typo.
app.post("/api/users/:username/login", async (req, res) => {
  const { username } = req.params;
  if (!(await userExists(username))) {
    return res.status(404).json({ error: "user not found", code: "USER_NOT_FOUND" });
  }
  const settings = await ensureSettings(username);
  const sent = typeof req.body?.password === "string" ? req.body.password : "";
  if (!settings.password) {
    // An account from before there were passwords. Nobody can be asked to prove
    // one that was never set, and stash will not lock its own readers out of
    // stashes they have been keeping — so the first sign-in to arrive here is the
    // one that chooses it, the same way opening an account does.
    const password = usablePassword(sent);
    if (!password) {
      return res
        .status(400)
        .json({ error: `password must be ${PASSWORD_MIN}–${PASSWORD_MAX} characters`, code: "PASSWORD_INVALID" });
    }
    await writeSettings(username, { ...settings, password });
  } else if (!passwordsMatch(sent, settings.password)) {
    return res.status(401).json({ error: "incorrect password", code: "INVALID_PASSWORD" });
  }
  startSession(username, req, res);
  res.json({ ok: true, username });
});

app.get("/api/session", (req, res) => {
  const session = currentSession(req);
  if (!session) return res.status(401).json({ error: "login required", code: "LOGIN_REQUIRED" });
  res.json({ username: session.username });
});

app.delete("/api/session", (req, res) => {
  clearSession(req, res);
  res.json({ ok: true });
});

app.get("/api/users/:username/settings", requireOwner, async (req, res) => {
  res.json({ settings: await ensureSettings(req.params.username) });
});

app.put("/api/users/:username/settings", requireOwner, async (req, res) => {
  const { settings } = req.body || {};
  if (!settings || typeof settings !== "object" || Array.isArray(settings)) {
    return res.status(400).json({ error: "invalid settings" });
  }
  // A safeIPs rule that can't be parsed matches nothing, so it hides the very
  // items it was written to allow — which reads as the feature being broken
  // rather than as a typo. Refused on the way in, while there's someone to tell.
  if (!safeIPsAcceptable(settings.safeIPs)) {
    return res.status(400).json({ error: "invalid safeIPs", code: "INVALID_SAFE_IPS" });
  }
  await writeSettings(req.params.username, settings);
  res.json({ settings });
});

app.get("/api/users/:username/stash", async (req, res) => {
  const { username } = req.params;
  if (!(await userExists(username))) return res.status(404).json({ error: "user not found", code: "USER_NOT_FOUND" });
  const settings = await ensureSettings(username);
  const showNsfw = nsfwVisibleFrom(settings, clientIp(req));
  const items = [];
  for (const store of Object.keys(STORES)) {
    let entries = [];
    try {
      entries = await fs.readdir(storeDir(username, store), { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      if (!entry.isDirectory()) continue;
      const record = await readJson(path.join(itemDir(username, store, entry.name), "item.json"), null);
      // nsfw items — flagged as such in the store picker (record.nsfw) or from a
      // platform that is nothing else (e.g. Pornhub) — are hidden from the
      // listing unless settings.hideNsfw is off *and*, with settings.useSafeIPs
      // on, the request comes from one of settings.safeIPs (see
      // nsfwVisibleFrom) — the underlying stash is untouched either way, so
      // they're all still there once the toggle is off and from an allowed
      // address. A record stashed before the flag existed
      // simply lacks it, which reads as unflagged.
      if (record && (showNsfw || !isNsfwItem(record))) items.push(withIconUrl(username, record));
    }
  }
  items.sort((a, b) => (b.stashedAt || "").localeCompare(a.stashedAt || ""));
  res.json({ username, items });
});

app.post("/api/users/:username/items", requireOwner, async (req, res) => {
  const { username } = req.params;
  const { store, itemId, name, byline, icon, url, preview, installCommand, video, note, nsfw } = req.body || {};
  if (!STORES[store]) return res.status(400).json({ error: "invalid store" });
  // A "write" store's items are authored, not analyzed — they have their own
  // endpoint (see POST .../notes) so their byline can't be spoofed here.
  if (STORES[store].type === "write") return res.status(400).json({ error: "invalid store" });
  if (!ITEM_ID_RE.test(itemId || "")) return res.status(400).json({ error: "invalid itemId" });

  const dir = itemDir(username, store, itemId);
  const jsonFile = path.join(dir, "item.json");
  if (await readJson(jsonFile, null)) return res.status(409).json({ error: "already stashed" });

  await fs.mkdir(dir, { recursive: true });
  await ensureSettings(username);

  // The store decides what the item is called (see STORES): analysis settles
  // the two together anyway, and an item stashed *as* another store's — an
  // Option-click on Stash — should read as the shelf it was filed on.
  const kindValue = STORES[store].kind;
  const imageBase = kindValue === "app" ? "icon" : "thumbnail";
  const iconFile = typeof icon === "string" && /^https?:\/\//.test(icon) ? await downloadIcon(dir, imageBase, icon, url) : null;

  const resolvedUrl = typeof url === "string" ? url : "";
  const hasPreview = typeof preview === "string";
  const hasInstall = typeof installCommand === "string";
  const backfilled = hasPreview && hasInstall ? null : await backfillSkillMeta(store, resolvedUrl);
  const record = {
    store,
    itemId,
    kind: kindValue,
    // An analyzed item can legitimately arrive nameless — a social clip whose
    // author wrote no caption (see analyzePost) — and is stored that way rather
    // than labelled here, so the client can label it in the viewer's language.
    name: String(name || ""),
    byline: String(byline || ""),
    url: resolvedUrl,
    iconFile,
    preview: hasPreview ? preview : (backfilled?.preview ?? null),
    installCommand: hasInstall ? installCommand : (backfilled?.installCommand ?? null),
    video: typeof video === "string" && /^https:\/\//.test(video) ? video : null,
    // A note written in the store picker alongside the stash (see StashAsModal).
    // A "write" store is turned away above, so there is never a note-kind name
    // to re-derive from it the way an edit has to (see the PATCH below).
    note: typeof note === "string" ? note : "",
    // Ticked in the same picker: keeps the item out of the listing while
    // settings.hideNsfw is on, whatever its URL (see GET .../stash). Anything but
    // an explicit true is unflagged, so a stray value can't hide an item — unless
    // the URL is an nsfw platform's, which flags it on its own (see isNsfwItem).
    nsfw: nsfw === true || isNsfwUrl(resolvedUrl),
    stashedAt: new Date().toISOString(),
  };
  await writeJson(jsonFile, record);
  if (SHOT_STORES.has(store) && record.url) captureInBackground(username, store, itemId, record.url);
  res.status(201).json({ item: withIconUrl(username, record) });
});

// A note is written rather than analyzed: its text is the item's body, the
// first line doubles as its name (see noteTitle), and its byline is the author.
// Two notes can legitimately hold the same text, so the itemId is random
// instead of a content hash like the analyzed stores use.
app.post("/api/users/:username/notes", requireOwner, async (req, res) => {
  const { username } = req.params;
  const text = typeof req.body?.text === "string" ? req.body.text : "";
  const images = noteImages(req.body);
  const hasImage = images.length > 0;
  // The NS box in the note modal, honored the same way as on an analyzed item
  // (see POST .../items): anything but a literal true is unflagged.
  const nsfw = req.body?.nsfw === true;
  // An image on its own is a whole note. It has no first line to name it, so it
  // is stored nameless and the client labels it (see itemTitle) — only a note
  // with neither text nor image is nothing at all.
  const name = noteTitle(text);
  if (!name && !hasImage) return res.status(400).json({ error: "note is empty", code: "NOTE_EMPTY" });
  if (images.length > MAX_NOTE_IMAGES) return res.status(400).json({ error: "too many images", code: "TOO_MANY_IMAGES" });

  const store = "notes";
  const itemId = crypto.randomBytes(8).toString("hex");
  const dir = itemDir(username, store, itemId);
  await fs.mkdir(dir, { recursive: true });
  await ensureSettings(username);

  // One at a time, in the order attached: each name has to steer clear of the
  // ones before it, and re-encoding several large images at once is a lot of
  // memory. Any one that won't decode refuses the whole note, rather than
  // saving it short of an image the writer thinks is in it.
  const imageFiles = [];
  for (const image of images) {
    const file = await saveNoteImage(dir, image.data, image.name, imageFiles);
    if (!file) {
      await fs.rm(dir, { recursive: true, force: true });
      return res.status(400).json({ error: "invalid image", code: "INVALID_IMAGE" });
    }
    imageFiles.push(file);
  }
  // The first image is the note's picture wherever an item shows just one.
  const iconFile = imageFiles[0] || null;

  const record = {
    store,
    itemId,
    kind: "note",
    name,
    byline: `@${username}`,
    url: "",
    iconFile,
    imageFiles,
    preview: null,
    installCommand: null,
    video: null,
    note: text,
    nsfw,
    stashedAt: new Date().toISOString(),
  };
  // AI only when ticked in the note form; best-effort, so a failure saves it as before.
  let saved = record;
  if (req.body?.ai === true && aiEnabled()) saved = await withNoteAI(username, record).catch(() => record);
  await writeJson(path.join(dir, "item.json"), saved);
  res.status(201).json({ item: withIconUrl(username, saved) });
});

// Copies another user's item (item.json, note, and any icon/screenshot files)
// into the caller's own stash. The itemId is a deterministic hash of the
// content (see analyzeSource), so it lines up across users and the existing
// "already stashed" 409 below doubles as dedup against a copy of a copy.
app.post("/api/users/:username/items/:store/:itemId/copy", requireOwner, async (req, res) => {
  const { username, store, itemId } = req.params;
  const from = String(req.body?.from || "");
  if (!USERNAME_RE.test(from)) return res.status(400).json({ error: "invalid source username" });
  if (from === username) return res.status(400).json({ error: "cannot copy your own item" });

  // "Stash as" (an Option-click on the Stash button) files the copy under a
  // store of the caller's choosing instead of the one it sits in over on the
  // source stash. An authored store is fair game here — unlike a fresh stash,
  // a copy carries the whole record across, byline and all.
  const toStore = req.body?.store === undefined ? store : String(req.body.store);
  if (!STORES[toStore]) return res.status(400).json({ error: "invalid store" });
  // A note written in the picker stands in for the one the item comes over with;
  // without one, the source's own note is what carries across. The nsfw flag
  // ticked (or unticked) there works the same way against the source's flag.
  const note = typeof req.body?.note === "string" ? req.body.note : null;
  const nsfw = typeof req.body?.nsfw === "boolean" ? req.body.nsfw : null;

  const sourceDir = itemDir(from, store, itemId);
  const sourceRecord = await readJson(path.join(sourceDir, "item.json"), null);
  if (!sourceRecord) return res.status(404).json({ error: "not found" });

  const destDir = itemDir(username, toStore, itemId);
  const destFile = path.join(destDir, "item.json");
  if (await readJson(destFile, null)) return res.status(409).json({ error: "already stashed" });

  await ensureSettings(username);
  await fs.cp(sourceDir, destDir, { recursive: true });

  // The record's own store has to follow the directory it now lives in, or the
  // copy's icon URLs (see withIconUrl) and later edits would point back at the
  // store it was copied out of; its kind follows too, so a copy filed on a
  // different shelf reads as that shelf's item.
  const record = {
    ...sourceRecord,
    store: toStore,
    kind: toStore === store ? sourceRecord.kind : STORES[toStore].kind,
    stashedAt: new Date().toISOString(),
  };
  if (note !== null) {
    record.note = note;
    // A note's text *is* the item, so replacing it re-derives the title the card
    // shows — the same way an edit does (see the PATCH below). Only for one that
    // was already a note over on the source stash, though: another store's item
    // filed on the Notes shelf keeps the name it was collected under.
    if (sourceRecord.kind === "note" && record.kind === "note") {
      record.name = noteTitle(note) || (record.iconFile ? "" : record.name);
    }
  }
  if (nsfw !== null) record.nsfw = nsfw;
  record.nsfw = isNsfwItem(record);
  await writeJson(destFile, record);
  res.status(201).json({ item: withIconUrl(username, record) });
});

app.patch("/api/users/:username/items/:store/:itemId", requireOwner, async (req, res) => {
  const { username, store, itemId } = req.params;
  const jsonFile = path.join(itemDir(username, store, itemId), "item.json");
  const record = await readJson(jsonFile, null);
  if (!record) return res.status(404).json({ error: "not found" });

  const { note, nsfw } = req.body || {};
  if (typeof note === "string") {
    record.note = note;
    // A note's text *is* the item, so editing it re-derives the title the card
    // shows — unless the AI has titled it. Emptying the text of one with an image
    // drops it back to nameless — the same state it would have been stashed in as
    // an image on its own. With no image to fall back on, the previous name is
    // kept instead of leaving the item with nothing to show.
    if (record.kind === "note") record.name = record.ai?.title || noteTitle(note) || (record.iconFile ? "" : record.name);
  }
  // The nsfw flag set in the store picker when the item was stashed can be
  // flipped from its detail view too (see ItemDetailModal). It decides whether
  // the item is listed while settings.hideNsfw is on (see GET .../stash).
  if (typeof nsfw === "boolean") record.nsfw = nsfw;
  record.nsfw = isNsfwItem(record);

  // The category picked in the detail view: the item moves to that store's
  // shelf, directory and all, and reads as that shelf's item from then on (as
  // "stash as" files a new one). A note stays a note, and nothing else becomes
  // one: an authored store is only written through its own endpoint.
  const toStore = req.body?.store === undefined ? store : String(req.body.store);
  if (toStore === store) {
    await writeJson(jsonFile, record);
    return res.json({ item: withIconUrl(username, record) });
  }
  if (!STORES[toStore] || STORES[toStore].type === "write" || STORES[store].type === "write") {
    return res.status(400).json({ error: "invalid store" });
  }
  const destDir = itemDir(username, toStore, itemId);
  if (await readJson(path.join(destDir, "item.json"), null)) return res.status(409).json({ error: "already stashed" });
  await fs.mkdir(storeDir(username, toStore), { recursive: true });
  await fs.rm(destDir, { recursive: true, force: true });
  await fs.rename(itemDir(username, store, itemId), destDir);
  const moved = { ...record, store: toStore, kind: STORES[toStore].kind };
  await writeJson(path.join(destDir, "item.json"), moved);
  // A shelf whose items carry a screenshot takes one of an item that arrives
  // without: a capture still under way was writing into the old directory.
  if (SHOT_STORES.has(toStore) && moved.url && !moved.screenshotFile && !moved.screenshotFailed) {
    captureInBackground(username, toStore, itemId, moved.url);
  }
  res.json({ item: withIconUrl(username, moved) });
});

// Re-runs analysis on the item's own stored URL and overwrites its metadata
// with whatever comes back — a way to pick up a page that's changed since it
// was first stashed. store/itemId/note/stashedAt are left untouched; the
// store never gets re-routed even if the URL would now classify differently
// (e.g. a video reclassified as a channel), since that would mean moving it
// to a different store directory.
app.post("/api/users/:username/items/:store/:itemId/refresh", analyzeLimiter, requireOwner, async (req, res) => {
  const { username, store, itemId } = req.params;
  const country = /^[a-z]{2}$/.test(req.query.country || "") ? req.query.country : "us";
  const dir = itemDir(username, store, itemId);
  const jsonFile = path.join(dir, "item.json");
  const record = await readJson(jsonFile, null);
  if (!record) return res.status(404).json({ error: "not found" });
  if (!record.url) return res.status(400).json({ error: "nothing to refresh from" });

  let analyzed;
  try {
    analyzed = await analyzeSource(record.url, store, country);
  } catch (err) {
    console.error("refresh failed:", err.message);
    return res.status(502).json({ error: "refresh failed" });
  }

  const imageBase = record.kind === "app" ? "icon" : "thumbnail";
  const iconFile = analyzed.icon ? await downloadIcon(dir, imageBase, analyzed.icon, record.url) : record.iconFile;
  const updated = {
    ...record,
    // Refreshing re-reads the source, not the shelf: an item stashed as another
    // store's item keeps reading as that store's, rather than being relabelled
    // back to whatever the analyzer makes of the URL.
    kind: STORES[store]?.kind || analyzed.kind || record.kind,
    name: analyzed.name || record.name,
    byline: analyzed.byline ?? record.byline,
    preview: analyzed.preview ?? record.preview,
    installCommand: analyzed.installCommand ?? record.installCommand,
    video: analyzed.video ?? record.video,
    iconFile,
  };
  // About to try the capture again: no longer failed, only pending.
  if (SHOT_STORES.has(store)) delete updated.screenshotFailed;
  await writeJson(jsonFile, updated);
  if (SHOT_STORES.has(store)) captureInBackground(username, store, itemId, record.url);
  res.json({ item: withIconUrl(username, updated) });
});

// The brain button: (re)generates a note's AI title and comment.
app.post("/api/users/:username/items/:store/:itemId/ai", analyzeLimiter, requireOwner, async (req, res) => {
  const { username, store, itemId } = req.params;
  const jsonFile = path.join(itemDir(username, store, itemId), "item.json");
  const record = await readJson(jsonFile, null);
  if (record?.kind !== "note") return res.status(404).json({ error: "not found" });
  try {
    const updated = await withNoteAI(username, record);
    await writeJson(jsonFile, updated);
    res.json({ item: withIconUrl(username, updated) });
  } catch (err) {
    console.error("note AI failed:", err.message);
    res.status(502).json({ error: "AI failed" });
  }
});

app.delete("/api/users/:username/items/:store/:itemId", requireOwner, async (req, res) => {
  const { username, store, itemId } = req.params;
  const dir = itemDir(username, store, itemId);
  const record = await readJson(path.join(dir, "item.json"), null);
  if (!record) return res.status(404).json({ error: "not found" });
  await fs.rm(dir, { recursive: true, force: true });
  res.json({ ok: true });
});

app.get("/api/users/:username/export.zip", requireOwner, async (req, res) => {
  const { username } = req.params;
  const dir = userDir(username);
  try {
    await fs.access(dir);
  } catch {
    return res.status(404).json({ error: "not found" });
  }

  const now = new Date();
  const pad = (n) => String(n).padStart(2, "0");
  const stamp =
    `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}` +
    `-${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
  res.setHeader("Content-Type", "application/zip");
  const filename = `stash-${username}-${stamp}.zip`;
  res.setHeader(
    "Content-Disposition",
    `attachment; filename="stash-export-${stamp}.zip"; filename*=UTF-8''${encodeURIComponent(filename)}`,
  );

  const archive = new ZipArchive({ zlib: { level: 9 } });
  archive.on("error", (err) => {
    console.error("export failed:", err.message);
    res.destroy(err);
  });
  archive.pipe(res);
  archive.directory(dir, username);
  archive.finalize();
});

app.use("/data", express.static(DATA_DIR, { fallthrough: false }));

// Dev: Vite runs as middleware in this same process, so the app and API
// share one port. Prod: the frontend is a prebuilt dist/ served as static files.
if (DEV) {
  const { createServer } = await import("vite");
  const vite = await createServer({ root: ROOT, server: { middlewareMode: true }, appType: "custom" });
  app.use(vite.middlewares);
  app.use(async (req, res, next) => {
    if (req.method !== "GET" || req.path.startsWith("/api/")) return next();
    try {
      const template = await fs.readFile(path.join(ROOT, "index.html"), "utf-8");
      res.status(200).set({ "Content-Type": "text/html" }).end(await vite.transformIndexHtml(req.originalUrl, template));
    } catch (err) {
      vite.ssrFixStacktrace(err);
      next(err);
    }
  });
} else {
  app.use(express.static(DIST_DIR));
  app.use((req, res, next) => {
    if (req.method !== "GET" || req.path.startsWith("/api/")) return next();
    res.sendFile(path.join(DIST_DIR, "index.html"), (err) => {
      if (err) next();
    });
  });
}

app.listen(PORT, (err) => {
  if (err) {
    console.error(
      err.code === "EADDRINUSE" ? `port ${PORT} is already in use — is another dev server running?` : err.message,
    );
    process.exit(1);
  }
  console.log(`stash server listening on http://localhost:${PORT}`);
});
