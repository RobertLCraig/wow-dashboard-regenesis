# Regenesis

Officer dashboard for the Regenesis (Silvermoon-EU) WoW guild. Pulls in-game
roster history from the [Guild_Roster_Manager](https://www.curseforge.com/wow/addons/guild-roster-manager)
addon and event/attendance data from [Raid-Helper](https://raid-helper.dev/),
and renders both as officer-friendly widgets, with an event creator that
posts to Raid-Helper, generates per-event `.ics` files, and serves a
`webcal://` subscription feed for Google Calendar.

## How the pieces fit

```
[WoW PC]                                   [Hostinger]                     [Discord / Raid-Helper]
 GRM SavedVariables.lua                    Laravel app                      Discord OAuth
   |  Task Scheduler (30 min)              |                                 |
   v                                       v                                 |
 grm-sync.ps1 -- extract.php ----> POST /api/ingest/grm (bearer)             |
                                           +-> IngestSnapshotJob             |
                                           |     +- snapshot row             |
                                           |     +- upsert members           |
                                           |     +- diff -> member_events    |
                                           <---- webhook event.* ------------+
 Officer browser --> Discord OAuth --> Dashboard                             |
                                           +-> /events/new --> RH API -------+
                                           +-> /events/{id}.ics
                                           +-> /calendar/{token}.ics (webcal)
```

Plan file: [`~/.claude/plans/luminous-moseying-bear.md`](C:/Users/r/.claude/plans/luminous-moseying-bear.md).

## Stack

- Laravel 12 / PHP 8.2+ (running PHP 8.4 locally via Herd)
- Pest 4 for tests (762 covering parser, ingest pipeline, Discord auth, webhook, iCal)
- Blade + Alpine.js + Chart.js (no SPA), Tailwind via CDN
- MySQL on Hostinger; SQLite for local dev
- Vite for asset build. Hostinger has no node, so `public/build/` is git-tracked
  and ships via `git pull` (mirrors [enhanceify-V2](../enhanceify-V2))

## What's built

| Surface | Status |
|---------|--------|
| Discord OAuth (officer/big6/GM gated) | done |
| Roster Health stats | done |
| Upcoming Events + Attendance | done |
| Action Queue (Promote/Demote/Kick) | done |
| Anniversaries this week | done |
| Recently Inactive (>30d) | done |
| Alt Group Viewer (search + expand) | done |
| Recent Log Timeline | done |
| Ban List | done |
| Rank Distribution donut | done |
| Churn line chart (12 weeks) | done |
| Event creator -> Raid-Helper API | done |
| Per-event signed .ics download | done |
| webcal:// subscription feed | done |
| Raid-Helper webhook receiver | done |
| Daily attendance snapshot command | done |
| GRM SavedVariables -> JSON sync (PowerShell) | done |
| wowaudit ilvl/vault/M+ data | done (Silver+ tier required) |
| Great Vault Progress widget | done |
| Mythic+ This Week widget | done |
| Battle.net (Blizzard) ilvl source | done |
| Multi-source ilvl resolver (Blizzard > Wowaudit > RIO) | done |
| BiS comparison vs SimulationCraft profiles | done |
| Multi-source BiS gear resolver (Blizzard > RIO > WCL) | done |
| Hero-talent-aware BiS matching | done |
| Roster BiS issues column + filter | done |
| Wowhead-linked items in BiS section | done |
| Social events hub (calendar + holidays + Discord feed) | done |
| Per-user social ICS feed + public world-events feed | done |
| Calendar grid view on Social page | done |
| Roster table page | v2 |
| Per-tier permission Gates | v2 (flat in v1, gates in place) |

## First-time setup

### 1. Local dev
```sh
composer install
cp .env.example .env
php artisan key:generate
php artisan migrate
npm install && npm run build
php artisan serve --port=8000
```

You should be able to visit `http://localhost:8000` and see the landing
page. The dashboard requires Discord OAuth (next step).

### 2. Discord application

Create one at <https://discord.com/developers/applications>.

- **Name**: Regenesis Dashboard (or whatever)
- **OAuth2 -> Redirects**: add `https://regenesis.test/auth/discord/callback`
  for local Herd, plus `https://regenesis.enhanceify.co.uk/auth/discord/callback`
  for production.
- Copy `CLIENT ID` -> `.env DISCORD_CLIENT_ID`
- Generate a `CLIENT SECRET` -> `.env DISCORD_CLIENT_SECRET`

The `DISCORD_GUILD_ID` and three role IDs (`DISCORD_ROLE_GM/BIG6/OFFICER`)
default to the Regenesis Discord values; only override if you're on a test
server.

### 3. Raid-Helper

In your Discord server (with Raid-Helper installed):

```
/apikey                                                                              <- gives the SERVER api key
/webhooks set type:event.create url:https://regenesis.enhanceify.co.uk/api/webhook/raidhelper
/webhooks set type:event.update url:https://regenesis.enhanceify.co.uk/api/webhook/raidhelper
/webhooks set type:event.delete url:https://regenesis.enhanceify.co.uk/api/webhook/raidhelper
/webhooks show                                                                       <- gives the webhook key
/webhooks refresh-key                                                                <- rotate if it leaks
```

`/webhooks set` takes one type per call, so run it three times to subscribe
to all the event lifecycle pushes. `/webhooks show` confirms each line and
prints the shared key Raid-Helper sends in the Authorization header.

Drop both into `.env`:
```
RAID_HELPER_API_KEY=<from /apikey>
RAID_HELPER_WEBHOOK_KEY=<from /webhooks show>
RAID_HELPER_DEFAULT_CHANNEL_ID=<right-click your raid-events channel -> Copy ID>
```

### 4. wowaudit (optional, requires a paid tier)

If you have a wowaudit Patreon (Silver+), grab your team API key from
<https://wowaudit.com> -> Settings -> API and drop it in `.env`:
```
WOWAUDIT_API_KEY=<from wowaudit Settings -> API>
```
The hourly `wowaudit:pull` cron job populates the Great Vault progress
and Mythic+ widgets on the dashboard. Runs as a no-op (logs "skipping")
when the key is empty, so cron stays armed without errors. Manually:
```sh
php artisan wowaudit:pull
```

### 5. Battle.net (optional, but recommended for current ilvls)

The roster's ilvl column prefers Blizzard data when available because
Blizzard refreshes within minutes of a character logging out, ahead of
Raider.IO's scrape cadence. Register a client at
<https://develop.battle.net/access/clients> (free; the redirect URI is
never used, just enter a valid HTTPS URL). Drop the credentials in
`.env`:
```
BLIZZARD_CLIENT_ID=<from develop.battle.net>
BLIZZARD_CLIENT_SECRET=<from develop.battle.net>
BLIZZARD_REGION=eu
```
Two batched Blizzard pulls run every 30 minutes (offset 15 min apart so
they don't fan out concurrently): `blizzard:pull --limit=100` for
profile summaries (active spec, equipped ilvl) and
`blizzard:pull-equipment --limit=100` for per-piece gear (item ids,
enchants, gems). Each run picks the 100 stalest members
(NULL last-sync first, then oldest captured_at) so a full roster
sweep takes ~4 hours and no single tick blows past Hostinger's 30s
PHP wall clock. The roster reads Blizzard -> Wowaudit -> Raider.IO in
priority order per member. Runs as a no-op when credentials are empty,
so cron stays armed without errors. Manually:
```sh
php artisan blizzard:pull              # profile summary, full roster
php artisan blizzard:pull --limit=100  # batched: stalest 100 only
php artisan blizzard:pull-equipment    # per-piece gear, full roster
```

The same `--limit=N` + oldest-first ordering is also available on
`raiderio:pull` for parity, in case a future rate-limit squeeze makes
batched RIO pulls preferable to the current 3-hourly full sweep.

### 5a. SimulationCraft BiS profiles (optional)

Pulls canonical BiS gear / enchants / gems / consumables per class+spec
from <https://github.com/simulationcraft/simc> and stores them in the
`bis_profiles` table. Powers the per-slot comparison panel on each
character page (and the BiS-issues column on the roster). SimC ships
profiles for DPS and tank specs only; healing specs are seeded from
a small curated JSON file at `database/data/healer-bis-profiles.json`,
applied by `php artisan bis:seed-healers` (run once after setup, then
again whenever the data file changes). The healer rows are stub
shells - consumables filled in, gear empty - so the widget renders
for healers and lists their currently-equipped items, even though
per-slot BiS recommendations need filling in by hand from a current-
tier source like Wowhead / Method / QuestionablyEpic.

The character-page widget resolves the player's currently-equipped gear
through a fallback chain so it works for the whole roster, not just
RIO-indexed mythic raiders: Blizzard `/character/equipment` first
(authoritative + ~100% coverage), then Raider.IO, then the most-recent
WCL parse. Spec is resolved on the same chain (Blizzard
`active_spec.name` -> RIO `active_spec_name` -> WCL `actor_spec`). The
header on the BiS section names whichever source actually fired.

Set a writable path for the cached `.simc` files:
```
SIMC_PROFILES_PATH=/var/www/regenesis/storage/app/simc/profiles
```
The weekly `simc:pull --fetch` schedule (Tuesdays 04:00 UK) downloads
fresh files from the configured branch+dir (Midnight Season 1 by
default) and parses them. For dev work without going to GitHub, point
`SIMC_PROFILES_PATH` at a local clone of the simc repo and run
`php artisan simc:pull` (no `--fetch`). Runs as a no-op when the path
is empty, so cron stays armed without errors.

### 5b. Discord bot (optional, for the Social page announcements feed)

The Social page polls a configured Discord channel for announcements
(transmog contests, drunken raid nights, etc.). This needs a bot token,
not the OAuth login flow:

1. Create an application at <https://discord.com/developers/applications>,
   add a Bot, copy its token.
2. Give the bot `Read Messages` + `Read Message History`. Invite to
   the server via the OAuth2 URL generator with `bot` scope.
3. Right-click the announcements channel in Discord (with Developer
   Mode on) -> Copy Channel ID.

Drop both into `.env`:
```
DISCORD_BOT_TOKEN=<from developers.discord.com>
DISCORD_ANNOUNCEMENTS_CHANNEL_ID=<channel id>
```
The hourly `discord:fetch-announcements` cron job populates the
`discord_announcements` table; the Social page renders the most recent
10 in the last 30 days. No-ops when either env is empty.

### 6. GRM ingest token + sync tool on the WoW PC

Generate a 32-byte hex token:
```sh
php -r "echo bin2hex(random_bytes(32));"
```
Set it as `GRM_INGEST_TOKEN` in the Laravel `.env`.

Then on the Windows PC where you play WoW:
```cmd
cd C:\Dev\Regenesis\tools\grm-sync
setup-grm-sync.bat
```

The installer prompts for the ingest URL and the same bearer token; it
registers the `RegenesisGrmSync` scheduled task that fires every 30 minutes
and at logon. To trigger a one-off sync:
```powershell
pwsh tools\grm-sync\grm-sync.ps1 -Verbose
# or
schtasks /Run /TN RegenesisGrmSync
```

### 7. First deploy
```sh
bash deploy-local.sh                 # build, push, run server-side deploy.sh
bash deploy-local.sh --dry-run       # preview only

# laptop only (needs pwsh): the same steps
pwsh ./deploy.ps1
pwsh ./deploy.ps1 -DryRun
```

Both routes are described under [Deploy](#deploy).

The server-side `deploy.sh` runs migrations, restarts the queue worker,
and pings `/up`.

### 8. Production cron (Hostinger)
Add via hPanel cron jobs:
```cron
* * * * * /opt/alt/php84/usr/bin/php /home/u408983312/domains/regenesis.enhanceify.co.uk/laravel/artisan schedule:run >> /dev/null 2>&1
```
This drives the queue worker (jobs from `/api/ingest/grm`) and the daily
`raidhelper:sync-attendance` command.

### 9. Google Calendar (officer push)
Optional: pushes raid events to a shared "Regenesis Officers" Google
Calendar so officers see the schedule alongside their personal calendars
(more reliable than ICS polling cadence). One-way only, dashboard is
the source of truth.

1. **Cloud project + API**: at https://console.cloud.google.com create
   or reuse a project. Under "APIs & Services" > "Library" enable
   **Google Calendar API**.
2. **OAuth consent screen**: under "APIs & Services" > "OAuth consent
   screen". User type: External (or Internal if a Workspace org owns
   the project). Scopes: `https://www.googleapis.com/auth/calendar` and
   `userinfo.email`. Add the connecting officer as a test user until
   the app is verified or marked Production.
3. **OAuth client credentials**: "APIs & Services" > "Credentials" >
   "Create Credentials" > "OAuth client ID". Application type: **Web
   application**. Authorised redirect URIs:
   ```
   https://regenesis.enhanceify.co.uk/auth/google-calendar/callback
   http://regenesis.test/auth/google-calendar/callback   (Herd local)
   ```
   Copy the client id + secret into `.env`:
   ```
   GOOGLE_CALENDAR_CLIENT_ID=...
   GOOGLE_CALENDAR_CLIENT_SECRET=...
   ```
4. **Connect**: an officer logs in, visits `/admin/google-calendar`,
   clicks Connect. The dashboard creates the dedicated calendar on
   their Google account and queues a backfill of the next 90 days.
5. **Share with the rest of the officers**: in Google Calendar UI,
   open the new "Regenesis Officers" calendar, "Settings and sharing"
   > "Share with specific people or groups", add each officer's
   Google address with "See all event details".

The daily reconcile cron (05:30 UK) repairs any drift between
raid_events and the calendar; per-event jobs handle real-time push on
create/edit/delete. Status is on `/admin/sync` and `/admin/google-calendar`.

## Useful commands

```sh
php artisan test                                # 762 Pest tests, about a minute, sqlite in memory
vendor/bin/pint --test                          # style check, exits 1 if anything is dirty
vendor/bin/pint                                 # ...and the same run, fixing in place
php artisan raidhelper:sync-attendance          # one-shot attendance pull
php artisan wowaudit:pull                       # one-shot wowaudit snapshot
php artisan tinker
  > App\Models\Member::active()->count()
  > App\Models\Snapshot::latest()->first()
  > App\Models\MemberEvent::ofType('joined')->where('occurred_at', '>=', now()->subDays(7))->count()
```

`pint.json` exists for one reason: it moves Pint's result cache to `.pint.cache`
in this directory (gitignored). Pint's own default puts that cache in the OS temp
directory under a name derived from the path you typed, so the answer depended on
the spelling of the argument and survived branch switches and whole checkouts. It
reported `passed` on a dirty tree for exactly that reason, and card `0014` shipped
a file still dirty on the strength of it. Keep the file. If a result ever looks
wrong, delete `.pint.cache` and run again.

## Repo layout

```
app/
  Http/
    Controllers/{Auth,Calendar,Dashboard,Events,Ingest,Webhook}/
    Middleware/{IngestBearerToken,RequireTier,RaidHelperWebhookAuth}.php
  Jobs/IngestSnapshotJob.php
  Models/                                       # 11 Eloquent models
  Services/
    Calendar/IcsBuilder.php
    Discord/RoleVerifier.php
    Grm/{LuaTableParser,GrmNormalizer,GrmSnapshotDiffer,GrmTimeUtil}.php
    RaidHelper/{RaidHelperClient,EventUpserter}.php
config/{discord,grm,raidhelper}.php
database/migrations/                            # 12 migrations
resources/views/
  dashboard/widgets/                            # 11 widget partials
  events/{index,create,show}.blade.php
  layouts/dashboard.blade.php
  {landing,auth/...}.blade.php
routes/{web,api,console}.php
tools/grm-sync/                                 # PowerShell sync + Task Scheduler XML
```

## Deploy

```sh
bash deploy-local.sh             # build, push, run server-side deploy.sh
bash deploy-local.sh --dry-run   # show what would happen

# pull the production database into local MySQL (mysql client on PATH)
bash db-pull.sh --dry-run        # print the ssh ... mysqldump | mysql pipeline

# the same three on the Windows laptop
pwsh ./deploy.ps1                # laptop only (needs pwsh)
pwsh ./deploy.ps1 -DryRun        # laptop only (needs pwsh)
pwsh ./db-pull.ps1 -DryRun       # laptop only (needs pwsh and the Windows MySQL client)
```

`deploy-local.sh` and `db-pull.sh` are ports of the `.ps1` scripts; change
both together until the PC is retired. `db-pull.sh --mysql '<cmd>'` runs a
client in Docker instead, e.g. `docker exec -i -e MYSQL_PWD <container> mysql`.

Mirrors [`enhanceify-V2/deploy.ps1`](../enhanceify-V2/deploy.ps1): same SSH
host, same `git pull` + `composer install --no-dev` + `artisan migrate
--force` + `optimize` + `queue:restart` flow on the server side.
