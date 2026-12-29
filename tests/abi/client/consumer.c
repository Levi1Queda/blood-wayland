#define _GNU_SOURCE
#include <wayland-client.h>
#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <fcntl.h>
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
    int xrgb, releases, callbacks;
    struct wl_callback *callback;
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
    CHECK(f->buffer == buffer && ++f->releases <= 3);
    puts("buffer release");
}

static const struct wl_shm_listener formats = { format };
static const struct wl_buffer_listener releases = { released };

static void finished(void *data, struct wl_callback *callback, uint32_t time)
{
    struct frame *f = data;
    CHECK(f->callback == callback && time == 123);
    CHECK(wl_callback_get_user_data(callback) == f);
    f->callbacks++;
    wl_callback_destroy(callback);
    f->callback = NULL;
    puts("callback done");
}

static const struct wl_callback_listener completion = { finished };

static void check_proxy(struct wl_display *display, void *object, const struct wl_interface *api)
{
    struct wl_proxy *p = object;
    CHECK(wl_proxy_get_display(p) == display);
    CHECK(wl_proxy_get_id(p) != 0);
    CHECK(wl_proxy_get_interface(p) == api);
    CHECK(!strcmp(wl_proxy_get_class(p), api->name));
    static const char *const tag = "private ABI consumer";
    CHECK(wl_proxy_get_tag(p) == NULL);
    wl_proxy_set_tag(p, &tag);
    CHECK(wl_proxy_get_tag(p) == &tag);
    wl_proxy_set_tag(p, NULL);
}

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
    check_proxy(display, surface, &wl_surface_interface);
    wl_surface_set_user_data(surface, f);
    CHECK(wl_surface_get_user_data(surface) == f);
    union wl_argument child[] = {{.o=NULL}};
    struct wl_region *region = seed % 2 ? wl_compositor_create_region(compositor) :
        (struct wl_region *)wl_proxy_marshal_array_constructor(
            (struct wl_proxy *)compositor, WL_COMPOSITOR_CREATE_REGION, child, &wl_region_interface);
    CHECK(region);
    check_proxy(display, region, &wl_region_interface);
    wl_region_add(region, -1, 0, 3, 2);
    wl_region_subtract(region, -1, 0, 1, 2);
    wl_surface_set_opaque_region(surface, region);
    wl_surface_set_input_region(surface, NULL);
    wl_region_destroy(region);
    wl_surface_set_buffer_transform(surface, WL_OUTPUT_TRANSFORM_NORMAL);
    wl_surface_set_buffer_scale(surface, 1);
    for (int step = 0; step < 3; step++) {
        // Touch only the top-left pixel after the first release.
        if (!step) {
            for (unsigned i = 0; i < 4; ++i)
                pixels[i] = 0xff000000u | (seed << 8) | i;
        } else {
            pixels[0] += 16;
        }
        f->callback = wl_surface_frame(surface);
        CHECK(f->callback);
        check_proxy(display, f->callback, &wl_callback_interface);
        CHECK(wl_callback_add_listener(f->callback, &completion, f) == 0);
        wl_surface_attach(surface, f->buffer, 0, 0);
        if (!step)
            wl_surface_damage(surface, 0, 0, 2, 2);
        else if (step == 1 && wl_surface_get_version(surface) >= 4)
            wl_surface_damage_buffer(surface, 0, 0, 1, 1);
        else {
            union wl_argument damage[] = {{.i=0}, {.i=0}, {.i=1}, {.i=1}};
            wl_proxy_marshal_array_flags((struct wl_proxy *)surface, WL_SURFACE_DAMAGE,
                                         NULL, wl_surface_get_version(surface), 0, damage);
        }
        if (step == 1)
            wl_proxy_marshal_array((struct wl_proxy *)surface, WL_SURFACE_COMMIT, NULL);
        else
            wl_surface_commit(surface);
        CHECK(wl_display_roundtrip(display) >= 0);
        CHECK(f->releases == step+1 && f->callbacks == step+1 && !f->callback);
    }
    wl_surface_attach(surface, NULL, 0, 0);
    wl_surface_commit(surface);
    puts("three commits and detach");
    CHECK(munmap(pixels, 16) == 0);
    wl_buffer_destroy(f->buffer);
    wl_surface_destroy(surface);
    wl_shm_destroy(f->shm);
    CHECK(wl_display_roundtrip(display) >= 0 && f->releases == 3);
    puts("destroy buffer surface shm");
}

