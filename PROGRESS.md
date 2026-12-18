# PROGRESS — Deskboard

**Quelle der Wahrheit für den Projektstand.** Nach jedem Schritt pflegen → committen → pushen.

---

## Test-Devices-Widget (13.10.2026, uncommittet)

Neue Karte **„Test Devices"** in Spalte 1 zwischen System und Batteries
(`Widgets/TestDevices/`): wer gerade welches gemeinsam genutzte Testgerät bedient. Liest
das Device-Board eines anderen Werkzeugs — ein Ordner mit je einer `key=value`-Datei pro
Gerät (`holder`, `since`, `purpose`, optional `requested_by`), fehlende Datei = frei, dazu
eine `roles`-Datei mit den Sessions. Strikt lesend, alle 5 s neu (winzige Dateien, kein
Reload-Knopf). Zeile: Punkt + Name, Halter (`VETO`; `GAP-FILLER` wird als `AUDIT`
gezeigt; `free`) + Uhrzeit, darunter der Zweck in einer Zeile (voller Text im Tooltip);
eine offene Übergabe-Anfrage zeigt eine Sanduhr. Die Sessions stehen klein in der
Titelzeile (`VETO 58  AUDIT 84`) statt in einer Fußzeile — Spalte 1 hat die Höhe nicht.
Ordner = Setting `deviceBoardPath` im inTouch-Tab, **Default leer** (öffentliches Repo);
Max' Wert `~/.intouch-devices` steht nur in den UserDefaults dieses Macs. Neuer Tint
`tintTestDevices` (alle drei Werte), Demo-Fixtures `Demo.testDevices`.
Geprüft: Build, Snapshots dark/darkColor mit echten Daten, light mit `--demo`, und das
Live-Nachladen in einer laufenden Instanz (Eintrag geändert → nach < 14 s sichtbar).
**Platz:** Karte fest 168 pt. Im 760-pt-Demofenster wird die dritte Batteriezeile knapp
angeschnitten; bei 1080 pt (BenQ) passt alles, auf dem iPad (≈ 820 pt) noch nicht
gegengeprüft.

## Aktueller Stand (17.9.2026)

**ClickUp-Deeplink repariert, Mail klickbar, Flywalk-Widget neu (17.9.2026, uncommittet).**

**ClickUp:** Der Klick auf eine Nachricht landete immer auf der Chat-Startseite
(`app.clickup.com/<ws>/v/c/t/<ws>`). Grund: `/<ws>/v/chat/<channel>` ist keine Route, die
ClickUp kennt, und unbekannte Routen leiten still dorthin um. Es gibt **zwei** Routen, je
nach Chat-Art — aus dem Web-Client kopiert: DM/Gruppen-DM `/<ws>/chat/r/<channel>`, Channel
`/<ws>/v/cn/<channel>`. `ClickUpMessage` trägt dafür jetzt `channelKind`; bei `.unknown`
entscheidet die ID-Form (`4-…` = Channel). Der geratene `?message=<id>`-Parameter ist raus —
ein Sprung zur einzelnen Nachricht braucht eine echte „Copy link"-URL zum Nachbauen.

**Mail:** Die Zeilen waren nie klickbar (nur ein `HStack`). Jetzt Button mit Hover wie im
ClickUp-Widget, Ziel ist die Mail im Webmail. Dafür holt der IMAP-FETCH zusätzlich die
**UID** (`UID FLAGS BODY.PEEK[…]`), und `Widgets/Email/WebmailLink.swift` baut den
Open-Xchange-Deeplink. Neuer Settings-Wert `webmailBase` (Default leer → Zeilen inert).
**Offen:** die OX-Fragment-Form ist die übliche, aber gegen ein echtes IONOS-Login noch
nicht getestet — wenn sie nicht auf der Mail landet, eine URL aus der Adresszeile holen.

**Flywalk-Widget** (`Widgets/Flywalk/`): die Fliege live im Dashboard, Kamera fährt mit.
Gerechnet wird in einem Fremdprozess des Flywalk-Projekts (`viz/serve.py`, dort neu), der
offscreen rendert und Bild + Gangmaße per HTTP auf `127.0.0.1:8787` legt. Das Widget besitzt
den Prozess: Start-Knopf startet, Stopp eskaliert `/quit` → SIGTERM → SIGKILL, App-Ende nimmt
ihn synchron mit. Rechenlast-Bremsen: Echtzeitdeckel, „niemand holt Bilder → nicht rechnen",
und ein Selbstende nach 30 min. Die Karte zeigt laufend, was sie kostet (CPU-Anteil,
Echtzeitfaktor). Preset-Menü kommt vom Server (`/presets`), damit im öffentlichen Repo keine
Namen aus dem privaten Projekt stehen. Neuer Settings-Tab „Flywalk" mit dem Projektpfad
(Default leer). Platz: zweite Spalte unter Claude Code, feste Höhe 300. Spalte 1 wurde
probiert und verworfen — dort laufen Uhr/System/Batterien schon ohne die Karte fast bis zum
Rand, mit ihr quetscht es das Layout (im Mac-Fenster bei 742 pt Höhe schneidet es oben und
unten ab, erst ab 1080 pt passt es).

