stash for iPhone
================

A small companion to stash: **stash** in every app's share sheet. A link
shared from Safari, YouTube, X, the App Store — anything — is read by stash's
server into the item it would be (a page, a post, a video, an app…), and one
press of **Stash** keeps it, with a note if one is written. Words with no
link in them become a note; so does a picture.

    ios/stash.xcodeproj            open in Xcode 16 or later; runs on iOS 17 or later
    ios/stash/StashApp.swift       the app: the stash, with the sign-in box over it until somebody is signed in
    ios/stash/StashModel.swift     who is signed in, and their stash
    ios/stash/Views/               SignInView (name, then password, like the website), StashView (the list and its bar),
                                   NoteModal (a new note), ItemModal (an item's detail box), SettingsModal (settings.json)
    ios/StashShare/                the share extension: what another app shared, read into the card
    ios/Shared/                    in both: StashAPI (the website's HTTP API), Session (the keychain),
                                   StashCard (reading a link, the note, stashing), Style (the look),
                                   KeyboardBar (the button over the keyboard that puts it away)
    ios/Shared/Localizable.xcstrings   English, Chinese, Japanese
    ios/setup.sh               once: point the Mac at Xcode and finish its setup
    ios/build.sh               build it: for the simulator, or `./build.sh device` for an iPhone
    ios/restart.sh             build if needed, reinstall on a connected iPhone and reopen it
    ios/emulate.sh             build and run it in the simulator


What it does
------------

**Sign in.** In the app, once. The name first, then the password — like the
website. A name nobody has is offered as a new account; an account from
before there were passwords has its password chosen here. The server is
`https://stash.gcc3.com` unless "Advanced" says otherwise (a dev server on the
same network, `http://192.168.0.79:3204` say, works too).

**Sharing.** In any app, Share › stash. The first time, stash may be at the end
of the row of apps: More › turn stash on (and drag it forward). The sheet
shows what the link was read as — its picture, its name, its kind and whose —
a **Category** row, a line for a note, and **Stash**. The category is the
shelf the server read the link onto (marked *default*); pressed, the row
drops the others down in the app's own look, as the website's "stash as"
does, and the link is filed on whichever is chosen. Stashed, the sheet
closes by itself; one already in the stash says so and adds nothing.

What is taken from what was shared, in order: a web link; else words — the
first link in them, or the words as a note; else a picture, as a note with it.

**The app.** The stash, newest first. A row or a card, pressed, opens its
page; held, its detail box: the note, the **Category** it is filed under
(changed there, it moves to that shelf — anything but a note, which stays
one), sharing or copying its link, and deleting it (asked first).
The bar: the plus writes a note, as the website's does — the words, whose
first line names it, a picture from the photo library to go with them or on
its own, the nsfw flag and the AI box; the clipboard stashes what was copied,
through the same card; the person shows whose account it is, opens settings.json to edit as text (the
same file the website's settings box edits; a new password in it is kept for
the quiet sign-in too) and signs out; the arrow asks for the stash
again (as does coming back to the app, and pulling the cards or the
list down a little — two thirds of a card is enough).


The session
-----------

The app and the extension share one keychain item, in the access group
`<team>.com.gcc3.stash`: the server, the name, the session cookie
(`stash_session`) and the password. The password is kept because stash keeps
sessions in its server's memory, so every restart — every deploy — signs
everyone out; a share that finds its session gone signs in again with it,
quietly, instead of failing. Signing out deletes the item.


Building
--------

    ios/setup.sh                 once, and after Xcode is installed or updated
    ios/emulate.sh               build and run in the simulator (the one running, else an iPhone 17)
    ios/restart.sh               build if needed, reinstall on the iPhone, reopen it
    ios/build.sh [sim|device]    only build, into ios/build/

For an iPhone the app is signed with the team of the Apple Development
certificate in the keychain (`DEVELOPMENT_TEAM=<id>` picks another); the
extension (`com.gcc3.stash.share`) is signed with it. The phone has to be
paired, unlocked and in Developer Mode.

`xcrun: error: unable to find utility "devicectl"` means the Mac has the
Command Line Tools selected instead of Xcode: `ios/setup.sh` puts that right.
