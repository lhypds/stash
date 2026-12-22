import path from "node:path";
import fs from "node:fs/promises";
import sharp from "sharp";

// Notes are the one store that isn't scraped from a URL — the user writes them
// in the app, optionally attaching images. Everything here is about turning
// that raw input into the same item.json shape every other store produces.

// A note's title is its first non-empty line, so the card has something to show
// without asking for a separate title field. Long first lines are trimmed; a
// note that is only whitespace has no title at all (callers reject it).
export const NOTE_TITLE_LENGTH = 80;

export function noteTitle(text) {
  const line = String(text || "")
    .split("\n")
    .map((l) => l.trim())
    .find(Boolean);
  if (!line) return "";
  return line.length > NOTE_TITLE_LENGTH ? `${line.slice(0, NOTE_TITLE_LENGTH - 1)}…` : line;
}

// Attached images arrive as a data: URL in the JSON body (no multipart parser in
// this server), capped well under the notes route's body limit.
export const MAX_NOTE_IMAGE_BYTES = 8 * 1024 * 1024;

// How many images one note can carry. Mirrored by MAX_NOTE_IMAGES in the
// clients, which stop taking more before the server has to refuse them.
export const MAX_NOTE_IMAGES = 9;

// What a note request attaches, as a list of { data, name } — `data` a data:
// URL. The plural `images` is what the clients send; the single
// `image`/`imageName` pair is the older shape, still sent by anything that
// attaches just the one.
export function noteImages(body) {
  if (Array.isArray(body?.images)) {
    return body.images.map((i) => ({ data: i?.data, name: typeof i?.name === "string" ? i.name : "" }));
  }
  if (typeof body?.image === "string" && body.image !== "") return [{ data: body.image, name: body.imageName }];
  return [];
}

// Decodes a `data:image/...;base64,...` string into raw bytes, or null if it
// isn't one / is oversized.
export function decodeImageDataUrl(dataUrl) {
  if (typeof dataUrl !== "string") return null;
  const m = dataUrl.match(/^data:image\/[a-z0-9.+-]+;base64,([A-Za-z0-9+/=\s]+)$/i);
  if (!m) return null;
  let buf;
  try {
    buf = Buffer.from(m[1], "base64");
  } catch {
    return null;
  }
  if (!buf.length || buf.length > MAX_NOTE_IMAGE_BYTES) return null;
  return buf;
}

// A note's image keeps the name it was attached with, so the file on disk is
// recognizable rather than a generic thumbnail. The bytes are still re-encoded
// to webp like every other stashed image, hence the fixed extension.
const MAX_IMAGE_NAME_LENGTH = 80;

// Path separators, control codes, and characters that make for hostile
// filenames. Whatever survives can only name a file inside the note's own
// directory — never a path out of it.
const UNSAFE_CHARS = '/\\:*?"<>|';
const isSafeChar = (ch) => {
  const code = ch.codePointAt(0);
  return code > 31 && code !== 127 && !UNSAFE_CHARS.includes(ch);
};

// `taken` is the names already used in the note's directory: two photos off a
// phone are both "photo", so a later one is numbered rather than overwriting.
export function noteImageName(name, taken = []) {
  let base = [
    ...String(name || "")
      .split(/[/\\]/)
      .pop()
      .replace(/\.[^.]*$/, ""), // its own extension goes; the stored bytes are webp
  ]
    .filter(isSafeChar)
    .join("")
    .replace(/^\.+/, "") // no dotfiles, and no "." or ".." left over
    .slice(0, MAX_IMAGE_NAME_LENGTH)
    .trim();
  // "screenshot" is the one name the server writes itself (for other stores)
  if (!base || base.toLowerCase() === "screenshot") base = "image";
  // Compared caselessly: "A.webp" and "a.webp" are one file on some disks.
  const used = new Set(taken.map((f) => f.toLowerCase()));
  let file = `${base}.webp`;
  for (let n = 2; used.has(file.toLowerCase()); n++) file = `${base}-${n}.webp`;
  return file;
}

// Writes an attached image into the note's own directory, named after the file
// it came from. Returns the filename, or null if the bytes turn out not to be a
// decodable image.
export async function saveNoteImage(dir, dataUrl, name, taken = []) {
  const buf = decodeImageDataUrl(dataUrl);
  if (!buf) return null;
  const file = noteImageName(name, taken);
  try {
    // Phone cameras leave the sensor's landscape pixels alone and record which
    // way was up as an EXIF Orientation tag. Browsers honor that tag, which is
    // why the attach preview looks upright, but the webp encode below drops it
    // — leaving the un-rotated pixels and no hint to rotate them. autoOrient
    // bakes the rotation in first, so the stored image needs no tag to be right.
    await sharp(buf, { animated: true }).autoOrient().webp({ quality: 80 }).toFile(path.join(dir, file));
    return file;
  } catch (err) {
    console.error("note image save failed:", err.message);
    await fs.rm(path.join(dir, file), { force: true });
    return null;
  }
}
