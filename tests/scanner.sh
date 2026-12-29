#!/usr/bin/env bash
# Regression checks for standalone wl-scan. --corpus also needs the reference
# scanner and system XML, and compiles one real generated bitfield consumer.
set -euo pipefail
unset BLOOD_DB
root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if [[ -z ${WL_SCAN:-} ]]; then
    (cd scan && blood build scan.main --release -o "$tmp/wl-scan")
    export WL_SCAN="$tmp/wl-scan"
fi
scan=$WL_SCAN
case ${1:-} in ''|--corpus) ;; *) echo "usage: tests/scanner.sh [--corpus]" >&2; exit 2 ;; esac
if ldd "$scan" 2>/dev/null | grep 'libwayland'; then echo 'linked Wayland library' >&2; exit 1; fi
"$scan" --validate tests/echo.xml
"$scan" --catalog --interface demo_child_v1 tests/echo.xml >"$tmp/catalog"
grep -q 'demo_child_v1_interface()' "$tmp/catalog"
if grep -q 'demo_echo_v1_interface()' "$tmp/catalog"; then exit 1; fi
"$scan" --describe --interface demo_echo_v1 tests/echo.xml >"$tmp/info"
python3 - "$tmp/info" <<'PY'
import json, sys
rows, = json.load(open(sys.argv[1]))
assert [r["path"] for r in rows if r["kind"] == "interface"] == ["demo_echo_v1", "demo_child_v1"]
assert next(r for r in rows if r["path"] == "demo_echo_v1.request.transfer")["position"] == 3
PY
sed 's/name="text" type="string"/name="text" type="array"/' tests/echo.xml >"$tmp/break.xml"
rc=0
"$scan" --compare tests/echo.xml "$tmp/break.xml" >"$tmp/diff" || rc=$?
[[ $rc == 3 ]]
grep -q 'BREAKING changed demo_echo_v1.request.echo.arg.text' "$tmp/diff"
sed '0,/version="2"/s//version="3"/' tests/echo.xml >"$tmp/new.xml"
"$scan" --compare tests/echo.xml "$tmp/new.xml" >"$tmp/diff"
grep -q 'compatible interface demo_echo_v1 v2 -> v3' "$tmp/diff"
cat >"$tmp/bad.xml" <<'XML'
<protocol name="bad">
  <interface name="custom" version="1">
    <request name="bad">
      <arg name="target" type="object" interface="missing"/>
    </request>
  </interface>
</protocol>
XML
if "$scan" --catalog tests/echo.xml "$tmp/bad.xml" >"$tmp/out" 2>"$tmp/err"; then exit 1; fi
grep -Fq "$tmp/bad.xml:4:7: unresolved interface missing" "$tmp/err"
test ! -s "$tmp/out"
if "$scan" --validate tests/echo.xml tests/echo.xml 2>"$tmp/err"; then exit 1; fi
grep -q 'tests/echo.xml:2:3: conflicting interface' "$tmp/err"
printf 'scanner diagnostics, comparison and catalog passed\n'
if [[ ${1:-} != --corpus ]]; then exit 0; fi
core=$(pkg-config --variable=pkgdatadir wayland-client)/wayland.xml
protocols=$(pkg-config --variable=pkgdatadir wayland-protocols)
export LC_ALL=C
files=("$core" "$protocols"/*/*/*.xml protocols/wlr-*.xml tests/echo.xml)
interfaces=0 messages=0 notices=0
for file in "${files[@]}"; do
    wayland-scanner -s private-code <"$file" | awk -f tests/protocol.awk | sort >"$tmp/reference"
    for mode in raw client server; do
        "$scan" "--$mode" "$file" >"$tmp/source"
        "$scan" "--$mode" "$file" | cmp "$tmp/source" -
        awk -f tests/protocol.awk "$tmp/source" | sort >"$tmp/observed"
        diff -u --label "$file" --label "wl-scan --$mode" "$tmp/reference" "$tmp/observed"
    done
    interfaces=$((interfaces + $(grep -c '^interface ' "$tmp/reference")))
    messages=$((messages + $(grep -c '^message ' "$tmp/reference")))
    if grep -q '^notice ' "$tmp/reference"; then notices=$((notices+1)); fi
done
echo "Matched ${#files[@]} XMLs, $interfaces interfaces, $messages messages and $notices notices in all three modes twice"
"$scan" --validate "$core" "$protocols"/{stable,staging}/*/*.xml
./assemble.sh "$tmp/wlgen" tests/echo.xml
cat >"$tmp/wlgen/flags_tests.blood" <<'BLOOD'
namespace wlgen

test "unknown flag bits survive typed combinations" {
    let initial = wl_seat_enum_capability_from_wire(2147483648u32)
    let both = wl_seat_enum_capability_union(initial,.Entry_keyboard)
    assert wl_seat_enum_capability_contains(both,.Entry_keyboard)
    assert !wl_seat_enum_capability_contains(both,.Entry_pointer)
    assert wl_seat_enum_capability_to_wire(wl_seat_enum_capability_without(both,.Entry_keyboard)) == 2147483648u32
    assert wl_seat_enum_capability_to_i32(both) == -2147483646
}
BLOOD
(cd "$tmp/wlgen" && blood test -k 'unknown flag bits' && blood check && blood lint)
