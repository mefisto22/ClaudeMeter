# ClaudeMeter fork – többfiókos átalakítás · HANDOFF

> Ezt a fájlt minden lépés után frissíteni kell. Egy új session innen folytathatja a munkát.
> Utolsó frissítés: 2026-12-13

## 1. Cél

A `eddmann/ClaudeMeter` macOS menüsor-app forkja (`mefisto22/ClaudeMeter`), átalakítva úgy, hogy:

1. **két (vagy több) Claude-fiók** legyen hozzáadható (most csak 1);
2. választható legyen, mi jelenjen meg a **menüsoron**:
   - csak az egyik kiválasztott fiók, **vagy**
   - mindkét fiók usage-e egyszerre.

## 2. Állapot

| Lépés | Állapot |
|---|---|
| Fork: `github.com/mefisto22/ClaudeMeter` | ✅ kész |
| Klón ide (ez a mappa), `origin` = fork, `upstream` = eddmann | ✅ kész, `main` @ `da44a40` |
| Repo megismerése, elemzés | ✅ kész (lásd 3–4. pont) |
| Tervezés (architektúra) | ✅ kész, döntések a 7. pontban |
| Implementáció (app kód) | ✅ megírva a `feature/multi-account` branchen, **app build zöld** |
| Tesztek átírása + új tesztek | ✅ 76 teszt zöld; 8 ikon-snapshot teszt piros, de **az eredeti kódon is** (macOS 27 renderelés ≠ rögzített PNG-k) |
| Közös menüsor-ikon szemrevételezése | ✅ PNG-be renderelve, mind a 6 stílus rendben |
| **Bundle ID / együttélés az eredeti appal** | ✅ döntés: **a fork leváltja az eredetit** (marad `com.eddmann.ClaudeMeter`, a migráció átveszi a kulcsot) |
| Stabil aláíró identitás (a Keychain-kérések miatt) | ✅ „ClaudeMeter Local Signing” önaláírt tanúsítvány a login keychainben (kódaláírásra megbízható, 10 évig érvényes) |
| Aláírt Release build | ✅ lefut, `codesign --verify` OK, DR: `certificate leaf = H"<a helyi tanúsítvány hash-e>"` |
| Telepítés `/Applications`-be (eredeti cseréje) | ✅ 2026-12-13 19:56, a fork fut; az eredeti mentése: `~/Library/Application Support/ClaudeMeter-backups/ClaudeMeter-20261213-195558.zip` |
| Migráció éles gépen | ✅ „Account 1” (label „1”, a régi `cached_organization_id`-vel), új Keychain-elem az account UUID alatt, a régi `"default"` elem törölve, `cached_organization_id` null, `usage.json` + `accounts.json` + `accounts/<id>.json` íródik, a lekérés működik (31%) |
| Böngészős import hibája („nincs munkamenet”) | ✅ ok megtalálva és javítva (6. pont), telepítve 20:34 |
| Kézi próba két valódi fiókkal | ✅ két valódi fiók felvéve (label „1” és „2”), mindkettő frissül |
| Menüsor-választás a lenyíló ablakban | ✅ „Menu bar shows” menü a fiókváltó alatt (1/2/All accounts), ugyanazt a beállítást írja, mint a Settings-beli választó |
| README frissítése (többfiókos JSON export) | ⏳ nincs kész |
| Commit + push a forkba | ⏳ nincs kész (a felhasználó kérésére) |

Branch: `feature/multi-account` (helyi, még nincs commit és push).

## 3. A repo röviden

- **Platform:** macOS 14+, SwiftUI + AppKit (`NSStatusItem` + `NSPopover`), Swift Concurrency.
  ~5 000 sor Swift, Xcode projekt (`ClaudeMeter.xcodeproj`, szinkronizált mappacsoportok: új fájlt elég a mappába tenni).
- **Szabályok (AGENTS.md / CLAUDE.md):** UI-állapot `@MainActor @Observable` típusokban, minden más actorban.
  Új `AppSettings` kulcs: menjen át a `SettingsRepository`-n, legyen a `SettingsView`-ban, és a régi mentett beállítás is dekódolható maradjon.
