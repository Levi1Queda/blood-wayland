// Inverse interoperability check using the stock Wayland client scanner.
#define _POSIX_C_SOURCE 200809L
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>
#include <wayland-client.h>
#include "echo-client.h"

static struct demo_echo_v1 *peer;
static unsigned replies, transfers;
static uint32_t echo_name;

static void reply(void *data, struct demo_echo_v1 *obj, uint32_t serial, const char *text) {
    (void)data;
    assert(obj == peer && serial == replies + 1);
    assert(!strcmp(text, replies ? "" : "olá, Blood"));
    ++replies;
}

static void transferred(void *data, struct demo_echo_v1 *obj,
                        struct demo_echo_v1 *source, struct wl_array *payload, int32_t fd) {
    (void)data;
    char bytes[3];
    assert(obj == peer && source == peer && payload->size == 3);
    assert(!memcmp(payload->data, "abc", 3));
    assert(pread(fd, bytes, 3, 0) == 3 && !memcmp(bytes, "xyz", 3));
    assert(close(fd) == 0);
    transfers++;
}

static void advertised(void *data, struct wl_registry *registry, uint32_t name,
                       const char *interface, uint32_t version) {
    (void)data;
    static const struct demo_echo_v1_listener listener = { .reply = reply, .transferred = transferred };
    if (strcmp(interface, demo_echo_v1_interface.name)) return;
    assert(version == 2 && !peer);
    echo_name = name;
    peer = wl_registry_bind(registry, name, &demo_echo_v1_interface, 2);
    assert(peer && demo_echo_v1_add_listener(peer, &listener, NULL) == 0);
}

static void removed(void *data, struct wl_registry *registry, uint32_t name) {
    (void)data;
    (void)registry;
    (void)name;
}

int main(int argc, char **argv) {
    assert(argc == 2);
    int pair[2], other[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, pair) == 0);
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, other) == 0);
    pid_t child = fork();
    assert(child >= 0);
    if (!child) {
        close(pair[0]);
        close(other[0]);
        assert(dup2(pair[1], 3) == 3);
        if (pair[1] != 3) close(pair[1]);
        assert(dup2(other[1], 4) == 4);
        if (other[1] != 4) close(other[1]);
        execl(argv[1], argv[1], "--fd3", "--fd4", (char *)NULL);
        _exit(127);
    }
    close(pair[1]);
    close(other[1]);
    struct wl_display *display = wl_display_connect_to_fd(pair[0]);
    assert(display);
    struct wl_registry *r = wl_display_get_registry(display);
    static const struct wl_registry_listener listener = { advertised, removed };
    assert(wl_registry_add_listener(r, &listener, NULL) == 0);
    assert(wl_display_roundtrip(display) >= 0 && peer);
    // A string that cannot be converted to Blood str must affect only its peer.
    struct demo_echo_v1 *good = peer;
    peer = NULL;
    struct wl_display *bad = wl_display_connect_to_fd(other[0]);
    assert(bad);
    struct wl_registry *bad_registry = wl_display_get_registry(bad);
    assert(bad_registry && wl_registry_add_listener(bad_registry, &listener, NULL) == 0);
    assert(wl_display_roundtrip(bad) >= 0 && peer);
    demo_echo_v1_echo(peer, 1, "\xff");
    assert(wl_display_dispatch(bad) < 0);
    wl_proxy_destroy((struct wl_proxy *)peer);
    wl_registry_destroy(bad_registry);
    wl_display_disconnect(bad);
    peer = good;
    FILE *file = tmpfile();
    assert(file && fwrite("xyz", 1, 3, file) == 3 && fflush(file) == 0);
    struct wl_array payload = { .size = 3, .alloc = 3, .data = "abc" };
    // A second resource can expire before the server handles the transfer.
    struct demo_echo_v1 *temp = wl_registry_bind(r, echo_name, &demo_echo_v1_interface, 2);
    assert(temp);
    demo_echo_v1_transfer(peer, temp, &payload, fileno(file));
    demo_echo_v1_destroy(temp);
    demo_echo_v1_transfer(peer, peer, &payload, fileno(file));
    assert(fclose(file) == 0);
    demo_echo_v1_clear(peer);
    demo_echo_v1_echo(peer, 1, "olá, Blood");
    demo_echo_v1_echo(peer, 2, "");
    while (replies < 2 || transfers < 1) assert(wl_display_dispatch(display) >= 0);
    demo_echo_v1_destroy(peer);
    assert(wl_display_flush(display) >= 0);
    wl_registry_destroy(r);
    wl_display_disconnect(display);
    int status;
    assert(waitpid(child, &status, 0) == child && WIFEXITED(status) && !WEXITSTATUS(status));
    puts("echo: invalid UTF-8 isolated, surviving C client -> Blood server, replies=2");
}
