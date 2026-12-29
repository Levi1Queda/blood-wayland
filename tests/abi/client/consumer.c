#define _GNU_SOURCE
#include <wayland-client.h>
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define CHECK(expr) do { if (!(expr)) { \
    fprintf(stderr, "consumer:%d: %s (errno=%d)\n", __LINE__, #expr, errno); \
    exit(1); \
} } while (0)

struct selection {
    struct wl_registry *registry;
    uint32_t name, version, shm_name;
};

static void global(void *data, struct wl_registry *registry, uint32_t name,
                   const char *interface, uint32_t version)
{
    struct selection *s = data;
    CHECK(s->registry == registry);
    printf("global %u %s %u\n", name, interface, version);
    if (!strcmp(interface, wl_shm_interface.name))
        s->shm_name = name;
    if (!strcmp(interface, wl_compositor_interface.name)) {
        s->name = name;
        s->version = version < 4 ? version : 4;
    }
}

static void removed(void *data, struct wl_registry *registry, uint32_t name)
{
    struct selection *s = data;
    CHECK(s->registry == registry);
    printf("remove %u\n", name);
    if (name == s->shm_name)
        s->shm_name = 0;
    if (name == s->name)
        s->name = 0;
}

static const struct wl_registry_listener listener = { global, removed };

static int fd_count(void)
{
    DIR *dir = opendir("/proc/self/fd");
    CHECK(dir);
    int count = 0;
    struct dirent *entry;
    errno = 0;
    while ((entry = readdir(dir)))
        if (entry->d_name[0] != '.')
            ++count;
    CHECK(!errno);
    CHECK(closedir(dir) == 0);
    return count - 1; /* Exclude dir itself. */
}

struct frame {
    struct wl_shm *shm;
    struct wl_buffer *buffer;
    int xrgb, releases;
};

static void format(void *data, struct wl_shm *shm, uint32_t value)
{
    struct frame *f = data;
    CHECK(f->shm == shm);
    printf("format %u\n", value);
    if (value == WL_SHM_FORMAT_XRGB8888)
        f->xrgb = 1;
}

static void released(void *data, struct wl_buffer *buffer)
{
    struct frame *f = data;
    CHECK(f->buffer == buffer && ++f->releases == 1);
    puts("buffer release");
}

static const struct wl_shm_listener formats = { format };
static const struct wl_buffer_listener releases = { released };

static void present(struct wl_display *display, struct wl_compositor *compositor,
                    struct frame *f, uint32_t seed)
{
    CHECK(f->xrgb);
    int fd = memfd_create("abi-pixels", MFD_CLOEXEC);
    CHECK(fd >= 0 && ftruncate(fd, 16) == 0);
    uint32_t *pixels = mmap(NULL, 16, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    CHECK(pixels != MAP_FAILED);
    struct wl_shm_pool *pool = wl_shm_create_pool(f->shm, fd, 16);
    CHECK(pool && close(fd) == 0);
    f->buffer = wl_shm_pool_create_buffer(pool, 0, 2, 2, 8, WL_SHM_FORMAT_XRGB8888);
    CHECK(f->buffer && wl_buffer_add_listener(f->buffer, &releases, f) == 0);
    wl_shm_pool_destroy(pool);
    struct wl_surface *surface = wl_compositor_create_surface(compositor);
    CHECK(surface);
    for (unsigned i = 0; i < 4; ++i)
        pixels[i] = 0xff000000u | (seed << 8) | i;
    wl_surface_attach(surface, f->buffer, 0, 0);
    wl_surface_damage(surface, 0, 0, 2, 2);
    wl_surface_commit(surface);
    puts("commit XRGB8888 2x2");
    CHECK(wl_display_roundtrip(display) >= 0 && f->releases == 1);
    CHECK(munmap(pixels, 16) == 0);
    wl_buffer_destroy(f->buffer);
    wl_surface_destroy(surface);
    wl_shm_destroy(f->shm);
    CHECK(wl_display_roundtrip(display) >= 0 && f->releases == 1);
    puts("destroy buffer surface shm");
}

static void cycle(const char *path, int with_shm)
{
    struct wl_display *display = wl_display_connect(path);
    CHECK(display);
    printf("connected %u\n", wl_display_get_version(display));
    struct selection s = { .registry = wl_display_get_registry(display) };
    CHECK(s.registry);
    CHECK(wl_registry_add_listener(s.registry, &listener, &s) == 0);
    CHECK(wl_display_roundtrip(display) >= 0);
    CHECK(s.name && s.version);
    printf("registry %u\n", wl_registry_get_version(s.registry));

    struct wl_compositor *compositor =
        wl_registry_bind(s.registry, s.name, &wl_compositor_interface, s.version);
    CHECK(compositor);
    CHECK(wl_compositor_get_version(compositor) == s.version);
    printf("bound %u %u\n", s.name, wl_compositor_get_version(compositor));
    struct frame f = {0};
    if (with_shm) {
        CHECK(s.shm_name);
        f.shm = wl_registry_bind(s.registry, s.shm_name, &wl_shm_interface, 1);
        CHECK(f.shm && wl_shm_add_listener(f.shm, &formats, &f) == 0);
    }
    CHECK(wl_display_roundtrip(display) >= 0);
    if (with_shm)
        present(display, compositor, &f, s.name);
    CHECK(wl_display_get_error(display) == 0);
    puts("roundtrip ok");

    wl_compositor_destroy(compositor);
    puts("destroy compositor");
    wl_registry_destroy(s.registry);
    puts("destroy registry");
    wl_display_disconnect(display);
    puts("disconnect");
}

static void closed_peer(const char *path)
{
    struct wl_display *display = wl_display_connect(path);
    CHECK(display);
    errno = 0;
    int status = wl_display_roundtrip(display);
    int saved = errno;
    int error = wl_display_get_error(display);
    printf("closed %d errno %d error %d\n", status, saved, error);
    CHECK(status == -1 && saved == EPIPE && error == EPIPE);
    wl_display_disconnect(display);
}

static void describe(const struct wl_interface *api, int methods, int events)
{
    CHECK(api->method_count == methods && api->event_count == events);
    printf("interface %s %d\n", api->name, api->version);
    for (int i = 0; i < methods; ++i) {
        const struct wl_message *m = &api->methods[i];
        printf("request %s %s\n", m->name, m->signature);
        if (!strcmp(m->signature, "n")) {
            const struct wl_interface *target = m->types[0];
            printf("new_id %s %d\n", target->name, target->version);
        }
    }
    for (int i = 0; i < events; ++i)
        printf("event %s %s\n", api->events[i].name, api->events[i].signature);
}

int main(int argc, char **argv)
{
    CHECK(argc == 3);
    Dl_info info;
    CHECK(dladdr((void *)wl_display_connect, &info));
    const void *symbols[] = {
        (void *)wl_display_disconnect, (void *)wl_display_roundtrip,
        (void *)wl_display_get_error, (void *)wl_proxy_marshal_flags,
        (void *)wl_proxy_add_listener, (void *)wl_proxy_get_version,
        &wl_shm_interface, &wl_shm_pool_interface, &wl_surface_interface, &wl_buffer_interface,
        (void *)wl_proxy_destroy, &wl_registry_interface, &wl_compositor_interface,
    };
    for (size_t i = 0; i < sizeof symbols / sizeof *symbols; ++i) {
        Dl_info other;
        CHECK(dladdr(symbols[i], &other));
        CHECK(other.dli_fbase == info.dli_fbase);
    }
    printf("library %s\n", info.dli_fname);
    CHECK(!strcmp(wl_registry_interface.name, "wl_registry"));
    CHECK(!strcmp(wl_compositor_interface.name, "wl_compositor"));
    describe(&wl_registry_interface, 1, 2);
    describe(&wl_compositor_interface, 3, 0);
    describe(&wl_shm_interface, 2, 1);
    describe(&wl_shm_pool_interface, 3, 0);
    describe(&wl_surface_interface, 12, 4);
    describe(&wl_buffer_interface, 1, 1);
    const int baseline = fd_count();
    const int count = atoi(argv[2]);
    CHECK(count > 0);
    for (int i = 0; i < count; ++i) {
        cycle(argv[1], 0);
        CHECK(fd_count() == baseline);
        cycle(argv[1], 1);
        CHECK(fd_count() == baseline);
        closed_peer(argv[1]);
        CHECK(fd_count() == baseline);
    }
    printf("cycles %d fds %d -> %d\n", count, baseline, fd_count());
    return 0;
}
