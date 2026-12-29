# Bundled protocol definitions

The wlr XML files are inputs to the SDK's existing scanner. Each file
retains its copyright and permission notice. The 0.1.5 output management,
output power and foreign toplevel management inputs come from
[wlr-protocols b010a03](https://github.com/swaywm/wlr-protocols/tree/b010a03648b88d143236de193bddbfea0c08bc84/unstable).
The management XMLs mark the documented terminal `finished` events with
`type="destructor"` so both generated runtimes retire their handles.
The wire opcodes and signatures are unchanged. The layer-shell definition
predates this addition.

The other XMLs come from the installed wayland-protocols package.
[Client](client.list) and [server](server.list) lists are relative to
its pkgdatadir. Generating bindings does not activate a protocol.
