#!/usr/bin/env bash
# Builds one case of reduction/cases (reduce.yml says what a case holds) and
# ends with a notice: ok, fail or hang. Environment: CASE, TARGET, TRAITS,
# LIMIT (seconds the build may run), STALL (seconds with no output that count
# as a hang, default 300).
set -uo pipefail

# jq ends its lines with a carriage return on Windows, and no name or commit matches with one.
jq() { command jq "$@" | tr -d '\r'; }

dir="reduction/cases/$CASE"
work="$RUNNER_TEMP/case"
checkout() { # <owner/name> <commit> <folder>
  git clone -q -c core.autocrlf=false "https://github.com/$1" "$3" && git -C "$3" checkout -q -B main "$2" || {
    echo "::error::could not check out $1 at $2"; exit 2; }
}
if [ -d "$dir/package" ]; then
  # The case's own root package.
  cp -r "$dir/package" "$work"
else
  [ -f "$dir/source" ] || { echo "::error::$dir/source is missing"; exit 2; }
  read -r repository commit < <(tr -d '\r' < "$dir/source")
  checkout "$repository" "$commit" "$work"
fi
# change.diff applies to the dependency the case names, or else to the root.
patched="$work"
if [ -f "$dir/dependency" ]; then
  read -r dependency dependency_commit < <(tr -d '\r' < "$dir/dependency")
  patched="$RUNNER_TEMP/dependency/${dependency##*/}"
  checkout "$dependency" "$dependency_commit" "$patched"
fi
if [ -f "$dir/change.diff" ]; then
  tr -d '\r' < "$dir/change.diff" | git -C "$patched" apply || { echo "::error::$CASE: change.diff does not apply"; exit 2; }
fi
if [ -f "$dir/dependency" ]; then
  git -C "$patched" add -A && git -C "$patched" -c user.name=reduce -c user.email=reduce@localhost commit -q --allow-empty -m case
  (cd "$work" && swift package config set-mirror --original "https://github.com/$dependency" --mirror "$patched")
fi

# A case's own run.ps1 takes the place of the build: it gets the checked-out package.
if [ -f "$dir/run.ps1" ]; then
  LIMIT="$LIMIT" pwsh -NoProfile -File "$dir/run.ps1" -Work "$(cygpath -w "$work")" -Case "$CASE"
  exit
fi

if [ "${RUNNER_OS}" = Windows ]; then scratch=C:/b; else scratch="$RUNNER_TEMP/b"; fi
if [ -f "$dir/command" ]; then
  read -r -a command < <(tr -d '\r' < "$dir/command")
else
  command=(swift build --build-system native --target "$TARGET" --traits "$TRAITS")
fi
flags=()
[ -f "$dir/flags" ] && read -r -a flags < <(tr -d '\r' < "$dir/flags")
# macOS has bash 3.2, where an empty array under `set -u` is an error.
command+=(${flags[@]+"${flags[@]}"} --scratch-path "$scratch")

swift --version
# SwiftPM's resolve sometimes fails on Windows for no reason in the case: it gets a second try.
(cd "$work" && swift package resolve --scratch-path "$scratch") || (cd "$work" && swift package resolve --scratch-path "$scratch") \
  || { echo "::error title=$CASE::resolve failed"; exit 2; }