- **Build:** `xcodebuild clean build -project ClaudeMeter.xcodeproj -scheme ClaudeMeter -configuration Debug`
- **Teszt:** `xcodebuild test -project ClaudeMeter.xcodeproj -scheme ClaudeMeter -configuration Debug`
- **Függőségek (SPM):** SweetCookieKit 0.4.1 (böngésző-cookie import), swift-snapshot-testing, swift-custom-dump.
- **Adatforrás:** `GET https://claude.ai/api/organizations` → org UUID, majd `GET https://claude.ai/api/organizations/{orgId}/usage`, `Cookie: sessionKey=sk-ant-…` fejléccel.

### Fő fájlok és szerepük

| Fájl | Szerep |
|---|---|
| `ClaudeMeter/App/AppModel.swift` | Központi `@Observable` állapot: `settings`, `usageData`, `isLoading`, `errorMessage`, `isSetupComplete`; frissítési ciklus, ébredés-figyelő, session key mentés/törlés. |
| `ClaudeMeter/App/AppDelegate.swift`, `ClaudeMeterApp.swift` | Indulás, `MenuBarManager` létrehozása. |
| `ClaudeMeter/Views/MenuBar/MenuBarManager.swift` | **Egy** `NSStatusItem`, ikonfrissítés `withObservationTracking`-gal, popover. |
| `ClaudeMeter/Views/MenuBar/MenuBarIconRenderer.swift`, `MenuBarIconView.swift`, `IconStyles/*` | SwiftUI ikon → `NSImage` (6 stílus: battery, circular, minimal, segments, dualBar, gauge). |
| `ClaudeMeter/Views/MenuBar/IconCache.swift` | Renderelt ikonok cache-e, kulcs: százalékok + státusz + stílus. |
| `ClaudeMeter/Views/MenuBar/MenuBarPopoverView.swift`, `UsagePopoverView.swift`, `UsageCardView.swift` | Popover: setup varázsló vagy usage kártyák (5 órás, heti, Sonnet). |
| `ClaudeMeter/Views/Settings/SettingsView.swift` (720 sor) | Beállítások: General (session key, frissítés, Sonnet, ikon, login), Notifications, About. |
| `ClaudeMeter/Views/Setup/SetupWizardView.swift` | Első indítás: kulcs beillesztése vagy böngészőből import. |
| `ClaudeMeter/Services/UsageService.swift` | Lekérés, retry/backoff, cache, org-ID feloldás. **Keményen `"default"` keychain-fiókot használ.** |
| `ClaudeMeter/Services/NetworkService.swift` | URLSession + böngészőszerű fejlécek. Fiókfüggetlen, nem kell módosítani. |
| `ClaudeMeter/Services/NotificationService.swift` | Küszöb-értesítések, egyetlen globális `NotificationState`. |
| `ClaudeMeter/Services/SessionKeyImportService.swift` | Böngésző-cookie import, **az első talált** `sessionKey`-t adja vissza. |
| `ClaudeMeter/Repositories/KeychainRepository.swift` | Már van `account:` paramétere → többfiókra kész, csak a hívók használják fixen `"default"`-tal. |
| `ClaudeMeter/Repositories/SettingsRepository.swift` | `UserDefaults` JSON: `app_settings`, `notification_state`. |
| `ClaudeMeter/Repositories/CacheRepository.swift` | Egyetlen memória-cache + `~/Library/Application Support/com.claudemeter/usage_cache.json` + publikus `~/.claudemeter/usage.json` (statusline szkriptekhez). |
| `ClaudeMeter/Models/AppSettings.swift` | `refreshInterval`, értesítések, `cachedOrganizationId` (egyetlen!), `isSonnetUsageShown`, `iconStyle`, `isColoredIcon`. |
| `ClaudeMeterTests/*` | AppModel-, UsageService-, Settings-, Notification-, ikon-snapshot tesztek; fake/stub test double-ök a `TestDoubles/` alatt. |

## 4. Hol van „beégetve” az egyetlen fiók

