%include "config/memory.asm"

BITS 16
ORG 0

snap_api:
snap_init_entry:
    jmp     near snap_init
snap_take_entry:
    jmp     near snap_take
snap_undo_entry:
    jmp     near snap_undo
snap_info_entry:
    jmp     near snap_info

SNAP_STRIDE     equ 0x2100
SNAP_RING_BYTES equ SNAP_STRIDE * 32

snap_ready      db 0
snap_base       dd 0
snap_head       dw 0
snap_count      dw 0
meta_tmp        times 96 db 0

snap_info:
    mov     al, [cs:snap_ready]
    mov     eax, [cs:snap_base]
    retf

snap_init:
    push    ds
    push    es
    pusha
    call    snap_init_core
    popa
    pop     es
    pop     ds
    retf

snap_init_core:
    mov     ax, SNAP_SEG
    mov     ds, ax
    mov     word [snap_head], 0
    mov     word [snap_count], 0
    mov     byte [snap_ready], 0
    call    snap_read_e820
    mov     cx, [e820_count]
    test    cx, cx
    jz      .no_room
    mov     bx, e820_buf
.entry:
    cmp     dword [bx + 16], 1
    jne     .next
    cmp     dword [bx + 4], 0
    jne     .next
    cmp     dword [bx + 12], 0
    jne     .next
    mov     eax, [bx]
    cmp     eax, 0x00100000
    jae     .base_ok
    mov     eax, 0x00100000
.base_ok:
    add     eax, 0xFFF
    and     eax, 0xFFFFF000
    mov     edx, eax
    add     eax, SNAP_RING_BYTES
    jc      .next
    mov     ecx, [bx + 8]
    add     ecx, [bx]
    jc      .found
    cmp     eax, ecx
    jbe     .found
    jmp     .next
.found:
    mov     [snap_base], edx
    mov     byte [snap_ready], 1
    clc
    ret
.next:
    add     bx, E820_ENTRY_SIZE
    dec     cx
    jnz     .entry
.no_room:
    stc
    ret

snap_read_e820:
    push    es
    mov     ax, SNAP_SEG
    mov     es, ax
    mov     di, e820_buf
    mov     word [e820_count], 0
    xor     ebx, ebx
.loop:
    mov     eax, 0xE820
    mov     edx, 0x534D4150
    mov     ecx, 20
    int     0x15
    jc      .done
    cmp     eax, 0x534D4150
    jne     .done
    inc     word [e820_count]
    cmp     word [e820_count], 16
    jae     .done
    add     di, E820_ENTRY_SIZE
    test    ebx, ebx
    jz      .done
    jmp     .loop
.done:
    mov     ax, SNAP_SEG
    mov     ds, ax
    pop     es
    ret

e820_count  dw 0
e820_buf    times 16 * 20 db 0

snap_take:
    push    ds
    push    es
    pusha
    mov     ax, SNAP_SEG
    mov     ds, ax
    mov     di, meta_tmp
    mov     cx, 96
.copy_meta:
    mov     al, [es:si]
    mov     [di], al
    inc     si
    inc     di
    loop    .copy_meta
    cmp     byte [snap_ready], 1
    je      .ready
    call    snap_init_core
    jc      .fail
.ready:
    call    snap_ensure_a20
    jc      .fail
    mov     ax, [snap_head]
    movzx   eax, ax
    imul    eax, eax, SNAP_STRIDE
    mov     ebx, [snap_base]
    add     ebx, eax
    mov     [ring_ptr], ebx
    mov     esi, SNAP_ORG + meta_tmp
    mov     edi, ebx
    mov     ecx, 96
    call    copy_to_high
    mov     edi, [ring_ptr]
    add     edi, 128
    mov     esi, SHELLCODE_BASE
    mov     ecx, 4096
    call    copy_to_high
    mov     edi, [ring_ptr]
    add     edi, 4224
    mov     esi, 0x6000
    mov     ecx, 4096
    call    copy_to_high
    inc     word [snap_head]
    and     word [snap_head], 31
    cmp     word [snap_count], 32
    jae     .count_done
    inc     word [snap_count]
.count_done:
    popa
    pop     es
    pop     ds
    clc
    retf
.fail:
    popa
    pop     es
    pop     ds
    stc
    retf

snap_undo:
    push    ds
    push    es
    pusha
    mov     ax, SNAP_SEG
    mov     ds, ax
    cmp     word [snap_count], 0
    je      .fail
    cmp     byte [snap_ready], 1
    jne     .fail
    mov     ax, [snap_head]
    dec     ax
    and     ax, 31
    mov     [snap_head], ax
    movzx   eax, ax
    imul    eax, eax, SNAP_STRIDE
    mov     ebx, [snap_base]
    add     ebx, eax
    mov     [ring_ptr], ebx
    mov     esi, ebx
    mov     edi, SNAP_ORG + meta_tmp
    mov     ecx, 96
    call    copy_from_high
    mov     esi, [ring_ptr]
    add     esi, 4224
    mov     edi, 0x6000
    mov     ecx, 4096
    call    copy_from_high
    mov     esi, [ring_ptr]
    add     esi, 128
    mov     edi, SHELLCODE_BASE
    mov     ecx, 4096
    call    copy_from_high
    dec     word [snap_count]
    popa
    pop     es
    pop     dx
    mov     [cs:caller_ds], dx
    mov     ax, SNAP_SEG
    mov     ds, ax
    mov     si, meta_tmp
    mov     cx, 96
    cld
    rep     movsb
    mov     ax, [cs:caller_ds]
    mov     ds, ax
    clc
    retf
.fail:
    popa
    pop     es
    pop     ds
    stc
    retf

caller_ds   dw 0

ring_ptr dd 0

copy_to_high:
    push    ax
    push    ebx
    pushf
    cli
    call    unreal_enter
    cld
.loop:
    test    ecx, ecx
    jz      .done
    mov     eax, [ds:esi]
    mov     [es:edi], eax
    add     esi, 4
    add     edi, 4
    sub     ecx, 4
    jmp     .loop
.done:
    mov     ax, SNAP_SEG
    mov     ds, ax
    mov     es, ax
    popf
