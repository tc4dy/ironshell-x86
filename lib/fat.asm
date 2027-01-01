%include "config/memory.asm"

%ifndef LIB_FAT_ASM
%define LIB_FAT_ASM

fat_read_sector:
    pusha
    push    ds
    push    es
    mov     si, ax
    mov     di, bx
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    mov     [fat_dap_lba], si
    mov     [fat_dap_off], di
    mov     word [fat_dap_seg], STAGE2_SEG
    mov     byte [fat_retry], 3
.retry:
    mov     ah, 0x42
    mov     dl, [engine_drive]
    mov     si, fat_dap
    int     0x13
    jnc     .ok
    xor     ah, ah
    mov     dl, [engine_drive]
    int     0x13
    dec     byte [fat_retry]
    jnz     .retry
    pop     es
    pop     ds
    popa
    stc
    ret
.ok:
    pop     es
    pop     ds
    popa
    clc
    ret

fat_format_name:
    pusha
    mov     di, fat_namebuf
    mov     cx, 8
.base_loop:
    mov     al, [si]
    call    to_upper
    mov     [di], al
    inc     si
    inc     di
    loop    .base_loop
.base_trim:
    cmp     di, fat_namebuf
    je      .base_done
    cmp     byte [di - 1], ' '
    jne     .base_done
    dec     di
    jmp     .base_trim
.base_done:
    mov     al, [si]
    cmp     al, ' '
    jne     .ext_yes
    mov     al, [si + 1]
    cmp     al, ' '
    jne     .ext_yes
    mov     al, [si + 2]
    cmp     al, ' '
    je      .finish
.ext_yes:
    mov     byte [di], '.'
    inc     di
    mov     cx, 3
.ext_loop:
    mov     al, [si]
    call    to_upper
    mov     [di], al
    inc     si
    inc     di
    loop    .ext_loop
.ext_trim:
    cmp     byte [di - 1], ' '
    jne     .finish
    dec     di
    jmp     .ext_trim
.finish:
    mov     byte [di], 0
    popa
    ret

fat_cmd_ls:
    pusha
    mov     si, str_fat_ls_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    mov     word [fat_count], 0
    mov     word [fat_sec], 0
.sec_loop:
    cmp     word [fat_sec], FAT_ROOT_SECTORS
    jae     .done
    mov     ax, FAT_ROOT_LBA
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .err
    mov     word [fat_off], 0
.entry_loop:
    cmp     word [fat_off], 512
    jae     .next_sec
    mov     si, fat_buf
    add     si, [fat_off]
    mov     al, [si]
    test    al, al
    jz      .done
    cmp     al, 0xE5
    je      .next_entry
    mov     al, [si + 11]
    test    al, 0x08
    jnz     .next_entry
    mov     ah, al
    and     ah, 0x0F
    cmp     ah, 0x0F
    je      .next_entry
    mov     [fat_attr], al
    mov     ax, [si + 28]
    mov     [fat_size], ax
    call    fat_format_name
    mov     si, str_fat_ls_pfx
    call    log_partial
    mov     si, fat_namebuf
    call    log_partial
    test    byte [fat_attr], 0x10
    jz      .show_size
    mov     si, str_fat_dir_mark
    call    log_partial
    jmp     .line_end
.show_size:
    mov     si, str_fat_gap
    call    log_partial
    mov     ax, [fat_size]
    call    log_decimal
.line_end:
    mov     si, fat_str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    inc     word [fat_count]
.next_entry:
    add     word [fat_off], 32
    jmp     .entry_loop
.next_sec:
    inc     word [fat_sec]
    jmp     .sec_loop
.done:
    cmp     word [fat_count], 0
    jne     .out
    mov     si, str_fat_empty
    mov     bl, LOG_SLOT_DIM
    call    log_colored
.out:
    popa
    ret
.err:
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    ret

fat_dap          db 0x10, 0
fat_dap_count    dw 1
fat_dap_off      dw 0
fat_dap_seg      dw 0
fat_dap_lba      dw 0
fat_dap_lba_mid  dw 0
fat_dap_lba_hi   dd 0
fat_retry        db 0
fat_buf          times 514 db 0
fat_namebuf      times 16 db 0
fat_count        dw 0
fat_sec          dw 0
fat_off          dw 0
fat_attr         db 0
fat_size         dw 0
fat_str_empty    db 0
str_fat_ls_hdr   db "[FAT] root directory:", 0
str_fat_ls_pfx   db "  ", 0
str_fat_dir_mark db " <DIR>", 0
str_fat_gap      db "  ", 0
str_fat_empty    db "  (empty)", 0
str_fat_read_err db "[ERR] FAT sector read failed.", 0

%endif
