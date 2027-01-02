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
    mov     [cs:caller_ss], ax
    mov     [cs:caller_sp], sp
    mov     ax, PM32_SEG
    mov     ds, ax
    mov     es, ax
    mov     dword [ctx_status], 0
    mov     dword [ctx_vec], 0
    mov     dword [ctx_err], 0
    mov     dword [ctx_cr2], 0
    call    pm32_detect
    call    pm32_setup_paging
    call    pm32_setup_tables
    mov     ax, PM32_SEG
    mov     ds, ax
    lgdt    [gdtr_src]
    lidt    [idtr_src]
    mov     eax, cr0
    or      eax, 1
    mov     cr0, eax
    jmp     dword 0x08:(PM32_ORG + pm_entry32)

pm32_detect:
    mov     byte [feature_nx], 0
    mov     byte [feature_pae], 0
    mov     byte [use_pae], 0
    mov     eax, 0x80000000
    cpuid
    cmp     eax, 0x80000001
    jb      .done
    mov     eax, 0x80000001
    cpuid
    test    edx, 0x00000040
    jz      .no_pae
    mov     byte [feature_pae], 1
.no_pae:
    test    edx, 0x00100000
    jz      .done
    mov     byte [feature_nx], 1
    cmp     byte [feature_pae], 0
    je      .done
    mov     byte [use_pae], 1
.done:
    ret

pm32_setup_paging:
    mov     ax, 0x3000
    mov     es, ax
    cmp     byte [use_pae], 0
    jne     .pae
    xor     eax, eax
    xor     di, di
    mov     cx, 1024
    cld
    rep     stosd
    mov     dword [es:0], 0x00031007
    mov     di, 0x1000
    xor     ebx, ebx
.legacy_loop:
    mov     eax, ebx
    shl     eax, 12
    mov     edx, 3
    cmp     ebx, 4
    je      .legacy_user
    cmp     ebx, 6
    je      .legacy_user
    cmp     ebx, 10
    je      .legacy_user
    jmp     .legacy_store
.legacy_user:
    mov     edx, 7
.legacy_store:
    or      eax, edx
    mov     [es:di], eax
    add     di, 4
    inc     ebx
    cmp     ebx, 1024
    jb      .legacy_loop
    ret
.pae:
    xor     eax, eax
    xor     di, di
    mov     cx, 8
    cld
    rep     stosd
    mov     dword [es:0], 0x00031001
    mov     dword [es:4], 0
    xor     eax, eax
    mov     di, 0x1000
    mov     cx, 1024
    rep     stosd
    mov     dword [es:0x1000], 0x00032007
    mov     dword [es:0x1004], 0
    mov     di, 0x2000
    xor     ebx, ebx
.pae_loop:
    mov     eax, ebx
    shl     eax, 12
    mov     edx, 3
    cmp     ebx, 4
    je      .pae_user
    cmp     ebx, 6
    je      .pae_user
    cmp     ebx, 10
    je      .pae_user
    jmp     .pae_nx
.pae_user:
    mov     edx, 7
.pae_nx:
    or      eax, edx
    mov     [es:di], eax
    xor     edx, edx
    cmp     ebx, 4
    je      .pae_store
    cmp     ebx, 10
    je      .pae_store
    cmp     ebx, 0x24
    jb      .pae_nx_bit
    cmp     ebx, 0x27
    jbe     .pae_store
.pae_nx_bit:
    mov     edx, 0x80000000
.pae_store:
    mov     [es:di + 4], edx
    add     di, 8
    inc     ebx
    cmp     ebx, 512
    jb      .pae_loop
    ret

pm32_setup_tables:
    mov     ax, PM32_SEG
    mov     ds, ax
    mov     byte [gdt_tss + 5], 0x89
    mov     dword [tss + 4], 0x00033F00
    mov     word [tss + 8], 0x0010
    mov     word [tss + 102], 104
    ret

pm32_get:
    push    ds
    mov     ax, PM32_SEG
    mov     ds, ax
    mov     si, ctx_block
    mov     cx, CTX_SIZE
    cld
    rep     movsb
    pop     ds
    retf

