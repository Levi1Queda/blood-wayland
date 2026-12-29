// A single-window Wayland peer for CI. Verify actual shared memory, drive a
// resize, and retain the last buffer through a ping after surface destruction.
#define _POSIX_C_SOURCE 200809L
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>
#include <wayland-server.h>
#include "xdg-server.h"

static struct wl_display *display;
static struct wl_resource *wm, *surface, *role, *top, *callback, *attached, *busy;
static const int widths[] = { 320, 641 }, heights[] = { 180, 361 };
static int cancel_frame;
static unsigned frames, acks, pongs, damaged, detached, destroyed;

static void configure(void) {
    struct wl_array states = {0};
    xdg_toplevel_send_configure(top, widths[frames], heights[frames], &states);
    xdg_surface_send_configure(role, 100 + frames);
}

static void check_pixels(void) {
    int w = widths[frames], h = heights[frames];
    struct wl_shm_buffer *shm = wl_shm_buffer_get(attached);
    assert(shm && wl_shm_buffer_get_format(shm) == WL_SHM_FORMAT_XRGB8888);
    assert(wl_shm_buffer_get_width(shm) == w && wl_shm_buffer_get_height(shm) == h);
    assert(wl_shm_buffer_get_stride(shm) == w * 4);
    wl_shm_buffer_begin_access(shm);
    const uint8_t *pixels = wl_shm_buffer_get_data(shm);
    const uint8_t *sun = pixels + ((h * 149 / 360) * w + w/2) * 4;
    assert(sun[2] > 220 && sun[0] < 190 && pixels[2] < 120);
    wl_shm_buffer_end_access(shm);
}

static void commit(struct wl_client *client, struct wl_resource *resource) {
    (void)client;
    assert(resource == surface && top && !detached);
    if (!acks) {
        assert(!attached && !callback);
        xdg_wm_base_send_ping(wm, 42);
        configure();
        return;
    }
    if (!attached) {
        assert(frames == 2 && busy);
        detached++;
        return;
    }
    if (busy) {
        assert(busy != attached);
        wl_buffer_send_release(busy);
    }
    busy = attached;
    assert(frames < 2 && pongs == 1 && acks == frames+1 && damaged == acks && callback);
    check_pixels();
    frames++;
    if (!cancel_frame || frames == 1) {
        wl_callback_send_done(callback, frames);
        wl_resource_destroy(callback);
        callback = NULL;
    }
    if (frames == 1) configure();
    else xdg_toplevel_send_close(top);
}

static void attach(struct wl_client *c, struct wl_resource *r, struct wl_resource *b,
                   int32_t x, int32_t y) {
    assert(c && r == surface && !x && !y && acks);
    attached = b;
}

static void damage(struct wl_client *c, struct wl_resource *r, int32_t x, int32_t y,
                   int32_t w, int32_t h) {
    assert(c && r == surface && !x && !y && frames < 2);
    assert(w == widths[frames] && h == heights[frames]);
    damaged++;
}

static void frame(struct wl_client *c, struct wl_resource *r, uint32_t id) {
    assert(r == surface && !callback);
    callback = wl_resource_create(c, &wl_callback_interface, 1, id);
    assert(callback);
}

static void destroy(struct wl_client *c, struct wl_resource *r) {
    struct wl_resource *order[] = { top, role, surface, wm };
    assert(c && detached && destroyed < 4 && r == order[destroyed]);
    if (r == surface) {
        assert(busy);
        if (cancel_frame) {
            assert(callback);
            wl_resource_destroy(callback);
            callback = NULL;
        }
        xdg_wm_base_send_ping(wm, 43);
    }
    if (r == wm) assert(pongs == 2 && !busy);
    destroyed++;
    wl_resource_destroy(r);
}

