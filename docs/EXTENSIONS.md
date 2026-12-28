# Security context broker

`wlext` implements the server side of staging `wp_security_context_v1` on
Linux x86-64. It uses generated request decoders, the existing Wayland server
event loop and libc. Build a separate consumer workspace from the repo root.

```sh
out=$(mktemp -d)
xml="$(pkg-config --variable=pkgdatadir wayland-protocols)/staging/security-context/security-context-v1.xml"
./assemble.sh --server "$out/wlserver" "$xml"
cp -r extensions "$out/wlext"
cp -r tests/extensions "$out/extensions_test"
echo 'Workspace { members: ["wlserver","wlext","extensions_test"] }' > "$out/workspace.blood"
(cd "$out" && blood pkg lock && blood build extensions_test.main --dev -o check)
```

For an application, replace `extensions_test` with your package. Grant
`allow_ffi: true` to both dependencies and provide `wlserver.Native` and
`wlext.Native`. See the [consumer](../tests/extensions/main.blood) for the
event loop. Its policy trusts every direct connection on a private test
socket. Never use this policy on a shared display.

## Integration

1. Create one `wlext.Broker.new(wlext.Limits {})` per server. Defer
   `broker.close(mut host)` before the server closes.
2. Call `broker.handle(mut host,event)?` exactly once for **every** dispatched
   event in order. Skip other handlers when it returns true. The broker
   consumes request descriptors and handles its own readiness events.
3. On `.Connected(client)`, inspect `broker.identity(client)`. A present
   identity includes the issuer handle and optional sandbox engine, app ID
   and instance ID. Restrict these clients even when every field is absent.
   The broker records the identity before the connected event and forgets
   it on disconnect. Use `host.publish_for` for restricted globals. Anything
   published display-wide remains visible.
4. Only after independently authenticating a sandbox engine, call
   `broker.grant(mut host,client)?` once to publish its private manager.
   A missing identity alone proves nothing. The broker rejects grants to
   contextual peers. Never publish this manager display-wide. The returned
   global can be removed with `host.remove`, which leaves existing bindings
   intact. Metadata is issuer-supplied and requires application policy.

## Lifetime and limits

Supply a listening AF_UNIX stream socket with O_NONBLOCK already set and
a pollable lifetime descriptor such as a pipe read end. After transfer,
close your copies and keep only the writer. The issuer must never change
shared socket flags or race the broker for accepts. The broker checks
SO_ACCEPTCONN and flags at creation and again before accepting. A commit
activates the listener. Destroying an uncommitted object cancels it.
Committed listeners survive object destruction and issuer disconnect.
Hangup stops new accepts while established peers keep their identities.
The issuer owns cleanup of any filesystem socket path.

Default limits are 32 contexts, 128 concurrent contextual peers and 1024
bytes per metadata field. Contexts occupy a slot until both the protocol
object and listener are gone. Excess contexts disconnect the issuer.
Excess connections are closed before attachment. Duplicate fields,
oversized fields and reuse after commit produce protocol errors. Configure
server request limits separately and propagate dispatch or broker failures.

Run `tests/extensions.sh --dev` or `tests/extensions.sh --release` with
Python 3 and the system Wayland XML installed. The independent wire peer
sends SCM_RIGHTS over private Unix sockets, checks registry visibility and
protocol errors, exercises lifetime and limits, and compares open descriptor
counts in procfs under a 64-descriptor soft limit.

The SDK assembler can include the broker with the usual compositor modules.
Run `SDK_SECURITY_CONTEXT=1 scripts/sdk.sh --server-only NEW_DIR`.
This adds the XML and wlext package without granting any application access.
The standard demo has no issuer policy and never publishes this manager.