pm32_set:
    push    ds
    push    es
    cld
    mov     ax, es
    mov     ds, ax
    mov     ax, PM32_SEG
    mov     es, ax
    mov     si, di
    mov     di, ctx_block
    mov     cx, CTX_SIZE
    cld
    rep     movsb
    pop     es
    pop     ds
    retf

pm32_info:
    call    pm32_detect
    mov     al, [cs:feature_pae]
    mov     ah, [cs:feature_nx]
    mov     dl, [cs:use_pae]
    retf

gdt_base:
    dq      0x0000000000000000
    dw      0xFFFF
    dw      0x0000
    db      0x00
    db      0x9A
    db      0xCF
    db      0x00
    dw      0xFFFF
    dw      0x0000
    db      0x00
    db      0x92
    db      0xCF
    db      0x00
    dw      0xFFFF
    dw      0x0000
    db      0x00
    db      0xFA
    db      0xCF
    db      0x00
    dw      0xFFFF
    dw      0x0000
    db      0x00
    db      0xF2
    db      0xCF
    db      0x00
    dw      0xFFFF
    dw      (PM32_ORG & 0xFFFF)
    db      ((PM32_ORG >> 16) & 0xFF)
    db      0x9A
    db      0x00
    db      ((PM32_ORG >> 24) & 0xFF)
    dw      0xFFFF
    dw      (PM32_ORG & 0xFFFF)
    db      ((PM32_ORG >> 16) & 0xFF)
    db      0x92
    db      0x00
    db      ((PM32_ORG >> 24) & 0xFF)
gdt_tss:
    dw      tss_end - tss - 1
    dw      ((PM32_ORG & 0xFFFF) + tss)
    db      ((PM32_ORG >> 16) & 0xFF)
    db      0x89
    db      0x00
    db      ((PM32_ORG >> 24) & 0xFF)
gdt_end:

gdtr_src:
    dw      (gdt_end - gdt_base - 1)
    dd      (PM32_ORG + gdt_base)

idtr_src:
    dw      2047
    dd      (PM32_ORG + idt_base)

idtr_real:
    dw      0x03FF
    dd      0x00000000

tss:
    times 4 db 0
    dd      0x00033F00
    dw      0x0010
    times 92 db 0
    dw      104
tss_end:

idt_base:
%assign vec 0
%rep 32
    dw      ((PM32_ORG & 0xFFFF) + isr_stub_%+vec)
    dw      0x0008
    db      0x00
    db      0x8E
    dw      ((PM32_ORG >> 16) & 0xFFFF)
%assign vec vec+1
%endrep
    times (128 - 32) * 8 db 0
    dw      ((PM32_ORG & 0xFFFF) + isr_stub_80)
    dw      0x0008
    db      0x00
    db      0xEE
    dw      ((PM32_ORG >> 16) & 0xFFFF)
    times (256 - 129) * 8 db 0

BITS 32

pm_entry32:
    cli
    mov     ax, 0x0010
    mov     ds, ax
    mov     es, ax
    mov     fs, ax
    mov     gs, ax
    mov     ss, ax
    mov     esp, 0x00033F00
    mov     ax, 0x0038
    ltr     ax
    cmp     byte [(PM32_ORG + use_pae)], 0
    je      .legacy_pg
    mov     eax, cr4
    or      eax, 0x00000020
    mov     cr4, eax
    mov     ecx, 0xC0000080
    xor     edx, edx
    mov     eax, 0x00000800
    wrmsr
    mov     eax, 0x00030000
    mov     cr3, eax
    jmp     .enable_pg
.legacy_pg:
    mov     eax, 0x00030000
    mov     cr3, eax
.enable_pg:
    mov     eax, cr0
    or      eax, 0x80000000
    mov     cr0, eax
    jmp     short .pg_on
.pg_on:
    push    dword 0x00000023
    mov     eax, [(PM32_ORG + ctx_esp)]
    push    eax
    mov     eax, [(PM32_ORG + ctx_eflags)]
    push    eax
    push    dword 0x0000001B
    mov     eax, [(PM32_ORG + ctx_eip)]
    push    eax
    mov     ax, 0x0023
    mov     ds, ax
    mov     es, ax
    mov     fs, ax
    mov     gs, ax
    mov     ebx, [(PM32_ORG + ctx_ebx)]
    mov     ecx, [(PM32_ORG + ctx_ecx)]
    mov     edx, [(PM32_ORG + ctx_edx)]
    mov     esi, [(PM32_ORG + ctx_esi)]
    mov     edi, [(PM32_ORG + ctx_edi)]
    mov     ebp, [(PM32_ORG + ctx_ebp)]
    mov     eax, [(PM32_ORG + ctx_eax)]
    iretd

