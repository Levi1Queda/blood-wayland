// Only invoked by the private Weston fixture with its own runtime directory.
#define _GNU_SOURCE
#include <wayland-client.h>
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dlfcn.h>
#include <sys/stat.h>

struct globals {
    struct wl_compositor *compositor;
    struct wl_shm *shm;
    unsigned formats;
};

static void format(void *data, struct wl_shm *shm, uint32_t fmt)
{
    struct globals *g = data;
    assert(g->shm == shm);
    if (fmt == WL_SHM_FORMAT_XRGB8888) g->formats |= 1;
    if (fmt == WL_SHM_FORMAT_ARGB8888) g->formats |= 2;
}

static const struct wl_shm_listener formats = { format };

static void bind_global(void *data, struct wl_registry *reg, uint32_t name,
                        const char *interface, uint32_t version)
{
    struct globals *g = data;
    if (!strcmp(interface, "wl_compositor") && !g->compositor) {
        g->compositor = wl_registry_bind(reg, name, &wl_compositor_interface, version > 4 ? 4 : version);
        assert(g->compositor);
    }
    if (!strcmp(interface, "wl_shm") && !g->shm) {
        g->shm = wl_registry_bind(reg, name, &wl_shm_interface, 1);
        assert(g->shm && wl_shm_add_listener(g->shm, &formats, g) == 0);
    }
}

static void remove_global(void *data, struct wl_registry *reg, uint32_t name)
{
    (void)data; (void)reg; (void)name;
}

static const struct wl_registry_listener listener = {bind_global, remove_global};

int main(int argc, char **argv)
{
    assert(argc == 2);
    struct stat expected, loaded;
    Dl_info info;
    assert(dladdr((void *)wl_display_connect, &info));
    assert(stat(argv[1], &expected) == 0 && stat(info.dli_fname, &loaded) == 0);
    assert(expected.st_dev == loaded.st_dev && expected.st_ino == loaded.st_ino);
    assert(getenv("WAYLAND_DISPLAY") && !strcmp(getenv("WAYLAND_DISPLAY"), "wayland-weston"));
    struct wl_display *display = wl_display_connect(NULL);
    assert(display);
    struct globals g = {0};
    struct wl_registry *registry = wl_display_get_registry(display);
    assert(registry && wl_registry_add_listener(registry, &listener, &g) == 0);
    assert(wl_display_roundtrip(display) >= 0 && g.shm && g.compositor);
    assert(wl_display_roundtrip(display) >= 0 && g.formats == 3);
    struct wl_surface *surface = wl_compositor_create_surface(g.compositor);
    struct wl_region *region = wl_compositor_create_region(g.compositor);
    assert(surface && region);
    wl_region_add(region, 0, 0, 32, 16);
    wl_surface_set_input_region(surface, region);
    wl_region_destroy(region);
    wl_surface_commit(surface);
    wl_surface_destroy(surface);
    assert(wl_display_roundtrip(display) >= 0 && !wl_display_get_error(display));
    wl_shm_destroy(g.shm);
    wl_compositor_destroy(g.compositor);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    puts("registry bind, ARGB/XRGB formats, region and surface lifecycle passed");
}