1. `"default"` keychain-fióknév: `AppModel` (4×), `UsageService` (2×), tesztek (~11×).
2. `AppSettings.cachedOrganizationId` – egyetlen org ID; a `UsageService` innen olvassa.
3. `AppModel.usageData / isLoading / isRefreshing / errorMessage / isSetupComplete` – mind skalár.
4. `CacheRepository` – egyetlen memória- és lemez-cache, egyetlen `usage.json`.
5. `NotificationState` – egyetlen, a figyelmeztetés/kritikus/visszaállás állapota nem fiókonkénti.
6. `MenuBarManager.updateIcon()` – egyetlen `UsageData`-ból renderel.
7. `SettingsView.sessionKeySection` és `SetupWizardView` – egyetlen kulcsmező.
8. `SessionKeyImportService` – az első talált cookie-t adja vissza, ezért két fióknál mindig ugyanazt importálná.

## 5. Javasolt architektúra

### 5.1 Adatmodell

```swift
struct ClaudeAccount: Codable, Identifiable, Equatable, Sendable {
    let id: UUID                 // keychain account = id.uuidString
    var name: String             // pl. "Munka", "Privát"
    var shortLabel: String       // 1–2 karakter a menüsorra, pl. "M", "P"
    var organizationId: UUID?    // eddig: AppSettings.cachedOrganizationId
    var organizationName: String?
}

enum MenuBarDisplayMode: Codable, Equatable, Sendable {
    case single(accountId: UUID) // csak a kiválasztott fiók
    case all                     // minden fiók egyszerre
}
```

`AppSettings` új kulcsai: `accounts: [ClaudeAccount]`, `menuBarDisplayMode`.
A `cachedOrganizationId` dekódolásnál megmarad (migrációhoz), utána nem használjuk.

### 5.2 Migráció (meglévő telepítés)

`AppModel.bootstrap()`-ban egyszer: ha az `accounts` üres **és** van `"default"` keychain-elem →
új `ClaudeAccount` (név: „Fiók 1”, vagy az org neve), a kulcs átmásolása `id.uuidString` alá, `cachedOrganizationId` → `account.organizationId`, `menuBarDisplayMode = .single(id)`, végül a `"default"` elem törlése. Teszt kell rá.

### 5.3 Szolgáltatások

- `UsageServiceProtocol.fetchUsage(for account: ClaudeAccount, forceRefresh:)` – a kulcsot `account.id`-vel olvassa, az org ID-t a fiókból kapja (nem a `SettingsRepository`-ból).
- `CacheRepository` fiókonként: `[UUID: (UsageData, Date)]` memória, `usage_cache_<id>.json` lemezen.
  Publikus export: `~/.claudemeter/usage.json` marad a **menüsoron elsődleges** fiókra (visszafelé kompatibilis a statusline-szkriptekkel), plusz `~/.claudemeter/accounts/<id>.json` és egy `~/.claudemeter/accounts.json` index (id, név, label, fájlútvonal).
- `NotificationState` → `[UUID: NotificationState]` (a régi egyetlen állapot az első fiókhoz migrálódik); az értesítés címében szerepeljen a fiók neve.
- `SessionKeyImportService.importAllSessionKeys() -> [ImportedSessionKey]` – az összes böngésző/profil összes `sessionKey`-ét visszaadja (duplikátumok szűrve), a UI-ban a felhasználó választ; a már felvett kulcsokat jelöljük. Két fiók jellemzően két böngészőben vagy két böngészőprofilban van.

### 5.4 AppModel

```swift
struct AccountUsageState { var usageData: UsageData?; var isLoading: Bool; var isRefreshing: Bool; var errorMessage: String? }
var accountStates: [UUID: AccountUsageState]
var isSetupComplete: Bool { !settings.accounts.isEmpty }
```

- `refreshAll(forceRefresh:)` – `TaskGroup`-pal fiókonként, egymástól függetlenül (egyik hibája nem blokkolja a másikat).
- `addAccount(name:sessionKey:)`, `importAccount(...)`, `removeAccount(id:)`, `renameAccount(...)`, `updateSessionKey(accountId:...)`.
- Egyetlen frissítési ciklus marad, ami minden fiókot frissít.

### 5.5 Menüsor

