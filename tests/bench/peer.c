// Independent libwayland baseline and socket-pair launcher. Only the client
// measures time, from the first measured send to the last checked response.
#define _POSIX_C_SOURCE 200809L
#include <assert.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include "echo-client.h"
#include "echo-server.h"

static struct wl_display *server;
static struct demo_echo_v1 *proxy;
static uint32_t sent, received;

static void echo(struct wl_client *c, struct wl_resource *r, uint32_t serial, const char *text) {
    (void)c;
    demo_echo_v1_send_reply(r, serial, text);
}

static void destroy(struct wl_client *c, struct wl_resource *r) {
    (void)c;
    wl_resource_destroy(r);
}

static void bind_echo(struct wl_client *c, void *data, uint32_t version, uint32_t id) {
    (void)data;
    static const struct demo_echo_v1_interface ops = { .echo = echo, .destroy = destroy };
    assert(version == 2);
    struct wl_resource *r = wl_resource_create(c, &demo_echo_v1_interface, version, id);
    assert(r);
    wl_resource_set_implementation(r, &ops, NULL, NULL);
}

static void disconnected(struct wl_listener *l, void *data) {
    (void)l;
    (void)data;
    wl_display_terminate(server);
}

static void serve(int fd) {
    server = wl_display_create();
    assert(server);
    struct wl_global *g = wl_global_create(server, &demo_echo_v1_interface, 2, NULL, bind_echo);
    struct wl_client *c = wl_client_create(server, fd);
    assert(g && c);
    struct wl_listener listener = { .notify = disconnected };
    wl_client_add_destroy_listener(c, &listener);
    wl_display_run(server);
    wl_global_destroy(g);
    wl_display_destroy(server);
}

static void reply(void *data, struct demo_echo_v1 *obj, uint32_t serial, const char *text) {
    (void)data;
    ++received;
    assert(received <= sent && serial == received && obj == proxy && !strcmp(text, "wayland"));
}

static void advertised(void *data, struct wl_registry *registry, uint32_t name,
                       const char *interface, uint32_t version) {
    (void)data;
    static const struct demo_echo_v1_listener listener = { .reply = reply };
    assert(!proxy && !strcmp(interface, demo_echo_v1_interface.name) && version == 2);
    proxy = wl_registry_bind(registry, name, &demo_echo_v1_interface, 2);
    assert(proxy && demo_echo_v1_add_listener(proxy, &listener, NULL) == 0);
}

static uint64_t now_ns(void) {
    struct timespec ts;
    assert(clock_gettime(CLOCK_MONOTONIC, &ts) == 0);
    return (uint64_t)ts.tv_sec * 1000000000 + ts.tv_nsec;
}

static void run(struct wl_display *display, unsigned batch, unsigned count) {
    const struct timespec timeout = { .tv_sec = 1 };
    sent = received = 0;
    while (sent < count) {
        for (unsigned i = 0; i < batch; i++)
            demo_echo_v1_echo(proxy, ++sent, "wayland");
        while (received < sent)
            assert(wl_display_dispatch_timeout(display, &timeout) > 0);
    }
}

static void measure(int fd, unsigned batch) {
    struct wl_display *display = wl_display_connect_to_fd(fd);
    assert(display);
    struct wl_registry *registry = wl_display_get_registry(display);
    static const struct wl_registry_listener listener = { .global = advertised };
    assert(registry && wl_registry_add_listener(registry, &listener, NULL) == 0);
    assert(wl_display_roundtrip(display) >= 0 && proxy);
    run(display, batch, 1024);
    uint64_t start = now_ns();
    run(display, batch, 8192);
    uint64_t elapsed = now_ns() - start;
    demo_echo_v1_destroy(proxy);
    assert(wl_display_roundtrip(display) >= 0);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    printf("%" PRIu64 "\n", elapsed);
}

// Each argument is either "C" or the corresponding Blood executable.
int main(int argc, char **argv) {
    assert(argc == 4 && (!strcmp(argv[3], "1") || !strcmp(argv[3], "32")));
    int pair[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, pair) == 0);
    pid_t server_pid = fork();
    assert(server_pid >= 0);
    if (!server_pid) {
        close(pair[0]);
        if (!strcmp(argv[2], "C")) { serve(pair[1]); return 0; }
        assert(dup2(pair[1], 3) == 3);
        if (pair[1] != 3) close(pair[1]);
        execl(argv[2], argv[2], "--fd3", (char *)NULL);
        _exit(127);
    }
    close(pair[1]);
    pid_t client_pid = fork();
    assert(client_pid >= 0);
    if (!client_pid) {
        if (!strcmp(argv[1], "C")) { measure(pair[0], (unsigned)atoi(argv[3])); return 0; }
        char fd[32];
        snprintf(fd, sizeof(fd), "%d", pair[0]);
        assert(setenv("WAYLAND_SOCKET", fd, 1) == 0);
        execl(argv[1], argv[1], argv[3], (char *)NULL);
        _exit(127);
    }
    close(pair[0]);
    int a, b;
    assert(waitpid(client_pid, &a, 0) == client_pid);
    assert(waitpid(server_pid, &b, 0) == server_pid);
    return !(WIFEXITED(a) && !WEXITSTATUS(a) && WIFEXITED(b) && !WEXITSTATUS(b));
}
