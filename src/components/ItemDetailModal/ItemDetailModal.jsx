import { useEffect, useRef, useState } from "react";
import { useTranslation } from "react-i18next";
import { Checkbox, Modal, TextArea, showToast } from "@ui";
import ItemThumbnail from "@components/ItemThumbnail";
import { SHOT_STORES, STORE_KEYS, WRITE_STORES } from "@utils/api";
import { sourceName, videoEmbedUrl } from "@utils/url";
import { itemMeta, itemTitle } from "@utils/item";
import { useLongPress } from "@utils/longPress";
import styles from "./detail.module.css";

// CLI commands offered from the Actions rows.
// yt (github.com/lhypds/yt) drives the video row — not available for WeChat,
// whose videos aren't reachable by the yt tool.
const VIDEO_ACTIONS = [
  { flag: "d", label: "app.videoDownload" },
  { flag: "s", label: "app.videoSummaries" },
  { flag: "t", label: "app.videoTranscript" },
];

// ft (github.com/lhypds/ft) drives the preview row — it fetches/summarizes
// page text and has no transcript command.
const TEXT_ACTIONS = [
  { flag: "d", label: "app.textDownload" },
  { flag: "s", label: "app.textSummaries" },
];

function ActionsRow({ tool, actions, url, repoUrl, t }) {
  const [showHelp, setShowHelp] = useState(false);
  const helpRef = useRef(null);

  useEffect(() => {
    function handleOutside(e) {
      if (helpRef.current && !helpRef.current.contains(e.target)) {
        setShowHelp(false);
      }
    }
    document.addEventListener("pointerdown", handleOutside);
    return () => document.removeEventListener("pointerdown", handleOutside);
  }, []);

  async function copyCommand(flag) {
    const command = `${tool} -${flag}u "${url}"`;
    try {
      await navigator.clipboard.writeText(command);
      showToast(t("app.commandCopied"));
    } catch {
      showToast(t("app.commandCopyFailed"));
    }
  }

  return (
    <div className={styles.actionsRow}>
      {actions.map(({ flag, label }) => (
        <button key={flag} className={styles.actionBtn} onClick={() => copyCommand(flag)}>
          {t(label)}
        </button>
      ))}
      <div ref={helpRef} className={styles.helpWrap} data-open={showHelp}>
        <button type="button" className={styles.helpBtn} onClick={() => setShowHelp((v) => !v)} aria-label={t("app.actionsHelp")}>
          ?
        </button>
        <div className={styles.helpPopover}>
          <p className={styles.helpText}>{t("app.actionsHelpText", { tool })}</p>
          <a href={repoUrl} target="_blank" rel="noreferrer" className={styles.helpLink}>
            {repoUrl.replace("https://", "")} ↗
          </a>
        </div>
      </div>
    </div>
  );
}

