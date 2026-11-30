#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

passed=0; failed=0
logdir=$(mktemp -d)
trap 'rm -rf "$logdir"' EXIT

# A test passes iff it exits 0, prints output, and reports no FAIL line.
run_case() {
  local name="$1"; shift
  local log="$logdir/$(echo "$name" | tr '/ ' '__').log"
  if "$@" >"$log" 2>&1 && [ -s "$log" ] && ! grep -q '^FAIL' "$log"; then
    passed=$((passed + 1)); echo "ok   $name"
  else
    failed=$((failed + 1)); echo "FAIL $name"; tail -20 "$log"
  fi
}

# Known-answer check on the program itself: stdout+stderr must contain the expected text.
expect_output() {
  local name="$1" expected="$2"; shift 2
  local out
  out=$("$@" 2>&1)
  if printf '%s' "$out" | grep -qF -- "$expected"; then
    passed=$((passed + 1)); echo "ok   $name"
  else
    failed=$((failed + 1)); echo "FAIL $name: expected '$expected', got:"; printf '%s\n' "$out" | tail -10
  fi
}

# 1) Upstream's unit tests (what `make check` runs), built by build.sh with the normal flags.
shopt -s nullglob
srcs=(tests/test_*.cpp)
[ ${#srcs[@]} -gt 0 ] || { echo "no unit tests found" >&2; exit 1; }
for src in "${srcs[@]}"; do
  bin="${src%.cpp}"
  if [ ! -x "$bin" ]; then
    failed=$((failed + 1)); echo "FAIL $bin: not built (build.sh bug)"; continue
  fi
  run_case "$bin" "./$bin"
done
[ -x tests/test_split_texture_upload_cache ] && run_case "tests/test_split_texture_upload_cache --10-bpc" ./tests/test_split_texture_upload_cache --10-bpc

# 2) The program's command-line parsers, known input -> known message (no window is opened:
#    every case fails or exits before any file is opened).
VC=./video-compare
[ -x "$VC" ] || { echo "video-compare not built (build.sh bug)" >&2; exit 1; }
cd "$logdir"
VC="$SRC/video-compare"
N="--no-auto-options-file"
expect_output "cli --version" "video-compare 20" "$VC" --version
expect_output "cli -w single token (fix 228bf0c118)" "Error: Cannot parse window size argument" "$VC" $N -w 800 l.mp4 r.mp4
expect_output "cli -w three tokens" "Error: Cannot parse window size argument" "$VC" $N -w 800x600x1 l.mp4 r.mp4
expect_output "cli -t invalid" "Cannot parse time shift offset: Invalid numeric value in timestamp" "$VC" $N -t abc l.mp4 r.mp4
expect_output "cli -t multiplier+offset" "Timeshift config: multiplier=26/25 (x1.040000), offset=100 ms" "$VC" $N -t x1.04+0.1 l.mp4 r.mp4
expect_output "cli -m invalid" "Cannot parse display mode argument (valid options: split, vstack, hstack)" "$VC" $N -m bogus l.mp4 r.mp4
expect_output "cli --conversion-size invalid" "Error: Cannot parse --conversion-size" "$VC" $N --conversion-size 12 l.mp4 r.mp4
expect_output "cli -T invalid" "Cannot parse tone mapping mode (valid options: auto, off, on, rel)" "$VC" $N -T zzz l.mp4 r.mp4
expect_output "cli -L negative" "Cannot parse peak nits" "$VC" $N -L -5 l.mp4 r.mp4
expect_output "cli --scope-color-mode invalid" "Cannot parse scope color mode 'foo' (valid options: rgb, yuv)" "$VC" $N --scope-color-mode foo l.mp4 r.mp4
expect_output "cli one input" "Two or more FFmpeg compatible video files must be supplied" "$VC" $N l.mp4
expect_output "cli missing input" "Error: [LEFT] l.mp4: No such file or directory" "$VC" $N l.mp4 r.mp4
printf -- '-w 640x480\n"l y.mp4"\n' > o.opt
expect_output "cli options-file quoting" "Error: [LEFT] l y.mp4: No such file or directory" "$VC" $N -o o.opt r.mp4
cd "$SRC"

emit_ctrf "video-compare-unit+cli" "$passed" "$failed" 0
