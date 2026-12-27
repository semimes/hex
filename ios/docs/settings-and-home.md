# Settings and Home

Part of [Hex for iPhone](../README.md).

Home, its settings groups and Labs, and every `--snap-state` scene the app and the keyboard
render.

## Settings (`ContentView`, `HEXMobile/Settings/`)

Home scrolls: the
Hex header (with "Ready" or "Finish setup ›" on the right, swapping with the recording and warm-mic pills),
Dictate, the keyboard as it looks now (with the full keyboard only: its theme and key size,
`KeyboardLookPreview`; a tap opens Look), then three cards of settings groups, each row with a
line saying what the page holds (`SettingsPage.homeCards`, `summary`), then **iOS Settings ↗**
(Hex's page in iOS Settings), **Run setup again** and **What's new** (see
[What's new](#whats-new)), and last **Privacy
policy**, **Support**, **Send feedback** (only in a build with a report key; see
[Send feedback](#send-feedback)), **Rate Hex on the App Store** and **Hex for Mac, Windows &
Linux** (`https://github.com/semimes/hex` in this build), then **Acknowledgements**.
After 10 completed dictations (counted silently in the App Group under
`successful_dictation_count`), the container app invokes Apple's native StoreKit review
prompt at most once per `CFBundleShortVersionString` on a calm Home open (never inside the
keyboard extension, onboarding, a link handoff, or active dictation). Privacy policy (App Review
5.1.1(i)) and Support open in Safari inside Hex (`HexLinks`, base URL
`https://github.com/semimes/hex` in this build; the privacy policy is `ios/PRIVACY.md` on
`dev` and Support is the repo's GitHub issues). Each row has a one-line description at most. While Home or its
setup sheet shows (and Hex is active), Home reads the setup state once a second
(`KeyboardSetupMonitor.refresh`), as well as when Hex comes to the foreground and when the
keyboard reports Full Access, so a change made with Hex still in front (the keyboard's Allow
Paste flag in one of Hex's own fields, a keyboard added from Settings beside Hex in iPad
Split View) shows within a second; on a Settings page it doesn't run. Home's speech model
card and the keyboard's speech model link open Settings › Speech model.

Above the groups, **Search settings** (this fork; Labs › This app › Settings search
turns it off) finds any settings row by its title, description, page or another word for it
(`SettingsSearch`, `SettingsSearchIndex.swift`). While searching, an iPhone's Home shows only the
field and its results; a result opens its page scrolled to the row, lit for a moment, or to the
switch that shows it while it's hidden. A new settings row needs an entry in the index:
`SettingsSearchTests` fails without one.

In a wide window (a regular width: the iPhone Duo unfolded, an iPad) Home is two columns
from the top: the header, Dictate, its transcript and model cards on the left; the keyboard's
preview, the groups and every link below them on the right. The Settings pages keep one column, 680 pt wide,
each page's title lined up with its cards' leading edge. An iPhone (compact width) keeps its
500 pt column everywhere.

The groups follow Clink's Home (Appearance, Keys & toolbar, Languages, Typing & gestures, Sound
& haptics), named for what they change, with dictation first. **Every lab's switch shows in two
places:** at the bottom of its group's page, under **Labs**, with that lab's own settings under
the switch once it's on; and in Labs, under the group's name, with a link to them
(`LabsSection`, `LabsSection+Rows.swift`). Each switch is one App Group key, so both places show
the same value, and each keeps its default: most labs are off until turned on, and some are on
until turned off (Only Hex's speech models, Settings search, Gboard layout, Compact keyboard,
Romanian typing model, Bilingual swipe, Haptic feel pad, Gboard delete, Comma, ! and ? on a
held period, Steady suggestion bar, Both languages on the space bar, Comma and period keys,
Swipe typing in more languages, Smart context autocorrect, Adaptive touch and its Shift key
targets, Trackpad haptics and Steadier key haptics). The pages (`SettingsPage`; Keys and layout
keeps the raw value `keyboard`, which links and scenes open):

- **Dictation** (`DictationSettingsPage`): Style, Dictation language and Translate what I say;
  under **Formatting**, Lowercase, Format lists, and Spoken punctuation, Numbers as digits and
  End with a period, those three hidden while Style is Verbatim, which ignores them (their
  values are kept); **Live words** (iOS 26 and later): **Off**, **In bar** or **Into field**,
  one choice stored in Show what I say's and Type as I speak's two App Group keys
  (`LiveDictationMode`: Into field when Type as I speak's is on, In bar when only Show what I
  say's is, Off when neither; picking one writes both, so the two together, which 1.0.4
  allowed, keep working until another is picked); then Clean up what I say and Custom
  vocabulary (below the switch while it's on: its list, then the **Word replacements** and
  **Words file** rows, and **Undo last import** while an import can still be undone; see
  [dictation.md](dictation.md#word-replacements-and-hex-words-files-settings--dictation--custom-vocabulary));
  under **Microphone**, Keep mic warm and Microphone. Labs: While dictating, Two-language
  dictation, Show what goes in, Voice isolation, Clean up with Apple Intelligence, Signature
  (below the switch while it's on, its one line, at most 200 characters, empty appending
  nothing; on, every normal dictation in the app and in the keyboard ends with it on a line of
  its own, and one it already ends with is not added twice), Hinglish (Hindi in Latin
  letters) and Greeklish (Greek in Latin letters).
- **Speech model** (`SpeechModelSettingsPage`): Speech model in keyboard, then **Speech
  model**: every model with its errors and speed, and the picked one's status below
  ([dictation.md](dictation.md#speech-model-picker-settings--speech-model-this-fork)).
  Home's row shows the picked model's English errors and seconds per 30 s of speech. Labs:
  Only Hex's speech models and Live words from the speech model.
- **Look** (`LookSettingsPage`): the keyboard's preview, Key pop-ups and Animate suggestions
  (off, the strip's words fade rather than spring into place), with the full keyboard. Labs:
  Key colors (its Theme row under it), Key size (its page under it) and Steady suggestion bar.
- **Keys and layout** (`KeyboardSettingsPage`): Keyboard, **Full** (the default) or
  **Dictation bar** (stored as `FullKeyboardSettings.isEnabled`, App Group key
  `experiments.fullKeyboard` from when the full keyboard was an experiment: unset or true is
  Full, false the dictation bar, so testers who turned that experiment off keep the bar; an
  iPad follows the same choice, where until build 117 it always showed the bar), with
  Auto-start (Never, On switch by default, or Always) below it while the dictation bar is
  chosen, and Hex key and Number row (Key flicks on an iPad) while Full is; Emoji key; and a
  field to try the keyboard in. Labs: Custom layouts (Layouts under it), Gboard layout,
  Compact keyboard, One-handed keyboard and Split keyboard (each with its mode's settings
  under it: one-handed's switch, side and width, or split's switch and gap), Join the keyboard
  when unfolded (only on a foldable iPhone, `FullKeyboardView.isFoldable`), Comma and period
  keys, No comma key, Numbers on row 1, Dvorak punctuation keys, Punctuation on the period key,
  Comma, ! and ? on a held period, and ABC under the emoji key.
- **Keyboard languages** (`KeyboardLanguagesSettingsPage`): Languages (with the full
  keyboard), then **Built in**, always on: Gboard word models, Romanian diacritics and Keyboard
  language in the Hex menu. Labs: Swipe space bar to switch language, Both languages on the
  space bar, Bilingual swipe, Romanian typing model, Korean keyboard (두벌식), Swipe typing in
  more languages, German spatial autocorrect (greyed, its value kept, unless Autocorrect and
  Spatial autocorrect are on) and Learn each language separately.
- **Typing and gestures** (`TypingSettingsPage`): with the full keyboard, Auto-capitalization,
  Autocorrect (with Spatial autocorrect below it while it's on), Swipe typing, Suggest swear
  words and Vocabulary (Hex's custom vocabulary list, how many words it holds); under
  **Emoji**, Emoji suggestions (the strip's emoji, with or without the key) and Clear emoji
  history while the key or the suggestions are on, which asks first; and a field to try the
  keyboard in. Labs: Autocorrect strength, Smart context autocorrect (on 6 GB+ iPhones the app
  auto-downloads its typing model over Wi-Fi; below it while it is on, or while its model is on
  the iPhone: where the model stands and Download, Cancel, Try again or Remove; greyed, with
  "Needs an iPhone with 6 GB of memory", where it can't run), Words fix themselves as you
  type, Adaptive touch (below it while it is on, its status, the keyboard with your learned
  centres drawn over the letters, Shift key targets and Reset touch learning), Two-thumb selection, Gboard delete, Delete swiped words letter by letter, Hold
  space to dictate, Quick accents, Hide word suggestions, Emoji shortcodes and Emoji
  favourites.
- **Haptics** (`HapticsSettingsPage`): Haptics (the dictation bar uses it too; Strength below it
  while it's on: Light, the default until you choose, Medium or Strong; choosing one plays a
  key tick at it; with Haptic feel pad on, the pad in its place). Labs: Key sounds
  (below the switch while it's on, the packs, your imported clips and Volume; choosing one or
  letting go of the volume plays it), Haptic feel pad, Steadier key haptics and Trackpad
  haptics.
- **Sidekick** (`SidekickSettingsPage`): the panels to order, hide, edit and add, Clipboard
  history with how long to keep clips and Search and groups, which work with Sidekick off too,
  and the macros (see keyboard.md › Sidekick). Labs: Sidekick and Text editing. Home's row says when Sidekick
  is off and still opens the page, for Clipboard history.
- **Profiles and rules** (`LabsOnlySettingsPage`): Labs only: Keyboard profiles (Profiles under
  it) and Adaptive rules (off; while it's on the rules, each opening its editor with When and
  Then menus, and Add rule; see keyboard.md › Adaptive rules).
- **Typing statistics** (`LabsOnlySettingsPage`): Labs only: Typing statistics (off; while
  it's on, today's words, speed and streak, the week's words and Reset statistics; see
  keyboard.md › Typing statistics). Home's row shows today's words while it's on.
- **Privacy** (`PrivacySettingsPage`): "Everything stays on this iPhone", Learn how I type
  (what it learned below the switch), and under **Advanced**, Record typing logs (off by
  default) with its Typing logs viewer while it's on; last, under **Feedback**, what Send
  feedback sends and when (only in a build with a report key).
- **Labs** (`ExperimentsSettingsPage`): **All** or **On** at the top, then every group's labs
  under its name (a tap on the name opens the group), **This app** (Settings search), **Built
  in** (Shared settings when sideloaded), and last **Send feedback**, for testers to say how an
  experiment went (only with a report key).

Simulator scenes: `--snap-state settings-home` (ready), `settings-whats-new` (Home with What's new open), `setup` (keyboard
added, Full Access not confirmed yet), `setup-sheet`, `setup-sheet-microphone`
(before iOS has asked for the microphone), and
`settings-<page>[-on][-end]` for any `SettingsPage` raw value (`dictation`, `speechModel`,
`look`, `keyboard`, `languages`, `typing`, `haptics`, `sidekick`, `profiles`, `statistics`,
`privacy`, `experiments`), and
`model-card-<waiting|downloading|ready>` (Home's speech model card, with English
dictation and no keyboard limit, so nothing downloads),
`settings-speechModel-model-<english|multilingual>-<waiting|downloading|ready>` (Settings ›
Speech model with that model picked and its download in that state; waiting wants
`--simulate-cellular`, which makes Hex read the connection as off Wi-Fi). Each settings scene writes
its page's switches to the App Group: off by default, on with `-on`; switches that are
on by default (Spatial autocorrect, Swipe typing, Emoji key, Emoji suggestions) stay on,
except the default-on Labs switches, written off without `-on` so Labs renders as before.
`-end` starts the page scrolled to the bottom. `settings-privacy-confirm`
opens Record typing logs' consent dialog. `--experiment-keyboard-themes` turns
Key colors on, and `--keyboard-theme automatic|black|white|navy|forest|ember|burgundy`
picks a preset; `--keyboard-theme '<theme file JSON>'` saves that theme and picks it.
`settings-look-themes[-edit][-light]` opens Look › Key colors › Theme with two made
themes (`-edit`: the first in the builder; `-light`: previews on light glass).
A theme colours the keys only (every keycap, special keys included, their
pressed and held states, the key pop-ups and the labels), the same in light and dark; the
background stays iOS's glass, matching the band iOS draws above a third-party keyboard and
the globe row below it, and the strip, emoji panel, menus and dictation bar keep the system
look.

The Theme page shows the presets and the themes you made as small keyboards over a pinned
preview (Light or Dark glass); touch and hold a preset to Customize it, or a made theme to
Edit or Duplicate it, and New theme copies the theme in use. The builder sets a name, the
key and return-key colours, White, Black or Automatic labels (with a warning under 4.5:1),
and the material: Solid, Gloss (a highlight over each key's top half) or Glass (the key
colour thinned over iOS's glass, under a bright rim). Each change is saved and in use at
once. Key size and roundness are set with Look › Key size (its page under the switch while it's
on), for every theme; the previews draw the size the keyboard uses.

Every keyboard Settings shows (Home, Look, Key size, the themes and the builder, the layout
editor, Adaptive touch) is `KeyboardPreview`: the keyboard extension's own views
(`FullKeyboardView` in its Sidekick and one-handed hosts), laid out for this screen at the
keyboard's real width (an iPad's docked keyboard, the foldable's) and scaled to the column,
so it can't drift from the keyboard. It reads Settings like the keyboard, with the page's
unsaved slider or theme on top, and types into a message line above it whose return key is
Send. It reads what the keyboard learned (Adaptive touch frozen) and never learns, counts or
logs. Only iOS's own parts are missing: its glass (the keyboard's stand-in backdrop instead)
and the globe and mic band under a Face ID iPhone's keyboard. Adaptive touch's preview draws,
from the keyboard's own state, a dot where you hit each letter and, with Shift key targets
on, the strips along the borders where `FullKeyboardEngine.personalKey` gives a tap to the
letter next door (`TouchTargetsOverlay`); the keyboard itself never draws them.

A made theme is one small JSON file (`KeyboardThemeDocument`): `{"format":
"hex.keyboard-theme", "version": 1, "id", "name", "keys": "#RRGGBB", "returnKey":
"#RRGGBB", "labels": "automatic|light|dark", "material": "solid|gloss|glass"}`. Pressed,
held and pop-up colours are derived from `keys` by the presets' OKLCH steps. A newer version
or another format is refused; an unknown material or labels value reads as Solid or
Automatic. Made themes are an array under the App Group key `keyboard.themes`, and
`settings.keyboardTheme` holds a preset's name or `custom:<UUID>`; a missing theme draws
Automatic, and turning Key colors off draws Automatic without deleting any.

## What's new (`HEXMobile/WhatsNew/`)

A sheet over Home, at full height with a grab bar: "What's new in Hex", then the release's
items one under another, each a picture from the real app over a name and one sentence, and
**Continue** kept at the bottom. Continue or swiping the sheet down closes it. Home's
**What's new** row (under Run setup again) opens the same sheet any time.

When it shows by itself (`WhatsNew`, `WhatsNewMoment`):

- Each list belongs to the App Store version that brings it (`WhatsNew.releases`, newest
  first). A build shows the newest list at or below its `CFBundleShortVersionString`, so
  TestFlight's 9.0.0 shows the newest list too, once. A version without a list of its own
  shows nothing new: the last list has shown by then.
- Once: the list is marked seen (`whatsNew.seen` in Hex's own `UserDefaults`, the list's
  version) as it appears. A lock or a quit part-way doesn't bring it back.
- Never on a first run: when onboarding opened at launch (a new install, or setup left
  part-way), the current list is marked seen as Home first shows after it. Someone
  updating has `onboarding.completed`, so the list is due.
- Only on a plain open, over Home itself: it waits 1 s after Hex comes to the front, then
  shows only if no link opened Hex since it was last in the background (the keyboard's
  hand-off or Open Hex, a Hex words file, setup), no setup sheet, Settings page or other
  sheet is showing, nothing is recording or transcribing, Hex isn't asking for the
  microphone and Hex is active. Otherwise it waits for the next open.
- The keyboard never reads or shows it, and it downloads nothing.

A release with something new adds one `WhatsNewRelease` at the top of `WhatsNew.releases`
(its version, then each item's picture name, name, sentence and VoiceOver label, with
Simplified Chinese in `Localizable.xcstrings`) and its pictures in
`Assets.xcassets/WhatsNew/<name>.imageset`. Pictures are crops of real simulator
screenshots, never drawn: dark (Hex is always dark), one JPEG at 3× (quality 82, 1206 px
wide on an iPhone 18 Pro), with a `zh-Hans` variant where the picture shows Hex's own words.
1.0.5's eight files are 336 KB. The 1.0.5 crops, from iPhone 18 Pro screenshots (1206 × 2622):

| Picture | Scene | Crop (w×h+x+y) |
| --- | --- | --- |
| `languages` | `full-keyboard-typing-dark --keyboard-layout sv --dictation-language sv-SE` | 1206x800+0+1766 |
| `emoji` | `full-keyboard-emoji-word-dark` (debug builds) | 1206x470+0+1766 |
| `replacements` | Settings › Dictation › Custom vocabulary › Word replacements, three entries added by hand | 1206x530+0+1030 |
| `kept` (and `zh-Hans`) | `full-keyboard-strip-stopped-dark` (debug builds) | 1206x470+0+1766 |
| `key-colors` | `full-keyboard-typing-dark --experiment-keyboard-themes --keyboard-theme burgundy` | 1206x800+0+1766 |
| `feedback` (and `zh-Hans`) | Home › Send feedback with Idea picked (a message typed in English) | 1206x780+0+250 |

## Send feedback (`HEXMobile/Feedback/`)

A form that sends one report to Bellhop, Anomaly's feedback inbox
(`POST https://api.blhp.app/v1/feedback`, https://blhp.app/docs/feedback), from Home's
**Send feedback** row (`metadata.screen` "Home") and the row at the end of Settings ›
Labs ("Settings › Labs"). Only the app has it: the keyboard target has no
feedback code or key and still makes no network request.

```ts
Send feedback (row)
├─ draws Hex's key window (never the screen) → the form's first picture, JPEG
└─ the form: Problem · Idea · Question · Other, subject, message, pictures (✕ removes;
   Add opens the system photo picker, no permission, up to 5 in all), an optional email
   (without one the feedback is anonymous), and what is sent in plain words
   └─ Send → Idempotency-Key made now → multipart (payload JSON + screenshot parts), progress bar
      ├─ 201 → Thanks; email "pending" → "you'll get an email if they reply, confirm once"
      ├─ no connection / 5xx → retried (4 tries, 1 s, 2 s, 4 s), same body and key → offline words
      ├─ 409 request_pending, 429 → after Retry-After (≤ 60 s), same key
      ├─ 413, 415, 429 → kind words; 401, 403 feedback_disabled → "unavailable", logged as a fault
      └─ other 4xx → not retried
```

- **Payload** (`FeedbackRequest.payload`): message, subject and category when set, app
  (name, version, build), device (platform, os, model identifier, locale), metadata (screen,
  dictation_language, speech_model: internal ids for the team, never shown). With an email:
  the email and install_id (a random UUID in Hex's `UserDefaults`, `feedback.installID`,
  made at the first such send). Without one: `anonymous: true`, no email, and no install_id
  (none is made). A typed email that isn't an address stops Send until it's fixed or cleared. Never `user` (no accounts)
  or `logs`, and nothing Hex keeps (typing logs, dictations, vocabulary, learned words,
  recordings).
- **Pictures** (`FeedbackImage`): re-encoded as JPEG at 80% with the longest side at most
  2048 px (HEIC included). Limits are checked before sending: message 20,000 characters,
  subject 200, 5 pictures, 10 MiB each, 20 MiB in all.
- **Report key**: `BELLHOP_REPORT_KEY` in `HEXMobile/Feedback.xcconfig`, committed: a
  Bellhop report key is publishable and safe to ship (Android keeps its own in
  `android/gradle.properties`). It reaches the app as Info.plist's `BellhopReportKey`; no Swift
  file holds it. A gitignored `HEXMobile/Feedback.local.xcconfig`, included after it, overrides
  it: written locally, or by `ci_scripts/ci_post_clone.sh` from an Xcode Cloud
  `BELLHOP_REPORT_KEY` secret if one is set. An empty key means no Send feedback row (Home,
  Labs and the Privacy page's Feedback note all hide); the `com.semimes.hex` build ships empty,
  since upstream's key filed into Anomaly's workspace. To rotate
  it, make a new key and revoke the old one in Bellhop › Settings › Report keys, change the
  xcconfig (or set the override), and ship a build: builds with the old key then say feedback
  is unavailable. Each send that works logs `feedback sent as #<number>` (subsystem
  `anomaly.hex.mobile`, category `feedback`).
- **Simulator proof** (debug builds only): `--feedback-log-request` writes each request
  (headers without the key, the payload, each picture's bytes and pixel size) and each answer
  to Documents/feedback-requests; `--feedback-key <key>` and `--feedback-endpoint <url>`
  replace the key or address; `--feedback-drop-first-response` loses the first answer as a
  dropped connection would; `--feedback-broken-image` cuts the last picture in half.
- No unit test covers it: none of `HEXMobileTests`' files is about the app's networking.
