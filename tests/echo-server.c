// Independent peer. Only this reference server uses generated C code.
#define _POSIX_C_SOURCE 200809L
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>
#include <wayland-server.h>
#include "echo-server.h"

static struct wl_display *display;
static struct wl_global *global;
static int reject;
static unsigned expected, requests, clears, destroys, binds, transfers;

static void echo(struct wl_client *client, struct wl_resource *resource,
                 uint32_t serial, const char *text) {
    (void)client;
    assert(requests < 2 && serial == requests + 1);
    assert(!strcmp(text, requests ? "segunda" : "água 🌊"));
    demo_echo_v1_send_reply(resource, serial, text);
    if (++requests == 2)
        wl_global_remove(global);
}

static void destroy(struct wl_client *client, struct wl_resource *resource) {
    (void)client;
    destroys++;
    wl_resource_destroy(resource);
}

static void clear(struct wl_client *client, struct wl_resource *resource) {
    (void)client;
    assert(wl_resource_get_version(resource) >= 2);
    clears++;
}

static void transfer(struct wl_client *client, struct wl_resource *resource,
                     struct wl_resource *source, struct wl_array *data, int32_t fd) {
    static const unsigned char expected_bytes[] = {0, 42, 255, 0, 7};
    unsigned char bytes[sizeof expected_bytes];
    assert(source == resource && data->size == sizeof bytes);
    assert(!memcmp(data->data, expected_bytes, sizeof bytes));
    assert(pread(fd, bytes, sizeof bytes, 0) == (ssize_t)sizeof bytes);
    assert(!memcmp(bytes, expected_bytes, sizeof bytes));
    assert(pwrite(fd, "X", 1, 2) == 1);
    demo_echo_v1_send_transferred(resource, source, data, fd);
    assert(close(fd) == 0);
    struct wl_resource *child = wl_resource_create(client, &demo_child_v1_interface, 2, 0);
    assert(child);
    demo_echo_v1_send_child(resource, child);
    demo_child_v1_send_done(child, 42);
    wl_resource_destroy(child);
    transfers++;
}

static void bind_echo(struct wl_client *client, void *data, uint32_t version, uint32_t id) {
    (void)data;
    static const struct demo_echo_v1_interface ops = { echo, destroy, clear, transfer };
    assert(version == expected);
    binds++;
    struct wl_resource *r = wl_resource_create(client, &demo_echo_v1_interface, version, id);
    assert(r);
    wl_resource_set_implementation(r, &ops, NULL, NULL);
    if (reject) wl_resource_post_error(r, 37, "test rejection");
}

static void disconnected(struct wl_listener *listener, void *data) {
    (void)listener;
    (void)data;
    wl_display_terminate(display);
}

// Usage: echo-server CLIENT ADVERTISED CLIENT_MAX. Version 0 simulates a stalled peer.
int main(int argc, char **argv) {
    assert(argc == 4);
    int pair[2];
    assert(socketpair(AF_UNIX, SOCK_STREAM, 0, pair) == 0);
    unsigned advertised = atoi(argv[2]), ceiling = atoi(argv[3]);
    reject = ceiling == 0;
    if (reject) ceiling = 1;
    expected = advertised < ceiling ? advertised : ceiling;
    pid_t child = fork();
    assert(child >= 0);
    if (!child) {
        close(pair[0]);
        char fd[32];
        snprintf(fd, sizeof(fd), "%d", pair[1]);
        if (reject) {
            assert(dup2(pair[1], 3) == 3);
            if (pair[1] != 3) close(pair[1]);
        } else assert(setenv("WAYLAND_SOCKET", fd, 1) == 0);
        execl(argv[1], argv[1], argv[2], argv[3], (char *)NULL);
        _exit(127);
    }
    close(pair[1]);
    if (advertised) {
        display = wl_display_create();
        assert(display);
        global = wl_global_create(display, &demo_echo_v1_interface, advertised, NULL, bind_echo);
        assert(global);
        struct wl_client *client = wl_client_create(display, pair[0]);
        assert(client);
        struct wl_listener listener = { .notify = disconnected };
        wl_client_add_destroy_listener(client, &listener);
        wl_display_run(display);
        wl_global_destroy(global);
        wl_display_destroy(display);
    }
    int status;
    assert(waitpid(child, &status, 0) == child);
    if (!advertised) close(pair[0]);
    if (!WIFEXITED(status) || WEXITSTATUS(status)) {
        fprintf(stderr, "Blood client failed, wait status %d\n", status);
        return 1;
    }
    if (reject) {
        assert(binds == 1 && !requests);
        puts("protocol error: fd, interface, object ID and code verified");
    } else if (advertised) {
        assert(binds == 1 && requests == 2 && clears == (expected == 2) && destroys == 1);
        assert(transfers == (expected == 2));
        printf("echo: server=%u client=%u bound=%u replies=2 clear=%u destroy=1\n",
               advertised, ceiling, expected, clears);
    } else puts("stalled peer: client deadline reached");
    return 0;
}
