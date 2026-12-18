# CLAUDE.md — Deskboard

macOS-Dashboard (SwiftUI, macOS 14+), optimiert für ein iPad als Sidecar-Zweitbildschirm.
**Bei Wiedereinstieg zuerst [PROGRESS.md](PROGRESS.md) lesen** — dort stehen Stand, Blocker
und die offenen Schritte.

## Regeln

- UI-Sprache **Englisch**, schlicht/professionell, kein „KI-Look". Farben/Fonts NUR über
  `Support/Theme.swift` — nichts hardcoden. Jeder Farb-Token hat drei Werte
  (light / dark / darkColor, s. `Appearance`); neue Tokens immer für alle drei anlegen.
  Karten-Chrome (Inset in Light/Dark, Tint in Dark Color) lebt ausschließlich in `WidgetCard`.
- `.xcodeproj` ist generiert (XcodeGen) und gitignored. Neue Dateien einfach anlegen,
  dann `xcodegen generate`. Quelle der Wahrheit: `project.yml`.
- Build-Verifikation:
  ```bash
  xcodegen generate
  DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
    xcodebuild -project Deskboard.xcodeproj -scheme Deskboard -configuration Debug \
    -derivedDataPath build build
  ```
  (für den signierten Build `--spec project.local.yml` an `xcodegen generate` hängen.)
  Visuelle Prüfung ohne Screen-Recording-Berechtigung (Debug-Build):
  `build/Build/Products/Debug/Deskboard.app/Contents/MacOS/Deskboard --appearance=light|dark|darkColor --snapshot=/pfad.png`
  — rendert das Fenster nach ~8 s als PNG und beendet sich (`--snapshot-after=<sek>` schiebt
  das nach hinten, `--flywalk-start` drückt vorher auf Start, `--settings` öffnet das
  Einstellungsfenster und nimmt dieses auf — anders ist die Settings-UI von hier aus nicht
  prüfbar, und die Tab-Leiste steckt mit drin; `--appearance` gilt nur für
  diesen Start, nichts wird gespeichert); `--demo` dazu zeigt Fixtures statt echter Daten; `--move-next` wechselt
  vorher das Display (PNG-Größe = Auflösung des Ziel-Displays im Vollbild). Fenster-Log:
  `/usr/bin/log show --info --predicate 'subsystem == "com.maxvogt.deskboard" AND category == "window"'`.
- Fenster-/Vollbild-Logik nur in `Support/WindowManager.swift` (Auto-Vollbild, Display-Wechsel,
  gemerktes Display). Vollbild ist das native macOS-Vollbild, kein Kiosk-Fenster.
- Ein Widget = ein Ordner unter `Widgets/` (View + @Observable-Service). Neue Widgets in
  `DashboardView` einhängen. Manuelles Nachladen über `WidgetRefreshButton` (in
  `Widgets/WidgetCard.swift`) im `accessory`-Slot, nicht pro Widget neu bauen.
- Services **nicht** aus einem `withTaskGroup` heraus aktualisieren: Child-Tasks erben den
  MainActor nicht, die Mutation läuft off-main und die View sieht die Änderung nicht. Im
  `.task` sequenziell `await`en; blockierende Arbeit (Prozesse) selbst auf eine eigene Queue
  schieben.
- Das Einstellungsfenster hat eine **feste Breite** (`SettingsView`, aktuell 560 pt) und
  acht Tabs. Ein neunter Tab oder ein längeres Label sprengt die Leiste: die hinteren Tabs
  verlieren erst ihr Label, dann werden sie abgeschnitten — es sieht nach „ausgegraut" aus,
  nicht nach einem Fehler. Nach jeder Änderung an den Tabs mit `--settings --snapshot`
  nachsehen. Lange Hilfetexte brauchen `.fixedSize(horizontal: false, vertical: true)`,
  sonst ziehen sie die natürliche Breite des ganzen Fensters auf (gemessen: 900 pt) und
  quetschen bei fester Breite die Formularspalten zusammen.
- Die Karten sind schmal (~230 pt in den Randspalten). Lange Statustexte quetschen den
  Bezeichner auf „…" — dort Glyph+Zahl nehmen und die Langform in `.help()` legen.
- Credentials IMMER über `KeychainHelper`, nie in UserDefaults.
- App ist bewusst NICHT sandboxed (liest `~/.claude/settings.json`, spawnt `ideviceinfo`).

## Externe Verträge