- `MenuBarDisplayMode.single(id)` → a mai viselkedés, a kiválasztott fiók adataival.
- `MenuBarDisplayMode.all` → két lehetőség (**döntés kell, 7. pont**):
  - **A) Egy status item, összetett ikon:** a kiválasztott ikonstílus fiókonként egymás mellett, előtte a fiók rövid címkéjével (`M ▮▮▯ 45%  P ▮▯▯ 20%`). Egy popover, mindkét fiókkal. *(javasolt)*
  - **B) Fiókonként külön `NSStatusItem`:** natívabb (külön mozgatható ikonok), de két popover vagy fiókra szűrt popover kell, és több a kód.
- `IconCache` kulcsa bővül a fiók címkéjével / a fiókok számával.

### 5.6 Popover és beállítások

- Popover tetején fiókválasztó (szegmentált vezérlő), vagy „mind” nézetben egymás alatt fiókonként tömör kártyák.
- Új „Accounts” rész a General fülön: fióklista (név, címke, állapot), hozzáadás (beillesztés / böngészőből import a talált kulcsok közül választva), átnevezés, kulcsfrissítés, törlés.
- Új „Menu bar shows” választó: `Fiók 1` / `Fiók 2` / `Mindkettő`.
- Setup varázsló: az első fiók felvétele marad, a továbbiak a Beállításokból.

### 5.7 Tesztek

Meglévő tesztek átírása `"default"` helyett fiók-ID-re; újak: migráció, két fiók független frissítése/hibája, fiókonkénti értesítési állapot, `AppSettings` régi JSON dekódolása, ikon-snapshot az „all” módra.

## 5.8 Ami ténylegesen elkészült (feature/multi-account)

Új fájlok:
- `ClaudeMeter/Models/ClaudeAccount.swift` – `ClaudeAccount` (id, name, shortLabel ≤2 karakter, organizationId/Name, `keychainAccount = id.uuidString`, `maxCount = 4`, `legacyKeychainAccount = "default"`), `MenuBarDisplayMode` (`single`/`all`), `MenuBarSelection` (pickerhez).
- `ClaudeMeter/Views/MenuBar/CombinedMenuBarIconView.swift` – `MenuBarIconEntry` + több fiók ikonja egymás mellett, előttük a címkével (a címke a fiók állapotszínét kapja).
- `ClaudeMeter/Views/Settings/AccountsSettingsSection.swift` – fióklista (címke, név, állapot, kulcsfrissítés, törlés megerősítéssel), „Add Account”, újrahasznosítható `SessionKeyEditor` (beillesztés / böngészőből import; több talált munkamenetnél választó dialógus), „Menu Bar Shows” választó (fiókok + „All accounts”).
- `ClaudeMeterTests/AccountSettingsTests.swift`.

Módosítások röviden:
- `AppSettings`: `accounts`, `menuBarDisplayMode` (`menu_bar_display_mode`), `menuBarAccountId` (`menu_bar_account_id`); segédek: `primaryAccount`, `menuBarAccounts`, `menuBarSelection`, `account(withId:)`. Régi JSON dekódolható.
- `AppModel`: `accountStates: [UUID: AccountUsageState]`, `selectedAccountId` (popover), `displayedAccount`; `usageData`/`errorMessage`/`isLoading` a megjelenített fiókra számolt értékek. `refreshUsage()` TaskGroup-pal minden fiókra, `refreshUsage(accountId:)`. Fiókkezelés: `addAccount`, `updateSessionKey`, `renameAccount`, `removeAccount`, `importableSessionKeys`, `addImportedAccount`; a wizard API (`validateAndSaveSessionKey`, `importAndSaveSessionKey`) megmaradt. `clearSessionKey()` megszűnt. Migráció: `migrateLegacyAccountIfNeeded()` a bootstrapban. Demó módban semmit nem perzisztál.
- `UsageService`: `fetchUsage(for:forceRefresh:)`, az org ID a fiókból jön; már nem függ a `SettingsRepository`-tól.
- `CacheRepository`: fiókonkénti memória/lemez cache (`usage_cache_<id>.json`), export: `~/.claudemeter/usage.json` (primary fiók, régi formátum), `~/.claudemeter/accounts/<id>.json`, `~/.claudemeter/accounts.json` (index).
- `NotificationService`: fiókonkénti állapot (`notification_states` UserDefaults kulcs, a régi `notification_state` átvéve), több fióknál a cím: „<fióknév>: Usage Warning”. Az értékelések sorba vannak állítva (párhuzamos frissítésnél se írják felül egymást).
- `SessionKeyImportService`: `importAllSessionKeys()` (minden böngésző/profil, duplikátum nélkül); `importSessionKey()` az első találatnál megáll (kevesebb Keychain-prompt).
- `MenuBarManager`: a menüsor a `settings.menuBarAccounts` alapján rajzol (1 fiók → régi ikon, több → közös ikon).
- `UsagePopoverView`: szegmentált fiókváltó („Név · 72%”), ha több fiók van; a Retry csak a megjelenített fiókot frissíti.
- `AppDelegate`: XCTest alatt nem indítja el az appot (ne nyúljon a valódi Keychainhez/beállításokhoz tesztfuttatáskor).
- Demó: új `twoAccounts` mód (`scripts/demo.sh` is).

