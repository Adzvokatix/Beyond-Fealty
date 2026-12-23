# Source from a site check in the checkout root. A gate slot can run
# many maps. Bound the maps separately from colony_run's worker pool.
site_limit=${CASTLE_SITE_JOBS:-4}
if [[ ! $site_limit =~ ^[1-9][0-9]*$ ]]; then
  echo "CASTLE_SITE_JOBS must be a positive integer" >&2
  exit 2
fi
active_sites=0

run_site() {
  local name=$1
  shift
  if (( active_sites >= site_limit )); then
    # Only these wrappers run in the background. Keep the failed
    # command's exit code with its log for the scenario's own checks.
    wait -n || :  # Bash returns 127 if every wrapper already exited.
    active_sites=$((active_sites - 1))
  fi
  ( "$@" > "$TMP/$name.log" 2>&1 || echo "exit $?" >> "$TMP/$name.log" ) &
  active_sites=$((active_sites + 1))
}

wait_sites() {
  wait
  active_sites=0
}
