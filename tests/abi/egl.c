// Independent ABI consumer. Build once with the system headers and linker,
// then run the same executable against each library in a private process.
#include <assert.h>
#include <stddef.h>
#include <stdio.h>
#include <wayland-egl.h>
#include <wayland-egl-backend.h>

_Static_assert(WL_EGL_WINDOW_VERSION == 3, "expected EGL window v3");
_Static_assert(sizeof(struct wl_egl_window) == 64, "expected Linux LP64");
_Static_assert(offsetof(struct wl_egl_window, surface) == 56, "surface offset");
_Static_assert(offsetof(struct wl_egl_window, width) == 8, "pending geometry");
_Static_assert(offsetof(struct wl_egl_window, attached_width) == 24, "attachment");
_Static_assert(offsetof(struct wl_egl_window, driver_private) == 32, "driver");
_Static_assert(offsetof(struct wl_egl_window, resize_callback) == 40, "resize");
_Static_assert(offsetof(struct wl_egl_window, destroy_window_callback) == 48, "destroy");
static int calls, destroyed;

static void resize(struct wl_egl_window *w, void *p) {
    assert(p == &calls && w->driver_private == p);
    printf("resize %d %d %d %d\n", w->width, w->height, w->dx, w->dy);
    w->attached_width = w->width;
    w->attached_height = w->height;
    calls++;
}

static void destroy(void *p) {
    assert(p == &calls);
    destroyed++;
}

struct driver {
    struct wl_egl_window *window;
    int resized, destroyed;
};

static void resize_once(struct wl_egl_window *w, void *data) {
    struct driver *d = data;
    assert(w == d->window && w->driver_private == d);
    assert(!d->resized && !d->destroyed);
    assert(w->width == 101 && w->height == 55 && w->dx == -1 && w->dy == 2);
    w->attached_width = 99;
    w->attached_height = 51;
    w->resize_callback = NULL;
    d->resized++;
}

static void on_destroy(void *data) {
    struct driver *d = data;
    struct wl_egl_window *w = d->window;
    assert(!d->destroyed && w->version == 3 && w->driver_private == d);
    assert(w->width == 107 && w->height == 60);
    assert(w->attached_width == (d->resized ? 99 : 0));
    d->window = NULL;
    d->destroyed++;
}

static void callbacks(struct wl_surface *s, int with_resize, int with_destroy) {
    struct wl_egl_window *w = wl_egl_window_create(s, 90, 45);
    assert(w);
    struct driver d = { .window = w };
    w->driver_private = &d;
    if (with_resize) w->resize_callback = resize_once;
    if (with_destroy) w->destroy_window_callback = on_destroy;
    wl_egl_window_resize(w, 101, 55, -1, 2);
    assert(d.resized == with_resize && !w->resize_callback);
    wl_egl_window_resize(w, 107, 60, 3, -4);
    assert(w->width == 107 && w->height == 60 && w->dx == 3 && w->dy == -4);
    assert(w->driver_private == &d && !d.destroyed && d.resized == with_resize);
    int width = -1, height = -1;
    wl_egl_window_get_attached_size(w, &width, &height);
    assert(width == (with_resize ? 99 : 0) && height == (with_resize ? 51 : 0));
    wl_egl_window_destroy(w);
    assert(d.destroyed == with_destroy && d.resized == with_resize);
    printf("hooks resize=%d destroy=%d attached=%dx%d\n", d.resized, d.destroyed, width, height);
}

int main(void) {
    int token, width = -1, height = -1;
    struct wl_surface *s = (struct wl_surface *)&token;
    for (int r = 0; r <= 1; ++r)
        for (int d = 0; d <= 1; ++d)
            callbacks(s, r, d);
    assert(!wl_egl_window_create(s, 0, 20));
    assert(!wl_egl_window_create(s, 40, -1));
    struct wl_egl_window *w = wl_egl_window_create(s, 320, 180);
    assert(w && w->version == 3 && w->surface == s);
    assert(w->width == 320 && w->height == 180 && !w->dx && !w->dy);
    assert(!w->driver_private && !w->resize_callback && !w->destroy_window_callback);
    wl_egl_window_get_attached_size(w, &width, &height);
    assert(width == 0 && height == 0);
    wl_egl_window_resize(w, 640, 360, 7, -3);
    assert(w->width == 640 && w->height == 360 && w->dx == 7 && w->dy == -3);
    assert(!w->attached_width && !w->attached_height);
    w->driver_private = &calls;
    w->resize_callback = resize;
    w->destroy_window_callback = destroy;
    wl_egl_window_resize(w, 0, 100, 0, 0);
    wl_egl_window_resize(w, 100, -1, 0, 0);
    printf("invalid %d %d %d\n",w->width,w->height,calls);
    wl_egl_window_resize(w, 641, 361, -5, 8);
    wl_egl_window_get_attached_size(w, &width, NULL);
    wl_egl_window_get_attached_size(w, NULL, &height);
    wl_egl_window_get_attached_size(w, NULL, NULL);
    assert(width == 641 && height == 361);
    wl_egl_window_resize(w, 641, 361, 0, 0);
    wl_egl_window_destroy(w);
    assert(calls == 2 && destroyed == 1);
    printf("attached %d %d, callbacks %d %d\n",width,height,calls,destroyed);
    return 0;
}
