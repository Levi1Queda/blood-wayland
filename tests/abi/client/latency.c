// Measure only checked wl_display_roundtrip calls. The private server runs
// the installed libwayland-server event loop on the same CPU as the client.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <sys/stat.h>
#include <assert.h>
#include <inttypes.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client-core.h>
#include <wayland-server-core.h>

static uint64_t now(void) {
    struct timespec t;
    assert(clock_gettime(CLOCK_MONOTONIC, &t) == 0);
    return (uint64_t)t.tv_sec * 1000000000 + t.tv_nsec;
}

static void disconnected(struct wl_listener *listener, void *data) {
    (void)listener;
    (void)data;
    _exit(0);
}

int main(int argc, char **argv) {
    assert(argc == 3);
    Dl_info info;
    struct stat expected, loaded;
    assert(dladdr((void *)wl_display_roundtrip, &info));
    assert(stat(argv[2], &expected) == 0 && stat(info.dli_fname, &loaded) == 0);
    assert(expected.st_dev == loaded.st_dev && expected.st_ino == loaded.st_ino);
    char path[108];
    int n = snprintf(path, sizeof path, "%s/bench-socket", argv[1]);
    assert(n > 0 && (size_t)n < sizeof path);
    struct wl_display *host = wl_display_create();
    assert(host && wl_display_add_socket(host, path) == 0);
    pid_t pid = fork();
    assert(pid >= 0);
    if (pid == 0) {
        alarm(10);
        struct wl_listener listener = { .notify = disconnected };
        // Exit on client teardown, including an assertion in the parent.
        struct wl_event_loop *loop = wl_display_get_event_loop(host);
        assert(wl_event_loop_dispatch(loop, 3000) == 0);
        struct wl_list *clients = wl_display_get_client_list(host);
        assert(wl_list_length(clients) == 1);
        wl_client_add_destroy_listener(wl_client_from_link(clients->next), &listener);
        wl_display_run(host);
        _exit(1);
    }
    struct wl_display *d = wl_display_connect(path);
    assert(d);
    for (int i = 0; i < 1024; i++) assert(wl_display_roundtrip(d) >= 0);
    uint64_t start = now();
    for (int i = 0; i < 8192; i++) assert(wl_display_roundtrip(d) >= 0);
    uint64_t elapsed = now() - start;
    assert(!wl_display_get_error(d));
    wl_display_disconnect(d);
    int status;
    assert(waitpid(pid, &status, 0) == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0);
    wl_display_destroy(host);
    printf("%" PRIu64 "\n", elapsed);
}