if [ -f "$dir/before" ]; then
  # Each dependency on a branch at that branch's last commit before this time, as a sweep at that time saw it.
  before=$(tr -d '\r\n' < "$dir/before")
  resolved="$work/Package.resolved"
  for id in $(jq -r '.pins[] | select(.state.branch != null) | .identity' "$resolved"); do
    branch=$(jq -r --arg i "$id" '.pins[] | select(.identity == $i) | .state.branch' "$resolved")
    # The clone is <identity>-<hash>; the glob also matches a longer identity, as iso-11664 does iso.
    repo=$(ls -d "$scratch/repositories/$id-"* | grep -E "/$id-[0-9a-f]+$" | head -n 1)
    commit=$(git -C "$repo" rev-list -1 --before="$before" "refs/heads/$branch")
    [ -n "$commit" ] || { echo "::error title=$CASE::no commit of $id before $before"; exit 2; }
    echo "$id $branch at $commit"
    jq --arg i "$id" --arg c "$commit" '(.pins[] | select(.identity == $i) | .state.revision) = $c' "$resolved" > "$resolved.new"
    mv "$resolved.new" "$resolved"
  done
  # At that time the packages could take others than they do now: SwiftPM names each one the file misses, and it is added.
  while ! (cd "$work" && swift package resolve --force-resolved-versions --scratch-path "$scratch") > "$RUNNER_TEMP/resolve.log" 2>&1; do
    added=$(grep -oE "'[^']+' \(https://[^)]+\)" "$RUNNER_TEMP/resolve.log" | sort -u)
    [ -n "$added" ] || { cat "$RUNNER_TEMP/resolve.log"; echo "::error title=$CASE::resolve at $before failed"; exit 2; }
    while read -r id url; do
      id=${id//\'/} url=${url//[()]/}
      if jq -e --arg i "$id" 'any(.pins[]; .identity == $i)' "$resolved" > /dev/null; then
        cat "$RUNNER_TEMP/resolve.log"; echo "::error title=$CASE::resolve at $before failed at $id"; exit 2
      fi
      git clone -q --bare --filter=blob:none "$url" "$RUNNER_TEMP/added/$id" || exit 2
      commit=$(git -C "$RUNNER_TEMP/added/$id" rev-list -1 --before="$before" refs/heads/main)
      echo "$id main at $commit (added)"
      jq --arg i "$id" --arg u "$url" --arg c "$commit" \
        '.pins += [{identity: $i, kind: "remoteSourceControl", location: $u, state: {branch: "main", revision: $c}}]' "$resolved" > "$resolved.new"
      mv "$resolved.new" "$resolved"
    done <<< "$added"
  done
  command+=(--force-resolved-versions)
fi
echo "${command[*]}"
log="$RUNNER_TEMP/build.log"
# A case with a file retry gets one more try where swift build dies before any module is built (toolchain-issues#90).
retry=""
[ -f "$dir/retry" ] && retry=1
build() {
  "${command[@]}"
  local status=$?
  if [ -n "$retry" ] && { [ "$status" -eq 132 ] || [ "$status" -eq 139 ]; } \
    && [ -z "$(find "$scratch" -path '*/debug/*' -name '*.swiftmodule' -print -quit 2> /dev/null)" ]; then
    echo "::warning title=$CASE::swift build died with $status before any module was built: one more try"
    "${command[@]}"
    status=$?
  fi
  return "$status"
}
(cd "$work" && build) > "$log" 2>&1 &
pid=$!

compilers() {
  if [ "${RUNNER_OS}" = Windows ]; then
    # CPU seconds and memory tell a loop from a wait; WerFault is Windows' crash reporter.
    powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.Name -match 'swift|WerFault|lld|clang' } | ForEach-Object { \"\$(\$_.ProcessId) parent \$(\$_.ParentProcessId) up \$([int]((Get-Date) - \$_.CreationDate).TotalSeconds)s cpu \$([int]((\$_.UserModeTime + \$_.KernelModeTime) / 10000000))s mem \$([int](\$_.WorkingSetSize / 1048576))MB \$(\$_.CommandLine)\" }"
  else
    ps -eo pid,ppid,etimes,time,rss,args | grep -E 'swift-(frontend|build|driver)' | grep -v grep
  fi
}

start=$(date +%s) last=0 quiet=0 outcome=""
while kill -0 "$pid" 2> /dev/null; do
  sleep 10
  size=$(wc -c < "$log")
  if [ "$size" -ne "$last" ]; then last=$size quiet=0; else quiet=$((quiet + 10)); fi
  elapsed=$(( $(date +%s) - start ))
  if [ "$quiet" -ge "${STALL:-300}" ] || [ "$elapsed" -ge "$LIMIT" ]; then
    outcome=hang
    echo "::group::compiler processes after ${elapsed}s, ${quiet}s with no output"
    snapshot=$(compilers)
    echo "$snapshot"
    sleep 30
    echo "--- 30 s later"
    compilers | cut -c1-160
    # The files each response file names as primary or as input.
    for resp in $(grep -oE '@[^ "]+' <<< "$snapshot" | sed 's/^@//' | sort -u); do
      [ -f "$resp" ] || continue
      echo "--- $resp"
      grep -A1 -E '^-primary-file$|^"?-primary-file"?$' "$resp" | grep -v -- '-primary-file' | grep -v '^--$'
    done
    echo "::endgroup::"
    if [ "${RUNNER_OS}" = Windows ]; then
      # The command line of the compiler that runs longest: it is run again below, one phase at a time.
      powershell -NoProfile -Command "(Get-CimInstance Win32_Process -Filter \"Name='swift-frontend.exe'\" | Sort-Object CreationDate | Select-Object -First 1).CommandLine" \
        > "$RUNNER_TEMP/stalled.txt"
    fi
    if [ "${RUNNER_OS}" = Windows ]; then
      taskkill //F //T //IM swift-build.exe > /dev/null 2>&1
      taskkill //F //T //IM swift-frontend.exe > /dev/null 2>&1
    fi
    kill "$pid" 2> /dev/null
    break
  fi
done
wait "$pid"
status=$?
elapsed=$(( $(date +%s) - start ))
grep '^::warning' "$log"
echo "::group::build log (last 60 lines)"
tail -n 60 "$log"
echo "::endgroup::"
if grep -q 'recorded an issue' "$log"; then
  # A test run ends with the tests that finished last: each failure stands earlier.
  echo "::group::test failures (at most 300)"
  grep -A 2 'recorded an issue' "$log" | grep -vE '^(--)?\s*$' | cut -c1-500 | head -n 300
  echo "::endgroup::"
fi
if [ "$status" -ne 0 ] && [ -z "$outcome" ]; then
  # A compiler that crashes prints its assertion and stack long before the build ends.
  echo "::group::first crash or error"
  grep -m 3 -n -E 'Assertion failed|Stack dump|LLVM ERROR|Fatal error|error:' "$log" | cut -c1-400
  # "Assertion" alone also matches the command lines that name a file Assertions.swift.
  first=$(grep -m 1 -n -E 'Assertion failed|Stack dump|LLVM ERROR|Fatal error' "$log" | cut -d: -f1)
  [ -n "$first" ] && sed -n "$((first > 5 ? first - 5 : 1)),$((first + 60))p" "$log" | cut -c1-1500
  echo "::endgroup::"
fi
if [ -z "$outcome" ]; then
  if [ "$status" -eq 0 ]; then outcome=ok; else outcome="fail $status"; fi
fi
echo "::notice title=$CASE::$outcome after ${elapsed}s; last line: $(grep -E "^\[|error:" "$log" | tail -n 1)"

# Which phase of the stalled compiler does not end: the same command, stopped after each phase in turn.
if [ "$outcome" = hang ] && [ -s "$RUNNER_TEMP/stalled.txt" ]; then
  # A case's file phases holds its own list, one per line: the frontend action and any flags after it.
  if [ -f "$dir/phases" ]; then
    mapfile -t phases < <(tr -d '\r' < "$dir/phases")
  else
    phases=(emit-silgen emit-sil emit-irgen emit-ir emit-assembly c)
  fi
  function=""
  for phase in "${phases[@]}"; do
    # {function} in a phase is the last function that the phase before it named (-Xllvm -sil-print-pass-name).
    phase=${phase//'{function}'/$function}
    result=$(powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$PWD/reduction/phase.ps1")" \
      -File "$(cygpath -w "$RUNNER_TEMP/stalled.txt")" -Phase "$phase" -Limit "${PHASE_LIMIT:-240}" -Directory "$(cygpath -w "$work")" \
      -Output "$(cygpath -w "$RUNNER_TEMP/phase.log")")
    echo "::notice title=$CASE -$phase::$(tr -d '\r\n' <<< "$result" | cut -c1-250)"
    if [ -s "$RUNNER_TEMP/phase.log" ]; then
      function=$(grep -oE 'Function: \S+' "$RUNNER_TEMP/phase.log" | tail -n 1 | cut -d' ' -f2 | tr -d '\r')
      echo "::notice title=$CASE last pass::$(grep -E 'Run (module pass )?#' "$RUNNER_TEMP/phase.log" | tail -n 1 | tr -d '\r')"
      echo "::group::standard error of -$phase (last ${PHASE_LINES:-400} lines)"
      tail -n "${PHASE_LINES:-400}" "$RUNNER_TEMP/phase.log" | cut -c1-1000
      echo "::endgroup::"
    fi
    rm -f "$RUNNER_TEMP/phase.log"
  done
fi

# A case may hold a one-off script that cuts the stalled module down, with the stalled command line and a folder to work in.
if [ "$outcome" = hang ] && [ -f "$dir/reduce.py" ]; then
  python "$dir/reduce.py" "$(cygpath -w "$RUNNER_TEMP/stalled.txt")" "$(cygpath -w "$RUNNER_TEMP/reduce")"
fi
