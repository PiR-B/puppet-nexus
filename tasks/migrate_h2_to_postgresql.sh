#!/bin/bash
# Migrate a stopped Nexus from H2 to PostgreSQL (see migrate_h2_to_postgresql.json and the README).
set -u

fail() {
  printf '{"_error": {"kind": "nexus/migrate-h2-to-postgresql", "msg": "%s"}}\n' "$(printf '%s' "$1" | sed 's/"/\\"/g')"
  exit 1
}

schema="${PT_schema:-public}"
work_dir="${PT_work_dir:-/opt/sonatype/sonatype-work/nexus3}"
run_as="${PT_user:-nexus}"
service="${PT_service-nexus}"
max_memory="${PT_max_memory:-4g}"
migrator="${PT_migrator:?}"
java="${PT_java:?}"
jdbc_url="${PT_jdbc_url:?}"
username="${PT_username:?}"
password="${PT_password:?}"

[ -f "$migrator" ] || fail "no migrator at $migrator"
[ -x "$java" ] || fail "no java at $java"
[ -f "$work_dir/db/nexus.mv.db" ] || fail "no H2 database at $work_dir/db/nexus.mv.db"
if [ -n "$service" ] && systemctl is-active --quiet "$service"; then
  fail "$service is running: stop Nexus first (and keep configuration management from starting it again)"
fi
major=$("$java" -version 2>&1 | sed -nE '1s/.*version "([0-9]+).*/\1/p')
[ -n "$major" ] && [ "$major" -ge 25 ] || fail "$java is Java ${major:-unknown}: the migrator needs 25 or newer"
runuser -u "$run_as" -- test -r "$migrator" || fail "$run_as cannot read $migrator"

# The URL's query values: percent-encode everything but unreserved characters.
encode() {
  local s="$1" out="" c i
  for ((i = 0; i < ${#s}; i++)); do
    c="${s:i:1}"
    case "$c" in
      [A-Za-z0-9.~_-]) out+="$c" ;;
      *) out+=$(printf '%%%02X' "'$c") ;;
    esac
  done
  printf '%s' "$out"
}
url="${jdbc_url}?user=$(encode "$username")&currentSchema=$(encode "$schema")"

# The password reaches the JDBC driver through a password file (PGPASSFILE), never the command line, which
# every local user can read while the migrator runs. The file is the run's own, readable by the migrator's
# user only, and removed when the task ends.
case "$password" in *$'\n'*) fail "the password holds a newline, which a password file cannot carry" ;; esac
pgpass_field() { printf '%s' "$1" | sed 's/[\\:]/\\&/g'; }
pgpass=$(mktemp) || fail "cannot create a password file"
trap 'rm -f "$pgpass"' EXIT
if ! printf '*:*:*:%s:%s\n' "$(pgpass_field "$username")" "$(pgpass_field "$password")" > "$pgpass" ||
  ! chown "$run_as" "$pgpass"; then
  fail "cannot write the password file for $run_as"
fi

log="$work_dir/log/db-migrator-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$work_dir/log"
touch "$log" && chown "$run_as" "$log" && chmod 0640 "$log"
start=$(date +%s)
# The migrator asks "Do you want to continue [y/n]?" on stdin. No pipefail: yes(1) ends on SIGPIPE.
(cd "$work_dir/db" && yes y | PGPASSFILE="$pgpass" runuser -u "$run_as" -- "$java" "-Xmx$max_memory" -jar "$migrator" \
  --migration_type=h2_to_postgres --yes --db_url="$url") > "$log" 2>&1
rc=$?
took=$(($(date +%s) - start))

migrated=$(sed -nE 's/.* ([0-9]+) records were migrated.*/\1/p' "$log" | tail -1)
skipped=$(sed -nE 's/.* ([0-9]+) records were skipped.*/\1/p' "$log" | tail -1)
filtered=$(sed -nE 's/.* ([0-9]+) records were filtered.*/\1/p' "$log" | tail -1)
if [ $rc -ne 0 ] || ! grep -q 'Migration job finished' "$log"; then
  cause=$(grep -m1 -oE '(FATAL|ERROR): [^;]*' "$log" || grep -m1 -E 'ERROR|Exception' "$log")
  fail "the migrator failed (rc $rc), see $log: $(printf '%s' "$cause" | cut -c1-200)"
fi
[ "${skipped:-1}" = 0 ] || fail "the migrator skipped ${skipped:-an unknown number of} records, see $log"

printf '{"migrated": %s, "skipped": %s, "filtered": %s, "seconds": %s, "log": "%s", "next": "%s"}\n' \
  "${migrated:-0}" "${skipped:-0}" "${filtered:-0}" "$took" "$log" \
  "point Nexus at PostgreSQL (manage_datastore and the postgresql_* parameters), start it, and run the agent: the EULA and the telemetry acknowledgement are not migrated (nexus::config::eula, nexus::config::telemetry)"
