%include "config/memory.asm"

BITS 16
ORG 0

pm32_api:
pm32_reset_entry:
    jmp     near pm32_reset
pm32_run_entry:
    jmp     near pm32_run
pm32_step_entry:
    jmp     near pm32_step
pm32_get_entry:
    jmp     near pm32_get
pm32_set_entry:
    jmp     near pm32_set
pm32_info_entry:
    jmp     near pm32_info

ctx_block:
ctx_eax      dd 0
ctx_ebx      dd 0
ctx_ecx      dd 0
ctx_edx      dd 0
ctx_esi      dd 0
ctx_edi      dd 0
ctx_ebp      dd 0
ctx_esp      dd 0
ctx_eip      dd 0
ctx_eflags   dd 0
ctx_cr2      dd 0
ctx_vec      dd 0
ctx_err      dd 0
ctx_status   dd 0
ctx_cs       dw 0
ctx_ds       dw 0
ctx_es       dw 0
ctx_fs       dw 0
ctx_gs       dw 0
ctx_ss       dw 0
ctx_fault_esp dd 0
ctx_fault_ss dw 0
ctx_pad      times 20 db 0

CTX_SIZE equ 96

caller_ss    dw 0
caller_sp    dw 0
caller_ds    dw 0
caller_es    dw 0
use_pae      db 0
feature_nx   db 0
feature_pae  db 0

pm32_reset:
    push    ds
    push    es
    xor     ax, ax
    mov     es, ax
    mov     byte [es:0x4000], 0xCD
    mov     byte [es:0x4001], 0x80
    mov     word [es:0x4002], 0x9090
    mov     ax, PM32_SEG
    mov     ds, ax
    mov     dword [ctx_eax], 0
    mov     dword [ctx_ebx], 0
    mov     dword [ctx_ecx], 0
    mov     dword [ctx_edx], 0
    mov     dword [ctx_esi], 0
    mov     dword [ctx_edi], 0
    mov     dword [ctx_ebp], 0
    mov     dword [ctx_esp], 0x6FF8
    mov     dword [ctx_eip], SHELLCODE_BASE
    mov     dword [ctx_eflags], 0x0002
    mov     dword [ctx_cr2], 0
    mov     dword [ctx_vec], 0
    mov     dword [ctx_err], 0
    mov     dword [ctx_status], 0
    mov     dword [ctx_fault_esp], 0
    mov     word [ctx_fault_ss], 0
    mov     word [ctx_cs], 0x1B
    mov     word [ctx_ds], 0x23
    mov     word [ctx_es], 0x23
    mov     word [ctx_fs], 0x23
    mov     word [ctx_gs], 0x23
    mov     word [ctx_ss], 0x23
    mov     dword [es:0x6FF8], 0x00004000
    mov     dword [es:0x6FFC], 0x0000001B
    pop     es
    pop     ds
    retf

pm32_run:
    and     dword [cs:ctx_eflags], ~0x100
    jmp     near pm32_execute
    retf

pm32_step:
    or      dword [cs:ctx_eflags], 0x100
    jmp     near pm32_execute
    retf

pm32_execute:
    cli
    mov     [cs:caller_ds], ds
    mov     [cs:caller_es], es
    mov     ax, ss
