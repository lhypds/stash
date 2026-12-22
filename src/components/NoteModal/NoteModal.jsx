import { useCallback, useEffect, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { Checkbox, Modal, TextArea, showToast } from "@ui";
import { MAX_NOTE_IMAGE_MB, MAX_NOTE_IMAGES } from "@utils/api";
import { clipboardFiles, isImageFile, isTextFile } from "@utils/file";
import styles from "./note.module.css";

const MAX_IMAGE_BYTES = MAX_NOTE_IMAGE_MB * 1024 * 1024;

// A dropped text file is read straight into the writing area, so the cap is
// about keeping that area usable rather than anything the server enforces.
const MAX_TEXT_MB = 1;
const MAX_TEXT_BYTES = MAX_TEXT_MB * 1024 * 1024;

// Starting height of the writing area, and the floor its resize handle honors.
// Kept in step with .textArea's min-height.
const NOTE_HEIGHT = 260;

// A file's contents, read whole: as text, or as the data: URL an image is
// previewed from and sent as. Null for one that can't be read.
const readFile = (file, as) =>
  new Promise((resolve) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => resolve(null);
    if (as === "text") reader.readAsText(file);
    else reader.readAsDataURL(file);
  });

// Writes a new note: free text whose first line becomes the card title, plus
// any attached images (up to MAX_NOTE_IMAGES), and an nsfw flag (the NS box
// beside Stash, as in StashAsModal) that keeps the note out of the listing
// while settings.hideNsfw is on. `initialFiles` are files the note is opening
// with — dropped on the page rather than picked in here. `onSave` gets
// { text, images, nsfw, ai }; each image is { data, name }: a data: URL, which
// is how the server takes it, and the file it came from.
export default function NoteModal({ isOpen, initialFiles = null, onClose, onSave }) {
  const { t } = useTranslation();
  const [text, setText] = useState("");
  // Attached images in the order they were added: { id, data, name }
  const [images, setImages] = useState([]);
  const [nsfw, setNsfw] = useState(false);
  const [ai, setAi] = useState(false);
  const [saving, setSaving] = useState(false);
  const textRef = useRef(null);
  const fileRef = useRef(null);
  const formRef = useRef(null);
  // How many images are attached or still being read in. State lags behind a
  // batch that is mid-read, so the limit is counted here instead.
  const takenRef = useRef(0);
  const nextIdRef = useRef(0);

  useEffect(() => {
    if (!isOpen) return;
    setText("");
    setImages([]);
    takenRef.current = 0;
    setNsfw(false);
    setAi(false);
    setSaving(false);
    requestAnimationFrame(() => textRef.current?.focus());
  }, [isOpen]);

  // The one path every file takes, however it arrives — picked with the button,
  // dropped on the modal, pasted, or dropped on the page before the modal even
  // opened — and however many arrive at once. Images become attachments; a
  // text file is read into the writing area.
  const acceptFiles = useCallback(
    async (list) => {
      const files = [...(list || [])].filter(Boolean);
      if (!files.length) return;
      // Each kind of refusal is said once, however many files earned it
      const refused = new Set();

      for (const file of files.filter(isTextFile)) {
        if (file.size > MAX_TEXT_BYTES) {
          refused.add(t("app.textTooLarge", { max: MAX_TEXT_MB }));
          continue;
        }
        // One after another, so several text files land in the order given
        const loaded = await readFile(file, "text");
        if (loaded === null) {
          refused.add(t("app.invalidFile"));
          continue;
        }
        // Appended rather than assigned, so dropping a file never wipes out
        // something already typed. With an empty area it just loads the text.
        setText((prev) => (prev.trim() ? `${prev}\n${loaded}` : loaded));
      }

      if (files.some((f) => !isTextFile(f) && !isImageFile(f))) refused.add(t("app.invalidFile"));

      let picked = files.filter(isImageFile).filter((file) => {
        if (file.size <= MAX_IMAGE_BYTES) return true;
        refused.add(t("app.imageTooLarge", { max: MAX_NOTE_IMAGE_MB }));
        return false;
      });
      const room = MAX_NOTE_IMAGES - takenRef.current;
      if (picked.length > room) {
        refused.add(t("app.tooManyImages", { max: MAX_NOTE_IMAGES }));
        picked = picked.slice(0, room);
      }
      // Claimed before the read, so a second batch arriving meanwhile can't
      // also fill the same room
      takenRef.current += picked.length;
      const read = await Promise.all(
        picked.map(async (file) => {
          const data = await readFile(file, "dataURL");
          return data && { id: nextIdRef.current++, data, name: file.name };
        }),
      );
      const loaded = read.filter(Boolean);
      if (loaded.length < picked.length) {
        takenRef.current -= picked.length - loaded.length;
        refused.add(t("app.invalidImage"));
      }
      if (loaded.length) setImages((prev) => [...prev, ...loaded]);
      if (refused.size) showToast([...refused].join(" "));
    },
    [t],
  );

  function pickImages(e) {
    const files = [...(e.target.files || [])];
    // Let the same file be picked again after being removed
    e.target.value = "";
    acceptFiles(files);
  }

  function removeImage(id) {
    setImages((prev) => prev.filter((i) => i.id !== id));
    takenRef.current -= 1;
  }

  // Files the note opened with (dropped on the page) go through the same
  // checks as picked ones. Declared after the reset above so it wins on open,
  // and re-runs if more are dropped while the modal is already up.
  useEffect(() => {
    if (isOpen && initialFiles?.length) acceptFiles(initialFiles);
  }, [isOpen, initialFiles, acceptFiles]);

  // The drop target is the whole dialog — title bar included — rather than just
  // the attach button, so the listeners go on the modal box itself instead of
  // anything this component renders. dragover has to be prevented for a drop to
  // fire at all, and the drop too: a file dropped on a textarea otherwise gets
  // handled by the browser, which navigates away from the app.
  useEffect(() => {
    const dialog = formRef.current?.closest('[role="dialog"]');
    if (!isOpen || !dialog) return;
    const dragged = (e) => e.dataTransfer?.types?.includes("Files");
    const onDragOver = (e) => {
      if (!dragged(e)) return;
      e.preventDefault();
      dialog.dataset.dragging = "true";
    };
    // Crossing into a child fires dragleave on the ancestor; ignore those
    const onDragLeave = (e) => {
      if (!dialog.contains(e.relatedTarget)) delete dialog.dataset.dragging;
    };
    const onDrop = (e) => {
      delete dialog.dataset.dragging;
      if (!e.dataTransfer?.files?.length) return;
      e.preventDefault();
      acceptFiles(e.dataTransfer.files);
    };
    dialog.addEventListener("dragover", onDragOver);
    dialog.addEventListener("dragleave", onDragLeave);
    dialog.addEventListener("drop", onDrop);
    return () => {
      dialog.removeEventListener("dragover", onDragOver);
      dialog.removeEventListener("dragleave", onDragLeave);
      dialog.removeEventListener("drop", onDrop);
    };
  }, [isOpen, acceptFiles]);

  // Pasting takes images off the clipboard — a screenshot, or one copied from
  // a page — the same way dropping one does. The listener is on the document so
  // a paste lands wherever focus sits, not only in the writing area, and the
  // default paste is only prevented for a file the note takes: a text paste,
  // which carries no file, is left to the textarea.
  useEffect(() => {
    if (!isOpen) return;
    const onPaste = (e) => {
      const files = clipboardFiles(e.clipboardData);
      if (!files.length) return;
      e.preventDefault();
      acceptFiles(files);
    };
    document.addEventListener("paste", onPaste);
    return () => document.removeEventListener("paste", onPaste);
  }, [isOpen, acceptFiles]);

  // An image on its own is enough; only a blank note with no image is nothing.
  const empty = !text.trim() && !images.length;

  async function save() {
    if (saving) return;
    if (empty) {
      showToast(t("app.noteEmpty"));
      textRef.current?.focus();
      return;
    }
    setSaving(true);
    try {
      await onSave({ text, images: images.map(({ data, name }) => ({ data, name })), nsfw, ai });
    } finally {
      setSaving(false);
    }
  }

  return (
    <Modal isOpen={isOpen} onClose={onClose} onSubmit={save} title={t("app.newNote")} className={styles.modal}>
      <div className={styles.form} ref={formRef}>
        <TextArea
          ref={textRef}
          className={styles.textArea}
          value={text}
          minHeight={NOTE_HEIGHT}
          onChange={(e) => setText(e.target.value)}
        />

        <div className={styles.imageRow}>
          <input ref={fileRef} type="file" accept="image/*" multiple className={styles.file} onChange={pickImages} />
          <button
            type="button"
            className={styles.uploadBtn}
            disabled={images.length >= MAX_NOTE_IMAGES}
            onClick={() => fileRef.current?.click()}
          >
            {t("app.attachImage")}
          </button>
          {images.length === 1 && <span className={styles.imageName}>{images[0].name}</span>}
          {images.length > 1 && (
            <span className={styles.imageName}>
              {images.length} / {MAX_NOTE_IMAGES}
            </span>
          )}
        </div>

        {/* One image is shown whole; several become a grid of square thumbs */}
        {images.length > 0 && (
          <div className={images.length === 1 ? styles.previews : `${styles.previews} ${styles.previewGrid}`}>
            {images.map((image) => (
              <div key={image.id} className={styles.previewWrap} title={image.name}>
                <img src={image.data} alt={image.name} className={styles.preview} />
                <button
                  type="button"
                  className={styles.removeBtn}
                  onClick={() => removeImage(image.id)}
                  aria-label={t("app.removeImage")}
                  title={t("app.removeImage")}
                >
                  ✕
                </button>
              </div>
            ))}
          </div>
        )}

        <div className={styles.actions}>
          <Checkbox title={t("app.nsfwHint")} checked={nsfw} onChange={(e) => setNsfw(e.target.checked)}>
            {t("app.nsfw")}
          </Checkbox>
          <Checkbox checked={ai} onChange={(e) => setAi(e.target.checked)}>
            {t("app.ai")}
          </Checkbox>
          <button type="button" className={styles.saveBtn} disabled={saving || empty} onClick={save}>
            {t("app.stash")}
          </button>
        </div>
      </div>
    </Modal>
  );
}
