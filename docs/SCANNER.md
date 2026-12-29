# wl-scan

The scanner parses Wayland protocol XML and generates Blood source using
only the Blood standard library. Local XML files work without libwayland,
pkg-config or a running display. The typed bindings need the corresponding
runtime when compiled. See [generated API and ownership](BINDINGS.md) and
[project tooling](DEVTOOLS.md).

## Scan a protocol

Run these commands from the SDK checkout with Blood 0.0.26 and Clang 16+.

```sh
(cd scan && blood build scan.main --release -o ../wl-scan)
./wl-scan tests/echo.xml
./wl-scan --client tests/echo.xml
./wl-scan --server tests/echo.xml
./wl-scan --describe tests/echo.xml
./wl-scan --validate tests/echo.xml
./wl-scan --catalog tests/echo.xml
```

- The default mode and `--raw` emit low-level ABI constants, word builders
  and decoders. They accept one XML file, as do `--client` and `--server`.
- `--client` adds typed request helpers, event decoders and schemas.
  `--server` reverses the directions. Both standalone modes retain the
  historical `wlgen` namespace. The assembler and `bwl generate --server`
  rename it to `wlserver`.
- `--describe` emits JSON. Each input contributes one ordered array of
  declarations. Each row has `kind`, `path`, `position`, `attributes` and
  `description`. Position is the zero-based opcode within a direction,
  the argument index within a message, or null. For example,
  `demo_echo_v1.request.transfer` has position 3.
- `--validate` checks the input files as a single package. `--catalog`
  performs the same checks and emits the Blood `protocol_interfaces()`
  index used by [assemble.sh](../assemble.sh).

Source goes to stdout. Check the exit status before replacing any existing
generated file. A diagnostic such as
`extension.xml:4:7: unresolved interface missing in custom (byte 102)`
identifies the offending declaration. Line and column start at one,
columns count Unicode scalars, CRLF counts as one line break and byte
offsets start at zero. Unreadable files are reported at 1:1.

### Select interfaces

```sh
./wl-scan --client --interface demo_child_v1 tests/echo.xml
./wl-scan --catalog --interface demo_echo_v1 tests/echo.xml
./bwl generate --server --interface demo_echo_v1 tests/echo.xml
```

Repeat `--interface NAME` to include more roots. Selection follows named
object, constructor and enum references in the supplied XML, including
cycles. The child alone emits one interface. Selecting its parent includes
both. Output follows XML order. Unknown roots fail. `--validate` and
`--catalog` check the full input set before selection. Single-file
generation and `--describe` permit references supplied by other files.
For a package, include the core and every referenced extension when checking
the set. Generate conflicting legacy/stable definitions separately.

## Documentation, enums and flags

Protocol descriptions become comments after the namespace. Interface,
message, argument, enum and entry summaries and descriptions appear as
documentation on declaration constants, including `since` and
`deprecated-since` when present. Each line is escaped as a comment.
The copyright notice stays in the file header.

Enum variants, entry constants and signed and unsigned conversion helpers
keep their existing names. Signed decimal values use their 32-bit wire
representation. Multiple names can share a value. Decoding picks the first
declared name and preserves unrecognized patterns as `.Unknown(bits)`.

For a typed bitfield, `_union` sets bits, `_contains` requires all mask
bits and `_without` clears the specified mask. These operations preserve
unrelated unknown bits.

```blood
let current = wlgen.wl_seat_enum_capability_from_wire(2147483648u32)
let updated = wlgen.wl_seat_enum_capability_union(current,.Entry_keyboard)
assert wlgen.wl_seat_enum_capability_contains(updated,.Entry_keyboard)
let restored = wlgen.wl_seat_enum_capability_without(updated,.Entry_keyboard)
assert wlgen.wl_seat_enum_capability_to_wire(restored) == 2147483648u32
```

## Review a protocol revision

```sh
./wl-scan --compare old.xml new.xml
./bwl compare old.xml new.xml
./bwl validate --compare old.xml new.xml
```

Each comparison accepts a pair of individual XML files. Exit 0 means no
breaking declaration changes were detected. Exit 3 means the report
contains `BREAKING` lines. Scanner errors exit 1 and usage errors exit 2.

The comparison checks interface version reductions, removed declarations,
opcodes and argument order, types, nullability, targets, enum references,
bitfield status, numeric values, destructors and introduction versions.
It flags new messages exposed at already advertised versions and argument
changes to existing messages. Renames are treated conservatively as removal
and addition. Higher interface versions and appended messages gated at a
new version are compatible. Documentation, deprecation annotations and
equivalent decimal/hex values do not cause a binding change. New enum
entries are additive on the wire. Recheck exhaustive source matches after
regeneration. The comparison cannot establish behavioral compatibility or
resolve other XML files on its own.

## Validation boundaries

Use trusted UTF-8 Wayland XML. The reader supports an optional declaration
and BOM, comments, quoted attributes, the five predefined entities,
numeric character references and literal CDATA in descriptions and notices.
It rejects DTDs and external entities. It implements the Wayland vocabulary
and does not implement a general XML processor or a full DTD validator.

The scanner rejects duplicate or unknown attributes, invalid nesting,
unsafe identifiers, conflicting names and decoder variants, invalid
versions, decreasing message versions within each direction, invalid
nullability, unsupported constructors and out-of-range enum values.
Package validation also resolves references and checks the 20-slot runtime
limit, counting a dynamic `new_id` as three slots. Raw generation can
inspect larger messages. The runtime implements dynamic construction for
registry binding. Other dynamic constructors need application-specific
support. Supplying an XML file does not implement its protocol policy.

## Verification

```sh
(cd scan && blood test && blood check && blood lint)
tests/scanner.sh
tests/scanner.sh --corpus
```

Pass `WL_SCAN=/absolute/path/to/wl-scan` to reuse a matching build.
The corpus check needs the system XML, pkg-config and wayland-scanner.
On Blood 0.0.23, Wayland 1.26.0 and wayland-protocols 1.50, 24 scanner
tests passed. Raw, client and server output matched reference metadata
for 64 files, 202 interfaces, 1,003 messages and 63 notices. Two runs of
each mode produced identical bytes. The test also built and ran a generated
bitfield consumer and checked the combined core and stable/staging catalog.
These counts describe metadata coverage. Live protocol coverage is narrower.
