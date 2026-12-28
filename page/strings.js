import meta from "./meta.json";
import { useEffect, useState } from "react";

// Everything this page says, in the three languages the gcc³ apps speak.
// Kept inside the page folder so stash stays a self-contained thing.
const STRINGS = {
  en: {
    // The English title is the one a search result carries, so it is kept
    // where the rest of the page's search metadata lives.
    title: meta.seo.title,
    tagline: "Paste a link. Keep the thing.",
    lede: "Pages, posts, videos, channels, conversations, repositories, mobile apps — the things you find in a day scatter across a dozen apps that will not talk to each other. stash puts them in one place, with a note attached, in a collection you can share or take away with you.",
    open: "Open stash",
    source: "Source on GitHub",
    shotAlt: "The stash grid: rows of kept items, each with a picture, a title, the source it came from and a note",
    boxTitle: "One box for everything",
    boxLede: "There is nothing to file. Paste a link and stash reads it, works out what it is, and puts it in the right place. Type something that is not a link and it becomes a note.",
    paste: {
      placeholder: "paste links, type text...",
      inputAria: "Paste a link or type text",
      stash: "Stash",
      try: "try",
      working: "Analyzing…",
      empty: "Nothing stashed yet.",
      samples: [
        {
          chip: "GitHub",
          store: "Repositories",
          source: "GitHub",
          name: "lhypds/stash",
          byline: "lhypds",
          preview: "Stashing things like pages, posts, videos, channels, repositories and mobile apps — into a personal, shareable collection.",
          meta: "TypeScript · MIT",
        },
        {
          chip: "YouTube",
          store: "Videos",
          source: "YouTube",
          name: "Me at the zoo",
          byline: "jawed",
          preview: "The first video uploaded to YouTube. Recorded at the San Diego Zoo.",
          meta: "0:19 · 2005",
        },
        {
          chip: "ChatGPT",
          store: "Chats",
          source: "ChatGPT",
          name: "Shared conversation",
          byline: "ChatGPT",
          preview: "A shared conversation is read like any other page, and a screenshot of it is kept alongside the text.",
          meta: "screenshot captured",
        },
        {
          chip: "App Store",
          store: "Apps",
          source: "App Store",
          name: "An app you found",
          byline: "Its developer",
          preview: "Name, icon, developer and description come straight from the store listing.",
          meta: "iOS",
        },
        {
          chip: "Plain text",
          store: "Notes",
          source: "Written by you",
          name: "a thought worth keeping",
          byline: "you",
          preview: "Anything that is not a link becomes a note. Attach an image or a text file to it.",
          meta: "note",
        },
      ],
      fallback: {
        store: "Pages",
        source: "Other",
        name: "Any other link",
        byline: "the page itself",
        preview: "Every link that is not one of the recognised platforms is still stashed as a page — title, image and description read from the page, plus a screenshot.",
        meta: "screenshot captured",
      },
    },
    storesTitle: "Ten stores",
    stores: [
      { name: "Pages", sources: "Any website" },
      { name: "Posts", sources: "X · Threads · Instagram · RedNote · Facebook · Bluesky · Mastodon · Zhihu · WeChat" },
      { name: "Publishers", sources: "Profile pages on the same platforms as Posts" },
      { name: "Videos", sources: "YouTube · bilibili · TikTok · WeChat Channels · Vimeo · Twitch · niconico" },
      { name: "Channels", sources: "Creator pages on the same platforms as Videos" },
      { name: "Chats", sources: "ChatGPT · Gemini · Grok · Claude · Doubao" },
      { name: "Repositories", sources: "GitHub · GitLab · Bitbucket · Codeberg · Gitee" },
      { name: "Apps", sources: "App Store · Google Play — found by searching, not by link" },
      { name: "Skills", sources: "skills.sh — found by searching, not by link" },
      { name: "Notes", sources: "Written by you, with an image or a text file attached" },
    ],
    behavesTitle: "How it behaves",
    features: [
      {
        name: "A name and a password are the whole sign-up",
        body: "No email, no confirmation link, no waiting. Type the name you want, choose a password on the next screen, and the stash is yours. There is nothing to reset by mail, because stash never asked for an address.",
      },
      {
        name: "File it where you want it",
        body: "stash guesses the shelf, but the guess is not the last word: hold Option — or press and hold on a phone — and pick the store yourself, writing the note in the same breath.",
      },
      {
        name: "Rich previews, not bare links",
        body: "Title, image, author and a snippet are pulled from the page itself, so a stashed item still means something a year from now. Pages and chats also keep a screenshot.",
      },
      {
        name: "Nothing is lost to a bad fetch",
        body: "When a site refuses to be read, stash keeps the link anyway as a plain page. Refresh it another day and the title and picture fill themselves in — and any item can be re-read the same way, without touching your note or the day you kept it.",
      },
      {
        name: "Videos play where you kept them",
        body: "A stashed X or Instagram video plays in the card itself, not on a round trip back to a site that will ask you to log in.",
      },
      {
        name: "Notes on anything",
        body: "Add your own note beside an item — why you kept it, what to do with it. Paste an image straight in; a photo from a phone camera is stored the way you took it, not on its side.",
      },
      {
        name: "Search and filter",
        body: "Search across everything you have kept, or narrow to one store and one source.",
      },
      {
        name: "Take what you find in someone else's",
        body: "Every stash is readable at its own address. Find something in one you like and it copies straight across into yours — note and all — with nothing kept twice.",
      },
      {
        name: "Yours to take",
        body: "Share your stash with a link, or export the whole thing as a ZIP whenever you like. Add it to a phone's home screen and it opens like an app.",
      },
    ],
  },

  zh: {
    title: "stash — 把找到的东西留下来",
    tagline: "粘一条链接，东西就留下了。",
    lede: "网页、帖子、视频、频道、对话、代码仓库、手机应用 —— 一天里遇到的东西散落在十几个互不搭理的应用里。stash 把它们放到同一个地方，可以附上一段自己的备注，整个集合能分享，也能随时打包带走。",
    open: "打开 stash",
    source: "在 GitHub 查看源码",
    shotAlt: "stash 的网格：一行行收好的条目，每个都有图片、标题、来源和备注",
    boxTitle: "一个框，收下所有东西",
    boxLede: "没有需要归档的动作。粘一条链接，stash 会去读它、判断它是什么，然后放到该放的地方。输入的不是链接，它就成为一条笔记。",
    paste: {
      placeholder: "粘贴链接，或直接打字…",
      inputAria: "粘贴链接或输入文字",
      stash: "收下",
      try: "试试",
      working: "解析中…",
      empty: "还什么都没收。",
      samples: [
        {
          chip: "GitHub",
          store: "代码仓库",
          source: "GitHub",
          name: "lhypds/stash",
          byline: "lhypds",
          preview: "把网页、帖子、视频、频道、仓库和手机应用这类东西，收进一个属于自己、也能分享的集合。",
          meta: "TypeScript · MIT",
        },
        {
          chip: "YouTube",
          store: "视频",
          source: "YouTube",
          name: "Me at the zoo",
          byline: "jawed",
          preview: "YouTube 上传的第一个视频，拍摄于圣地亚哥动物园。",
          meta: "0:19 · 2005",
        },
        {
          chip: "ChatGPT",
          store: "对话",
          source: "ChatGPT",
          name: "分享出来的对话",
          byline: "ChatGPT",
          preview: "分享出来的对话会像普通网页一样被读取，并且连同正文一起保留一张截图。",
          meta: "已截图",
        },
        {
          chip: "App Store",
          store: "应用",
          source: "App Store",
          name: "你发现的一个应用",
          byline: "它的开发者",
          preview: "名称、图标、开发者和介绍，都直接取自商店页面。",
          meta: "iOS",
        },
        {
          chip: "纯文字",
          store: "笔记",
          source: "你自己写的",
          name: "一个值得留下的想法",
          byline: "你",
          preview: "不是链接的内容都会变成笔记，可以再附上一张图或一个文本文件。",
          meta: "笔记",
        },
      ],
      fallback: {
        store: "网页",
        source: "其他",
        name: "任何其他链接",
        byline: "网页本身",
        preview: "不属于已识别平台的链接，同样会作为网页收下 —— 标题、配图和描述取自网页本身，另外还有一张截图。",
        meta: "已截图",
      },
    },
    storesTitle: "十个库",
    stores: [
      { name: "网页", sources: "任何网站" },
      { name: "帖子", sources: "X · Threads · Instagram · 小红书 · Facebook · Bluesky · Mastodon · 知乎 · 微信" },
      { name: "作者", sources: "与「帖子」相同平台上的主页" },
      { name: "视频", sources: "YouTube · 哔哩哔哩 · TikTok · 微信视频号 · Vimeo · Twitch · niconico" },
      { name: "频道", sources: "与「视频」相同平台上的创作者页面" },
      { name: "对话", sources: "ChatGPT · Gemini · Grok · Claude · 豆包" },
      { name: "代码仓库", sources: "GitHub · GitLab · Bitbucket · Codeberg · Gitee" },
      { name: "应用", sources: "App Store · Google Play —— 用搜索找，不是贴链接" },
      { name: "Skills", sources: "skills.sh —— 用搜索找，不是贴链接" },
      { name: "笔记", sources: "你自己写的，可附一张图或一个文本文件" },
    ],
    behavesTitle: "它是怎么运作的",
    features: [
      {
        name: "一个名字加一个密码，注册就完了",
        body: "没有邮箱、没有确认链接、不用等。输入想用的名字，下一步选个密码，这个 stash 就是你的了。没有什么可以通过邮件重置 —— stash 从头就没要过你的地址。",
      },
      {
        name: "收到哪个库，你说了算",
        body: "stash 会猜该放哪个架子，但猜的不是最终答案：按住 Option —— 手机上长按 —— 自己挑一个库，顺手把备注也写了。",
      },
      {
        name: "带内容的预览，不是光秃秃的链接",
        body: "标题、配图、作者和摘要都从网页本身取回，所以一年之后再看，收下的那一条仍然是有意义的。网页和对话还会另存一张截图。",
      },
      {
        name: "读取失败也丢不了东西",
        body: "网站拒绝被读取的时候，stash 照样把链接当成一个普通网页收下。改天刷新一下，标题和图片会自己补齐 —— 任何条目都能这样重读一遍，你的备注和收下的日期不会被动到。",
      },
      {
        name: "视频就在收下的地方播放",
        body: "收下的 X 或 Instagram 视频直接在卡片里播，不必绕回那个会要求你登录的网站。",
      },
      {
        name: "什么都能加备注",
        body: "在条目旁边写下你自己的话 —— 为什么留它、打算拿它做什么。图片可以直接粘进去；手机拍的照片按你拍的方向存，不会躺着。",
      },
      {
        name: "搜索与筛选",
        body: "在收下的所有东西里搜索，或者只看某一个库、某一个来源。",
      },
      {
        name: "看上别人收的，拿过来",
        body: "每个 stash 都有自己的地址，可以被翻看。在别人那里看到喜欢的，一下就复制进你自己的 —— 连备注一起 —— 且什么都不会存两份。",
      },
      {
        name: "东西是你的",
        body: "用一条链接分享你的 stash，或者随时把整个集合导出成一个 ZIP。加到手机主屏幕上，它像一个应用一样打开。",
      },
    ],
  },

  ja: {
    title: "stash — 見つけたものを、そのまま残す",
    tagline: "リンクを貼れば、それが残る。",
    lede: "ページ、投稿、動画、チャンネル、会話、リポジトリ、モバイルアプリ —— 一日のうちに見つけるものは、互いに口をきかない十数個のアプリに散らばります。stash はそれを一か所に集め、自分のメモを添えて、共有もエクスポートもできる一つのコレクションにします。",
    open: "stash を開く",
    source: "GitHub のソース",
    shotAlt: "stash のグリッド：しまった項目が並び、どれにも画像・タイトル・取得元・メモが付く",
    boxTitle: "何でも入る、一つの入力欄",
    boxLede: "整理の手間はありません。リンクを貼れば stash がそれを読み、何なのかを判断して、あるべき場所へ置きます。リンクでないものを打てば、それはノートになります。",
    paste: {
      placeholder: "リンクを貼るか、そのまま入力…",
      inputAria: "リンクを貼るかテキストを入力",
      stash: "残す",
      try: "お試し",
      working: "解析中…",
      empty: "まだ何もありません。",
      samples: [
        {
          chip: "GitHub",
          store: "リポジトリ",
          source: "GitHub",
          name: "lhypds/stash",
          byline: "lhypds",
          preview: "ページ、投稿、動画、チャンネル、リポジトリ、モバイルアプリを、自分だけの、そして共有できるコレクションへ。",
          meta: "TypeScript · MIT",
        },
        {
          chip: "YouTube",
          store: "動画",
          source: "YouTube",
          name: "Me at the zoo",
          byline: "jawed",
          preview: "YouTube に最初に投稿された動画。サンディエゴ動物園にて。",
          meta: "0:19 · 2005",
        },
        {
          chip: "ChatGPT",
          store: "会話",
          source: "ChatGPT",
          name: "共有された会話",
          byline: "ChatGPT",
          preview: "共有された会話も他のページと同じように読まれ、本文とあわせてスクリーンショットが残ります。",
          meta: "スクリーンショット取得済み",
        },
        {
          chip: "App Store",
          store: "アプリ",
          source: "App Store",
          name: "見つけたアプリ",
          byline: "その開発者",
          preview: "名前、アイコン、開発者、説明は、ストアの掲載情報からそのまま。",
          meta: "iOS",
        },
        {
          chip: "テキスト",
          store: "ノート",
          source: "自分で書いたもの",
          name: "残しておきたい思いつき",
          byline: "あなた",
          preview: "リンクでないものはノートになります。画像やテキストファイルを添えられます。",
          meta: "ノート",
        },
      ],
      fallback: {
        store: "ページ",
        source: "その他",
        name: "そのほかのリンク",
        byline: "ページそのもの",
        preview: "対応プラットフォーム以外のリンクも、ページとして残せます。タイトル・画像・説明はページから読み取り、スクリーンショットも一緒に。",
        meta: "スクリーンショット取得済み",
      },
    },
    storesTitle: "十のストア",
    stores: [
      { name: "ページ", sources: "あらゆるウェブサイト" },
      { name: "投稿", sources: "X · Threads · Instagram · RedNote · Facebook · Bluesky · Mastodon · 知乎 · WeChat" },
      { name: "投稿者", sources: "「投稿」と同じプラットフォームのプロフィールページ" },
      { name: "動画", sources: "YouTube · bilibili · TikTok · WeChat チャンネル · Vimeo · Twitch · ニコニコ" },
      { name: "チャンネル", sources: "「動画」と同じプラットフォームの制作者ページ" },
      { name: "会話", sources: "ChatGPT · Gemini · Grok · Claude · Doubao" },
      { name: "リポジトリ", sources: "GitHub · GitLab · Bitbucket · Codeberg · Gitee" },
      { name: "アプリ", sources: "App Store · Google Play —— リンクではなく検索から" },
      { name: "Skills", sources: "skills.sh —— リンクではなく検索から" },
      { name: "ノート", sources: "自分で書いたもの。画像やテキストファイルを添えて" },
    ],
    behavesTitle: "ふるまい",
    features: [
      {
        name: "名前とパスワード、それだけの登録",
        body: "メールも確認リンクも、待ち時間もありません。使いたい名前を打ち、次の画面でパスワードを選べば、その stash はあなたのものです。メールで再設定するものは何もありません —— stash は最初からアドレスを訊いていないので。",
      },
      {
        name: "どのストアに置くかは、あなたが決めていい",
        body: "stash は棚を推測しますが、推測が最終決定ではありません。Option を押しながら —— 電話なら長押しで —— ストアを自分で選び、同じ手でメモまで書けます。",
      },
      {
        name: "裸のリンクではなく、中身の見えるカード",
        body: "タイトル、画像、著者、抜粋をページ自身から取ってくるので、一年後に見ても意味が残ります。ページと会話にはスクリーンショットも。",
      },
      {
        name: "読めなかったものも、失われない",
        body: "読み取りを拒むサイトでも、stash はリンクをただのページとして残します。別の日に更新すればタイトルと画像がひとりでに埋まり —— どの項目も同じように読み直せて、メモも残した日付も動きません。",
      },
      {
        name: "動画は残した場所で再生",
        body: "残した X や Instagram の動画はカードの中でそのまま再生されます。ログインを求めてくるサイトへ戻る回り道はありません。",
      },
      {
        name: "何にでもメモを",
        body: "項目の隣に自分の言葉を —— なぜ残したのか、どうするつもりなのか。画像は貼り付けるだけで入り、電話のカメラで撮った写真は撮ったままの向きで残ります。",
      },
      {
        name: "検索と絞り込み",
        body: "残したもの全体を検索するか、ストアと出どころで絞り込むか。",
      },
      {
        name: "ほかの人の stash から、持ってくる",
        body: "どの stash にも自分のアドレスがあり、読むことができます。誰かのところで見つけた気に入りは、メモごとそのまま自分の stash へ写せます —— 何ひとつ二重には持たずに。",
      },
      {
        name: "持ち出せる",
        body: "リンク一本で共有、いつでも丸ごと ZIP でエクスポート。電話のホーム画面に足せば、アプリのように開きます。",
      },
    ],
  },

  fr: {
    title: "stash — gardez les liens, vidéos et notes que vous trouvez",
    tagline: "Collez un lien. Gardez la chose.",
    lede: "Pages, publications, vidéos, chaînes, conversations, dépôts, applis mobiles — ce que vous trouvez dans une journée s'éparpille dans une douzaine d'applis qui ne se parlent pas. stash les réunit au même endroit, avec une note jointe, dans une collection que vous pouvez partager ou emporter.",
    open: "Ouvrir stash",
    source: "Code source sur GitHub",
    shotAlt: "La grille de stash : des rangées d'éléments gardés, chacun avec une image, un titre, sa source et une note",
    boxTitle: "Une seule boîte pour tout",
    boxLede: "Rien à classer. Collez un lien et stash le lit, comprend ce que c'est et le range au bon endroit. Tapez autre chose qu'un lien et cela devient une note.",
    paste: {
      placeholder: "collez des liens, tapez du texte...",
      inputAria: "Collez un lien ou tapez du texte",
      stash: "Garder",
      try: "essayer",
      working: "Analyse…",
      empty: "Rien de gardé pour l'instant.",
      samples: [
        {
          chip: "GitHub",
          store: "Dépôts",
          source: "GitHub",
          name: "lhypds/stash",
          byline: "lhypds",
          preview: "Ranger pages, publications, vidéos, chaînes, dépôts et applis mobiles dans une collection personnelle et partageable.",
          meta: "TypeScript · MIT",
        },
        {
          chip: "YouTube",
          store: "Vidéos",
          source: "YouTube",
          name: "Me at the zoo",
          byline: "jawed",
          preview: "La première vidéo mise en ligne sur YouTube. Tournée au zoo de San Diego.",
          meta: "0:19 · 2005",
        },
        {
          chip: "ChatGPT",
          store: "Conversations",
          source: "ChatGPT",
          name: "Conversation partagée",
          byline: "ChatGPT",
          preview: "Une conversation partagée se lit comme n'importe quelle page, et une capture d'écran est gardée avec le texte.",
          meta: "capture d'écran prise",
        },
        {
          chip: "App Store",
          store: "Applis",
          source: "App Store",
          name: "Une appli que vous avez trouvée",
          byline: "Son développeur",
          preview: "Nom, icône, développeur et description viennent directement de la fiche du store.",
          meta: "iOS",
        },
        {
          chip: "Texte brut",
          store: "Notes",
          source: "Écrit par vous",
          name: "une idée à garder",
          byline: "vous",
          preview: "Tout ce qui n'est pas un lien devient une note. Joignez-y une image ou un fichier texte.",
          meta: "note",
        },
      ],
      fallback: {
        store: "Pages",
        source: "Autre",
        name: "Tout autre lien",
        byline: "la page elle-même",
        preview: "Un lien qui ne vient pas d'une plateforme reconnue est quand même gardé comme page — titre, image et description lus sur la page, plus une capture d'écran.",
        meta: "capture d'écran prise",
      },
    },
    storesTitle: "Dix rayons",
    stores: [
      { name: "Pages", sources: "N'importe quel site" },
      { name: "Publications", sources: "X · Threads · Instagram · RedNote · Facebook · Bluesky · Mastodon · Zhihu · WeChat" },
      { name: "Auteurs", sources: "Pages de profil sur les mêmes plateformes que les Publications" },
      { name: "Vidéos", sources: "YouTube · bilibili · TikTok · WeChat Channels · Vimeo · Twitch · niconico" },
      { name: "Chaînes", sources: "Pages de créateurs sur les mêmes plateformes que les Vidéos" },
      { name: "Conversations", sources: "ChatGPT · Gemini · Grok · Claude · Doubao" },
      { name: "Dépôts", sources: "GitHub · GitLab · Bitbucket · Codeberg · Gitee" },
      { name: "Applis", sources: "App Store · Google Play — par recherche, pas par lien" },
      { name: "Skills", sources: "skills.sh — par recherche, pas par lien" },
      { name: "Notes", sources: "Écrites par vous, avec une image ou un fichier texte joint" },
    ],
    behavesTitle: "Comment ça marche",
    features: [
      {
        name: "Un nom et un mot de passe, c'est toute l'inscription",
        body: "Pas d'e-mail, pas de lien de confirmation, pas d'attente. Tapez le nom que vous voulez, choisissez un mot de passe à l'écran suivant, et le stash est à vous. Rien à réinitialiser par courriel, puisque stash ne vous a jamais demandé d'adresse.",
      },
      {
        name: "Rangez-le où vous voulez",
        body: "stash devine l'étagère, mais sa supposition n'a pas le dernier mot : maintenez Option — ou un appui long sur téléphone — et choisissez le rayon vous-même, en écrivant la note dans la foulée.",
      },
      {
        name: "Des aperçus riches, pas des liens nus",
        body: "Titre, image, auteur et extrait sont tirés de la page elle-même, pour qu'un élément gardé veuille encore dire quelque chose dans un an. Les pages et les conversations gardent aussi une capture d'écran.",
      },
      {
        name: "Rien ne se perd sur un échec de lecture",
        body: "Quand un site refuse d'être lu, stash garde quand même le lien comme simple page. Actualisez-le un autre jour et le titre et l'image se remplissent d'eux-mêmes — et tout élément peut être relu de la même façon, sans toucher à votre note ni au jour où vous l'avez gardé.",
      },
      {
        name: "Les vidéos se lisent là où vous les avez gardées",
        body: "Une vidéo X ou Instagram gardée se lit dans la carte elle-même, sans aller-retour vers un site qui vous demandera de vous connecter.",
      },
      {
        name: "Des notes sur tout",
        body: "Ajoutez votre propre note à côté d'un élément — pourquoi vous l'avez gardé, ce que vous comptez en faire. Collez une image directement ; une photo prise avec un téléphone est enregistrée dans le bon sens, pas couchée.",
      },
      {
        name: "Recherche et filtres",
        body: "Cherchez dans tout ce que vous avez gardé, ou limitez-vous à un rayon et une source.",
      },
      {
        name: "Prenez ce que vous trouvez chez les autres",
        body: "Chaque stash se consulte à sa propre adresse. Un élément vous plaît dans celui de quelqu'un ? Il se copie directement dans le vôtre — note comprise — sans jamais être gardé deux fois.",
      },
      {
        name: "À emporter",
        body: "Partagez votre stash avec un lien, ou exportez-le en entier au format ZIP quand vous voulez. Ajoutez-le à l'écran d'accueil d'un téléphone et il s'ouvre comme une appli.",
      },
    ],
  },

  es: {
    title: "stash — guarda los enlaces, vídeos y notas que encuentras",
    tagline: "Pega un enlace. Quédate con la cosa.",
    lede: "Páginas, publicaciones, vídeos, canales, conversaciones, repositorios, apps móviles — lo que encuentras en un día se dispersa por una docena de apps que no se hablan entre sí. stash lo reúne en un solo lugar, con una nota adjunta, en una colección que puedes compartir o llevarte contigo.",
    open: "Abrir stash",
    source: "Código en GitHub",
    shotAlt: "La cuadrícula de stash: filas de elementos guardados, cada uno con una imagen, un título, su origen y una nota",
    boxTitle: "Una caja para todo",
    boxLede: "No hay nada que archivar. Pega un enlace y stash lo lee, averigua qué es y lo pone en su sitio. Escribe algo que no sea un enlace y se convierte en una nota.",
    paste: {
      placeholder: "pega enlaces, escribe texto...",
      inputAria: "Pega un enlace o escribe texto",
      stash: "Guardar",
      try: "prueba",
      working: "Analizando…",
      empty: "Aún no hay nada guardado.",
      samples: [
        {
          chip: "GitHub",
          store: "Repositorios",
          source: "GitHub",
          name: "lhypds/stash",
          byline: "lhypds",
          preview: "Guardar páginas, publicaciones, vídeos, canales, repositorios y apps móviles en una colección personal y compartible.",
          meta: "TypeScript · MIT",
        },
        {
          chip: "YouTube",
          store: "Vídeos",
          source: "YouTube",
          name: "Me at the zoo",
          byline: "jawed",
          preview: "El primer vídeo subido a YouTube. Grabado en el zoo de San Diego.",
          meta: "0:19 · 2005",
        },
        {
          chip: "ChatGPT",
          store: "Chats",
          source: "ChatGPT",
          name: "Conversación compartida",
          byline: "ChatGPT",
          preview: "Una conversación compartida se lee como cualquier otra página, y se guarda una captura de pantalla junto al texto.",
          meta: "captura tomada",
        },
        {
          chip: "App Store",
          store: "Apps",
          source: "App Store",
          name: "Una app que encontraste",
          byline: "Su desarrollador",
          preview: "Nombre, icono, desarrollador y descripción salen directamente de la ficha de la tienda.",
          meta: "iOS",
        },
        {
          chip: "Texto",
          store: "Notas",
          source: "Escrito por ti",
          name: "una idea que vale la pena guardar",
          byline: "tú",
          preview: "Todo lo que no es un enlace se convierte en nota. Adjúntale una imagen o un archivo de texto.",
          meta: "nota",
        },
      ],
      fallback: {
        store: "Páginas",
        source: "Otro",
        name: "Cualquier otro enlace",
        byline: "la propia página",
        preview: "Cualquier enlace que no sea de una plataforma reconocida se guarda igualmente como página — título, imagen y descripción leídos de la página, más una captura de pantalla.",
        meta: "captura tomada",
      },
    },
    storesTitle: "Diez secciones",
    stores: [
      { name: "Páginas", sources: "Cualquier sitio web" },
      { name: "Publicaciones", sources: "X · Threads · Instagram · RedNote · Facebook · Bluesky · Mastodon · Zhihu · WeChat" },
      { name: "Autores", sources: "Páginas de perfil en las mismas plataformas que Publicaciones" },
      { name: "Vídeos", sources: "YouTube · bilibili · TikTok · WeChat Channels · Vimeo · Twitch · niconico" },
      { name: "Canales", sources: "Páginas de creadores en las mismas plataformas que Vídeos" },
      { name: "Chats", sources: "ChatGPT · Gemini · Grok · Claude · Doubao" },
      { name: "Repositorios", sources: "GitHub · GitLab · Bitbucket · Codeberg · Gitee" },
      { name: "Apps", sources: "App Store · Google Play — se encuentran buscando, no con un enlace" },
      { name: "Skills", sources: "skills.sh — se encuentran buscando, no con un enlace" },
      { name: "Notas", sources: "Escritas por ti, con una imagen o un archivo de texto adjunto" },
    ],
    behavesTitle: "Cómo funciona",
    features: [
      {
        name: "Un nombre y una contraseña: ese es todo el registro",
        body: "Sin correo, sin enlace de confirmación, sin esperas. Escribe el nombre que quieras, elige una contraseña en la siguiente pantalla y el stash es tuyo. No hay nada que restablecer por correo, porque stash nunca te pidió una dirección.",
      },
      {
        name: "Guárdalo donde quieras",
        body: "stash adivina el estante, pero su suposición no es la última palabra: mantén pulsado Option — o mantén el dedo en el móvil — y elige tú la sección, escribiendo la nota de paso.",
      },
      {
        name: "Vistas previas completas, no enlaces sueltos",
        body: "Título, imagen, autor y un fragmento se toman de la propia página, así que un elemento guardado seguirá significando algo dentro de un año. Las páginas y los chats guardan además una captura de pantalla.",
      },
      {
        name: "Nada se pierde por una lectura fallida",
        body: "Cuando un sitio se niega a ser leído, stash guarda el enlace igualmente como página simple. Actualízalo otro día y el título y la imagen se completan solos — y cualquier elemento puede releerse así, sin tocar tu nota ni el día en que lo guardaste.",
      },
      {
        name: "Los vídeos se reproducen donde los guardaste",
        body: "Un vídeo de X o Instagram guardado se reproduce en la propia tarjeta, sin volver a un sitio que te pedirá iniciar sesión.",
      },
      {
        name: "Notas sobre cualquier cosa",
        body: "Añade tu propia nota junto a un elemento — por qué lo guardaste, qué piensas hacer con él. Pega una imagen directamente; una foto de la cámara del móvil se guarda tal como la hiciste, no tumbada.",
      },
      {
        name: "Buscar y filtrar",
        body: "Busca en todo lo que has guardado, o limítate a una sección y un origen.",
      },
      {
        name: "Llévate lo que encuentres en el de otros",
        body: "Cada stash se puede leer en su propia dirección. Si ves algo que te gusta en el de otra persona, se copia directamente al tuyo — con nota y todo — sin guardar nada dos veces.",
      },
      {
        name: "Tuyo para llevar",
        body: "Comparte tu stash con un enlace, o exporta todo como ZIP cuando quieras. Añádelo a la pantalla de inicio del móvil y se abre como una app.",
      },
    ],
  },

  de: {
    title: "stash — behalte die Links, Videos und Notizen, die du findest",
    tagline: "Link einfügen. Sache behalten.",
    lede: "Seiten, Posts, Videos, Kanäle, Unterhaltungen, Repositories, mobile Apps — was du an einem Tag findest, verstreut sich über ein Dutzend Apps, die nicht miteinander reden. stash bringt alles an einen Ort, mit einer Notiz daran, in einer Sammlung, die du teilen oder mitnehmen kannst.",
    open: "stash öffnen",
    source: "Quellcode auf GitHub",
    shotAlt: "Das stash-Raster: Reihen gespeicherter Einträge, jeder mit Bild, Titel, Quelle und Notiz",
    boxTitle: "Ein Feld für alles",
    boxLede: "Es gibt nichts einzusortieren. Füge einen Link ein, und stash liest ihn, erkennt, was er ist, und legt ihn an die richtige Stelle. Tippe etwas, das kein Link ist, und es wird zur Notiz.",
    paste: {
      placeholder: "Links einfügen, Text tippen...",
      inputAria: "Link einfügen oder Text tippen",
      stash: "Behalten",
      try: "probier",
      working: "Wird analysiert…",
      empty: "Noch nichts behalten.",
      samples: [
        {
          chip: "GitHub",
          store: "Repositories",
          source: "GitHub",
          name: "lhypds/stash",
          byline: "lhypds",
          preview: "Seiten, Posts, Videos, Kanäle, Repositories und mobile Apps in einer persönlichen, teilbaren Sammlung aufbewahren.",
          meta: "TypeScript · MIT",
        },
        {
          chip: "YouTube",
          store: "Videos",
          source: "YouTube",
          name: "Me at the zoo",
          byline: "jawed",
          preview: "Das erste auf YouTube hochgeladene Video. Aufgenommen im Zoo von San Diego.",
          meta: "0:19 · 2005",
        },
        {
          chip: "ChatGPT",
          store: "Chats",
          source: "ChatGPT",
          name: "Geteilte Unterhaltung",
          byline: "ChatGPT",
          preview: "Eine geteilte Unterhaltung wird wie jede andere Seite gelesen, und ein Screenshot davon wird neben dem Text aufbewahrt.",
          meta: "Screenshot erstellt",
        },
        {
          chip: "App Store",
          store: "Apps",
          source: "App Store",
          name: "Eine App, die du gefunden hast",
          byline: "Ihr Entwickler",
          preview: "Name, Icon, Entwickler und Beschreibung kommen direkt aus dem Store-Eintrag.",
          meta: "iOS",
        },
        {
          chip: "Reiner Text",
          store: "Notizen",
          source: "Von dir geschrieben",
          name: "ein Gedanke, den man behalten sollte",
          byline: "du",
          preview: "Alles, was kein Link ist, wird zur Notiz. Häng ein Bild oder eine Textdatei an.",
          meta: "Notiz",
        },
      ],
      fallback: {
        store: "Seiten",
        source: "Sonstige",
        name: "Jeder andere Link",
        byline: "die Seite selbst",
        preview: "Jeder Link, der nicht zu einer erkannten Plattform gehört, wird trotzdem als Seite behalten — Titel, Bild und Beschreibung von der Seite gelesen, dazu ein Screenshot.",
        meta: "Screenshot erstellt",
      },
    },
    storesTitle: "Zehn Fächer",
    stores: [
      { name: "Seiten", sources: "Jede Website" },
      { name: "Posts", sources: "X · Threads · Instagram · RedNote · Facebook · Bluesky · Mastodon · Zhihu · WeChat" },
      { name: "Autoren", sources: "Profilseiten auf denselben Plattformen wie bei Posts" },
      { name: "Videos", sources: "YouTube · bilibili · TikTok · WeChat Channels · Vimeo · Twitch · niconico" },
      { name: "Kanäle", sources: "Creator-Seiten auf denselben Plattformen wie bei Videos" },
      { name: "Chats", sources: "ChatGPT · Gemini · Grok · Claude · Doubao" },
      { name: "Repositories", sources: "GitHub · GitLab · Bitbucket · Codeberg · Gitee" },
      { name: "Apps", sources: "App Store · Google Play — per Suche gefunden, nicht per Link" },
      { name: "Skills", sources: "skills.sh — per Suche gefunden, nicht per Link" },
      { name: "Notizen", sources: "Von dir geschrieben, mit Bild oder Textdatei im Anhang" },
    ],
    behavesTitle: "Wie es sich verhält",
    features: [
      {
        name: "Ein Name und ein Passwort sind die ganze Anmeldung",
        body: "Keine E-Mail, kein Bestätigungslink, kein Warten. Tippe den gewünschten Namen, wähle auf dem nächsten Bildschirm ein Passwort, und der stash gehört dir. Per Mail gibt es nichts zurückzusetzen, denn stash hat nie nach einer Adresse gefragt.",
      },
      {
        name: "Leg es ab, wo du willst",
        body: "stash rät das Regal, aber das letzte Wort hat die Vermutung nicht: Halte Option gedrückt — oder auf dem Handy lange tippen — und wähle das Fach selbst, die Notiz gleich mit.",
      },
      {
        name: "Echte Vorschauen statt nackter Links",
        body: "Titel, Bild, Autor und ein Auszug kommen von der Seite selbst, damit ein behaltener Eintrag auch in einem Jahr noch etwas bedeutet. Seiten und Chats bekommen zusätzlich einen Screenshot.",
      },
      {
        name: "Nichts geht durch einen Fehlabruf verloren",
        body: "Wenn eine Seite sich nicht lesen lässt, behält stash den Link trotzdem als einfache Seite. Aktualisiere ihn an einem anderen Tag, und Titel und Bild füllen sich von selbst — und jeder Eintrag lässt sich so neu lesen, ohne deine Notiz oder das Datum anzutasten.",
      },
      {
        name: "Videos laufen dort, wo du sie behalten hast",
        body: "Ein behaltenes X- oder Instagram-Video läuft direkt in der Karte, ohne Umweg zurück zu einer Seite, die dich zum Einloggen auffordert.",
      },
      {
        name: "Notizen zu allem",
        body: "Schreib deine eigene Notiz neben einen Eintrag — warum du ihn behalten hast, was du damit vorhast. Füge ein Bild direkt ein; ein Foto von der Handykamera wird so gespeichert, wie du es aufgenommen hast, nicht seitlich gekippt.",
      },
      {
        name: "Suchen und filtern",
        body: "Durchsuche alles, was du behalten hast, oder beschränke dich auf ein Fach und eine Quelle.",
      },
      {
        name: "Nimm, was du bei anderen findest",
        body: "Jeder stash ist unter seiner eigenen Adresse lesbar. Findest du bei jemandem etwas, das dir gefällt, wandert es direkt in deinen — samt Notiz — ohne dass etwas doppelt gespeichert wird.",
      },
      {
        name: "Deins zum Mitnehmen",
        body: "Teile deinen stash per Link oder exportiere alles als ZIP, wann immer du willst. Leg ihn auf den Home-Bildschirm deines Handys, und er öffnet sich wie eine App.",
      },
    ],
  },
};