Telepítés (Release build a helyi tanúsítvánnyal, a futó app kiléptetése, a régi zip-mentése a `~/Library/Application Support/ClaudeMeter-backups/` mappába, csere, indítás):
`scripts/install-local.sh` (`--no-launch` opcióval indítás nélkül).

Megjegyzések: az eredeti appnak sincs entitlementje, a `ClaudeMeter.entitlements` fájl nincs bekötve (`CODE_SIGN_ENTITLEMENTS` nincs beállítva); a Keychain access group fájlalapú keychainnél hatástalan, nem okoz gondot. Az eredeti telepített verzió 1.4.0, a projekt `MARKETING_VERSION`-je 1.0 (a release workflow a taggből állítja).

Build/teszt parancs (tesztekhez elég az ad-hoc aláírás):
`xcodebuild test -project ClaudeMeter.xcodeproj -scheme ClaudeMeter -configuration Debug CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=`

## 6. Kockázatok, tudnivalók

- 🔒 **Böngészős import és macOS adatvédelem (2026-12-13):** macOS 14+ védi más appok adatait (Safari container, Chrome/Brave profilmappa). Full Disk Access nélkül a mappák listázása `NSFileReadNoPermissionError` (257) hibát ad; a SweetCookieKit ezt „store not found”-ként kezeli (`try? contentsOfDirectory`, `fileExists`), ezért az app félrevezetően „No Claude browser session found”-ot írt. A FDA-t a **ClaudeMeter.app**-nak kell adni (nem a Safarinak), és az app újraindítása kell. **Csapda:** a listában maradt „ClaudeMeter” bejegyzés az eredeti app aláírásához (Team ANGUD7343N) kötött, így bekapcsolva látszik, de a forkra nem érvényes → „−” gombbal törölni, „+”-szal újra felvenni, újraindítani (vagy `tccutil reset SystemPolicyAllFiles com.eddmann.ClaudeMeter`, utána újra felvenni). A stabil aláírás miatt a FDA-engedély a későbbi buildeknél is megmarad. Javítás: `BrowserDataAccessProbe` (257 → tiltott, 260 → nincs telepítve), új hiba: `SessionKeyImportError.browserDataAccessDenied([böngészők])` „Open Full Disk Access” gombbal; az `importableSessionKeys()` is ezt adja, ha csak már felvett kulcsot talált, de más böngészők tiltva vannak.

- 🔑 **Keychain-jelszókérések (2026-12-13, ~10 db):** oka, hogy az `xcodebuild test` a valódi appot indítja tesztgazdaként (párhuzamosan 2–3 példányt), és az indulás olvasta az eredeti app `"default"` Keychain-elemét. Annak hozzáférési listáján csak az eredeti aláírás (Team ANGUD7343N) szerepel, az ad-hoc build pedig minden fordításnál új identitás, ezért a „Mindig engedélyez” sem marad meg. Javítások: (1) `AppDelegate` XCTest alatt nem indítja az appot; (2) `CachedKeychainRepository`: fiókonként egyszer olvas indításonként (korábban minden 60 mp-es frissítésnél). Ellenőrizve: semmi nem migrálódott, a `"default"` elem és az eredeti beállítások érintetlenek.
- 🔑 **Éles telepítés előtt stabil aláírás kell.** Ad-hoc aláírással minden új build újra jelszót kérne a saját (fork által létrehozott) kulcsaihoz is. Önaláírt tanúsítvánnyal a „designated requirement” a tanúsítványhoz kötődik, így az „Always Allow” megmarad a buildek között. Az első indításkor egyszer kérni fogja a régi `"default"` elemet (→ „Always Allow”), utána a migráció új, a forkhoz tartozó elemeket hoz létre, és törli a régit.

