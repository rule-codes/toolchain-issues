#!/usr/bin/env bash
# rule-codes/toolchain-issues#75. Builds the macros, then for each shape and count of
# types in one file: (1) emits the module with the frontend flag of the crash, and
# (2) builds, links and runs the same file. The last line has the counts.
set -uo pipefail
scratch=.build
[ "${1:-}" = --scratch-path ] && scratch=$2
swift build --scratch-path "$scratch" || exit 1
bin=$(swift build --scratch-path "$scratch" --show-bin-path)
out=$(mktemp -d)
flags=(-parse-as-library -swift-version 6 -Onone -enable-testing -g -I "$bin")
[ -d "$bin/Modules" ] && flags+=(-I "$bin/Modules")
[ "$(uname)" = Darwin ] && flags+=(-target arm64-apple-macosx27.0)
for feature in ExistentialAny InternalImportsByDefault MemberImportVisibility NonisolatedNonsendingByDefault InferIsolatedConformances; do
  flags+=(-enable-upcoming-feature "$feature")
done
for plugin in "$bin"/*Plugin "$bin"/*Plugin-tool; do
  [ -f "$plugin" ] || continue
  module=$(basename "${plugin%-tool}")
  flags+=(-load-plugin-executable "$plugin#${module// /_}")
done
one() { # <kind> <count> <more>
  local name="$1$2$3"
  bash generate.sh "$1" "$2" "$3" > "$out/$name.swift"
  swiftc "${flags[@]}" -module-name L -emit-module -emit-module-path "$out/$name.swiftmodule" \
    -Xfrontend -experimental-skip-non-inlinable-function-bodies-without-types "$out/$name.swift" > "$out/$name.emit" 2>&1
  echo "$name emit-module $?" > "$out/$name.result"
  [ "$2" = 3 ] || [ "$2" = 5 ] || return 0
  swiftc "${flags[@]}" -module-name L -c "$out/$name.swift" -o "$out/$name.o" > "$out/$name.compile" 2>&1
  echo "$name compile $?" >> "$out/$name.result"
  # Only the witness table symbols matter: undefined ones of this module are the second fault.
  echo "$name undefined-witness-tables $(nm -u "$out/$name.o" | grep -cE '\$s1L.*WP$')" >> "$out/$name.result"
}
for kind in small call operations prisms; do
  for count in 1 2 3 4 5 8 16; do
    for more in "" more; do
      while [ "$(jobs -rp | wc -l)" -ge 4 ]; do sleep 0.1; done
      one "$kind" "$count" "$more" &
    done
  done
done
wait
cat "$out"/*.result | sort
bad=$(cat "$out"/*.result | grep -vc ' 0$')
grep -h -E 'error:|Stack dump|TypeCheckPrimaryFileRequest' "$out"/*.emit "$out"/*.compile | sort | uniq -c | head -20
version=$(swiftc --version 2>&1 | grep -oE '(Apple )?Swift version [^ ]+ \([^)]*\)' | head -1)
echo "[probe] $version, $(uname -sm): $(cat "$out"/*.result | wc -l | tr -d ' ') checks, $bad not 0: $(cat "$out"/*.result | grep -v ' 0$' | head -8 | tr '\n' ';')"
[ "$bad" -eq 0 ]
