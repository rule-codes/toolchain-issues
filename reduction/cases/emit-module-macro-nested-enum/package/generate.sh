#!/usr/bin/env bash
# generate.sh <small|call|operations|prisms> <types> [more]: one file with that many
# types of a shape, two more declarations with `more`, and a use of each conformance.
kind=$1 count=$2
if [ "$kind" = small ]; then echo 'public import Small'; else printf 'public import Interface\npublic import Operation\n'; fi
for i in $(seq "$count"); do
  case $kind in
    small) echo "@Nest public struct A$i {}" ;;
    call) echo "@Interface public struct A$i: A$i.Interface { public protocol Interface { func callAsFunction(_ value: Int) -> Int } }" ;;
    operations) printf '@Interface public struct A%s: A%s.Interface {\n  public protocol Interface {\n    func send(_ text: String) -> Int\n    func count() -> Int\n  }\n}\n' "$i" "$i" ;;
    prisms) printf '@Prisms @dynamicMemberLookup public enum A%s {\n  case a(Int)\n  case b(String)\n  public subscript<T>(dynamicMember k: KeyPath<Prisms, T>) -> T { Self.prisms[keyPath: k] }\n}\n' "$i" ;;
  esac
done
[ "${3:-}" = more ] && printf 'public struct X {}\npublic enum Y { case y }\n'
# The witness table of each generated conformance is named here, so a missing one fails the link.
case $kind in
  small) constraint=P suffix=.Inner ;;
  prisms) constraint='__OpticPrismAccessible & ~Copyable' suffix= ;;
  *) constraint='__OpticPrismAccessible & ~Copyable' suffix=.Call ;;
esac
echo "@inline(never) func use<T: $constraint>(_: T.Type) { print(T.self) }"
echo '@main struct Main { static func main() {'
for i in $(seq "$count"); do echo "  use(A$i$suffix.self)"; done
echo '} }'
