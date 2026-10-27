#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  Regenesis - Pull production database into local dev (MySQL)
#  Bash port of db-pull.ps1: needs no pwsh, and finds `mysql` on PATH
#  instead of the Windows MySQL install path.
#
#  Runs mysqldump on prod over SSH and pipes the output directly into the
#  local MySQL database. No temp files, no format conversion.
#
#  Usage:
#    bash db-pull.sh              # pull and import
#    bash db-pull.sh --dry-run    # print the pipeline, run nothing
#    bash db-pull.sh --mysql 'docker exec -i -e MYSQL_PWD mysql mysql'   # client in Docker
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SSH_HOST='141.136.33.219'
SSH_USER='u408983312'
SSH_PORT=65002
APP_DIR='/home/u408983312/domains/regenesis.enhanceify.co.uk/laravel'

# Local MySQL connection (matches local .env)
LOCAL_DB='regenesis'
LOCAL_USER='root'
LOCAL_PASS='root'

# The local client command. Word-split on purpose so a Docker wrapper fits.
MYSQL_CLIENT='mysql'

# Tables excluded from the dump (ephemeral / session / queue state).
EXCLUDE_TABLES=(cache cache_locks jobs failed_jobs job_batches sessions migrations password_reset_tokens)

DRY_RUN=0

while [ $# -gt 0 ]; do
    case "$1" in
        --ssh-host) SSH_HOST="$2"; shift 2 ;;
        --ssh-user) SSH_USER="$2"; shift 2 ;;
        --ssh-port) SSH_PORT="$2"; shift 2 ;;
        --app-dir) APP_DIR="$2"; shift 2 ;;
        --local-db) LOCAL_DB="$2"; shift 2 ;;
        --local-user) LOCAL_USER="$2"; shift 2 ;;
        --local-pass) LOCAL_PASS="$2"; shift 2 ;;
        --mysql) MYSQL_CLIENT="$2"; shift 2 ;;
        --dry-run) DRY_RUN=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

step() { printf '\n%s %s\n' "$1" "$2"; }
die() { echo "ERROR: $*" >&2; exit 1; }

echo
echo "=================================================="
echo " Regenesis - DB pull (prod MySQL -> local MySQL)"
echo "=================================================="
echo
echo "  Source : ${SSH_USER}@${SSH_HOST}:${SSH_PORT}"
echo "  Target : ${LOCAL_USER}@localhost/${LOCAL_DB}"
echo "  Client : $MYSQL_CLIENT"
echo "  DryRun : $([ "$DRY_RUN" = 1 ] && echo yes || echo no)"
echo

read -r -a client_cmd <<< "$MYSQL_CLIENT"
if ! command -v "${client_cmd[0]}" >/dev/null 2>&1; then
    [ "$DRY_RUN" = 1 ] || die "'${client_cmd[0]}' is not on PATH. Install the MySQL client, or pass --mysql 'docker exec -i -e MYSQL_PWD <container> mysql'."
    echo "WARNING: '${client_cmd[0]}' is not on PATH; a real run would stop here."
fi

ssh_target="${SSH_USER}@${SSH_HOST}"

dump_cmd() { # $1 host, $2 port, $3 user, $4 pass, $5 db
    local flags='' t
    for t in "${EXCLUDE_TABLES[@]}"; do flags+=" --ignore-table=$5.$t"; done
    # --single-transaction : consistent snapshot, no table locks on InnoDB
    # --no-create-info     : schema comes from migrate:fresh; skip CREATE TABLE
    # --no-tablespaces     : avoids needing PROCESS privilege on some hosts
    echo "mysqldump --host=$1 --port=$2 --user='$3' --password='$4' --single-transaction --no-create-info --no-tablespaces$flags $5"
}

# ── 1. Read prod DB credentials ───────────────────────────────────────
step "[1/3]" "Reading prod DB credentials via SSH..."

if [ "$DRY_RUN" = 1 ]; then
    echo "       (dry run - would read $APP_DIR/.env)"
    echo "       (dry run - would migrate:fresh then pipe mysqldump -> local mysql:)"
    echo "       ssh -p $SSH_PORT $ssh_target \"$(dump_cmd '<DB_HOST>' '<DB_PORT>' '<DB_USERNAME>' '***' '<DB_DATABASE>')\" | MYSQL_PWD=*** $MYSQL_CLIENT -u $LOCAL_USER $LOCAL_DB"
    echo
    echo "OK Dry run complete. No changes made."
    exit 0
fi

env_lines=$(ssh -p "$SSH_PORT" "$ssh_target" "grep -E '^DB_' '$APP_DIR/.env'") \
    || die "SSH failed or could not read $APP_DIR/.env."

env_value() { printf '%s\n' "$env_lines" | sed -n "s/^$1=//p" | head -n1 | sed 's/[[:space:]]*$//'; }

db_host=$(env_value DB_HOST); db_host=${db_host:-127.0.0.1}
db_port=$(env_value DB_PORT); db_port=${db_port:-3306}
db_name=$(env_value DB_DATABASE)
db_user=$(env_value DB_USERNAME)
db_pass=$(env_value DB_PASSWORD)

[ -n "$db_name" ] && [ -n "$db_user" ] || die "Could not parse DB_DATABASE / DB_USERNAME from prod .env."

echo "       Database : $db_name on ${db_host}:${db_port}"

# ── 2. Wipe and recreate local schema ─────────────────────────────────
step "[2/3]" "Recreating local schema (migrate:fresh)..."
php artisan migrate:fresh --force || die "migrate:fresh failed."

# ── 3. Pipe prod dump straight into local MySQL ───────────────────────
step "[3/3]" "Streaming prod dump into local MySQL..."
echo "       Piping dump -> ${LOCAL_USER}@localhost/${LOCAL_DB}..."

# MYSQL_PWD keeps the local password off the command line; the server side
# has no login-path, so mysqldump takes its password on the command line.
ssh -p "$SSH_PORT" "$ssh_target" "$(dump_cmd "$db_host" "$db_port" "$db_user" "$db_pass" "$db_name")" \
    | MYSQL_PWD="$LOCAL_PASS" "${client_cmd[@]}" -u "$LOCAL_USER" "$LOCAL_DB" \
    || die "mysql import failed."

echo
echo "=================================================="
echo " OK Local DB is now a copy of production."
echo "=================================================="
echo
