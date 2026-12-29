/* Linux x86-64 data only. wl_message is 24 bytes, wl_interface is 40.
 * The exported descriptors follow wayland.xml 1.26.0.
 * The private output reference carries identity only. */
.section .rodata
.Lregistry: .asciz "wl_registry"
.Lcompositor: .asciz "wl_compositor"
.Lsurface: .asciz "wl_surface"
.Lregion: .asciz "wl_region"
.Lbind: .asciz "bind"
.Lglobal: .asciz "global"
.Lremove: .asciz "global_remove"
.Lcreate_surface: .asciz "create_surface"
.Lcreate_region: .asciz "create_region"
.Lrelease: .asciz "release"
.Lusun: .asciz "usun"
.Lusu: .asciz "usu"
.Lu: .asciz "u"
.Ln: .asciz "n"
.L7: .asciz "7"

.section .data.rel.ro,"aw",@progbits
.balign 8
.Lnone: .quad 0, 0, 0, 0
.Lsurface_type: .quad wl_surface_interface
.Lregion_type: .quad wl_region_interface

.Lregistry_requests:
    .quad .Lbind, .Lusun, .Lnone
.Lregistry_events:
    .quad .Lglobal, .Lusu, .Lnone
    .quad .Lremove, .Lu, .Lnone
.Lcompositor_requests:
    .quad .Lcreate_surface, .Ln, .Lsurface_type
    .quad .Lcreate_region, .Ln, .Lregion_type
    .quad .Lrelease, .L7, .Lnone

.globl wl_registry_interface
.type wl_registry_interface,@object
wl_registry_interface:
    .quad .Lregistry
    .long 1, 1
    .quad .Lregistry_requests
    .long 2, 0
    .quad .Lregistry_events
.size wl_registry_interface, . - wl_registry_interface

.globl wl_compositor_interface
.type wl_compositor_interface,@object
wl_compositor_interface:
    .quad .Lcompositor
    .long 7, 3
    .quad .Lcompositor_requests
    .quad 0, 0
.size wl_compositor_interface, . - wl_compositor_interface

.section .rodata
.Lshm: .asciz "wl_shm"
.Lpool: .asciz "wl_shm_pool"
.Lbuffer: .asciz "wl_buffer"
.Lcallback: .asciz "wl_callback"
.Loutput: .asciz "wl_output"
.Lcreate_pool: .asciz "create_pool"
.Lformat: .asciz "format"
.Lcreate_buffer: .asciz "create_buffer"
.Lresize: .asciz "resize"
.Ldestroy: .asciz "destroy"
.Lattach: .asciz "attach"
.Ldamage: .asciz "damage"
.Lframe: .asciz "frame"
.Lopaque: .asciz "set_opaque_region"
.Linput: .asciz "set_input_region"
.Lcommit: .asciz "commit"
.Ltransform: .asciz "set_buffer_transform"
.Lscale: .asciz "set_buffer_scale"
.Ldamage_buffer: .asciz "damage_buffer"
.Loffset: .asciz "offset"
.Lget_release: .asciz "get_release"
.Lenter: .asciz "enter"
.Lleave: .asciz "leave"
.Lpreferred_scale: .asciz "preferred_buffer_scale"
.Lpreferred_transform: .asciz "preferred_buffer_transform"
.Lempty: .asciz ""
.Lnhi: .asciz "nhi"
.Lniiiiu: .asciz "niiiiu"
.L2: .asciz "2"
.Li: .asciz "i"
.Loii: .asciz "?oii"
.Liiii: .asciz "iiii"
.Lnullable: .asciz "?o"
.L2i: .asciz "2i"
.L3i: .asciz "3i"
.L4iiii: .asciz "4iiii"
.L5ii: .asciz "5ii"
.L7n: .asciz "7n"
.Lo: .asciz "o"
.L6i: .asciz "6i"
.L6u: .asciz "6u"

.section .data.rel.ro,"aw",@progbits
.balign 8
.Loutput_api:
    .quad .Loutput
    .long 4, 0
    .quad 0, 0, 0
.Lcallback_type: .quad wl_callback_interface
.Loutput_type: .quad .Loutput_api
.Lpool_type: .quad wl_shm_pool_interface, 0, 0
.Lbuffer_type: .quad wl_buffer_interface, 0, 0, 0, 0, 0
.Lshm_requests:
    .quad .Lcreate_pool, .Lnhi, .Lpool_type
    .quad .Lrelease, .L2, .Lnone
.Lshm_events:
    .quad .Lformat, .Lu, .Lnone