static void create_surface(struct wl_client *c, struct wl_resource *r, uint32_t id) {
    static const struct wl_surface_interface ops = {
        .attach=attach, .damage=damage, .frame=frame, .commit=commit, .destroy=destroy
    };
    surface = wl_resource_create(c, &wl_surface_interface, wl_resource_get_version(r), id);
    assert(surface);
    wl_resource_set_implementation(surface, &ops, NULL, NULL);
}

static void title(struct wl_client *c, struct wl_resource *r, const char *text) {
    assert(c && r == top && strlen(text));
}

static void get_top(struct wl_client *c, struct wl_resource *r, uint32_t id) {
    static const struct xdg_toplevel_interface ops = { .set_title=title, .destroy=destroy };
    assert(r == role);
    top = wl_resource_create(c, &xdg_toplevel_interface, 1, id);
    assert(top);
    wl_resource_set_implementation(top, &ops, NULL, NULL);
}

static void ack(struct wl_client *c, struct wl_resource *r, uint32_t serial) {
    assert(c && r == role && serial == 100+acks);
    acks++;
}

static void get_role(struct wl_client *c, struct wl_resource *r, uint32_t id,
                     struct wl_resource *s) {
    static const struct xdg_surface_interface ops = {
        .get_toplevel=get_top, .ack_configure=ack, .destroy=destroy
    };
    assert(r == wm && s == surface);
    role = wl_resource_create(c, &xdg_surface_interface, 1, id);
    assert(role);
    wl_resource_set_implementation(role, &ops, NULL, NULL);
}

static void pong(struct wl_client *c, struct wl_resource *r, uint32_t serial) {
    assert(c && r == wm);
    if (pongs == 0) {
        assert(serial == 42);
    } else {
        assert(pongs == 1 && serial == 43 && destroyed == 3 && busy);
        wl_buffer_send_release(busy);
        busy = NULL;
    }
    pongs++;
}

static void bind_global(struct wl_client *c, void *data, uint32_t version, uint32_t id) {
    static const struct wl_compositor_interface comp = { .create_surface=create_surface };
    static const struct xdg_wm_base_interface shell = {
        .get_xdg_surface=get_role, .pong=pong, .destroy=destroy
    };
    if (data) {
        wm = wl_resource_create(c, &xdg_wm_base_interface, version, id);
        assert(wm);
        wl_resource_set_implementation(wm, &shell, NULL, NULL);
    } else {
        struct wl_resource *r = wl_resource_create(c, &wl_compositor_interface, version, id);
        assert(r);
        wl_resource_set_implementation(r, &comp, NULL, NULL);
    }
}

static void disconnect_client(struct wl_listener *l, void *data) {
    (void)l;
    (void)data;
    wl_display_terminate(display);
}

int main(int argc, char **argv) {
    int fd[2], status;
    cancel_frame = argc == 3 && strcmp(argv[2], "--cancel-frame") == 0;
    assert((argc == 2 || cancel_frame) && socketpair(AF_UNIX, SOCK_STREAM, 0, fd) == 0);
    pid_t child = fork();
    assert(child >= 0);
    if (!child) {
        close(fd[0]);
        char value[32];
        snprintf(value, sizeof(value), "%d", fd[1]);
        assert(setenv("WAYLAND_SOCKET", value, 1) == 0);
        execl(argv[1], argv[1], (char *)NULL);
        _exit(127);
    }
    close(fd[1]);
    display = wl_display_create();
    assert(display && wl_display_init_shm(display) == 0);
    assert(wl_global_create(display, &wl_compositor_interface, 4, NULL, bind_global));
    assert(wl_global_create(display, &xdg_wm_base_interface, 1, display, bind_global));
    struct wl_client *client = wl_client_create(display, fd[0]);
    assert(client);
    struct wl_listener listener = { .notify=disconnect_client };
    wl_client_add_destroy_listener(client, &listener);
    wl_display_run(display);
    wl_display_destroy(display);
    assert(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0);
    assert(destroyed == 4 && frames == 2 && detached == 1 && pongs == 2);
    puts("window: ping, resize, SHM pixels, delayed releases and close verified");
}
