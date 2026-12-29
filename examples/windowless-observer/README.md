# A windowless Wayland observer in Blood

Read a window title and four workspace names without opening a window. Tested on Linux x86-64 with Blood 0.0.23 and [blood-wayland 0.1.5](https://github.com/Levi1Queda/blood-wayland/tree/v0.1.5). Use the [SDK build prerequisites](https://github.com/Levi1Queda/blood-wayland/tree/v0.1.5#quick-start), Bash, GNU coreutils and a wayland-protocols installation with ext-workspace and ext-foreign-toplevel-list.

From this folder in a full SDK checkout, with Blood 0.0.23 on PATH, run the following. For a shallow checkout missing the release commit, pass a separate checkout of v0.1.5 in place of `../..`.

```sh
BLOOD_TOOLCHAIN=local ./run.sh ../..
```

The runner exports the exact release commit into a temporary workspace. It generates typed bindings using an additional XML via SDK_EXTRA_XML. It starts the SDK's private software compositor, maps a sample window, waits for the first capture and runs [a separate observer](observer/main.blood). The observer uses libwayland-client and opens no window. The script clears the inherited display variables and uses a temporary runtime directory.

Expected output after the build

```text
frame 768x480 XRGB8888
workspaces: 1, 2, 3, 4
window: Wayland in Blood
```

This checks initial events for a fixed fixture with one window and four workspaces. Real compositors choose which globals to expose. A general client would track handles, done events, changes and removals. This example does not exercise activation, virtual devices or COSMIC.
