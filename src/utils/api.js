async function request(url, options) {
  const res = await fetch(url, options);
  const body = await res.json().catch(() => ({}));
  if (!res.ok) {
    const err = new Error(body.error || `HTTP ${res.status}`);
    err.status = res.status;
    err.code = body.code;
    throw err;
  }
  return body;
}

const json = (method, body) => ({
  method,
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify(body),
});

// Also the order the store filter lists them in — notes first, being the one
// store you write into rather than collect from somewhere else.
export const STORE_KEYS = [
  "notes",
  "pages",
  "posts",
  "publishers",
  "videos",
  "channels",
  "chats",
  "repositories",
  "apps",
  "skills",
];
export const URL_STORES = new Set(["posts", "publishers", "pages", "videos", "channels", "chats", "repositories"]);

// Stores whose items are authored rather than collected, and so can't be
// stashed into: a note is written through its own endpoint (see createNote).
// Mirrors the "write" type on the server's STORES.
export const WRITE_STORES = new Set(["notes"]);

// Stores filled by a keyword search rather than a pasted link.
export const SEARCH_STORES = new Set(["apps", "skills"]);

// Stores whose items get a background screenshot instead of arriving with one;
// the detail view polls for it to land. Mirrors SHOT_STORES on the server.
export const SHOT_STORES = new Set(["pages", "chats"]);

// Largest image attachable to a note. Mirrors MAX_NOTE_IMAGE_BYTES on the
// server, so an oversized pick is caught before it's read and base64-inflated.
export const MAX_NOTE_IMAGE_MB = 8;

// How many images one note can carry. Mirrors MAX_NOTE_IMAGES on the server.
export const MAX_NOTE_IMAGES = 9;

const userPath = (username) => encodeURIComponent(username);

export const searchStore = (store, term, country = "us") =>
  request(`/api/search?store=${store}&country=${country}&term=${encodeURIComponent(term)}`);

// The server auto-detects the type (Page/Post/Video/Channel, or an app from an
// App Store / Google Play link) from the URL's host. country steers app lookups.
export const analyzeUrl = (url, country = "us") =>
  request(`/api/analyze?store=auto&country=${country}&url=${encodeURIComponent(url)}`);

// Opening an account: the name and the password it will be signed into with, in one
// request, which comes back already signed in.
export const createUser = (username, password) =>
  request(`/api/users/${userPath(username)}`, json("POST", { password }));

// The first of the two steps signing in is asked in: whether the name is an account,
// and whether it has a password yet. Nobody is signed in by it — what comes back is
// what the password step needs in order to know whether it is asking for a password
// or asking for one to be chosen.
export const checkLogin = (username) => request(`/api/users/${userPath(username)}/login`);

export const login = (username, password) =>
  request(`/api/users/${userPath(username)}/login`, json("POST", { password }));

export const getSession = () => request("/api/session");

export const logout = () => request("/api/session", { method: "DELETE" });

export const getSettings = (username) => request(`/api/users/${userPath(username)}/settings`);

export const saveSettings = (username, settings) =>
  request(`/api/users/${userPath(username)}/settings`, json("PUT", { settings }));

export const getStash = (username) => request(`/api/users/${userPath(username)}/stash`);

export const stashItem = (username, item) => request(`/api/users/${userPath(username)}/items`, json("POST", item));

// Writes a new note into the Notes store. `images` are its attached images, in
// order, each { data, name }: a data: URL and the file it came from — the
// server stores each under that name, re-encoded to webp. `nsfw` flags the
// note as in stashItem.
export const createNote = (username, { text, images = [], nsfw = false, ai = false }) =>
  request(
    `/api/users/${userPath(username)}/notes`,
    json("POST", { text, images: images.map(({ data, name }) => ({ data, name: name || null })), nsfw: nsfw === true, ai: ai === true }),
  );

// `store` locates the item in the source stash; `toStore` is where the copy
// should land — omitted, it lands in the store it came from. `note` and `nsfw`
// stand in for the note and nsfw flag the item carries over; omitted, the
// source's own are kept as-is.
export const copyItem = (username, fromUsername, store, itemId, toStore = null, note = null, nsfw = null) =>
  request(
    `/api/users/${userPath(username)}/items/${store}/${encodeURIComponent(itemId)}/copy`,
    json("POST", {
      from: fromUsername,
      ...(toStore ? { store: toStore } : {}),
      ...(typeof note === "string" ? { note } : {}),
      ...(typeof nsfw === "boolean" ? { nsfw } : {}),
    }),
  );

export const updateItem = (username, store, itemId, patch) =>
  request(`/api/users/${userPath(username)}/items/${store}/${encodeURIComponent(itemId)}`, json("PATCH", patch));

export const refreshItem = (username, store, itemId, country = "us") =>
  request(
    `/api/users/${userPath(username)}/items/${store}/${encodeURIComponent(itemId)}/refresh?country=${country}`,
    { method: "POST" },
  );

export const generateAI = (username, store, itemId) =>
  request(`/api/users/${userPath(username)}/items/${store}/${encodeURIComponent(itemId)}/ai`, { method: "POST" });

export const removeItem = (username, store, itemId) =>
  request(`/api/users/${userPath(username)}/items/${store}/${encodeURIComponent(itemId)}`, { method: "DELETE" });
