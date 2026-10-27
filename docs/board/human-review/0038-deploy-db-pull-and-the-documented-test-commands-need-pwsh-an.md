---
no_outward_effect: "deploy" is a script written and proved by a dry run on the dev box; nothing reaches the live host
---
# Deploy, db-pull and the documented test commands need pwsh and Herd, which the Ubuntu VM does not have

## What I need from you

The loop moved this card from in-progress/ to human-review/. 2 takes in a row ended with it still in in-progress/, and the last one said: `made no progress: 3 of 3 still open, exactly as this take found it`. What this card is waiting for is not another session. bin/work-card.ps1 counts those takes out of storage/logs/work-card.log, and will start it again as soon as a person has moved it back to todo/.

## Why
Dev work and the unattended loop are moving to the Ubuntu VM `ubuntu-dev` (code in
`/home/rob/dev`, PHP 8.5 CLI, Node, Docker, no `pwsh`, no Laravel Herd, sites served by PHP-FPM
behind Caddy). The plan is `C:\Dev\SecondBrain\outputs\2026-10-16 Plan to move dev work and the loop to ubuntu-dev.md`.

The app code is portable. Checked on 2026-10-27: no PSR-4, `use`, view or include name differs in
case from the file on disk; path joins in `app/Services/Simc/` and their tests use
`DIRECTORY_SEPARATOR`; no test branches on the OS; `.gitattributes` forces `eol=lf`, and
`deploy.sh` is LF and is run as `bash deploy.sh`, so its missing executable bit does not matter.
`tools/grm-sync/` (PowerShell, `wscript`, Task Scheduler, `%LOCALAPPDATA%`) is Windows by design:
HANDOVER says it runs on Rob's WoW PC, not on a dev box, and it stays as it is. What breaks or
misleads on Linux:

1. **The run commands.** `docs/HANDOVER.md` "How to pick up" says "From PowerShell" and gives
   `.\vendor\bin\pest.bat` and `.\vendor\bin\pint.bat --test`, plus Herd at
   `https://regenesis.test`; its browser-check trap is written about Herd serving `C:\Dev\Regenesis`.
   Card 0037's Plan says to run `.\vendor\bin\pest.bat` and `.\vendor\bin\pint.bat --test`, and card
   0025's Plan says "Stand in `C:\Dev\Regenesis`" and run "from the PowerShell tool". The header of
   `tools/build-webp.php` and `docs/planning/next-session.md` give the run line as
   `C:/Users/r/.config/herd/bin/php84/php.exe`. None of those exist on Linux.
2. **The deploy.** `deploy.ps1` is the only local deploy route (`README.md` "Deploy",
   `docs/ops-runbook.md`, and card 0037's task "Deploy (card 0036's route: `pwsh ./deploy.ps1`)").
   It is invoked as `pwsh ./deploy.ps1`, and the VM has no `pwsh`.
3. **The database pull.** `db-pull.ps1` (`pwsh ./db-pull.ps1`) pipes a production `mysqldump` into a
   local MySQL through `C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe`. That path and `pwsh`
   are both absent on the VM.

## Links

**Relates to**
- `0037` - its Plan and task name `pest.bat`, `pint.bat` and `pwsh ./deploy.ps1`, which criteria
  #1 and #2 replace.
