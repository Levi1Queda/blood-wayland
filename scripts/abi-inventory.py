#!/usr/bin/env python3
"""Inventory the installed libwayland 1.26.0 ABI without loading its DSOs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shlex
import subprocess
import sys
import xml.etree.ElementTree as ET

VERSION = "1.26.0"
HEADERS = {
    "client": ["wayland-client.h"],
    "server": ["wayland-server.h"],
    "cursor": ["wayland-cursor.h"],
    # The umbrella EGL header also pulls in the entire client API.
    "egl": ["wayland-egl-core.h", "wayland-egl-backend.h"],
}
CLIENT = {
    "wl_buffer_interface", "wl_callback_interface", "wl_compositor_interface",
    "wl_display_cancel_read", "wl_display_connect", "wl_display_connect_to_fd",
    "wl_display_disconnect", "wl_display_dispatch", "wl_display_dispatch_pending",
    "wl_display_dispatch_pending_single", "wl_display_flush", "wl_display_get_error",
    "wl_display_get_fd", "wl_display_get_protocol_error", "wl_display_interface",
    "wl_display_prepare_read", "wl_display_read_events", "wl_display_roundtrip",
    "wl_proxy_add_listener", "wl_proxy_destroy", "wl_proxy_get_class",
    "wl_proxy_get_display", "wl_proxy_get_id", "wl_proxy_get_interface",
    "wl_proxy_get_listener", "wl_proxy_get_tag", "wl_proxy_get_user_data",
    "wl_proxy_marshal_array", "wl_proxy_marshal_array_constructor",
    "wl_proxy_marshal_array_constructor_versioned",
    "wl_proxy_get_version", "wl_proxy_marshal_array_flags", "wl_proxy_marshal_flags",
    "wl_proxy_set_tag", "wl_proxy_set_user_data", "wl_region_interface",
    "wl_registry_interface", "wl_shm_interface", "wl_shm_pool_interface",
    "wl_surface_interface",
}
INLINE = {
    "wl_buffer_add_listener", "wl_buffer_destroy", "wl_callback_add_listener",
    "wl_callback_destroy", "wl_callback_get_user_data", "wl_compositor_create_region",
    "wl_compositor_create_surface", "wl_compositor_destroy", "wl_compositor_get_version",
    "wl_display_get_registry", "wl_display_get_version", "wl_display_sync",
    "wl_region_add", "wl_region_destroy", "wl_region_subtract",
    "wl_registry_add_listener", "wl_registry_bind", "wl_registry_destroy",
    "wl_registry_get_user_data", "wl_registry_get_version", "wl_registry_set_user_data",
    "wl_shm_add_listener", "wl_shm_create_pool", "wl_shm_destroy",
    "wl_shm_pool_create_buffer", "wl_shm_pool_destroy", "wl_surface_attach",
    "wl_surface_commit", "wl_surface_damage", "wl_surface_damage_buffer",
    "wl_surface_destroy", "wl_surface_frame", "wl_surface_get_user_data",
    "wl_surface_get_version", "wl_surface_set_buffer_scale", "wl_surface_set_buffer_transform",
    "wl_surface_set_input_region", "wl_surface_set_opaque_region", "wl_surface_set_user_data",
}
EGL = {
    "wl_egl_window_create", "wl_egl_window_resize",
    "wl_egl_window_get_attached_size", "wl_egl_window_destroy",
}
BASELINE = Path(__file__).resolve().parents[1] / "tests/abi/client/reference.sha256"


def output(*args, source=None):
    return subprocess.check_output(args, input=source, text=True).strip()


def require(condition, message):
    if not condition:
        sys.exit(message)


def symbols(path, imports=False):
    result = {}
    for line in output("readelf", "-W", "--dyn-syms", path).splitlines():
        fields = line.split()
        if len(fields) < 8 or fields[4] not in ("GLOBAL", "WEAK"):
            continue
        _, _, size, kind, _, _, section, symbol = fields[:8]
        if (section == "UND") != imports or not symbol.startswith("wl_"):
            continue
        name, _, version = symbol.partition("@")
        require(name not in result, f"{path}: multiple versions of {name}")
        require(kind in ("FUNC", "OBJECT"), f"{path}: {name} has type {kind}")
        result[name] = {"kind": kind, "elf_version": version or None}
        if kind == "OBJECT" and not imports:
            result[name]["bytes"] = int(size)
    return result


def dynamic(path, soname):
    data = output("readelf", "-W", "-d", path)
    require(re.findall(r"\(SONAME\).*?\[(.*?)\]", data) == [soname],
            f"{path}: expected SONAME {soname}")
    return sorted(re.findall(r"\(NEEDED\).*?\[(.*?)\]", data))


def references(node):
    ref = node.get("referencedDecl", {})
    if ref.get("kind") in ("FunctionDecl", "VarDecl") and ref["name"].startswith("wl_"):
        yield ref["name"]
    for child in node.get("inner", []):
        yield from references(child)


def headers(package, files):
    flags = shlex.split(output("pkg-config", "--cflags", package))
    clang = ["clang", "-std=c11", "-x", "c", *flags, "-fsyntax-only", "-", "-Xclang"]
    source = "#include <wayland-version.h>\n" + "".join(f"#include <{f}>\n" for f in files)
    source += """