%assign stvec 0
%rep 32
isr_stub_%+stvec:
%if stvec = 8 || stvec = 10 || stvec = 11 || stvec = 12 || stvec = 13 || stvec = 14 || stvec = 17 || stvec = 21 || stvec = 29 || stvec = 30
%else
    push    dword 0
%endif
    push    dword stvec
    jmp     isr_common
%assign stvec stvec+1
%endrep

isr_stub_80:
    push    dword 0
    push    dword 0x80
    jmp     isr_common

isr_common:
    mov     [(PM32_ORG + ctx_eax)], eax
    mov     [(PM32_ORG + ctx_ebx)], ebx
    mov     [(PM32_ORG + ctx_ecx)], ecx
    mov     [(PM32_ORG + ctx_edx)], edx
    mov     [(PM32_ORG + ctx_esi)], esi
    mov     [(PM32_ORG + ctx_edi)], edi
    mov     [(PM32_ORG + ctx_ebp)], ebp
    mov     ax, 0x0010
    mov     ds, ax
    mov     es, ax
    mov     fs, ax
    mov     gs, ax
    cld
    mov     eax, [esp]
    mov     [(PM32_ORG + ctx_vec)], eax
    mov     eax, [esp + 4]
    mov     [(PM32_ORG + ctx_err)], eax
    mov     eax, [esp + 8]
    mov     [(PM32_ORG + ctx_eip)], eax
    mov     eax, [esp + 16]
    and     eax, 0xFFFEFEFF
    mov     [(PM32_ORG + ctx_eflags)], eax
    mov     eax, [esp + 20]
    mov     [(PM32_ORG + ctx_esp)], eax
    mov     [(PM32_ORG + ctx_fault_esp)], eax
    mov     ax, [esp + 24]
    mov     [(PM32_ORG + ctx_fault_ss)], ax
    mov     eax, 0
    cmp     dword [(PM32_ORG + ctx_vec)], 14
    jne     .no_cr2
    mov     eax, cr2
.no_cr2:
    mov     [(PM32_ORG + ctx_cr2)], eax
    mov     eax, [(PM32_ORG + ctx_vec)]
    cmp     eax, 0x80
    jne     .not_exit
    mov     dword [(PM32_ORG + ctx_status)], 0
    jmp     unwind_pm
.not_exit:
    cmp     eax, 1
    jne     .is_fault
    mov     dword [(PM32_ORG + ctx_status)], 2
    jmp     unwind_pm
.is_fault:
    mov     dword [(PM32_ORG + ctx_status)], 1
    jmp     unwind_pm

unwind_pm:
    cli
    mov     eax, cr0
    and     eax, 0x7FFFFFFF
    mov     cr0, eax
    xor     eax, eax
    mov     cr3, eax
    mov     ax, 0x0030
    mov     ds, ax
    mov     es, ax
    mov     fs, ax
    mov     gs, ax
    mov     ss, ax
    mov     esp, 0x00003E00
    jmp     dword 0x0028:ret16_pm

BITS 16
ret16_pm:
    mov     ax, 0x0030
    mov     ds, ax
    mov     es, ax
    mov     fs, ax
    mov     gs, ax
    mov     ss, ax
    lidt    [cs:idtr_real]
    mov     eax, cr0
    and     al, 0xFE
    mov     cr0, eax
    jmp     0x2400:ret16_real

ret16_real:
    mov     ax, PM32_SEG
    mov     ds, ax
    mov     ax, [caller_ss]
    mov     ss, ax
    mov     sp, [caller_sp]
    mov     ax, [ctx_status]
    push    ax
    mov     ax, [caller_ds]
    mov     ds, ax
    mov     ax, [cs:caller_es]
    mov     es, ax
    pop     ax
    sti
    cmp     ax, 1
    je      .fault_ret
    clc
    retf
.fault_ret:
    stc
    retf

times PM32_MAX_BYTES - ($ - $$) db 0