**Settings-Fenster (17.9.2026):** Mit dem achten Tab („Flywalk") passte die Tab-Leiste nicht
mehr in die festen 460 pt — die hinteren Tabs verloren ihr Label, „General" war nur noch ein
angeschnittener Kreis. Breite jetzt 560 pt; die beiden neuen Hilfetexte haben
`.fixedSize(horizontal: false, vertical: true)`, ohne das zogen sie die natürliche Fensterbreite
auf 900 pt und quetschten die Formularspalten. Neu dafür: `--settings` nimmt das
Einstellungsfenster statt des Dashboards auf (Titel = ausgewählter Tab, deshalb wird es über
„nicht Deskboard" gefunden); geöffnet wird es über `openSettings()` aus `DashboardView` —
`NSApp.sendAction(showSettingsWindow:)` tut in macOS 26 nichts.

**Usage-429 (17.9.2026, kein Defekt):** Das Claude-Widget zeigte „Usage API error 429". Ursache
waren die zwölf App-Starts dieser Sitzung, jeder feuert sofort gegen `/api/oauth/usage`. Im Log
belegt: 429 um 12:06 und 12:07, um 12:09:30 wieder „Session=33 % | Week · all=59 %". Der
Fehlertext erscheint nur, solange `limits` leer ist — also nur direkt nach einem Start. Offen
als mögliche Härtung: ein einmaliger Retry nach kurzer Wartezeit statt sofort Fehlertext.

**Flüssige Vorschau (17.9.2026):** Die Vorschau ruckelte, weil zwei Engpässe hintereinander
lagen: der Server rechnete 12 Bilder je Sekunde *Simulationszeit* (bei Faktor 0,44 also gut
5 auf der Wanduhr) und das Widget pollte alle 250 ms, zeigte also höchstens 4. Jetzt hält
`/frame.jpg?after=<n>` die Antwort zurück, bis ein neueres Bild da ist (Nummer im Header
`X-Frame`, 204 nach zwei Sekunden) — ein Abruf je erzeugtem Bild, keines doppelt, keines
verpasst. Gemessen mit dem `swiftc`-Harness gegen den echten Service, je 20 s:

| `--fps` | gezeichnet | erzeugt | CPU | Echtzeitfaktor |
|---|---|---|---|---|
| 12 (vorher, mit Polling) | ~4 /s | 5,3 /s | 0,34 | 0,45 |
| 30 | 13,5 /s | 13,5 /s | 0,41 | 0,447 |
| 45 | 20,0 /s | 20,0 /s | 0,41 | 0,439 |
| 60 | 25,4 /s | 25,4 /s | 0,40 | 0,407 |
| 45 bei 640×480 | 18,3 /s | 18,3 /s | 0,44 | 0,403 |

Rendern und JPEG kosten neben einem Hirnschritt fast nichts — bezahlt wird mit
Simulationsgeschwindigkeit, nicht mit Last. Default jetzt `--fps 45` und 640×480, weil die
Karte seit dem Umbau groß genug ist, dass 480×360 sichtbar weich wird.

**Kalender entfernt (17.9.2026, auf Ansage):** `Widgets/Calendar/` gelöscht, dazu
`Demo.calendarEntries`, `Theme.tintCalendar` und die beiden
`INFOPLIST_KEY_NSCalendars…`-Einträge aus den Specs — die App fragt damit keine
EventKit-Berechtigung mehr an. Layout jetzt: Claude Code wieder über die volle Höhe, die
Fliege oben in Spalte 3 über Spotify und Reminders. README-Widgettabelle nachgezogen
(Kalenderzeile raus, ClickUp und Flywalk rein — Flywalk bewusst neutral beschrieben, die
Karte spricht mit jedem lokalen HTTP-Dienst, der die drei Endpunkte liefert).

**Verifiziert (17.9.2026):** Build grün. ClickUp- und Webmail-URLs aus den echten Quelldateien
gegen ein `swiftc`-Harness — die beiden ClickUp-Formen kommen zeichengleich mit den aus dem
Web-Client kopierten Links heraus. Flywalk: `/status`, `/presets`, `/frame.jpg` des laufenden
Servers durch die echten `Decodable`-Typen dekodiert; Lebenszyklus mit demselben Harness
gefahren (Start → `starting` → Bilder → `stop()` → Prozess weg, `pgrep` leer). Im echten App-Lauf
(`--flywalk-start --snapshot-after=110`) steht die Fliege in der Karte, Fußzeile „0,68 mm/s ·
6/6 Beine · Tripod +0,02 · 4 Hz" und „38 % CPU · 0,42× Echtzeit"; nach dem App-Ende kein
Simulationsprozess mehr offen. Leerlaufbremse gemessen: 34 % CPU laufend → 0,0 % ohne Abrufe.

---

## Aktueller Stand (11.9.2026)

**Externe Laufwerke im System-Widget (11.9.2026, uncommittet):** Unter der „Disk"-Zeile
listet die System-Karte jetzt jedes angesteckte externe Volume als eigenen Balken
(Laufwerksname + `externaldrive`-Symbol, bei read-only ein Schloss, Detail
„<frei> free of <gesamt>"). Ohne angesteckte Platte sieht die Karte aus wie vorher.

`Widgets/System/SystemStats.swift`:
- `ExternalVolume` (id = Mount-Pfad, name, free, total, readOnly, `usedFraction`) und
  `SystemSnapshot.volumes`.
- Filter: `mountedVolumeURLs(options: [.skipHiddenVolumes])` + `volumeIsInternal == false`
  && `volumeIsLocal == true` && `volumeIsBrowsable == true`. **Nicht** über
  `isRemovable`/`isEjectable` filtern — die LaCie meldet für beide `false`, sie fiele raus.
  `skipHiddenVolumes` wirft die nobrowse-Mounts (Simulator-DMG) weg; `isLocal` schließt
  Netzlaufwerke aus (bewusst: „externe Festplatten").
- **Freier Platz mit Fallback:** `volumeAvailableCapacityForImportantUsage` ist auf
  Nicht-APFS-Volumes 0 (an der exFAT-LaCie gemessen) → die Platte sähe voll aus. Daher
  `important > 0 ? important : volumeAvailableCapacity`. Gilt jetzt auch für die interne Disk.
- `sampleVolumes()` ist `async` und läuft über `Task.detached` **off-main**: `statfs` auf ein
  schlafendes/hängendes Laufwerk kann blockieren, und `sample()` läuft auf dem MainActor.
  Deshalb ist `SystemStats` jetzt `@MainActor` (die beiden Statik-Helfer `nonisolated`).
  Eigener `.task`-Loop im Widget mit 10 s statt der 3 s des CPU/Netz-Samplings.
- Neu `ByteFormat.disk()` mit `countStyle: .file` (dezimal) für alle Disk-Zeilen — eine
  2-TB-Platte liest sich sonst als „1,82 TB". Memory bleibt auf `.memory`.
- Die interne Zeile heißt weiter „Disk" und zeigt jetzt zusätzlich die Gesamtgröße;
  Externe tragen ihren Volume-Namen (mittig gekürzt bei langen Namen).
- `Demo.system.volumes`: „Archive 4TB" und „Time Machine" (letztere 91 % voll → roter Balken).

**Verifiziert (11.9.2026):** Build grün (`xcodebuild … BUILD SUCCEEDED`). Demo-Snapshots in
allen drei Appearances zeigen beide Laufwerkszeilen. Gegen echte Hardware über ein
`swiftc`-Harness, das `SystemStats.swift` direkt einbindet: 1 externes Volume erkannt,
„LaCie — 2 TB free of 2 TB (used 0 %)", deckt sich mit `df -H` (47 MB belegt); das
Simulator-DMG wird korrekt nicht gelistet.

**Offen:** Das Verhalten beim Aus-/Einstecken ist nicht getestet (dafür hätte die Platte
ausgeworfen werden müssen) — die Liste wird per 10-s-Poll aktualisiert, nicht über
`NSWorkspace`-Mount-Notifications; nach dem Abziehen steht die Zeile also bis zu 10 s länger.

---

## Aktueller Stand (10.9.2026)

**ClickUp-Widget (10.9.2026, uncommittet):** Zehntes Widget, vierte Spalte zwischen Mail und
GitHub (`minHeight: 180`). Zeigt **ungelesene Chat-Nachrichten flach über alle Chats**,
neueste zuerst (Max' Entscheidung; Alternative „pro Kanal gruppiert" verworfen), max. 10
Zeilen: Absender (fett wenn ungelesen), Textvorschau (2 Zeilen), Kanalname als dritte Zeile
(bei DMs weggelassen — der Absender benennt den Chat schon, Gruppen-DMs zeigen „Group DM").
Kopfzeile „n unread" + Refresh-Button, Poll 60 s. **Jede Zeile ist ein Button**: Klick öffnet
`app.clickup.com/<ws>/v/chat/<channel>?message=<id>` im Standardbrowser (Hover-Highlight über
`Theme.fill`).

`Widgets/ClickUp/`:
- `ClickUpAPI.swift` — lesender Client. v2 `GET /api/v2/team` (Workspace-Wahl + `user_id →
  Name`-Map, weil Chat-Nachrichten nur `user_id` tragen) und `GET /api/v2/user` (eigene ID,
  um eigene Nachrichten aus der Liste zu werfen), dann v3
  `GET /api/v3/workspaces/<ws>/chat/channels?limit=100&include_closed=false` und
  `…/channels/<id>/messages?limit=&content_format=text/plain`. Auth: Personal API Token roh
  im `Authorization`-Header, **kein `Bearer`** (so erwartet ClickUp `pk_`-Token).
  Parsing absichtlich tolerant (JSONSerialization, Envelope `data` *oder* Plural-Key,
  Timestamps als Millis-Zahl/-String oder ISO-8601, `content` als String *oder* Blocklist);
  Response-Keys einmal pro Start ins os_log (Kategorie `clickup`), Fehler-Bodies gekürzt.
- `ClickUpWidget.swift` — Service + View. Gelesen werden nur Chats, die `counts.num_unread`
  bzw. `mention_count` melden (max. 8 Chats parallel im TaskGroup, publiziert wird erst
  danach — Child-Tasks erben den MainActor nicht). **Fallback:** liefert die Kanalliste
  überhaupt kein `counts`, zeigt die Karte die jeweils letzte Nachricht der aktivsten Chats
  statt einer leeren Karte (Logzeile sagt, welcher Modus lief).
- Settings → Tab „ClickUp": Token (Keychain `clickupToken`) + optionale Workspace-ID
  (leer = erster Workspace, den der Token sieht; alle sichtbaren Workspaces werden geloggt).
- Neuer Theme-Token `tintClickUp`, Demo-Fixtures `Demo.clickUpMessages`.

**Nebenfix (10.9.2026): `--demo` liest keinen Keychain mehr.** CLAUDE.md versprach das schon,
der Code tat es nicht: `AppSettings.init` (und `SpotifyAuth.init`) lasen die Keychain-Items
auch im Demo-Start. Weil die App nur ad-hoc signiert ist, ändert sich ihre Signatur mit jedem
Build → macOS fragt pro Item das Login-Passwort, der `--snapshot`-Lauf hing minutenlang an
einem SecurityAgent-Dialog (live beobachtet). Jetzt liefert `AppSettings.secret()` im
Demo-Mode `nil`.

**Verifiziert (10.9.2026):** Build grün; Demo-Snapshots in allen drei Appearances zeigen die
Karte korrekt (Absender/Vorschau/Kanal, „4 unread", Divider, Scroll). `perl -e 'alarm 40;
exec @ARGV'` als Watchdog um den Snapshot-Aufruf — `timeout` gibt es auf macOS nicht.

**Offen / ungeprüft:**
1. **Kein Lauf gegen die echte ClickUp-API** — dafür fehlt ein Personal API Token
   (`pk_…`, ClickUp → Settings → Apps). Ungeprüft sind damit: Envelope-Key der v3-Listen,
   ob `counts` in der Kanal-Liste überhaupt mitkommt (sonst greift der Fallback), Feldname
   und Format von `date`/`content`, und ob der Token die Chat-Endpunkte sehen darf.
   Diagnose danach: `/usr/bin/log show --info --predicate 'subsystem ==
   "com.maxvogt.deskboard" AND category == "clickup"'` — dort stehen die Response-Keys.
2. **Deeplink-Form ist geraten.** `app.clickup.com/<ws>/v/chat/<channel>?message=<id>` ist
   nicht dokumentiert (ClickUp hat keine Permalink-Felder in der Chat-API). Gegen ein echtes
   „Link kopieren" aus dem ClickUp-Chat abgleichen und ggf. `ClickUpAPI.webURL` anpassen —
   die Form steht nur dort.
3. Ungelesen-Status ist abgeleitet: die API liefert `num_unread` pro Kanal, nicht pro
   Nachricht → die n neuesten fremden Nachrichten eines Kanals gelten als ungelesen.
4. Threads/Replies (`replies_count`) werden ignoriert; Antworten in einem Thread erscheinen
   nicht als eigene Zeile.

---

## Aktueller Stand (8.9.2026)

**Reminders-Refresh-Button (8.9.2026):** Kreispfeil in der Titelzeile neben Papierkorb und
Bereichs-Picker, zieht `refresh()` (Areas + Items) sofort, unabhängig vom 10-s-Poll. Der
Spinner läuft mindestens 450 ms, sonst blitzt er bei schnellem Round-Trip nur auf. Die
Affordanz liegt jetzt geteilt in `WidgetCard.swift` als `WidgetRefreshButton` — GitHub und
Workers nutzen dieselbe. Nebenfix: der Kartentitel bekam `lineLimit(1) + fixedSize`, weil
„REMINDERS" mit drei Accessory-Controls sonst zweizeilig umbrach.

**GitHub-Widget: Activity → Repository-Abgleich (8.9.2026):** Die Activity-Sektion ist weg
(`GitHubEvent`, `fetchEvents` gelöscht); stattdessen steht oben `REPOSITORIES` mit
„<gesamt> · <n> need a push", darunter nur die Repos mit Handlungsbedarf und als Fußzeile
„<k> repositories in sync". Offene PRs rutschen darunter (max. 4).

Neu `Widgets/GitHub/LocalRepoService.swift`:
- **Fund:** BFS über die in den Settings gepflegten Scan-Wurzeln (Default `~/Documents`),
  Tiefe 3, `.git` auf jeder Ebene (verschachtelte Repos zählen mit), Skip-Liste für
  `node_modules`/`build`/… und keine Symlinks. Anzeigename = Ordnername, bei Namensgleichheit
  mit Elternordner davor — außer das Elternteil ist selbst eine Scan-Wurzel.
- **Abgleich:** pro Repo `rev-parse --abbrev-ref HEAD`, `status --porcelain` (Zähler),
  `ls-remote --heads <remote> refs/heads/<branch>` (**read-only, kein fetch, schreibt nichts
  in .git**), dann `rev-list --left-right --count <remoteSHA>...HEAD`. Kennt das lokale
  Objektlager den Remote-SHA nicht, ist der Stand `behind(count: nil)` → „remote ahead".
  Zustände: inSync / ahead / behind / diverged / noRemoteBranch / noRemote / unreachable.
- **Tempo:** 12 Repos parallel (netzgebunden — gemessen 6,4 s bei 6, 3,6 s bei 12 für 25
  Repos). Ergebnisse werden **einlaufend** publiziert (`repos = found` in der Group-Schleife),
  der Header zählt währenddessen „24/25"; sonst stünde die Karte sekundenlang auf „Scanning…".
- **Keine Keychain-Prompts (wichtig):** Jeder git-Aufruf läuft mit
  `-c credential.helper=`, `GIT_TERMINAL_PROMPT=0`, `GIT_ASKPASS`/`SSH_ASKPASS=/usr/bin/true`,
  `SSH_ASKPASS_REQUIRE=never`, `GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=10"`
  und `GIT_OPTIONAL_LOCKS=0`. Grund: Die App ist nur ad-hoc signiert, ihre Signatur ändert
  sich mit jedem Build — `osxkeychain` fragt dann **pro Repo** das Login-Passwort ab (bei den
  HTTPS-Remotes live beobachtet). Private HTTPS-Remotes auf github.com bekommen stattdessen
  das gh-CLI-Token als `http.extraHeader: Authorization: Basic base64(x-access-token:TOKEN)`,
  übergeben per `GIT_CONFIG_COUNT/KEY_0/VALUE_0` — **Umgebung, nicht argv**, damit das Token
  nicht in `ps` auftaucht. Der gh-Token-Lookup liegt jetzt geteilt in `GitHubCLI` (NSLock-
  Cache), `gh` hält sein Token in der eigenen Config und fragt die Keychain nicht.
- **Zeilen-Layout:** Die Karte ist nur ~230 pt breit, Klartext-Status („branch not pushed ·
  33 changed") quetscht den Namen auf „…". Deshalb Glyph+Zahl (↑ push, ↓ pull, ✎ uncommitted)
  mit `fixedSize`, Langform im Tooltip; der Branch hängt als zweiter Textlauf am Namen (sonst
  bleibt beim Kürzen ein Ein-Zeichen-Stummel stehen) und wird bei main/master weggelassen.

**Workers-Widget (Cloudflare) — gebaut und wieder entfernt (8.9.2026):** Zehntes Widget mit
Requests/Fehlerquote der letzten 24 h und letztem Deploy pro Script, aus
`GET /client/v4/accounts/<id>/workers/scripts` plus GraphQL
`workersInvocationsAdaptiveGroups`. **Auf Max' Entscheidung zurückgebaut**, weil er zwei
Cloudflare-Accounts nutzt: ein Account-ID-Feld und ein Token reichen dafür nicht, und zwei
Token einzurichten war ihm die Sache nicht wert. Wenn es je zurückkommt, muss es eine *Liste*
von Account/Token-Paaren sein (Zeilen dann pro Account gruppiert). Nötig wäre ein
User-API-Token mit *Account Analytics: Read* + *Workers Scripts: Read*; das
Wrangler-OAuth-Token taugt nicht (kein `account_analytics`-Scope).

**Verifiziert (8.9.2026):** Build grün; Live-Läufe per `--snapshot` in dark und light zeigen
25 gefundene Repos, „14 need a push", korrekte ↑/✎-Badges und den Reminders-Refresh-Button;
`ls-remote` ohne Credential-Helper gegen vier Repos (zwei davon privat, HTTPS) per Hand
gegengeprüft — liefert dieselben SHAs, ohne Keychain-Abfrage.
**Harness-Eigenheit:** Der **erste** `--snapshot`-Start nach einem Rebuild liest leere
UserDefaults (alle Widgets zeigen ihre Settings-Platzhalter); der zweite Start ist korrekt.
Also nach jedem Build zweimal starten, sonst hält man den leeren Zustand für einen Bug.

---

## Aktueller Stand (2.9.2026)

**Reminders „Erledigte löschen" (2.9.2026):** Papierkorb-Button in der Titelzeile des
Reminders-Widgets (nur sichtbar, wenn abgehakte Todos da sind), Bestätigungsdialog wie in
der App, dann `DELETE /api/addons/reminders/items?area=<id>&done=true`, optimistisch
lokal entfernt, bei Fehler Rollback + Meldung. Backend-Seite (inTouch `reminders.js`):
Soft-Delete `is_deleted=1, pending=1`, Spiegel blendet sofort aus, App löscht per
Pending-Op (`deleted: true` → `ReminderStore.deleteItem`) und räumt per ack. **Neue
Spalte** `is_deleted` → einmalig auf der Prod-D1: `ALTER TABLE api_reminder_items ADD COLUMN
is_deleted INTEGER NOT NULL DEFAULT 0;` Migration + Deploy am 2.9.2026 erledigt (Worker-Version fd140d0a; Route live, antwortet
ohne Key mit 401 statt 404). **Offen:** App-Seite (Lösch-Op im Sync) liegt uncommittet im
inTouch-Working-Tree und braucht einen neuen Device-Build — bis dahin verschwinden gelöschte
Items zwar im Widget, aber noch nicht in der App.

**Spotify-Widget (2.9.2026, uncommittet):** Neuntes Widget in der dritten Spalte zwischen
Calendar und Reminders (feste Höhe 136): Albumcover links (84 pt), rechts Titel, „Artist ·
Album" und eine Reihe mit ⏮ ⏯ ⏭ + Fortschrittsbalken + Position. Quelle: **Spotify Web API**
(Max' Entscheidung, weil keine Spotify-Desktop-App auf dem Mac liegt; zeigt jedes Gerät des
Accounts). `Widgets/Spotify/`: `SpotifyService` (View-Modell, Backend-Seam
`SpotifyBackend`, Demo-Backend), `SpotifyWebAPI` (`GET /v1/me/player?additional_types=track,episode`,
PUT play/pause, POST next/previous, Fehler-Mapping 401/403 PREMIUM_REQUIRED/404/429),
`SpotifyAuth` (Auth-Code + PKCE gegen die eigene Developer-App, Client-ID in UserDefaults,
Refresh-Token im Keychain `spotifyRefreshToken`, Access-Token nur im RAM, `invalid_grant` →
Disconnect + Hinweis). Redirect `deskboard://spotify-callback`: URL-Scheme in
`Deskboard/Info.plist` (per `INFOPLIST_FILE` in die generierte Plist gemergt, verifiziert per
`plutil`), Empfang über `AppDelegate.application(_:open:)` (kein zweites Fenster). Settings →
Tab „Spotify" (Client-ID, Redirect-URI zum Kopieren, Connect/Disconnect, Fehlerzeile).
Polling 3 s, Fortschritt per `TimelineView` sekündlich interpoliert. Verifiziert: Build grün,
Demo-Snapshots in allen drei Appearances, Callback-Empfang per os_log (Kategorie `spotify`:
„Callback ignored: state mismatch"), PKCE-Challenge gegen den RFC-7636-Testvektor.
**Offen:** Ende-zu-Ende-Login braucht Max' Spotify-Developer-App (Client-ID) — noch nicht
durchgeführt; 429-Handling ist nur Hinweistext (kein Retry-After-Backoff). Hinweis: Spotify
gewährt neuen Apps im Development-Mode nur wenige Nutzer, für den Eigengebrauch reicht das.

**Veröffentlichung (2.9.2026):** Repo ist öffentlich; Historie neu aufgesetzt (ein Root-Commit „Initial public release“, alte Commits nur noch lokal als Bundle unter `~/Documents/Deskboard-history-backup.bundle`). Audit ohne Befund bei
Secrets (Code + komplette Historie), aber persönliche Werte entfernt: Defaults für
claudeAPIBase / inTouchAPIBase / githubUser / imapHost sind jetzt **leer** (Werte liegen in den
UserDefaults dieses Macs, per `defaults write` nachgetragen — Widgets zeigen bei leerer URL
einen Settings-Hinweis), Apple-Team-ID aus `project.yml` ins gitignorierte
`project.local.yml` (`xcodegen generate --spec project.local.yml`; nacktes Spec baut
„Sign to Run Locally"), E-Mail-/Account-Namen aus PROGRESS.md/CLAUDE.md, Provider-Bezug aus
den Settings-Texten. Neu: `Support/Demo.swift` (`--demo` = Fixtures für alle 8 Widgets ohne
Netz/Keychain/EventKit, `--appearance=` nur für den Start), `CalendarEntry` statt EKEvent
im Widget, Query-Parameter (GitHub-User, Reminders-Area) percent-encoded, MIT-LICENSE,
englische README mit drei Demo-Screenshots unter `docs/screenshots/`. Build grün (beide
Specs), Screenshots verifiziert.

**PR #1 (Widget-Fixes vom 1.9.) am 2.9.2026 in main gemergt.**

**Rate-Limit-Balken im Claude-Widget (2.9.2026):** Unter der Session-Liste dieselben drei Fenster wie `/usage`
in Claude Code — „Session" (5-h), „Week · all", „Week · Fable" — je mit Prozent, Capsule-Bar
(accent / warn ≥70 % / bad ≥90 %) und Reset-Zeit („resets 13:20", „resets tomorrow 02:00",
„resets Mon 00:00"). Quelle: `Widgets/Claude/ClaudeRateLimitService.swift` liest das
Claude-Code-OAuth-Token per `/usr/bin/security find-generic-password -s "Claude Code-credentials" -w`
(kein Keychain-Prompt, weil Claude Code das Item selbst über `security` schreibt) und
fragt alle 120 s `GET https://api.anthropic.com/api/oauth/usage` ab (Header
`anthropic-beta: oauth-2025-04-20`). **Undokumentierter interner Endpunkt** — Antwortfelder:
`five_hour`/`seven_day` `{utilization, resets_at}`, `limits[]` mit `kind == "weekly_scoped"`,
`scope.model.display_name`, `percent`, `resets_at` (daraus der Fable-Balken); Fallback auf
`seven_day_opus`/`seven_day_sonnet`. Bei 401 wird das Token einmal neu aus dem Keychain
gelesen (Claude Code refresht es selbst); abgelaufenes Token → Hinweis „login expired".
Diagnose: os_log-Kategorie `usage` (Antwort-Keys + geparste Fenster, nie das Token).
Live verifiziert per Snapshot: 79 % / 11 % / 20 %, identisch zu `/usage`-Log.

**Appearance-Redesign (2.9.2026):** Drei Modi in Settings → General → „Appearance":
**Auto** (System hell → Light, dunkel → Dark Color), **Light** (Soft-UI: einheitliche
graue Fläche `#DDE1E7`, Karten mit Inner-Shadow in den Hintergrund „gedrückt", Inhalt
flach, Titel farbig), **Dark** (dieselbe Inset-Technik auf dunkelgrauer Fläche `#1C1C20`,
Titel farbig, keine Kanten), **Dark Color** (der bisherige getönte Look, unverändert). Umsetzung: Tokens in
`Theme.swift` sind computed und lesen `AppSettings.appearance`; Karten-Chrome in
`WidgetCard.surface` per `Theme.mode(for: colorScheme)`; `preferredColorScheme` auf
Dashboard + Settings. Alle vier Zustände per Snapshot verifiziert (Debug-Hook
`Deskboard --snapshot=/pfad.png`, s. CLAUDE.md), Build grün.

**Vollbild + Display-Wechsel (2.9.2026):** `Support/WindowManager.swift`
bekommt das NSWindow über `WindowAccessor` (im Hintergrund der DashboardView). Natives
macOS-Vollbild automatisch beim Start (Settings → General „Start in full screen“,
Default an). Display wechseln: Settings → General „Display“-Picker oder View →
„Move to Next Display“ (⇧⌘M); Ablauf leave → setFrame → re-enter, weil ein
Vollbild-Fenster nicht direkt verschiebbar ist. Das zuletzt gewählte Display wird als
`lastDisplayID` gemerkt (SwiftUIs Frame-Restore vergisst es sonst; live beobachtet).
Verifiziert über drei Displays (2× BenQ, Sidecar) per `--snapshot … --move-next` und
os_log-Kategorie `window` (`log show --info` nötig, sonst fehlen die Info-Zeilen).


**GitHub-Widget „No open PRs" — gelöst (1.9.2026, PR #1):** Die Widget-Query selbst war
korrekt. Ursache: Der Settings-Token im Keychain (classic PAT `ghp_`, hat sogar
`repo`-Scope) hat Vorrang, sieht aber 0 PRs/0 Events — er gehört sehr wahrscheinlich zum
falschen GitHub-Account (ein Arbeits-Account statt dem eigenen); GitHub antwortet
dann mit HTTP 200 und leeren Listen, kein Fehler. Fix auf Branch
`github-widget-scope-hint` (PR #1): (a) Liefert der Settings-Token nichts, fällt das
Widget automatisch auf den gh-CLI-Token zurück; (b) `X-OAuth-Scopes`-Check mit
Hinweis-Platzhalter statt stummem „No open PRs"; (c) os_log-Diagnose
(`/usr/bin/log show --predicate 'subsystem == "com.maxvogt.deskboard"'`).
Live verifiziert: Widget zeigt nach Fallback 2 PRs + 8 Events. PR #1 dient zugleich
als Testdatensatz. **Empfehlung:** den falschen Token in den Settings trotzdem leeren.

**Reminders „inTouch error 500" (1.9.2026):** Nicht reproduzierbar — nach App-Neustart
liefen Areas-/Items-Polls über mehrere Zyklen fehlerfrei; sehr wahrscheinlich ein
transienter D1/Worker-Fehler, der genau den ERSTEN Refresh nach Neustart traf (der
Fehler-Platzhalter steht dann bis zum nächsten 60s-Poll). Wrangler war zudem wieder
mit dem Arbeits-Account eingeloggt (Worker liegt auf dem privaten Cloudflare-Account) →
kein `wrangler tail` möglich. Vorsorge im Widget: (a) InTouchClient loggt Fehler-Bodies
nach os_log (Kategorie `intouch`) und zeigt die Server-Fehlermeldung statt nur
„inTouch error 500"; (b) PATCH-Fehler (z.B. 404 nach ID-Churn durch App-Snapshot-Push,
live beobachtet bei Item 32) lösen jetzt ein Items-Resync aus statt nur Rollback.
**Merker Backend-Repo:** `reminders.js` + `api_reminders.sql` sind dort noch
UNTRACKED (deployt wurde aus dem Working Tree) — committen!

**Fixes 1.9.2026:** GitHub-Widget zeigte nichts an — die GitHub-Events-API liefert bei
PushEvents kein `commits`-Feld mehr im Payload, dadurch wurden alle Push-Events als „leer"
rausgefiltert. Fix: Fallback auf Branch-Name („Pushed to main") via `payload.ref`; zusätzlich
Platzhalter statt leerer Karte, wenn weder PRs noch Events da sind. Uhr-Widget: Minuten jetzt
immer zweistellig (`.minute(.twoDigits)`, „09:05" statt „09:5"). Gegen Live-API-Daten
verifiziert, Build grün. Hinweis: Im Keychain liegt ein `githubToken` (Settings), der Vorrang
vor dem gh-CLI-Token hat — falls das Widget einen Token-Fehler zeigt, den in den Settings leeren.

Erste Session (31.8.2026): App steht komplett als lokaler Debug-Build, alle 8 Widgets
implementiert, Build grün. Repo `maaxvogt/deskboard` (privat).

**Offen / Blocker:**

1. ~~inTouch-Backend nicht deployt~~ → **ERLEDIGT 31.8.2026**: Max hat Wrangler auf
   den privaten Cloudflare-Account umgeloggt; Schema `api_reminders.sql` remote eingespielt,
   `intouch-backend` deployt (Version ddde4aff). Kompletter Flow in Produktion
   getestet: push → extern lesen → extern add/PATCH → pending (beide Op-Typen) →
   ack → Opt-out räumt Spiegel; falscher Key → 403.
2. **inTouch-App:** Änderungen (Opt-in pro Bereich, Sync-Service) sind im Working Tree,
   Device-Build grün, aber UNCOMMITTET (Backend-Stand ist deployt → committen empfohlen)
   und ungetestet am Gerät. Simulator-Build des Repos bricht schon vorher an
   RealtimeKit (vorbestehend, nicht von uns).
3. **Gerätetest Reminders-Flow:** App-Build aufs iPhone, Bereich freigeben (Menü des
   Bereichs → „Über API freigeben"), Sync in beide Richtungen prüfen
   (Widget abhaken → App; App-Änderung → Widget).
   **Gefixter Live-Sync-Bug (31.8.2026, 1. Gerätetest):** kick() cancelte den
   EIGENEN laufenden Sync (Op anwenden → store.save → Notification → kick →
   Task.cancel → ack/push flogen als CancellationError raus) → Ops blieben
   pending, wurden bei jedem Lauf erneut angewendet (Duplikate in der App),
   push kam nie an. Fix: Debounce-Cancel trifft nur noch das Warten, Sync läuft
   in eigenem Task (launchSync + rerunRequested); zusätzlich Op-Anwendung
   idempotent über persistierte applied-Op-IDs. Erfordert NEUEN App-Build.
4. **iPad-Batterie:** iPad war zur Bauzeit nicht gekoppelt sichtbar — im Finder
   „iPad über WLAN anzeigen" aktivieren, dann liefert `idevice_id -n` das Gerät.
5. **API-Doku:** Reminders-Capability-Seite für intouch-api-docs fehlt noch
   (gleicher Deploy-Blocker).
6. **TestFlight:** bisher nur lokaler Debug-Build. Für TestFlight (macOS) braucht die
   App App Sandbox + App-Store-Signierung — bewusst verschoben; lokal reicht erstmal.

## Erledigt

- [x] **Schritt 1 — Gerüst:** project.yml (XcodeGen), Theme (Light/Dark, dezent),
      WidgetCard-Chrome, 4-Spalten-Layout (1180×800 ≈ iPad-Sidecar), Settings-Fenster,
      KeychainHelper, AppSettings (Token-Autoimport aus ~/.claude/settings.json).
- [x] **Schritt 2 — Widgets:** Clock+Weather (Open-Meteo + Geocoding), System-Monitor
      (host_cpu_load_info-Delta, vm_statistics64, statfs, getifaddrs-Raten), Batteries
      (IOKit + ideviceinfo mit Timeout), Claude Code (REST `?filter=all` + WS
      `/api/stream?token=`, Live-Events, „Stalled?" ab 5 min ohne Heartbeat),
      Calendar (EventKit, 7 Tage), Mail (eigener IMAP4rev1-Client: LOGIN/EXAMINE/
      STATUS/FETCH-Header, RFC-2047-Decoding), GitHub (Search-API PRs + Events),
      Reminders (inTouch-Addon, Area-Picker, Abhaken optimistisch, Hinzufügen).
- [x] **Schritt 3 — claude-status-Pipeline** (im Repo `claude-status`, gepusht):
      `begin` legt sofort synchron an, Titel async, stale Locks heilen sich,
      `touch`-Heartbeat + globaler PostToolUse-Hook. Live getestet.
- [x] **Schritt 4 — inTouch Reminders-Addon (Code fertig, Deploy offen):**
      Backend `api/addons/reminders.js` (+ `sql-schema/api_reminders.sql`, Routen in
      `api/index.js`): extern GET areas/items, POST items, PATCH items/:id (X-API-Key);
      App-Sync push/pending/ack (Snapshot-Modell, App = Quelle der Wahrheit).
      iOS: `ReminderArea.apiExposed` (abwärtskompatibel), Menü-Schalter in
      ReminderChatSettingsView (nur lokale Bereiche, geteilte bleiben E2E),
      `RemindersSyncAPI` + `ReminderAPISyncService` (Trigger: .reminderStoreChanged +
      Foreground, 3 s entprellt), Lokalisierung in 19 Sprachen. Device-Build grün.

## Architektur-Notizen

- Design-Tokens in `Support/Theme.swift`; keine Hardcodes in Widgets.
- Jedes Widget = eigener Ordner unter `Widgets/` mit View + Service (@Observable).
- Polling-Kadenz: Wetter 20 min, System 3 s, Batterien 60 s, Kalender 5 min,
  Mail 3 min, GitHub 5 min, Reminders 60 s; Claude live per WebSocket mit
  REST-Refetch als Lückenfüller nach Reconnect.
- Nicht sandboxed (liest ~/.claude/settings.json, spawnt ideviceinfo). Für App
  Store/TestFlight müsste beides raus bzw. anders gelöst werden.