export default function ItemDetailModal({
  item,
  isOwner,
  stashed,
  onClose,
  onSave,
  onDelete,
  onStash,
  onRefresh,
  onGenerateAI,
}) {
  const { t, i18n } = useTranslation();
  const [note, setNote] = useState(item.note || "");
  // The nsfw flag the item was stashed with (see StashAsModal), editable here
  // alongside the note and saved with it.
  const [nsfw, setNsfw] = useState(item.nsfw === true);
  // The category (store) the item is filed under, changed here and saved with
  // the rest: the item moves to that shelf. A note stays a note, and nothing
  // else becomes one, so a note has no picker and Notes is not offered.
  const [store, setStore] = useState(item.store);
  const canMove = isOwner && !WRITE_STORES.has(item.store);
  // Option-click or press-and-hold picks the store to file it under, same as on
  // the card's own Stash button (see StashAsModal).
  const stashPress = useLongPress({
    onClick: (e) => onStash({ chooseStore: e.altKey }),
    onLongPress: onStash && (() => onStash({ chooseStore: true })),
  });
  const title = itemTitle(item, t);
  const isVideoItem = item.store === "videos" && item.kind === "video";
  const videoEmbed = isVideoItem ? videoEmbedUrl(item.url) : null;
  // A post (e.g. an X/Twitter post) can carry a direct video file instead of
  // an embeddable player URL — play it back with a plain <video> tag, routed
  // through our own server (see /api/video-proxy) since twimg.com 403s a
  // direct browser fetch over its Referer.
  const directVideo = !videoEmbed && item.video ? `/api/video-proxy?url=${encodeURIComponent(item.video)}` : null;
  const source = sourceName(item.url);
  const hasVideoPlayer = Boolean(videoEmbed || directVideo);
  // yt can download from any recognized video platform except WeChat, even
  // when the platform offers no embeddable preview (e.g. Pornhub).
  const showVideoActions = (hasVideoPlayer || isVideoItem) && source !== "WeChat";

  const [generating, setGenerating] = useState(false);

  const dirty = note !== (item.note || "") || nsfw !== (item.nsfw === true) || store !== item.store;
  const patch = { note, nsfw, ...(store !== item.store ? { store } : {}) };
  const stashedDate = item.stashedAt ? new Date(item.stashedAt).toLocaleString(i18n.language) : "";

  async function copyLink() {
    try {
      await navigator.clipboard.writeText(item.url);
      showToast(t("app.linkCopied"));
    } catch {
      showToast(t("app.copyFailed"));
    }
  }

  // The system share sheet where there is one (phones, Safari); copying the
  // link everywhere else. Dismissing the sheet is not a failure.
  async function shareLink() {
    if (!navigator.share) return copyLink();
    try {
      await navigator.share({ title, url: item.url });
    } catch (err) {
      if (err?.name !== "AbortError") copyLink();
    }
  }

  async function copyInstallCommand() {
    try {
      await navigator.clipboard.writeText(item.installCommand);
      showToast(t("app.commandCopied"));
    } catch {
      showToast(t("app.commandCopyFailed"));
    }
  }

  return (
    <Modal
      isOpen
      onClose={onClose}
      // Matches the Save button: only an owner's unsaved edit has anything to save.
      // Cmd+S passes { keepOpen: true } through, to save without closing.
      onSubmit={isOwner && dirty ? (opts) => onSave(item, patch, opts) : undefined}
      title={title}
      closeOnOverlay
      headerActions={
        <>
          {onGenerateAI && (
            <button
              type="button"
              className={styles.refreshBtn}
              onClick={() => {
                setGenerating(true);
                onGenerateAI().finally(() => setGenerating(false));
              }}
              disabled={generating}
              aria-label={t("app.aiGenerate")}
              title={t("app.aiGenerate")}
            >
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M12 5a3 3 0 1 0-5.997.125 4 4 0 0 0-2.526 5.77 4 4 0 0 0 .556 6.588A4 4 0 1 0 12 18Z" />
                <path d="M12 5a3 3 0 1 1 5.997.125 4 4 0 0 1 2.526 5.77 4 4 0 0 1-.556 6.588A4 4 0 1 1 12 18Z" />
                <path d="M15 13a4.5 4.5 0 0 1-3-4 4.5 4.5 0 0 1-3 4" />
                <path d="M17.599 6.5a3 3 0 0 0 .399-1.375" />
                <path d="M6.003 5.125A3 3 0 0 0 6.401 6.5" />
                <path d="M3.477 10.896a4 4 0 0 1 .585-.396" />
                <path d="M19.938 10.5a4 4 0 0 1 .585.396" />
                <path d="M6 18a4 4 0 0 1-1.967-.516" />
                <path d="M19.967 17.484A4 4 0 0 1 18 18" />
              </svg>
            </button>
          )}
          {onRefresh && (
            <button
              type="button"
              className={styles.refreshBtn}
              onClick={onRefresh}
              aria-label={t("app.refresh")}
              title={t("app.refresh")}
            >
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
                <polyline points="23 4 23 10 17 10" />
                <path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10" />
              </svg>
            </button>
          )}
        </>
      }
    >
      <div className={styles.body}>
        <div className={styles.top}>
          {/* A note's image is its content, not an icon — it gets its own
              full-width block below instead of a thumbnail up here. */}
          {/* The cached picture opens on its own, full size: when the
              original link is gone, it is often all that is left to read. */}
          {item.kind !== "note" &&
            (item.iconUrl ? (
              <a
                href={item.iconUrl}
                target="_blank"
                rel="noreferrer"
                className={styles.bigIconLink}
                title={t("app.imageOpen")}
              >
                <ItemThumbnail
                  src={item.iconUrl}
                  name={title}
                  fallback={item.kind === "page" ? item.byline : undefined}
                  className={styles.bigIcon}
                />
              </a>
            ) : (
              <ItemThumbnail
                src={item.iconUrl}
                name={title}
                fallback={item.kind === "page" ? item.byline : undefined}
                className={styles.bigIcon}
              />
            ))}
          <div className={styles.info}>
            {item.byline && (
              <span>
                {t("app.byline")}: {item.byline}
              </span>
            )}
            {source && (
              <span>
                {t("app.sourceSelect")}: {source}
              </span>
            )}
            <span className={styles.bundle}>
              {t("app.meta")}: {itemMeta(item, t)}
            </span>
            <span>
              {t("app.stashedAt")}: {stashedDate}
            </span>
            {item.url && (
              <div className={styles.linkRow}>
                <a href={item.url} target="_blank" rel="noreferrer" className={styles.linkAction}>
                  {t("app.viewInStore")} ↗
                </a>
                <button type="button" className={styles.linkAction} onClick={shareLink}>
                  {t("button.share")}
                  <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                    <path d="M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8" />
                    <polyline points="16 6 12 2 8 6" />
                    <line x1="12" y1="2" x2="12" y2="15" />
                  </svg>
                </button>
                <button type="button" className={styles.linkAction} onClick={copyLink}>
                  {t("app.share")}
                  <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                    <path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71" />
                    <path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71" />
                  </svg>
                </button>
              </div>
            )}
          </div>
        </div>

        {/* Every image the note carries, one under another, each opening on
            its own. An older note lists just its iconUrl. */}
        {item.kind === "note" &&
          (item.imageUrls?.length ? item.imageUrls : item.iconUrl ? [item.iconUrl] : []).map((src, i, all) => (
            <div key={src}>
              <div className={styles.labelRow}>
                <label className={styles.label}>
                  {t("app.image")}
                  {all.length > 1 && ` ${i + 1}/${all.length}`}
                </label>
                <a href={src} target="_blank" rel="noreferrer" className={styles.shotLink}>
                  {t("app.imageOpen")} ↗
                </a>
              </div>
              <div className={styles.shotWrap}>
                <img src={src} alt={title} className={styles.shot} loading="lazy" />
              </div>
            </div>
          ))}

        {item.preview && (
          <div>
            <label className={styles.label}>{t("app.preview")}</label>
            <p className={styles.previewText}>{item.preview}</p>
            <ActionsRow tool="ft" actions={TEXT_ACTIONS} url={item.url} repoUrl="https://github.com/lhypds/ft" t={t} />
          </div>
        )}

        {item.installCommand && (
          <div>
            <label className={styles.label}>{t("app.install")}</label>
            <div className={styles.installCommandWrap}>
              <p className={styles.installCommand}>{item.installCommand}</p>
              <button
                type="button"
                className={styles.copyIconBtn}
                onClick={copyInstallCommand}
                aria-label={t("app.copy")}
                title={t("app.copy")}
              >
                <svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
                  <rect x="9" y="9" width="13" height="13" rx="2" />
                  <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1" />
                </svg>
              </button>
            </div>
          </div>
        )}

        {(hasVideoPlayer || showVideoActions) && (
          <div>
            <div className={styles.labelRow}>
              <label className={styles.label}>{t("app.video")}</label>
              <a href={item.url} target="_blank" rel="noreferrer" className={styles.shotLink}>
                {t("app.videoOpen")} ↗
              </a>
            </div>
            {hasVideoPlayer && (
              <div className={styles.videoWrap}>
                {videoEmbed ? (
                  <iframe
                    src={videoEmbed}
                    title={title}
                    className={styles.video}
                    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share"
                    allowFullScreen
                  />
                ) : (
                  <video src={directVideo} poster={item.iconUrl || undefined} className={styles.video} controls />
                )}
              </div>
            )}
            {showVideoActions && (
              <ActionsRow tool="yt" actions={VIDEO_ACTIONS} url={item.url} repoUrl="https://github.com/lhypds/yt" t={t} />
            )}
          </div>
        )}

        {item.screenshotUrl ? (
          <div>
            <div className={styles.labelRow}>
              <label className={styles.label}>{t("app.screenshot")}</label>
              <a href={item.screenshotUrl} target="_blank" rel="noreferrer" className={styles.shotLink}>
                {t("app.screenshotOpen")} ↗
              </a>
            </div>
            <div className={styles.shotWrap}>
              <img src={item.screenshotUrl} alt={t("app.screenshot")} className={styles.shot} loading="lazy" />
            </div>
          </div>
        ) : SHOT_STORES.has(item.store) ? (
          <div>
            <label className={styles.label}>{t("app.screenshot")}</label>
            <p className={styles.shotPending}>{t(item.screenshotFailed ? "app.screenshotFailed" : "app.screenshotPending")}</p>
          </div>
        ) : null}

        <div>
          <label className={styles.label}>{t("app.note")}</label>
          <TextArea
            className={styles.noteArea}
            value={note}
            minHeight={120}
            readOnly={!isOwner}
            onChange={(e) => setNote(e.target.value)}
          />
        </div>

        {item.ai?.comment && (
          <div>
            <label className={styles.label}>{t("app.ai")}</label>
            <p className={styles.previewText}>{item.ai.comment}</p>
          </div>
        )}

        {canMove && (
          <div className={styles.categoryRow}>
            <label className={styles.label} htmlFor="item-category">
              {t("app.category")}
            </label>
            <select
              id="item-category"
              className={styles.categorySelect}
              value={store}
              onChange={(e) => setStore(e.target.value)}
            >
              {STORE_KEYS.filter((s) => !WRITE_STORES.has(s)).map((s) => (
                <option key={s} value={s}>
                  {t(`app.storeNames.${s}`)}
                </option>
              ))}
            </select>
          </div>
        )}

        {isOwner ? (
          <div className={styles.actions}>
            <Checkbox
              className={styles.nsField}
              title={t("app.nsfwHint")}
              checked={nsfw}
              onChange={(e) => setNsfw(e.target.checked)}
            >
              {t("app.nsfw")}
            </Checkbox>
            <button className={styles.deleteBtn} onClick={() => onDelete(item)}>
              {t("button.delete")}
            </button>
            <button className={styles.saveBtn} disabled={!dirty} onClick={() => onSave(item, patch)}>
              {t("button.save")}
            </button>
          </div>
        ) : (
          onStash && (
            <div className={styles.actions}>
              <button
                className={styles.saveBtn}
                disabled={stashed}
                title={stashed ? undefined : t("app.stashAsHint")}
                {...stashPress}
              >
                {stashed ? `✓ ${t("app.stashed")}` : t("app.stash")}
              </button>
            </div>
          )
        )}
      </div>
    </Modal>
  );
}