.Lpool_requests:
    .quad .Lcreate_buffer, .Lniiiiu, .Lbuffer_type
    .quad .Ldestroy, .Lempty, .Lnone
    .quad .Lresize, .Li, .Lnone
.Lbuffer_requests:
    .quad .Ldestroy, .Lempty, .Lnone
.Lbuffer_events:
    .quad .Lrelease, .Lempty, .Lnone
.Lsurface_requests:
    .quad .Ldestroy, .Lempty, .Lnone
    .quad .Lattach, .Loii, .Lbuffer_type
    .quad .Ldamage, .Liiii, .Lnone
    .quad .Lframe, .Ln, .Lcallback_type
    .quad .Lopaque, .Lnullable, .Lregion_type
    .quad .Linput, .Lnullable, .Lregion_type
    .quad .Lcommit, .Lempty, .Lnone
    .quad .Ltransform, .L2i, .Lnone
    .quad .Lscale, .L3i, .Lnone
    .quad .Ldamage_buffer, .L4iiii, .Lnone
    .quad .Loffset, .L5ii, .Lnone
    .quad .Lget_release, .L7n, .Lcallback_type
.Lsurface_events:
    .quad .Lenter, .Lo, .Loutput_type
    .quad .Lleave, .Lo, .Loutput_type
    .quad .Lpreferred_scale, .L6i, .Lnone
    .quad .Lpreferred_transform, .L6u, .Lnone

.globl wl_shm_interface
.type wl_shm_interface,@object
wl_shm_interface:
    .quad .Lshm
    .long 3, 2
    .quad .Lshm_requests
    .long 1, 0
    .quad .Lshm_events
.size wl_shm_interface, . - wl_shm_interface

.globl wl_shm_pool_interface
.type wl_shm_pool_interface,@object
wl_shm_pool_interface:
    .quad .Lpool
    .long 3, 3
    .quad .Lpool_requests
    .long 0, 0
    .quad 0
.size wl_shm_pool_interface, . - wl_shm_pool_interface

.globl wl_buffer_interface
.type wl_buffer_interface,@object
wl_buffer_interface:
    .quad .Lbuffer
    .long 1, 1
    .quad .Lbuffer_requests
    .long 1, 0
    .quad .Lbuffer_events
.size wl_buffer_interface, . - wl_buffer_interface

.globl wl_surface_interface
.type wl_surface_interface,@object
wl_surface_interface:
    .quad .Lsurface
    .long 7, 12
    .quad .Lsurface_requests
    .long 4, 0
    .quad .Lsurface_events
.size wl_surface_interface, . - wl_surface_interface

.section .rodata
.Ldisplay: .asciz "wl_display"
.Lsync: .asciz "sync"
.Lget_registry: .asciz "get_registry"
.Lerror: .asciz "error"
.Ldelete_id: .asciz "delete_id"
.Lous: .asciz "ous"
.Ldone: .asciz "done"
.Ladd: .asciz "add"
.Lsubtract: .asciz "subtract"

.section .data.rel.ro,"aw",@progbits
.balign 8
.Lregistry_type: .quad wl_registry_interface
.Ldisplay_requests:
    .quad .Lsync, .Ln, .Lcallback_type
    .quad .Lget_registry, .Ln, .Lregistry_type
.Ldisplay_events:
    .quad .Lerror, .Lous, .Lnone
    .quad .Ldelete_id, .Lu, .Lnone
.Lcallback_events:
    .quad .Ldone, .Lu, .Lnone
.Lregion_requests:
    .quad .Ldestroy, .Lempty, .Lnone
    .quad .Ladd, .Liiii, .Lnone
    .quad .Lsubtract, .Liiii, .Lnone

.globl wl_display_interface
.type wl_display_interface,@object
wl_display_interface:
    .quad .Ldisplay
    .long 1, 2
    .quad .Ldisplay_requests
    .long 2, 0
    .quad .Ldisplay_events
.size wl_display_interface, . - wl_display_interface

.globl wl_callback_interface
.type wl_callback_interface,@object
wl_callback_interface:
    .quad .Lcallback
    .long 1, 0
    .quad 0
    .long 1, 0
    .quad .Lcallback_events
.size wl_callback_interface, . - wl_callback_interface

.globl wl_region_interface
.type wl_region_interface,@object
wl_region_interface:
    .quad .Lregion
    .long 7, 3
    .quad .Lregion_requests
    .quad 0, 0
.size wl_region_interface, . - wl_region_interface

.section .note.GNU-stack,"",@progbits