- ⛔ **Az eredeti ClaudeMeter telepítve van és fut** (`/Applications/ClaudeMeter.app`), a régi `"default"` Keychain-kulccsal és `com.eddmann.ClaudeMeter` UserDefaults-szal. A fork **ugyanezt a bundle ID-t és Keychain-szolgáltatást** (`com.claudemeter.sessionkey`) használja, ezért a fork első éles indításakor a migráció átvenné a kulcsot, és **törölné a `"default"` elemet** → az eredeti app elveszíti a kulcsát. Ugyanígy mindkettő a `~/.claudemeter/usage.json`-t írná. Döntés kell:
  - **A) A fork leváltja az eredetit:** az eredetit kilépteti/törli, a fork ugyanazzal a bundle ID-val átveszi a meglévő kulcsot (a migráció pont erre van).
  - **B) Párhuzamosan futnak:** a fork saját bundle ID-t (pl. `hu.mefisto22.ClaudeMeter`) és saját Keychain-szolgáltatásnevet kap, a fiókokat újra fel kell venni (böngészőből import), és a publikus exportot is külön mappába kell tenni.
  Ellenőrizve 2026-12-13: a tesztfuttatások eddig semmit nem módosítottak (az eredeti beállításai és kulcsa érintetlen; az ad-hoc build nem fért hozzá a kulcshoz). A `~/.claudemeter/accounts/` üres mappát a fork hozta létre, ártalmatlan.

- **Aláírás:** a projektben `DEVELOPMENT_TEAM = ANGUD7343N` (az eredeti szerzőé) és `com.eddmann.ClaudeMeter` bundle ID van. Saját gépen futtatáshoz saját Team / „Sign to Run Locally” kell, és érdemes saját bundle ID-t adni (pl. `hu.….ClaudeMeter`), hogy ne ütközzön az eredeti apppal. A `keychain-access-groups` entitlement (`$(AppIdentifierPrefix)com.claudemeter`) helyi aláírásnál gondot okozhat – a build első futtatásakor ellenőrizni.
- A `KeychainRepository` a `kSecAttrAccessGroup`-ba a `"$(AppIdentifierPrefix)com.claudemeter"` **szó szerinti** stringet teszi (Swift kódban ez nem helyettesítődik be). Működik, mert a fájlalapú macOS keychain ezt lényegében figyelmen kívül hagyja, de saját aláírásnál figyelni kell rá.
- **Release workflow** (`.github/workflows/release.yml`) Apple-tanúsítvány és notarizációs secreteket vár – a forkban ezek nincsenek, a release job nem fog futni. Helyi buildhez nem kell.
- **Rate limit:** két fiók = kétszer annyi kérés ugyanarról a gépről/IP-ről. A minimum 60 s intervallum mellett várhatóan nem gond, de a két fiók lekérését érdemes pár másodperccel eltolni.
- **iCloud mappa:** a repó iCloud Drive alatt van; a `.git` és a DerivedData iCloud-szinkronja néha gondot okoz. Ha furcsa git-hibák jönnek, érdemes a repót iCloudon kívülre (pl. `~/Developer/ClaudeMeter`) tenni.
- **Upstream követés:** `git fetch upstream && git merge upstream/main` – a változtatásokat kis, jól elkülönülő commitokban érdemes tartani, hogy az upstream frissítések beolvaszthatók maradjanak.

## 7. Döntések

