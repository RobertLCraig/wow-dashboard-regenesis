#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  Regenesis — Local Bash deploy trigger (port of deploy.ps1, needs no pwsh)
#
#  Same steps as deploy.ps1: run the suite, build frontend assets locally
#  (Hostinger has no node), commit the rebuilt public/build/ if it changed,
#  push to origin, then SSH to the Hostinger box to run deploy.sh.
#  Keep the two scripts in step until the PC is retired.
#
#  Usage:
#    bash deploy-local.sh                        # build, commit-if-dirty, push, deploy
#    bash deploy-local.sh --ssh-host 10.0.0.1    # override host
#    bash deploy-local.sh --ssh-user other --ssh-port 22
#    bash deploy-local.sh --skip-build           # skip npm run build
#    bash deploy-local.sh --skip-test            # skip local test run
#    bash deploy-local.sh --dry-run              # show what would run, do nothing
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SSH_HOST='141.136.33.219'
SSH_USER='u408983312'
SSH_PORT=65002
APP_DIR='/home/u408983312/domains/regenesis.enhanceify.co.uk/laravel'
BRANCH='main'
BUILD_COMMIT_MESSAGE="build: rebuild assets for deploy $(date '+%Y-%m-%d %H:%M')"
SKIP_BUILD=0
SKIP_TEST=0
DRY_RUN=0

while [ $# -gt 0 ]; do
    case "$1" in
        --ssh-host) SSH_HOST="$2"; shift 2 ;;
        --ssh-user) SSH_USER="$2"; shift 2 ;;
        --ssh-port) SSH_PORT="$2"; shift 2 ;;
        --app-dir) APP_DIR="$2"; shift 2 ;;
        --branch) BRANCH="$2"; shift 2 ;;
        --build-commit-message) BUILD_COMMIT_MESSAGE="$2"; shift 2 ;;
        --skip-build) SKIP_BUILD=1; shift ;;
        --skip-test) SKIP_TEST=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

step() { printf '\n%s %s\n' "$1" "$2"; }
die() { echo "ERROR: $*" >&2; exit 1; }
confirm() {
    local answer
    read -r -p "$1 [y/N] " answer
    [[ "$answer" =~ ^[yY] ]]
}
yesno() { if [ "$1" = 1 ]; then echo "$2"; else echo "$3"; fi; }

echo
echo "=================================================="
echo " regenesis.enhanceify.co.uk - Deploy pipeline"
echo "=================================================="
echo
echo "  Target : ${SSH_USER}@${SSH_HOST}:${SSH_PORT}"
echo "  AppDir : $APP_DIR"
echo "  Branch : $BRANCH"
echo "  Build  : $(yesno "$SKIP_BUILD" SKIPPED yes)"
echo "  Tests  : $(yesno "$SKIP_TEST" SKIPPED yes)"
echo "  DryRun : $(yesno "$DRY_RUN" yes no)"
echo

current_branch=$(git rev-parse --abbrev-ref HEAD)
if [ "$current_branch" != "$BRANCH" ]; then
    echo "WARNING: On branch '$current_branch' but deploying '$BRANCH'."
    if [ "$DRY_RUN" = 0 ]; then
        confirm "Continue?" || die "Aborted."
    fi
fi

# ── 1. Run the test suite locally ────────────────────────────────────
if [ "$SKIP_TEST" = 0 ]; then
    step "[1/6]" "Running local test suite..."
    if [ "$DRY_RUN" = 1 ]; then
        echo "       (dry run - would run: php artisan test)"
    else
        php artisan test || die "Tests failed. Fix before deploying (or --skip-test if you know what you're doing)."
    fi
else
    step "[1/6]" "Skipping test suite (--skip-test)"
fi