const LANGUAGES = [
  { code: "en", label: "EN" },
  { code: "zh", label: "ZH" },
  { code: "ja", label: "JP" },
  { code: "fr", label: "FR" },
  { code: "es", label: "ES" },
  { code: "de", label: "DE" },
];

const STORAGE_KEY = "gcc3-lang";

// Remembered choice first, then what the browser asks for, then English.
const initialLanguage = () => {
  try {
    const saved = window.localStorage.getItem(STORAGE_KEY);
    if (saved && STRINGS[saved]) return saved;
  } catch {
    // storage can be unavailable; fall through to the browser's language
  }
  const browser = (navigator.language || "").toLowerCase();
  if (browser.startsWith("zh")) return "zh";
  if (browser.startsWith("ja")) return "ja";
  if (browser.startsWith("fr")) return "fr";
  if (browser.startsWith("es")) return "es";
  if (browser.startsWith("de")) return "de";
  return "en";
};

const useStrings = () => {
  const [language, setLanguage] = useState(initialLanguage);

  useEffect(() => {
    document.documentElement.lang = language;
  }, [language]);

  const choose = (next) => {
    try {
      window.localStorage.setItem(STORAGE_KEY, next);
    } catch {
      // not being able to remember it is not a reason to refuse the change
    }
    setLanguage(next);
  };

  return { t: STRINGS[language], language, languages: LANGUAGES, setLanguage: choose };
};

export { useStrings };