- `0025` - its Plan says to stand in `C:\Dev\Regenesis` and use the PowerShell tool (criterion #1).
- `0036` - the card 0037 cites as the deploy route; read it before porting `deploy.ps1`.

## Not this card
`tools/grm-sync/`, its `.bat`, `.vbs` and Task Scheduler XML, and the Windows WoW paths listed in
`resources/views/admin/sync/index.blade.php`: they describe the WoW PC and are right. The server-side
`deploy.sh`. Cards' Comments, which are history rather than instructions.

## Acceptance
<!-- AC:BEGIN -->
- [ ] #1 WHEN a session reads `docs/HANDOVER.md` "How to pick up", or the Plan of card 0025 or 0037,
      THE TEXT SHALL give the suite as `vendor/bin/pest` (or `php artisan test`) and style as
      `vendor/bin/pint --test`, run from the project root, and SHALL name no `.bat` file, `C:\` path
      or PowerShell as a requirement. proves: `it names no windows-only run command in the handover or an open card plan`
- [ ] #2 WHEN Rob deploys from ubuntu-dev, A DEPLOY SCRIPT THAT NEEDS NO `pwsh` SHALL do what
      `deploy.ps1` does (build, commit `public/build/` if changed, push, run `deploy.sh` over ssh),
      and `README.md` "Deploy" SHALL name it. proves: manual, on ubuntu-dev run the script's dry
      run; pass is the same step list `pwsh ./deploy.ps1 -DryRun` prints, with nothing sent
- [ ] #3 WHEN a session pulls the production database on ubuntu-dev, A SCRIPT THAT NEEDS NO `pwsh`
      SHALL find `mysql` on PATH (or run it in Docker) instead of the Windows MySQL path. proves:
      manual, on ubuntu-dev run its dry run; pass is a printed `ssh ... mysqldump | mysql` pipeline
      naming no `C:\` path, with nothing run
<!-- AC:END -->

## Tasks
- [ ] Write the docs test and watch it go red on today's HANDOVER and cards 0025 and 0037
- [ ] Rewrite "How to pick up" and the browser-check trap for both machines; fix the
      `tools/build-webp.php` header
- [ ] Port `deploy.ps1` and `db-pull.ps1` to Bash beside the PowerShell originals, so the PC keeps
      working until the move is done

## Plan
#1's named test goes in a new `tests/Feature/RunDocsTest.php` (Pest). Read `deploy.ps1` whole first: it already shells out to `npm`, `git` and `ssh`, so a Bash port is
the same calls in the same order. Keep `-DryRun` in both ports; it is the proof for #2 and #3.
Rewriting the Plans of 0025 and 0037 is a card edit, which a loop build cannot land (ProgressBoard's
`Save-BuildResult` reverts card edits), so an attended session does that half of #1.

## Comments
<!-- The card's thread, appended by ProgressBoard. Append-only: entries are added, never edited or removed. An entry beginning **Decided:** is an answer, and that is what a decision card exits on. -->

**2026-10-27** RESULT: partial
TESTS: +3 new (1 green, 2 skipped: the card-Plan half of #1); suite 803 passed, 2 skipped; pint passed
TOUCHED: docs/HANDOVER.md, README.md, tools/build-webp.php, deploy-local.sh, db-pull.sh, tests/Feature/RunDocsTest.php
OUT-OF-SCOPE: none
#1: HANDOVER "How to pick up" and its browser trap are rewritten for both boxes, and the named test passes on them. I watched it fail first: the test checked that HANDOVER names vendor/bin/pest, and the old text named only .\vendor\bin\pest.bat. The Plans of 0025 and 0037 still name pest.bat, C:\Dev\Regenesis and PowerShell. A loop build cannot edit a card, so the second test (dataset 0025, 0037) went red and is now ->skip()'d. An attended session rewrites those two Plans, removes the skip, and then #1 is met.
#2: deploy-local.sh is a Bash port of deploy.ps1. It has the same 6 steps and takes --dry-run. README "Deploy" names it. It is not deploy.sh, because that name is the server-side script. Its Git Bash dry run on the PC printed the same step list as pwsh ./deploy.ps1 -DryRun. Still owed: the dry run on ubuntu-dev, which is the proof the card asks for. So #2 is not claimed.
#3: db-pull.sh uses `mysql` from PATH, or --mysql 'docker exec -i -e MYSQL_PWD <c> mysql'. Its --dry-run prints the ssh ... mysqldump | mysql pipeline, with no C:\ path and nothing run (checked in Git Bash). Still owed: the same dry run on ubuntu-dev. The real pull has not been run anywhere.
Not changed: docs/planning/next-session.md still gives the Herd php84 path. The card's Why names it, but no task or criterion does.

**2026-10-27** RESULT: blocked
TESTS: +0 new; suite 803 passed, 2 skipped; pint passed
TOUCHED: none
OUT-OF-SCOPE: none
This take found the build from 730aa85 complete. Nothing that remains can be done by a loop session on the PC:
#1: the Plans of 0025 (in-progress) and 0037 (human-review) still name C:\Dev\Regenesis, PowerShell and pest.bat/pint.bat. Only an attended session can edit a card. Then remove the ->skip() in tests/Feature/RunDocsTest.php and run the suite.
#2 and #3: the proof is a dry run of deploy-local.sh --dry-run and db-pull.sh --dry-run ON ubuntu-dev. This session runs on Windows and cannot push, so the branch cannot reach the VM. Rob (or an attended session on ubuntu-dev after the merge) runs both dry runs and compares the step list with pwsh ./deploy.ps1 -DryRun.
Add not_for_the_loop: to this card, or the loop will pick it up again with nothing to build.

**2026-10-27** The loop moved this card from in-progress/ to human-review/. 2 takes in a row ended with it still in in-progress/, and the last one said: `made no progress: 3 of 3 still open, exactly as this take found it`. What this card is waiting for is not another session. bin/work-card.ps1 counts those takes out of storage/logs/work-card.log, and will start it again as soon as a person has moved it back to todo/.

### 2026-10-27 manager (m20261027174442-160a)

**outcome: rob**

The build is done, and what is left is two card edits by a person plus two dry runs on ubuntu-dev, which a loop session on Windows cannot do.

**what the session said**

The builder has done all it can. I checked three things in the repo:

- `deploy-local.sh` and `db-pull.sh` are there.
- The second test in `tests/Feature/RunDocsTest.php` still has its `->skip()`. That is the test that checks the card Plans.
- The Plans of cards 0025 and 0037 still name `pest.bat`, `pint.bat`, `C:\Dev\Regenesis` or PowerShell.

No box on this card is ticked, so there is nothing to untick. The work that is left cannot be done by a loop session on the PC:

1. **#1:** An attended session (one where a person is present) must rewrite the Plans of cards 0025 and 0037. The loop cannot edit a card. Then remove the `->skip()` and run `vendor/bin/pest`.
2. **#2:** On ubuntu-dev, run `bash deploy-local.sh --dry-run`. Compare its step list with what `pwsh ./deploy.ps1 -DryRun` prints.
3. **#3:** On ubuntu-dev, run `bash db-pull.sh --dry-run`. Make sure it prints an `ssh ... mysqldump | mysql` pipeline with no `C:\` path.

The branch must get to the VM before steps 2 and 3 can run. Add `not_for_the_loop:` to the card, or the loop will take it again with nothing to build.

WHY: The build is done, and what is left is two card edits by a person plus two dry runs on ubuntu-dev, which a loop session on Windows cannot do.

OUTCOME: rob