static void cycle(const char *path, int with_shm)
{
    struct wl_display *display = wl_display_connect(path);
    CHECK(display);
    check_proxy(display, display, &wl_display_interface);
    printf("connected %u\n", wl_display_get_version(display));
    struct selection s = { .registry = wl_display_get_registry(display) };
    CHECK(s.registry);
    check_proxy(display, s.registry, &wl_registry_interface);
    CHECK(!wl_proxy_get_listener((struct wl_proxy *)s.registry));
    CHECK(wl_registry_add_listener(s.registry, &listener, &s) == 0);
    CHECK(wl_proxy_get_listener((struct wl_proxy *)s.registry) == &listener);
    CHECK(wl_registry_get_user_data(s.registry) == &s);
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

// An in-process peer controls the exact split between two reads. The
// caller can integrate the default queue into a poll loop without sleeps.
static void queue_test(void)
{
    int sockets[2];
    CHECK(socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, sockets) == 0);
    struct wl_display *d = wl_display_connect_to_fd(sockets[0]);
    CHECK(d && wl_display_get_fd(d) == sockets[0]);
    CHECK(wl_display_prepare_read(d) == 0);
    wl_display_cancel_read(d);
    struct wl_registry *r = wl_display_get_registry(d);
    struct selection s = { .registry = r, .name = 41, .shm_name = 42 };
    CHECK(wl_registry_add_listener(r, &listener, NULL) == 0);
    wl_registry_set_user_data(r, &s);
    CHECK(wl_display_flush(d) >= 0);
    uint32_t request[3];
    CHECK(recv(sockets[1], request, sizeof request, MSG_WAITALL) == sizeof request);
    uint32_t id = wl_proxy_get_id((struct wl_proxy *)r);
    CHECK(request[2] == id);
    uint32_t events[] = {id, (12u<<16)|1, 41, id, (12u<<16)|1, 42};
    CHECK(write(sockets[1], events, 5) == 5);
    CHECK(wl_display_prepare_read(d) == 0 && wl_display_read_events(d) == 0);
    CHECK(wl_display_dispatch_pending(d) == 0);
    CHECK(write(sockets[1], (char *)events+5, sizeof events-5) == sizeof events-5);
    CHECK(wl_display_prepare_read(d) == 0 && wl_display_read_events(d) == 0);
    CHECK(wl_display_prepare_read(d) == -1 && errno == EAGAIN);
    CHECK(wl_display_dispatch_pending_single(d) == 1 && !s.name && s.shm_name == 42);
    CHECK(wl_display_dispatch_pending(d) == 1 && !s.shm_name);
    // Queue a stale completion before a new listener takes the same local slot.
    union wl_argument args[] = {{.o=NULL}};
    struct wl_callback *old = (struct wl_callback *)wl_proxy_marshal_array_constructor_versioned(
        (struct wl_proxy *)d, WL_DISPLAY_SYNC, args, &wl_callback_interface, 1);
    CHECK(old && wl_proxy_get_version((struct wl_proxy *)old) == 1);
    CHECK(wl_display_flush(d) >= 0);
    CHECK(recv(sockets[1], request, sizeof request, MSG_WAITALL) == sizeof request);
    uint32_t retired = request[2];
    wl_callback_destroy(old);
    const uint32_t stale[] = {retired, 12u<<16, 99};
    CHECK(write(sockets[1], stale, sizeof stale) == sizeof stale);
    CHECK(wl_display_prepare_read(d) == 0 && wl_display_read_events(d) == 0);
    CHECK(wl_display_prepare_read(d) == 0);
    wl_display_cancel_read(d);
    CHECK(wl_display_dispatch_pending(d) == 0);
    const uint32_t deletion[] = {1, (12u<<16)|1, retired};
    CHECK(write(sockets[1], deletion, sizeof deletion) == sizeof deletion);
    CHECK(wl_display_prepare_read(d) == 0 && wl_display_read_events(d) == 0);
    CHECK(wl_display_prepare_read(d) == 0);
    wl_display_cancel_read(d);
    CHECK(wl_display_dispatch_pending(d) == 1);

    struct wl_callback *cancelled = wl_display_sync(d);
    CHECK(cancelled && wl_display_flush(d) >= 0);
    CHECK(recv(sockets[1], request, sizeof request, MSG_WAITALL) == sizeof request);
    retired = request[2];
    wl_callback_destroy(cancelled);
    struct frame f = { .callback = wl_display_sync(d) };
    CHECK(f.callback && wl_callback_add_listener(f.callback, &completion, &f) == 0);
    CHECK(wl_display_flush(d) >= 0);
    CHECK(recv(sockets[1], request, sizeof request, MSG_WAITALL) == sizeof request);
    CHECK(request[2] == wl_proxy_get_id((struct wl_proxy *)f.callback));
    CHECK(request[2] != retired);
    const uint32_t reply[] = {retired, 12u<<16, 99, 1, (12u<<16)|1, retired,
                              request[2], 12u<<16, 123};
    CHECK(write(sockets[1], reply, sizeof reply) == sizeof reply);
    CHECK(wl_display_dispatch(d) >= 1 && f.callbacks == 1);
    wl_registry_destroy(r);
    wl_display_disconnect(d);
    CHECK(fcntl(sockets[0], F_GETFD) == -1 && errno == EBADF);
    close(sockets[1]);
    puts("read, cancel, pending, single, dispatch, fd ownership verified");
}

