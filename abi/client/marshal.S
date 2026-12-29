/* SysV AMD64, integer/pointer arguments only. Keep the six argument
 * registers intact. Pass the address of the first stack slot as arg 7.
 * The Blood implementation decodes only the supported request shapes. */
.text
.globl wl_proxy_marshal_flags
.type wl_proxy_marshal_flags,@function
wl_proxy_marshal_flags:
    .cfi_startproc
    leaq 8(%rsp), %rax
    pushq %rax
    .cfi_adjust_cfa_offset 8
    call bw_marshal
    addq $8, %rsp
    .cfi_adjust_cfa_offset -8
    ret
    .cfi_endproc
.size wl_proxy_marshal_flags, . - wl_proxy_marshal_flags
.section .note.GNU-stack,"",@progbits

/* Pass the DSO's relocated data symbol as the second argument. */
.text
.globl wl_display_connect
.type wl_display_connect,@function
wl_display_connect:
    movq wl_display_interface@GOTPCREL(%rip), %rsi
    jmp bw_connect
.size wl_display_connect, . - wl_display_connect

.globl wl_display_connect_to_fd
.type wl_display_connect_to_fd,@function
wl_display_connect_to_fd:
    movq wl_display_interface@GOTPCREL(%rip), %rsi
    jmp bw_adopt
.size wl_display_connect_to_fd, . - wl_display_connect_to_fd
