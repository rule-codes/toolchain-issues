#!/usr/bin/env bash
# Compiles each candidate by itself, a few times, and prints whether the compiler ended within the limit.
cd "$(dirname "$0")" || exit 2
# The frontend by itself, so that the limit stops the compiler and not only its driver.
if command -v swift-frontend > /dev/null; then frontend=(swift-frontend); else frontend=(swiftc -frontend); fi
[ -n "${SDKROOT:-}" ] && frontend+=(-sdk "$SDKROOT")
for file in candidates/*.swift; do
  results=""
  for name in m module a_module_with_a_long_name; do
    timeout 15 "${frontend[@]}" -emit-sil -Onone -g "$file" -module-name "$name" -o "$name.sil" > log 2>&1
    results="$results $?"
  done
  echo "[$(basename "$file" .swift)]$results $(grep -m 1 error: log)"
done
