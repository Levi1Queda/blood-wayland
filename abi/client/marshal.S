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
