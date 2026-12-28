import React, { useEffect } from "react";
import meta from "./meta.json";
import { useStrings } from "./strings";
import LanguageSwitcher from "./LanguageSwitcher";
import PasteBar from "./PasteBar";
import Lightbox from "./Lightbox";
import { STORE_ICONS } from "./icons";
import styles from "./stash.module.css";
import SHOT from "./assets/stash-board.webp";

const { github, online } = meta.repositories[0];

const Stash = () => {
  const { t, language, languages, setLanguage } = useStrings();

  useEffect(() => {
    document.title = t.title;
  }, [t]);

  return (
    <div className={styles.page}>
      <nav className={styles.topbar}>
        <a className={styles.home} href="/">gcc³</a>
        <span className={styles.crumb}>/</span>
        <a className={styles.home} href="/apps">apps</a>
        <span className={styles.crumb}>/</span>
        <span className={styles.crumb}>stash</span>
        <LanguageSwitcher language={language} languages={languages} onChange={setLanguage} />
      </nav>

      <header className={styles.hero}>
        <div className={styles.heroText}>
          <h1 className={styles.wordmark}>stash</h1>
          {/* A heading, not a paragraph: it is the line that says what a name
              as short as this one means, to a reader and to a crawler alike. */}
          <h2 className={styles.tagline}>{t.tagline}</h2>
          <p className={styles.lede}>{t.lede}</p>
          <div className={styles.actions}>
            <a className={styles.primary} href={online} target="_blank" rel="noopener">{t.open}</a>
            <a className={styles.secondary} href={github} target="_blank" rel="noopener">{t.source}</a>
          </div>
          <ul className={styles.platforms}>
            {meta.seo.os.split(",").map((os) => <li key={os}>{os.trim()}</li>)}
          </ul>
        </div>
        <figure className={styles.shot}>
          <Lightbox src={SHOT} alt={t.shotAlt} />
        </figure>
      </header>

      <section className={styles.section}>
        <h2 className={styles.label}>{t.boxTitle}</h2>
        <p className={styles.sectionLede}>{t.boxLede}</p>
        <PasteBar t={t.paste} />
      </section>

      <section className={styles.sectionFlush}>
        <h2 className={styles.label}>{t.storesTitle}</h2>
        <div className={styles.stores}>
          {t.stores.map((store, i) => (
            <div className={styles.store} key={store.name}>
              <div className={styles.storeName}>{STORE_ICONS[i]}{store.name}</div>
              <div className={styles.storeSources}>{store.sources}</div>
            </div>
          ))}
        </div>
      </section>

      <section className={styles.section}>
        <h2 className={styles.label}>{t.behavesTitle}</h2>
        <div className={styles.features}>
          {t.features.map((feature) => (
            <div className={styles.feature} key={feature.name}>
              <h3 className={styles.featureName}>{feature.name}</h3>
              <p className={styles.featureBody}>{feature.body}</p>
            </div>
          ))}
        </div>
      </section>

      <footer className={styles.footer}>
        <div className={styles.footerLinks}>
          <a href={online}>stash.gcc3.com</a>
          <a href={github} target="_blank" rel="noopener">GitHub</a>
          <a href="/">gcc³</a>
        </div>
        <div className={styles.copyright}>© 2026 gcc3.com</div>
      </footer>
    </div>
  );
};

export default Stash;