static void protocol_error_test(void)
{
    int sockets[2];
    CHECK(socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, sockets) == 0);
    struct wl_display *d = wl_display_connect_to_fd(sockets[0]);
    CHECK(d);
    struct wl_registry *r = wl_display_get_registry(d);
    CHECK(r && wl_display_flush(d) >= 0);
    uint32_t id = wl_proxy_get_id((struct wl_proxy *)r);
    const uint32_t event[] = {1, 24u<<16, id, 37, 4, 0x646162};
    CHECK(write(sockets[1], event, sizeof event) == sizeof event);
    CHECK(wl_display_dispatch(d) == -1 && wl_display_get_error(d) == EPROTO);
    const struct wl_interface *api = NULL;
    uint32_t object = 0;
    CHECK(wl_display_get_protocol_error(d, &api, &object) == 37);
    CHECK(api == &wl_registry_interface && object == id);
    CHECK(wl_display_get_protocol_error(d, NULL, NULL) == 37);
    wl_registry_destroy(r);
    wl_display_disconnect(d);
    close(sockets[1]);
    puts("protocol error 37, registry and object id verified");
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
        &wl_display_interface,
        &wl_callback_interface,
        &wl_region_interface,
        (void *)wl_display_connect_to_fd,
        (void *)wl_display_get_fd,
        (void *)wl_display_flush,
        (void *)wl_display_get_protocol_error,
        (void *)wl_display_prepare_read,
        (void *)wl_display_cancel_read,
        (void *)wl_display_read_events,
        (void *)wl_display_dispatch,
        (void *)wl_display_dispatch_pending,
        (void *)wl_display_dispatch_pending_single,
        (void *)wl_proxy_marshal_array_flags,
        (void *)wl_proxy_marshal_array,
        (void *)wl_proxy_marshal_array_constructor,
        (void *)wl_proxy_marshal_array_constructor_versioned,
        (void *)wl_proxy_get_listener,
        (void *)wl_proxy_get_class,
        (void *)wl_proxy_get_interface,
        (void *)wl_proxy_get_display,
        (void *)wl_proxy_get_id,
        (void *)wl_proxy_get_user_data,
        (void *)wl_proxy_set_user_data,
        (void *)wl_proxy_get_tag,
        (void *)wl_proxy_set_tag,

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
    describe(&wl_display_interface, 2, 2);
    describe(&wl_region_interface, 3, 0);
    describe(&wl_callback_interface, 0, 1);
    describe(&wl_registry_interface, 1, 2);
    describe(&wl_compositor_interface, 3, 0);
    describe(&wl_shm_interface, 2, 1);
    describe(&wl_shm_pool_interface, 3, 0);
    describe(&wl_surface_interface, 12, 4);
    describe(&wl_buffer_interface, 1, 1);
    const int baseline = fd_count();
    queue_test();
    protocol_error_test();
    CHECK(fd_count() == baseline);
    const int count = atoi(argv[2]);
    CHECK(count > 0);
    for (int i = 0; i < count; ++i) {
        cycle(i % 2 ? NULL : "display", 0);
        CHECK(fd_count() == baseline);
        cycle(argv[1], 1);
        CHECK(fd_count() == baseline);
        closed_peer(argv[1]);
        CHECK(fd_count() == baseline);
    }
    printf("cycles %d fds %d -> %d\n", count, baseline, fd_count());
    return 0;
}
