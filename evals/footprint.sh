#!/bin/bash
# Measures the running Spill: memory footprint and CPU time used while idle.
#   evals/footprint.sh [seconds]      (default 300; do not touch the menu bar meanwhile)
# Writes evals/results/footprint-<date>.json.
set -euo pipefail
SECS="${1:-300}"
PID="$(pgrep -x Spill || true)"
[ -n "$PID" ] || { echo "Spill is not running" >&2; exit 1; }

cpu_seconds() { ps -o time= -p "$PID" | awk -F'[:.]' '{ if (NF==3) print $1*60+$2+$3/100; else print $1*3600+$2*60+$3+$4/100 }'; }
footprint_mb() { footprint "$PID" 2>/dev/null | awk '/phys_footprint:/ {print $2; exit}'; }
peak_mb() { footprint "$PID" 2>/dev/null | awk '/phys_footprint_peak:/ {print $2; exit}'; }

t0="$(cpu_seconds)"; sleep "$SECS"; t1="$(cpu_seconds)"
cpu_pct="$(awk -v a="$t0" -v b="$t1" -v s="$SECS" 'BEGIN { printf "%.2f", (b-a)/s*100 }')"
items="$(/Applications/Spill.app/Contents/MacOS/Spill list --json | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["items"]))')"
model="$(sysctl -n hw.model)"; chip="$(sysctl -n machdep.cpu.brand_string)"; os="$(sw_vers -productVersion)"
version="$(defaults read /Applications/Spill.app/Contents/Info CFBundleShortVersionString)"
out="$(dirname "$0")/results/footprint-$(date +%Y-%m-%d).json"
cat > "$out" <<JSON
{
  "spill_version": "$version",
  "date": "$(date +%Y-%m-%dT%H:%M:%S%z)",
  "machine": "$model, $chip, macOS $os",
  "menu_bar_items": $items,
  "idle_seconds": $SECS,
  "cpu_seconds_used": $(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.2f", b-a }'),
  "idle_cpu_percent": $cpu_pct,
  "memory_footprint_mb": $(footprint_mb),
  "memory_footprint_peak_mb": $(peak_mb)
}
JSON
cat "$out"