#if WAYLAND_VERSION_MAJOR != 1 || WAYLAND_VERSION_MINOR != 26 || WAYLAND_VERSION_MICRO != 0
#error Expected Wayland 1.26.0 headers
#endif
"""
    tree = json.loads(output(*clang, "-ast-dump=json", source=source))
    declarations, inline, typedefs, records = {}, {}, {}, {}
    for node in tree["inner"]:
        name = node.get("name", "")
        if not name.startswith("wl_"):
            continue
        kind = node["kind"]
        if kind == "TypedefDecl":
            typedefs[name] = node["type"]["qualType"]
        elif kind == "RecordDecl" and node.get("completeDefinition"):
            records[name] = [{"name": f["name"], "type": f["type"]["qualType"]}
                             for f in node["inner"] if f["kind"] == "FieldDecl"]
        elif kind in ("FunctionDecl", "VarDecl"):
            entry = {"signature": node["type"]["qualType"],
                     "variadic": node.get("variadic", False)}
            if node.get("inline"):
                inline[name] = dict(entry, requires=sorted(set(references(node))))
            else:
                declarations[name] = entry

    layouts = {}
    dump = output(*clang, "-fdump-record-layouts-complete", source=source)
    for block in dump.split("*** Dumping AST Record Layout"):
        start = re.match(r"\s*0 \| (struct|union) (wl_\w+)\n", block)
        if not start:
            continue
        tag, name = start.groups()
        size, alignment = re.search(r"sizeof=(\d+), align=(\d+)", block).groups()
        # Only immediate fields, ignoring nested struct expansions.
        offsets = re.findall(r"^\s*(\d+) \|   \S", block, re.M)
        for field, offset in zip(records[name], offsets, strict=True):
            field["offset"] = int(offset)
        layouts[name] = {"kind": tag, "size": int(size), "alignment": int(alignment),
                         "fields": records[name]}
    require(layouts.keys() == records.keys(), f"{package}: incomplete record layouts")
    return declarations, inline, typedefs, layouts


def fraction(targets, names):
    return f"{len(targets.intersection(names))}/{len(names)}"


def inventory(lib, files, versions):
    package = f"wayland-{lib}"
    pc = output("pkg-config", "--modversion", package)
    # wayland-egl has an independent pkg-config version.
    expected = "18.1.0" if lib == "egl" else VERSION
    require(pc == expected, f"{package}: expected {expected}, found {pc}")
    soname = f"lib{package}.so.{1 if lib == 'egl' else 0}"
    path = Path(output("pkg-config", "--variable=libdir", package)) / soname
    needed = dynamic(path, soname)
    exports = symbols(path)
    decls, inline, typedefs, layouts = headers(package, files)
    require(exports.keys() == decls.keys(),
            f"{package}: ELF/header mismatch {sorted(exports.keys() ^ decls.keys())}")
    for name, entry in exports.items():
        entry.update(decls[name])
        if entry["kind"] == "OBJECT":
            require(entry["bytes"] == layouts["wl_interface"]["size"],
                    f"{package}: {name} layout mismatch")
            entry["protocol_version"] = versions[name.removesuffix("_interface")]

    # Keep the ABI fingerprint independent of paths, code addresses, compiler
    # output sizes, distribution linkage and the set of tests in this tree.
    abi = dict(soname=soname, exports=exports, inline=inline, layouts=layouts, typedefs=typedefs)
    fingerprint = hashlib.sha256(json.dumps(abi, sort_keys=True).encode()).hexdigest()
    targets = {"client": CLIENT, "egl": EGL}.get(lib, set())
    helpers = INLINE if lib == "client" else set()
    require(targets <= exports.keys() and helpers <= inline.keys(), f"{lib}: missing test targets")
    test = {"client": "tests/client-abi.sh", "egl": "tests/egl-abi.sh"}.get(lib)
    for name, entry in (exports | inline).items():
        entry["test"] = test if name in targets or name in helpers else None
    funcs = {k for k, v in exports.items() if v["kind"] == "FUNC"}
    variadic = {k for k in funcs if exports[k]["variadic"]}
    counts = dict(exports=fraction(targets, exports), functions=fraction(targets, funcs),
                  variadic=fraction(targets, variadic), data=fraction(targets, exports.keys() - funcs),
                  inline=fraction(helpers, inline))
    return dict(abi, abi_sha256=fingerprint, pkg_config=pc, headers=files, needed=needed,
                test_targets=counts, untargeted=sorted(exports.keys() - targets))


def compare(client, library, consumer):
    needed = dynamic(library, client["soname"])
    require(not any("wayland" in dep for dep in needed) and not symbols(library, imports=True),
            f"{library}: unexpected Wayland dependency")
    actual = symbols(library)
    imports = symbols(consumer, imports=True)
    for path, entries in ((library, actual), (consumer, imports)):
        require(entries.keys() == CLIENT,
                f"{path}: missing {sorted(CLIENT - entries.keys())}, "
                f"unexpected {sorted(entries.keys() - CLIENT)}")
        for name, fields in entries.items():
            reference = client["exports"][name]
            require(all(reference[key] == value for key, value in fields.items()),
                    f"{path}: incompatible symbol {name} {fields}")
    client["experiment"] = dict(exports=sorted(actual), needed=needed,
                                missing=sorted(client["exports"].keys() - actual.keys()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--summary", action="store_true", help="print fractions instead of JSON")
    parser.add_argument("--check", action="store_true", help="compare frozen ABI fingerprints")
    parser.add_argument("--client-only", action="store_true")
    parser.add_argument("--client-so", type=Path)
    parser.add_argument("--consumer", type=Path)
    args = parser.parse_args()
    require(bool(args.client_so) == bool(args.consumer), "pass --client-so and --consumer together")
    require(platform.system() == "Linux" and platform.machine() == "x86_64", "Linux x86-64 only")
    os.environ["LC_ALL"] = "C"
    xml = Path(output("pkg-config", "--variable=pkgdatadir", "wayland-client")) / "wayland.xml"
    versions = {i.get("name"): int(i.get("version")) for i in ET.parse(xml).findall("interface")}
    libs = {lib: inventory(lib, files, versions) for lib, files in HEADERS.items()
            if lib == "client" or not args.client_only}
    if args.client_so:
        compare(libs["client"], args.client_so, args.consumer)
    if args.check:
        pinned = {name: digest for digest, name in
                  (line.split() for line in BASELINE.read_text().splitlines())}
        for name, entry in libs.items():
            require(entry["abi_sha256"] == pinned.get(name),
                    f"{name}: ABI differs from {BASELINE.name}, got {entry['abi_sha256']}")
    if args.summary:
        for name, entry in libs.items():
            counts = " ".join(f"{k}={v}" for k, v in entry["test_targets"].items())
            print(f"{entry['soname']} {VERSION} test targets {counts} sha256={entry['abi_sha256']}")
        if args.client_so:
            experiment = libs["client"]["experiment"]
            print("Blood exports:", " ".join(experiment["exports"]))
            print("Blood DT_NEEDED:", " ".join(experiment["needed"]))
            print("Missing client exports:", " ".join(experiment["missing"]))
    else:
        print(json.dumps(dict(version=VERSION, target="linux-x86_64", libraries=libs),
                         sort_keys=True, indent=2))


if __name__ == "__main__":
    main()