- **Claude-Widget** ↔ `claude-status-api` (Repo `maaxvogt/claude-status`, Root-CLAUDE.md
  „Architektur-Vertrag"). Status-Set `queued|running|waiting|done|failed`; Heartbeat via
  PostToolUse-Hook → „Stalled?"-Heuristik (running + 5 min ohne Update).
  Rate-Limit-Balken (`ClaudeRateLimitService`) ↔ interner Anthropic-Endpunkt
  `/api/oauth/usage` mit dem Claude-Code-Token aus dem Keychain (`security`-CLI) — kann
  sich ohne Vorwarnung ändern; Parser bewusst tolerant, Details in PROGRESS.md.
- **Reminders-Widget** ↔ inTouch `api/addons/reminders.js` (X-API-Key; GET areas/items, POST items,
  PATCH items/:id, DELETE items?area=&done=true für „Erledigte löschen"). Der Spiegel ist
  Klartext, aber NUR für in der App pro Bereich freigegebene, LOKALE Bereiche — geteilte
  Bereiche bleiben E2E und tauchen hier nie auf. Diese Grenze nicht aufweichen.
- **Spotify-Widget** ↔ Spotify Web API (`/v1/me/player`, Auth-Code + PKCE, eigene Developer-App
  des Nutzers, Client-ID in den Settings, Refresh-Token im Keychain). Redirect über das
  URL-Scheme `deskboard://spotify-callback` (`Deskboard/Info.plist`, wird in die generierte
  Info.plist gemergt; Empfang im `AppDelegate`). Steuerung braucht Premium (403
  `PREMIUM_REQUIRED` → Hinweis im Widget).
- **GitHub-Widget** ist zweiteilig: offene PRs über die GitHub-Such-API, und der
  Repository-Abgleich über die **lokale git-CLI** (`Widgets/GitHub/LocalRepoService.swift`).
  Der Abgleich ist strikt lesend: `ls-remote`, niemals `fetch`, nichts wird in `.git`
  geschrieben. **Jeder git-Aufruf läuft mit `-c credential.helper=`** — die App ist nur
  ad-hoc signiert, sonst fragt `osxkeychain` pro Repo das Login-Passwort ab. Credentials für
  private HTTPS-Remotes kommen als `http.extraHeader` aus dem gh-CLI-Token und werden über
  `GIT_CONFIG_*` in der Umgebung übergeben, nie als Argument (`ps`). Diese Grenzen nicht
  aufweichen.
- **ClickUp-Widget** ↔ ClickUp **Chat API v3** (`/api/v3/workspaces/<ws>/chat/channels` und
  `…/channels/<id>/messages`) plus v2 `team`/`user` für Workspace, Mitgliedsnamen und die
  eigene User-ID (Nachrichten tragen nur `user_id`). Auth: **Personal API Token** (`pk_…`,
  Keychain `clickupToken`), roh im `Authorization`-Header — **kein** `Bearer`-Prefix. Strikt
  lesend: kein Senden, kein Als-gelesen-Markieren. Die Chat-Endpunkte sind jung, Envelope
  (`data` vs. Plural-Key) und `counts` können wechseln → Parser tolerant, Response-Keys
  einmal pro Start ins os_log (Kategorie `clickup`). Fehlen `counts` komplett, zeigt das
  Widget die letzten Nachrichten der aktivsten Chats statt nichts. Der Klick-Deeplink ist
  **nicht** dokumentiert, hat **zwei Formen je nach Chat-Art** und steht nur in
  `ClickUpAPI.webURL`: DM/Gruppen-DM `app.clickup.com/<ws>/chat/r/<channel>`, Channel
  `app.clickup.com/<ws>/v/cn/<channel>` (aus dem Web-App-Client kopiert, 17.9.2026). Eine
  Route, die ClickUp nicht kennt, leitet still auf die Chat-Startseite um statt zu fehlern —
  ein falscher Deeplink sieht also aus wie „der falsche Chat geht auf", nicht wie ein Fehler.
  Deshalb trägt `ClickUpMessage` die Chat-Art mit; ist sie unbekannt, entscheidet die ID-Form
  (`4-…` = Channel).
- **Mail**: eigener minimaler IMAP-Client (`Widgets/Email/IMAPClient.swift`), bewusst ohne
  Fremd-Dependency und nur lesend (EXAMINE statt SELECT). Der FETCH holt die **UID** mit —
  die Sequenznummer adressiert nichts. Klick auf eine Zeile öffnet die Mail im Webmail:
  `WebmailLink` baut den Open-Xchange-Deeplink
  `<base>/appsuite/#!!&app=io.ox/mail&folder=default0/INBOX&id=default0/INBOX.<uid>`
  (IONOS, 1&1, Strato u.a. fahren OX). Basis-URL ist ein Settings-Wert (Default leer), ohne
  sie bleiben die Zeilen inert.
- **Flywalk-Widget** ↔ dem Python-Projekt Flywalk, über dessen `viz/serve.py`: die App
  **startet und beendet einen fremden Prozess** (`<pfad>/.venv/bin/python viz/serve.py
  --port 8787`, Arbeitsverzeichnis = Projektordner) und holt Bild und Zahlen per HTTP von
  `127.0.0.1:8787` (`/status`, `/presets`, `/frame.jpg`, `/preset?p=`, `/quit`). Der
  Projektpfad ist ein Settings-Wert (Default leer). Die Simulation kostet etwa ein Drittel
  eines Kerns, deshalb gilt: nichts läuft ohne Klick, das Stoppen eskaliert (`/quit` →
  SIGTERM → SIGKILL), und beim App-Ende wird der Prozess synchron mitgenommen
  (`NSApplication.willTerminateNotification`). Serverseitig bremsen `--speed` (Echtzeitdeckel),
  `--idle-timeout` (niemand holt Bilder → nicht rechnen) und `--max-minutes`.

## Öffentliches Repo — was NICHT hinein darf

- GitHub: `maaxvogt/deskboard` ist **öffentlich**. Keine Tokens, Hostnamen eigener Worker,
  E-Mail-Adressen, Account-Namen oder die Apple-Team-ID committen — auch nicht in
  PROGRESS.md. Endpunkte/Accounts sind reine Settings-Werte (Defaults leer).
- Die Team-ID steht nur im gitignorierten `project.local.yml`; generieren mit
  `xcodegen generate --spec project.local.yml`. Das nackte `project.yml` baut ad-hoc
  signiert („Sign to Run Locally").
- inTouch/claude-status-Worker liegen auf dem privaten Cloudflare-Account; Wrangler ist
  ggf. mit dem Arbeits-Account eingeloggt → vor Worker-Arbeit `npx wrangler whoami`.
- Screenshots nur mit Demo-Daten: `Deskboard --demo --appearance=light|dark|darkColor
  --snapshot=/pfad.png` (Fixtures in `Support/Demo.swift`, kein Netz und kein Keychain).
- Beim Snapshotten: der **erste** Start nach einem Rebuild liest leere UserDefaults (alle
  Widgets zeigen Settings-Platzhalter) — immer zweimal starten und den zweiten PNG nehmen.
