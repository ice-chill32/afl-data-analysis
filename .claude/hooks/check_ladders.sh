#!/bin/bash
# PostToolUse hook: after Claude edits db/load_games.R or db/schema.sql, check the
# ladder view against the AFL's own ladders (db/reconcile_ladders.R, ~5 seconds).
#   exit 0  not one of those files, or the check passed: nothing is said
#   exit 2  the check failed: the output goes to stderr, which Claude Code feeds
#           back to Claude so it can fix the problem
#   exit 1  the check could not run (Postgres down, no Rscript): shown to the user
#           only, because that is not a data failure
# Claude Code passes the tool call as JSON on stdin; the edited file is tool_input.file_path.
#
# Note: this checks the data as it is in Postgres NOW. Editing schema.sql or
# load_games.R changes nothing there until the file is run, so after such an edit
# the check is only meaningful once the schema has been re-applied or the loader run.

file=$(jq -r '.tool_input.file_path // empty')
case "$file" in
  */db/load_games.R | */db/schema.sql) ;;
  *) exit 0 ;;
esac

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 1

if ! /Library/PostgreSQL/15/bin/pg_isready -q -h localhost -p 5433; then
  echo "Ladder check skipped: Postgres is not running on localhost:5433 (start it with the pg_ctl command in CLAUDE.md)." >&2
  exit 1
fi
if ! command -v Rscript > /dev/null; then
  echo "Ladder check skipped: Rscript not found on PATH." >&2
  exit 1
fi

output=$(Rscript db/reconcile_ladders.R 2>&1)
if [ $? -ne 0 ]; then
  {
    echo "Ladder check FAILED after editing $file. The ladder view no longer matches fetch_ladder_afl(). Last lines of db/reconcile_ladders.R output:"
    echo "$output" | tail -40
  } >&2
  exit 2
fi
exit 0