1. ✅ „Mindkettő” mód a menüsoron: **egy közös ikon** (felhasználó döntése, 2026-12-13).
2. ✅ (alapértelmezés, módosítható) Popover: szegmentált fiókváltó a tetején.
3. ✅ (alapértelmezés) Legfeljebb 4 fiók (`ClaudeAccount.maxCount`).
4. ✅ (alapértelmezés) Helyi ad-hoc aláírás; nincs aláíró tanúsítvány a gépen.
5. ✅ A fork **leváltja** az eredeti appot (felhasználó, 2026-12-13): azonos bundle ID, az eredeti `"default"` kulcs migrálódik.
6. ✅ Stabil aláírás: önaláírt „ClaudeMeter Local Signing” tanúsítvány (felhasználó engedélyével, 2026-12-13). A privát kulcs csak a login keychainben van.

## 8. Megvalósítási sorrend (1–5 kész, 6–7 hátravan)

1. `ClaudeAccount`, `MenuBarDisplayMode`, `AppSettings` bővítés + régi JSON dekódolás teszt.
2. `CacheRepository`, `UsageService`, `NotificationService` fiókosítása + tesztek.
3. `AppModel`: fiókonkénti állapot, migráció, `refreshAll` + tesztek.
4. `MenuBarManager` + ikonrenderelés `single`/`all` módra + snapshot teszt.
5. Popover és Beállítások UI (fióklista, hozzáadás, import-választó, menüsor-mód).
6. Saját bundle ID / aláírás, build és kézi próba két valódi fiókkal.
7. README frissítés (többfiókos JSON export), commit, push a forkba.

## 9. Napló

- 2026-12-13: fork létrehozva (`mefisto22/ClaudeMeter`), klónozva ebbe a mappába, `upstream` remote beállítva. Kód átnézve, elemzés és architektúra-javaslat megírva.
- 2026-12-13: **döntés: saját alkalmazás a saját repóban, az eredeti repóba (eddmann/ClaudeMeter) semmi nem megy** – se PR, se push. Az `upstream` push URL-je letiltva, a `gh` alapértelmezett repója `mefisto22/ClaudeMeter` (így a `gh pr create` sem a szülő repót célozza). Az `upstream` csak fetch-re maradt (frissítések átvételéhez, ha kell).
- 2026-12-13: commit `6cbed0f` a `feature/multi-account` branchen, pusholva a forkba (origin = mefisto22/ClaudeMeter). A handoff.md-ből a személyes azonosítók (fióknevek, org ID, tanúsítvány-hash) kikerültek a push előtt. Nyitott: README frissítése (több fiók, JSON export), PR a fork `main`-jébe.
- 2026-12-13 20:45: második fiók felvéve (a FDA-bejegyzést újra kellett venni). Importnál ~2 Keychain-kérés jött: a böngészők „Safe Storage” kulcsai (Chrome, Brave) – várható, „Mindig engedélyez” után nem jön újra. A felhasználó a menüsor-választót a lenyíló ablakban kereste → oda is bekerült. Újratelepítve, 83 zöld teszt.
- 2026-12-13 20:34: a második fiók importja nem ment („nincs munkamenet”, Safari és Chrome is) → ok: hiányzó Full Disk Access a ClaudeMeternek, a hiba el volt nyelve. Javítva (érthető hibaüzenet + FDA gomb), 83 zöld teszt, újratelepítve; a kulcsolvasás jelszókérés nélkül ment.
- 2026-12-13 19:56: a fork lecserélte az eredeti appot (`scripts/install-local.sh`), a migráció sikeres, hibák nincsenek a logban. Következik: második fiók felvétele, kézi próba, README, commit/push.
- 2026-12-13: önaláírt kódaláíró tanúsítvány létrehozva és megbízhatónak jelölve (egy jelszókérés). Aláírt Release build OK. `scripts/install-local.sh` megírva; a csere még nem történt meg.
- 2026-12-13: a felhasználó ~10× adta meg a jelszavát Keychain-kérésre (ok és javítás a 6. pontban). Döntés: a fork leváltja az eredetit. 79 zöld teszt, 8 snapshot piros (régi).
- 2026-12-13: döntés: közös menüsor-ikon. Implementáció a `feature/multi-account` branchen (még nincs commit). Kiindulás az eredeti kódon: 51 zöld, 8 snapshot piros. Utána: 76 zöld, ugyanaz a 8 snapshot piros. Közös ikon PNG-ben ellenőrizve. Kiderült, hogy az eredeti app fut a gépen → bundle ID döntés kell az éles próba előtt.