# ── 2/3. Build frontend assets ───────────────────────────────────────
if [ "$SKIP_BUILD" = 0 ]; then
    step "[2/6]" "Installing/updating node modules..."
    if [ ! -d node_modules ]; then
        if [ -f package-lock.json ]; then
            echo "       node_modules missing, running npm ci..."
            [ "$DRY_RUN" = 1 ] || npm ci || die "npm ci failed."
        else
            echo "       node_modules and package-lock.json missing, running npm install..."
            [ "$DRY_RUN" = 1 ] || npm install || die "npm install failed."
        fi
    elif [ -f package-lock.json ]; then
        if [ package-lock.json -nt node_modules ]; then
            echo "       package-lock.json newer than node_modules, running npm ci..."
            [ "$DRY_RUN" = 1 ] || npm ci || die "npm ci failed."
        else
            echo "       node_modules up to date."
        fi
    else
        echo "       node_modules present but no package-lock.json - skipping reinstall."
    fi

    step "[3/6]" "Building assets with Vite..."
    if [ "$DRY_RUN" = 1 ]; then
        echo "       (dry run - would run: npm run build)"
    else
        npm run build || die "Vite build failed."
    fi
else
    step "[2/6]" "Skipping npm install (--skip-build)"
    step "[3/6]" "Skipping asset build (--skip-build)"
fi

# ── 4. Commit any build changes ──────────────────────────────────────
step "[4/6]" "Checking for build changes..."
build_status=$(git status --porcelain public/build 2>/dev/null || true)
if [ -n "$build_status" ]; then
    echo "       Rebuilt assets differ from last commit:"
    echo "$build_status"
    if [ "$DRY_RUN" = 0 ]; then
        git add public/build
        git commit -m "$BUILD_COMMIT_MESSAGE" >/dev/null
        echo "       OK Committed as: $BUILD_COMMIT_MESSAGE"
    else
        echo "       (dry run - would commit public/build)"
    fi
else
    echo "       No build changes - nothing to commit."
fi

other_status=$(git status --porcelain 2>/dev/null || true)
if [ -n "$other_status" ]; then
    echo "WARNING: Uncommitted changes remain (outside public/build):"
    echo "$other_status"
    if [ "$DRY_RUN" = 0 ]; then
        confirm "Continue deploying HEAD anyway (these changes will NOT ship)?" || die "Aborted - commit your work and rerun."
    fi
fi

# ── 5. Push to origin ────────────────────────────────────────────────
step "[5/6]" "Pushing to origin/$BRANCH..."
git config --get remote.origin.url >/dev/null 2>&1 \
    || die "No git remote 'origin' is configured. Run 'git remote add origin <url>' before deploying."
if ! git rev-parse --verify --quiet "origin/$BRANCH" >/dev/null 2>&1; then
    echo "       origin/$BRANCH does not exist yet, pushing for the first time..."
    if [ "$DRY_RUN" = 1 ]; then
        echo "       (dry run - would run: git push -u origin $BRANCH)"
    else
        git push -u origin "$BRANCH" || die "git push failed."
    fi
else
    unpushed=$(git log "origin/$BRANCH..HEAD" --oneline)
    if [ -n "$unpushed" ]; then
        echo "       Unpushed commits:"
        echo "$unpushed"
        if [ "$DRY_RUN" = 1 ]; then
            echo "       (dry run - would run: git push origin $BRANCH)"
        else
            git push origin "$BRANCH" || die "git push failed."
        fi
    else
        echo "       Already in sync with origin/$BRANCH."
    fi
fi

# ── 6. Trigger the server-side deploy ────────────────────────────────
step "[6/6]" "Running deploy.sh on ${SSH_USER}@${SSH_HOST}:${SSH_PORT}..."
remote_cmd="APP_DIR='$APP_DIR' BRANCH='$BRANCH' bash '$APP_DIR/deploy.sh'"
ssh_target="${SSH_USER}@${SSH_HOST}"

if [ "$DRY_RUN" = 1 ]; then
    echo "       (dry run - would run: ssh -p $SSH_PORT $ssh_target \"$remote_cmd\")"
    echo
    echo "OK Dry run complete. No changes made."
    exit 0
fi

set +e
ssh -p "$SSH_PORT" "$ssh_target" "$remote_cmd"
code=$?
set -e

echo
echo "=================================================="
if [ "$code" = 0 ]; then
    echo " OK Deploy finished cleanly."
else
    echo " FAIL Deploy exited with code $code"
    echo "=================================================="
    exit "$code"
fi
echo "=================================================="
echo
