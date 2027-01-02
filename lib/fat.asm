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

fat_cmd_rename:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_parse_input_name
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jnz     .isdir
    mov     ax, [fat_found_lba]
    mov     [fat_ren_lba], ax
    mov     ax, [fat_found_off]
    mov     [fat_ren_off], ax
.skip_old:
    cmp     byte [si], 0
    je      .usage
    cmp     byte [si], ' '
    je      .old_done
    inc     si
    jmp     .skip_old
.old_done:
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_parse_input_name
    call    fat_find_entry
    jc      .target_free
    mov     ax, [fat_found_lba]
    cmp     ax, [fat_ren_lba]
    jne     .exists
    mov     ax, [fat_found_off]
    cmp     ax, [fat_ren_off]
    jne     .exists
.target_free:
    mov     ax, [fat_ren_lba]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .readerr
    mov     di, fat_buf
    add     di, [fat_ren_off]
    mov     si, fat_namebuf
    mov     cx, 11
.copy_name:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jnz     .copy_name
    mov     ax, [fat_ren_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .writeerr
    mov     si, str_fat_rename_ok
    call    log_partial
    mov     si, fat_namebuf
    call    fat_format_short
    mov     si, fat_dispbuf
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.usage:
    mov     si, str_fat_rename_usage
    call    log_error_msg
    popa
    stc
    ret
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
    popa
    stc
    ret
.isdir:
    mov     si, str_fat_is_dir
    call    log_error_msg
    popa
    stc
    ret
.exists:
    mov     si, str_fat_exists
    call    log_error_msg
    popa
    stc
    ret
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    stc
    ret
.writeerr:
    mov     si, str_fat_write_err
    call    log_error_msg
    popa
    stc
    ret

fat_cmd_rm:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_parse_input_name
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jnz     .isdir
    call    fat_load_table
    jc      .readerr
    mov     ax, [fat_found_cluster]
    call    fat_free_chain
    mov     ax, [fat_found_lba]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .readerr
    mov     bx, [fat_found_off]
    mov     byte [fat_buf + bx], 0xE5
    mov     ax, [fat_found_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .writeerr
    call    fat_sync_table
    jc      .writeerr
    mov     si, str_fat_rm_ok
    call    log_partial
    mov     si, fat_namebuf
    call    fat_format_short
    mov     si, fat_dispbuf
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.usage:
    mov     si, str_fat_rm_usage
    call    log_error_msg
    popa
    stc
    ret
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
    popa
    stc
    ret
.isdir:
    mov     si, str_fat_is_dir
    call    log_error_msg
    popa
    stc
    ret
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    stc
    ret
.writeerr:
    mov     si, str_fat_write_err
    call    log_error_msg
    popa
    stc
    ret

fat_cmd_df:
    pusha
    call    fat_load_table
    jc      .readerr
    mov     word [fat_df_free], 0
    mov     word [fat_df_scan], 2
.scan:
    mov     ax, [fat_df_scan]
    cmp     ax, FAT_TOTAL_SECTORS - FAT_DATA_LBA + 2
    jae     .done_scan
    call    fat_table_get
    test    ax, ax
    jnz     .used
    inc     word [fat_df_free]
.used:
    inc     word [fat_df_scan]
    jmp     .scan
.done_scan:
    mov     si, str_fat_df_free
    call    log_partial
    mov     ax, [fat_df_free]
    call    log_decimal
    mov     si, str_fat_df_kb
    call    log_partial
    mov     ax, [fat_df_free]
    shr     ax, 1
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    clc
    ret
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    stc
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

fat_parse_input_name:
    pusha
    mov     di, fat_namebuf
    mov     cx, 11
    mov     al, ' '
.fill:
    mov     [di], al
    inc     di
    loop    .fill
    mov     di, fat_namebuf
    mov     cx, 8
.base:
    test    cx, cx
    jz      .skip_base
    mov     al, [si]
    test    al, al
    jz      .done
    cmp     al, ' '
    je      .done
    cmp     al, '.'
    je      .dot
    call    to_upper
    mov     [di], al
    inc     di
    inc     si
    dec     cx
    jmp     .base
.skip_base:
    mov     al, [si]
    test    al, al
    jz      .done
    cmp     al, ' '
    je      .done
    cmp     al, '.'
    je      .dot
    inc     si
    jmp     .skip_base
.dot:
    inc     si
    mov     di, fat_namebuf + 8
    mov     cx, 3
.ext:
    test    cx, cx
    jz      .done
    mov     al, [si]
    test    al, al
    jz      .done
    cmp     al, ' '
    je      .done
    call    to_upper
    mov     [di], al
    inc     di
    inc     si
    dec     cx
    jmp     .ext
.done:
    popa
    ret

fat_find_entry:
    pusha
    mov     word [fat_sec], 0
.sec:
    cmp     word [fat_sec], FAT_ROOT_SECTORS
    jae     .notfound
    mov     ax, FAT_ROOT_LBA
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .notfound
    mov     word [fat_off], 0
.entry:
    cmp     word [fat_off], 512
    jae     .nextsec
    mov     bx, [fat_off]
    mov     si, fat_buf
    add     si, bx
    cmp     byte [si], 0
    je      .notfound
    cmp     byte [si], 0xE5
    je      .nextentry
    mov     al, [si + 11]
    test    al, 0x08
    jnz     .nextentry
    mov     ah, al
    and     ah, 0x0F
    cmp     ah, 0x0F
    je      .nextentry
    mov     di, fat_namebuf
    mov     cx, 11
.cmp:
    mov     al, [si]
    cmp     al, [di]
    jne     .nextentry
    inc     si
    inc     di
    loop    .cmp
    mov     bx, [fat_off]
    mov     si, fat_buf
    add     si, bx
    mov     ax, [si + 26]
    mov     [fat_found_cluster], ax
    mov     ax, [si + 28]
    mov     [fat_found_size], ax
    mov     ax, [si + 30]
    mov     [fat_found_size + 2], ax
    mov     al, [si + 11]
    mov     [fat_found_attr], al
    mov     ax, [fat_sec]
    add     ax, FAT_ROOT_LBA
    mov     [fat_found_lba], ax
    mov     ax, [fat_off]
    mov     [fat_found_off], ax
    popa
    clc
    ret
.nextentry:
    add     word [fat_off], 32
    jmp     .entry
.nextsec:
    inc     word [fat_sec]
    jmp     .sec
.notfound:
    popa
    stc
    ret

fat_cluster_lba:
    sub     ax, 2
    add     ax, FAT_DATA_LBA
    ret

fat_next_cluster:
    push    bx
    push    cx
    push    dx
    push    si
    mov     si, ax
    mov     dx, ax
    shr     dx, 1
    add     dx, si
    mov     ax, dx
    shr     ax, 9
    add     ax, FAT_RESERVED_SECTORS
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .fail
    mov     cx, dx
    and     cx, 0x1FF
    cmp     cx, 511
    jne     .no_cross
    inc     ax
    mov     bx, fat_buf + 512
    call    fat_read_sector
    jc      .fail
.no_cross:
    mov     bx, cx
    mov     ax, [fat_buf + bx]
    test    si, 1
    jnz     .odd
    and     ax, 0x0FFF
    jmp     .ok
.odd:
    shr     ax, 4
    and     ax, 0x0FFF
.ok:
    pop     si
    pop     dx
    pop     cx
    pop     bx
    clc
    ret
.fail:
    pop     si
    pop     dx
    pop     cx
    pop     bx
    stc
    ret

fat_flush_line:
    pusha
    mov     bx, [fat_linepos]
    mov     byte [fat_linebuf + bx], 0
    mov     si, fat_linebuf
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     word [fat_linepos], 0
    inc     word [fat_lines]
    popa
    ret

fat_cmd_cat:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_parse_input_name
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jnz     .isdir
    mov     ax, [fat_found_size]
    mov     [fat_remain], ax
    mov     word [fat_linepos], 0
    mov     word [fat_lines], 0
    mov     word [fat_guard], 0
    test    ax, ax
    jz      .done
    mov     ax, [fat_found_cluster]
    mov     [fat_cluster], ax
.loop:
    cmp     word [fat_remain], 0
    je      .flush_end
    cmp     word [fat_lines], 64
    jae     .trunc
    cmp     word [fat_guard], 128
    jae     .flush_end
    mov     ax, [fat_cluster]
    cmp     ax, 2
    jb      .flush_end
    cmp     ax, 0xFF8
    jae     .flush_end
    call    fat_cluster_lba
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .readerr
    mov     word [fat_byte_idx], 0
.byte_loop:
    cmp     word [fat_remain], 0
    je      .cluster_done
    cmp     word [fat_byte_idx], 512
    jae     .cluster_done
    mov     bx, [fat_byte_idx]
    mov     al, [fat_buf + bx]
    inc     word [fat_byte_idx]
    dec     word [fat_remain]
    cmp     al, 0x0D
    je      .byte_loop
    cmp     al, 0x0A
    je      .newline
    cmp     al, 0x20
    jb      .byte_loop
    cmp     al, 0x7E
    ja      .byte_loop
    mov     bx, [fat_linepos]
    mov     [fat_linebuf + bx], al
    inc     bx
    mov     [fat_linepos], bx
    cmp     bx, 52
    jb      .byte_loop
    call    fat_flush_line
    jmp     .byte_loop
.newline:
    call    fat_flush_line
    jmp     .byte_loop
.cluster_done:
    cmp     word [fat_remain], 0
    je      .flush_end
    inc     word [fat_guard]
    mov     ax, [fat_cluster]
    call    fat_next_cluster
    jc      .flush_end
    mov     [fat_cluster], ax
    jmp     .loop
.flush_end:
    cmp     word [fat_linepos], 0
    je      .done
    call    fat_flush_line
    jmp     .done
.trunc:
    mov     si, str_fat_trunc
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    jmp     .done
.done:
    popa
    ret
.usage:
    mov     si, str_fat_cat_usage
    call    log_error_msg
    popa
    ret
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
    popa
    ret
.isdir:
    mov     si, str_fat_is_dir
    call    log_error_msg
    popa
    ret
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    ret

fat_format_short:
    pusha
    mov     di, fat_dispbuf
    mov     cx, 8
.copy_base:
    lodsb
    mov     [di], al
    inc     di
    loop    .copy_base
.trim_base:
    cmp     di, fat_dispbuf
    je      .base_done
    cmp     byte [di - 1], ' '
    jne     .base_done
    dec     di
    jmp     .trim_base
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
.copy_ext:
    lodsb
    mov     [di], al
    inc     di
    loop    .copy_ext
.trim_ext:
    cmp     byte [di - 1], ' '
    jne     .finish
    dec     di
    jmp     .trim_ext
.finish:
    mov     byte [di], 0
    popa
    ret

fat_cmd_load:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_parse_input_name
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jnz     .isdir
    cmp     word [fat_found_size + 2], 0
    jne     .toolarge
    mov     ax, [fat_found_size]
    test    ax, ax
    jz      .empty
    cmp     ax, 4096
    ja      .toolarge
    mov     [fat_remain], ax
    mov     [fat_load_total], ax
    mov     word [fat_guard], 0
    mov     ax, [fat_found_cluster]
    mov     [fat_cluster], ax

    push    es
    xor     ax, ax
    mov     es, ax
    mov     di, SHELLCODE_BASE
    mov     cx, 4096
    mov     al, 0
    cld
    rep     stosb

    mov     di, SHELLCODE_BASE
.loop:
    cmp     word [fat_remain], 0
    je      .loaded
    cmp     word [fat_guard], 128
    jae     .loaded
    mov     ax, [fat_cluster]
    cmp     ax, 2
    jb      .loaded
    cmp     ax, 0xFF8
    jae     .loaded
    call    fat_cluster_lba
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .readerr_es
    mov     cx, [fat_remain]
    cmp     cx, 512
    jbe     .copy_bytes
    mov     cx, 512
.copy_bytes:
    mov     si, fat_buf
    mov     ax, cx
    sub     [fat_remain], ax
    cld
    rep     movsb
    cmp     word [fat_remain], 0
    je      .loaded
    inc     word [fat_guard]
    mov     ax, [fat_cluster]
    call    fat_next_cluster
    jc      .loaded
    mov     [fat_cluster], ax
    jmp     .loop
.loaded:
    pop     es
    mov     si, str_fat_load_ok
    call    log_partial
    mov     ax, [fat_load_total]
    call    log_decimal
    mov     si, str_fat_load_at
    call    log_partial
    mov     si, fat_namebuf
    call    fat_format_short
    mov     si, fat_dispbuf
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.readerr_es:
    pop     es
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    ret
.usage:
    mov     si, str_fat_load_usage
    call    log_error_msg
    popa
    ret
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
    popa
    ret
.isdir:
    mov     si, str_fat_is_dir
    call    log_error_msg
    popa
    ret
.empty:
    mov     si, str_fat_empty_file
    call    log_error_msg
    popa
    ret
.toolarge:
    mov     si, str_fat_too_large
    call    log_error_msg
    popa
    ret

fat_write_sector:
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
    mov     ah, 0x43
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

fat_table_get:
    push    bx
    push    dx
    mov     dx, ax
    mov     bx, ax
    shr     bx, 1
    add     bx, ax
    mov     ax, [fat_table + bx]
    test    dx, 1
    jnz     .odd
    and     ax, 0x0FFF
    jmp     .done
.odd:
    shr     ax, 4
    and     ax, 0x0FFF
.done:
    pop     dx
    pop     bx
    ret

fat_table_set:
    push    ax
    push    bx
    push    cx
    push    dx
    push    si
    mov     dx, ax
    mov     si, ax
    shr     si, 1
    add     si, ax
    test    dx, 1
    jnz     .odd
    mov     al, bl
    mov     [fat_table + si], al
    mov     al, bh
    and     al, 0x0F
    mov     ah, [fat_table + si + 1]
    and     ah, 0xF0
    or      al, ah
    mov     [fat_table + si + 1], al
    jmp     .done
.odd:
    mov     al, bl
    mov     ah, al
    and     al, 0x0F
    shl     al, 4
    mov     dl, [fat_table + si]
    and     dl, 0x0F
    or      al, dl
    mov     [fat_table + si], al
    shr     ah, 4
    mov     al, bh
    shl     al, 4
    or      al, ah
    mov     [fat_table + si + 1], al
.done:
    pop     si
    pop     dx
    pop     cx
    pop     bx
    pop     ax
    ret

fat_find_free_slot:
    pusha
    mov     word [fat_sec], 0
.sec:
    cmp     word [fat_sec], FAT_ROOT_SECTORS
    jae     .full
    mov     ax, FAT_ROOT_LBA
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .full
    mov     word [fat_off], 0
.entry:
    cmp     word [fat_off], 512
    jae     .nextsec
    mov     bx, [fat_off]
    mov     al, [fat_buf + bx]
    test    al, al
    jz      .found
    cmp     al, 0xE5
    je      .found
    add     word [fat_off], 32
    jmp     .entry
.found:
    mov     ax, [fat_sec]
    add     ax, FAT_ROOT_LBA
    mov     [fat_slot_lba], ax
    mov     ax, [fat_off]
    mov     [fat_slot_off], ax
    popa
    clc
    ret
.nextsec:
    inc     word [fat_sec]
    jmp     .sec
.full:
    popa
    stc
    ret

fat_load_table:
    pusha
    mov     word [fat_sec], 0
.loop:
    cmp     word [fat_sec], FAT_SECTORS
    jae     .ok
    mov     ax, FAT_RESERVED_SECTORS
    add     ax, [fat_sec]
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    call    fat_read_sector
    jc      .fail
    inc     word [fat_sec]
    jmp     .loop
.ok:
    popa
    clc
    ret
.fail:
    popa
    stc
    ret

fat_sync_table:
    pusha
    mov     word [fat_sec], 0
.loop:
    cmp     word [fat_sec], FAT_SECTORS
    jae     .ok
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    mov     ax, FAT_RESERVED_SECTORS
    add     ax, [fat_sec]
    call    fat_write_sector
    jc      .fail
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    mov     ax, FAT_RESERVED_SECTORS + FAT_SECTORS
    add     ax, [fat_sec]
    call    fat_write_sector
    jc      .fail
    inc     word [fat_sec]
    jmp     .loop
.ok:
    popa
    clc
    ret
.fail:
    popa
    stc
    ret

fat_alloc_cluster:
    push    bx
    push    cx
    push    dx
    mov     dx, [fat_alloc_hint]
    cmp     dx, 2
    jae     .loop
    mov     dx, 2
.loop:
    cmp     dx, FAT_TOTAL_SECTORS - FAT_DATA_LBA + 2
    jae     .full
    mov     ax, dx
    call    fat_table_get
    test    ax, ax
    jz      .found
    inc     dx
    jmp     .loop
.found:
    mov     ax, dx
    inc     word [fat_alloc_hint]
    mov     bx, 0x0FFF
    call    fat_table_set
    mov     ax, dx
    pop     dx
    pop     cx
    pop     bx
    clc
    ret
.full:
    pop     dx
    pop     cx
    pop     bx
    stc
    ret

fat_free_chain:
    pusha
    mov     [fat_chain_cur], ax
    mov     word [fat_chain_guard], 0
.loop:
    mov     ax, [fat_chain_cur]
    cmp     ax, 2
    jb      .done
    cmp     ax, 0xFF8
    jae     .done
    inc     word [fat_chain_guard]
    cmp     word [fat_chain_guard], FAT_TOTAL_SECTORS - FAT_DATA_LBA + 4
    ja      .done
    call    fat_table_get
    mov     [fat_chain_next], ax
    mov     ax, [fat_chain_cur]
    xor     bx, bx
    call    fat_table_set
    mov     ax, [fat_chain_next]
    mov     [fat_chain_cur], ax
    jmp     .loop
.done:
    popa
    clc
    ret

fat_stream_begin:
    pusha
    call    fat_load_table
    jc      .fail
    mov     word [fat_st_first], 0
    mov     word [fat_st_prev], 0
    mov     word [fat_st_size], 0
    mov     word [fat_st_size + 2], 0
    mov     word [fat_st_used], 0
    mov     word [fat_alloc_hint], 2
    popa
    clc
    ret
.fail:
    popa
    stc
    ret

fat_stream_flush:
    pusha
    cmp     word [fat_st_used], 0
    je      .ok
    call    fat_alloc_cluster
    jc      .full
    mov     [fat_st_new], ax
    cmp     word [fat_st_first], 0
    jne     .link
    mov     [fat_st_first], ax
    jmp     .write_buf
.link:
    mov     bx, ax
    mov     ax, [fat_st_prev]
    call    fat_table_set
.write_buf:
    mov     cx, 512
    sub     cx, [fat_st_used]
    jz      .zero_done
    push    es
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, fat_st_buf
    add     di, [fat_st_used]
    xor     al, al
    cld
    rep     stosb
    pop     es
.zero_done:
    mov     ax, [fat_st_new]
    call    fat_cluster_lba
    mov     bx, fat_st_buf
    call    fat_write_sector
    jc      .io_fail
    mov     ax, [fat_st_new]
    mov     [fat_st_prev], ax
    mov     word [fat_st_used], 0
.ok:
    popa
    clc
    ret
.full:
    mov     si, str_fat_disk_full
    call    log_error_msg
    popa
    stc
    ret
.io_fail:
    mov     si, str_fat_write_err
    call    log_error_msg
    popa
    stc
    ret

fat_stream_write_block:
    pusha
    test    cx, cx
    jz      .ok
.wloop:
    mov     ax, [fat_st_used]
    cmp     ax, 512
    jb      .space
    call    fat_stream_flush
    jc      .fail
    jmp     .wloop
.space:
    mov     di, fat_st_buf
    add     di, [fat_st_used]
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     word [fat_st_used]
    add     word [fat_st_size], 1
    adc     word [fat_st_size + 2], 0
    dec     cx
    jnz     .wloop
.ok:
    popa
    clc
    ret
.fail:
    popa
    stc
    ret

fat_stream_close:
    pusha
    cmp     word [fat_st_used], 0
    je      .flushed
    call    fat_stream_flush
    jc      .fail
.flushed:
    call    fat_find_entry
    jnc     .found
    call    fat_find_free_slot
    jc      .root_full
    mov     word [fat_close_existing], 0
    jmp     .slot_ready
.found:
    test    byte [fat_found_attr], 0x10
    jnz     .is_dir
    mov     word [fat_close_existing], 1
    mov     ax, [fat_found_cluster]
    mov     [fat_close_old], ax
    mov     ax, [fat_found_lba]
    mov     [fat_slot_lba], ax
    mov     ax, [fat_found_off]
    mov     [fat_slot_off], ax
.slot_ready:
    cmp     word [fat_close_existing], 0
    jne     .overwrite
    call    fat_sync_table
    jc      .fail
    mov     ax, [fat_slot_lba]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .rollback
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     cx, 32
    xor     al, al
.clear_new:
    mov     [di], al
    inc     di
    dec     cx
    jnz     .clear_new
    mov     si, fat_namebuf
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     cx, 11
.copy_new_name:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jnz     .copy_new_name
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     byte [di + 11], 0x20
    mov     ax, [fat_st_first]
    mov     [di + 26], ax
    mov     ax, [fat_st_size]
    mov     [di + 28], ax
    mov     ax, [fat_st_size + 2]
    mov     [di + 30], ax
    mov     ax, [fat_slot_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .rollback
    jmp     .done
.overwrite:
    call    fat_sync_table
    jc      .fail
    mov     ax, [fat_slot_lba]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .rollback
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     byte [di + 11], 0x20
    mov     ax, [fat_st_first]
    mov     [di + 26], ax
    mov     ax, [fat_st_size]
    mov     [di + 28], ax
    mov     ax, [fat_st_size + 2]
    mov     [di + 30], ax
    mov     ax, [fat_slot_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .rollback
    mov     ax, [fat_close_old]
    call    fat_free_chain
    call    fat_sync_table
    jc      .fail
.done:
    popa
    clc
    ret
.rollback:
    mov     ax, [fat_st_first]
    test    ax, ax
    jz      .fail
    call    fat_free_chain
    call    fat_sync_table
    jmp     .fail
.fail:
    mov     si, str_fat_write_err
    call    log_error_msg
    popa
    stc
    ret
.root_full:
    mov     si, str_fat_root_full
    call    log_error_msg
    popa
    stc
    ret
.is_dir:
    mov     si, str_fat_is_dir
    call    log_error_msg
    popa
    stc
    ret

fat_cmd_save:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_parse_input_name
.skip_name:
    cmp     byte [si], 0
    je      .usage
    cmp     byte [si], ' '
    je      .name_done
    inc     si
    jmp     .skip_name
.name_done:
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .usage
    mov     [fat_save_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    parse_decimal_si
    jc      .usage
    test    ax, ax
    jz      .usage
    cmp     ax, 4096
    ja      .toolarge
    mov     [fat_save_len], ax
    mov     bx, [fat_save_addr]
    add     ax, bx
    jnc     .addr_ok
    cmp     ax, 0
    jne     .bad_range
.addr_ok:
    call    fat_find_entry
    jnc     .exists

    mov     word [fat_sec], 0
.load_fat:
    cmp     word [fat_sec], FAT_SECTORS
    jae     .alloc
    mov     ax, FAT_RESERVED_SECTORS
    add     ax, [fat_sec]
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    call    fat_read_sector
    jc      .readerr
    inc     word [fat_sec]
    jmp     .load_fat

.alloc:
    mov     ax, [fat_save_len]
    add     ax, 511
    shr     ax, 9
    mov     [fat_need], ax
    mov     word [fat_alloc_count], 0
    mov     word [fat_scan], 2
.scan:
    mov     cx, [fat_alloc_count]
    cmp     cx, [fat_need]
    jae     .alloc_done
    mov     ax, [fat_scan]
    cmp     ax, FAT_TOTAL_SECTORS - FAT_DATA_LBA + 2
    jae     .full
    call    fat_table_get
    test    ax, ax
    jnz     .next_cluster
    mov     bx, [fat_alloc_count]
    shl     bx, 1
    mov     ax, [fat_scan]
    mov     [fat_alloc + bx], ax
    inc     word [fat_alloc_count]
.next_cluster:
    inc     word [fat_scan]
    jmp     .scan

.alloc_done:
    mov     cx, 0
.chain:
    cmp     cx, [fat_alloc_count]
    jae     .write_data
    mov     bx, cx
    shl     bx, 1
    mov     ax, [fat_alloc + bx]
    mov     bx, cx
    inc     bx
    cmp     bx, [fat_alloc_count]
    jae     .last_cluster
    shl     bx, 1
    mov     bx, [fat_alloc + bx]
    jmp     .set_entry
.last_cluster:
    mov     bx, 0x0FFF
.set_entry:
    call    fat_table_set
    inc     cx
    jmp     .chain

.write_data:
    mov     word [fat_save_idx], 0
    mov     ax, [fat_save_len]
    mov     [fat_save_rem], ax
    mov     ax, [fat_save_addr]
    mov     [fat_save_ptr], ax
.wloop:
    cmp     word [fat_save_rem], 0
    je      .write_fat
    mov     bx, [fat_save_idx]
    shl     bx, 1
    mov     ax, [fat_alloc + bx]
    sub     ax, 2
    add     ax, FAT_DATA_LBA
    mov     [fat_save_lba], ax
    push    es
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, fat_buf
    mov     cx, 512
    xor     al, al
    cld
    rep     stosb
    xor     ax, ax
    mov     es, ax
    mov     si, [fat_save_ptr]
    mov     di, fat_buf
    mov     cx, [fat_save_rem]
    cmp     cx, 512
    jbe     .copy_len
    mov     cx, 512
.copy_len:
    mov     [fat_chunk], cx
.copy_loop:
    mov     al, [es:si]
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jnz     .copy_loop
    pop     es
    mov     ax, [fat_save_ptr]
    add     ax, [fat_chunk]
    mov     [fat_save_ptr], ax
    mov     ax, [fat_save_rem]
    sub     ax, [fat_chunk]
    mov     [fat_save_rem], ax
    mov     ax, [fat_save_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .writeerr
    inc     word [fat_save_idx]
    jmp     .wloop

.write_fat:
    mov     word [fat_sec], 0
.sync_fat:
    cmp     word [fat_sec], FAT_SECTORS
    jae     .write_root
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    mov     ax, FAT_RESERVED_SECTORS
    add     ax, [fat_sec]
    call    fat_write_sector
    jc      .writeerr
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    mov     ax, FAT_RESERVED_SECTORS + FAT_SECTORS
    add     ax, [fat_sec]
    call    fat_write_sector
    jc      .writeerr
    inc     word [fat_sec]
    jmp     .sync_fat

.write_root:
    mov     word [fat_sec], 0
.root_loop:
    cmp     word [fat_sec], FAT_ROOT_SECTORS
    jae     .root_full
    mov     ax, FAT_ROOT_LBA
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .readerr
    mov     word [fat_off], 0
.root_entry:
    cmp     word [fat_off], 512
    jae     .root_next
    mov     bx, [fat_off]
    cmp     byte [fat_buf + bx], 0
    je      .root_free
    cmp     byte [fat_buf + bx], 0xE5
    je      .root_free
    add     word [fat_off], 32
    jmp     .root_entry
.root_free:
    mov     di, fat_buf
    add     di, [fat_off]
    mov     cx, 32
    xor     al, al
.clear_entry:
    mov     [di], al
    inc     di
    dec     cx
    jnz     .clear_entry
    mov     di, fat_buf
    add     di, [fat_off]
    mov     si, fat_namebuf
    mov     cx, 11
.copy_name:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jnz     .copy_name
    mov     di, fat_buf
    add     di, [fat_off]
    mov     byte [di + 11], 0x20
    mov     ax, [fat_alloc]
    mov     [di + 26], ax
    mov     ax, [fat_save_len]
    mov     [di + 28], ax
    mov     word [di + 30], 0
    mov     ax, FAT_ROOT_LBA
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .writeerr
    mov     si, str_fat_save_ok
    call    log_partial
    mov     ax, [fat_save_len]
    call    log_decimal
    mov     si, str_fat_save_as
    call    log_partial
    mov     si, fat_namebuf
    call    fat_format_short
    mov     si, fat_dispbuf
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.root_next:
    inc     word [fat_sec]
    jmp     .root_loop
.usage:
    mov     si, str_fat_save_usage
    call    log_error_msg
    popa
    ret
.exists:
    mov     si, str_fat_exists
    call    log_error_msg
    popa
    ret
.toolarge:
    mov     si, str_fat_too_large
    call    log_error_msg
    popa
    ret
.bad_range:
    mov     si, str_fat_bad_range
    call    log_error_msg
    popa
    ret
.full:
    mov     si, str_fat_disk_full
    call    log_error_msg
    popa
    ret
.root_full:
    mov     si, str_fat_root_full
    call    log_error_msg
    popa
    ret
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
    popa
    ret
.writeerr:
    mov     si, str_fat_write_err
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
fat_found_cluster dw 0
fat_found_size   dd 0
fat_found_attr   db 0
fat_found_lba    dw 0
fat_found_off    dw 0
fat_slot_lba     dw 0
fat_slot_off     dw 0
fat_alloc_hint   dw 2
fat_chain_cur    dw 0
fat_chain_next   dw 0
fat_chain_guard  dw 0
fat_st_first     dw 0
fat_st_prev      dw 0
fat_st_new       dw 0
fat_st_used      dw 0
fat_st_size      dd 0
fat_close_existing dw 0
fat_close_old    dw 0
fat_df_free      dw 0
fat_df_scan      dw 0
fat_ren_lba      dw 0
fat_ren_off      dw 0
fat_st_buf       times 512 db 0
fat_remain       dw 0
fat_cluster      dw 0
fat_byte_idx     dw 0
fat_linepos      dw 0
fat_lines        dw 0
fat_guard        dw 0
fat_linebuf      times 56 db 0
fat_load_total   dw 0
fat_dispbuf      times 16 db 0
fat_save_addr    dw 0
fat_save_len     dw 0
fat_save_rem     dw 0
fat_save_ptr     dw 0
fat_save_lba     dw 0
fat_save_idx     dw 0
fat_chunk        dw 0
fat_need         dw 0
fat_scan         dw 0
fat_alloc_count  dw 0
fat_alloc        times 16 dw 0
fat_table        times FAT_SECTORS * 512 db 0
fat_str_empty    db 0
str_fat_ls_hdr   db "[FAT] root directory:", 0
str_fat_ls_pfx   db "  ", 0
str_fat_dir_mark db " <DIR>", 0
str_fat_gap      db "  ", 0
str_fat_empty    db "  (empty)", 0
str_fat_read_err db "[ERR] FAT sector read failed.", 0
str_fat_cat_usage db "[ERR] Use: cat <filename>", 0
str_fat_not_found db "[ERR] File not found.", 0
str_fat_is_dir   db "[ERR] Entry is a directory.", 0
str_fat_trunc    db "[FAT] output truncated", 0
str_fat_load_usage db "[ERR] Use: load <filename>", 0
str_fat_empty_file db "[ERR] File is empty.", 0
str_fat_too_large db "[ERR] File exceeds 4096 bytes.", 0
str_fat_load_ok  db "[FAT] loaded ", 0
str_fat_load_at  db " bytes from ", 0
str_fat_save_usage db "[ERR] Use: save <name> <hexaddr> <len>", 0
str_fat_exists   db "[ERR] File already exists.", 0
str_fat_bad_range db "[ERR] Address range is invalid.", 0
str_fat_disk_full db "[ERR] No free clusters on disk.", 0
str_fat_root_full db "[ERR] Root directory is full.", 0
str_fat_write_err db "[ERR] FAT sector write failed.", 0
str_fat_save_ok  db "[FAT] saved ", 0
str_fat_save_as  db " bytes as ", 0
str_fat_df_free  db "[DF] free clusters: ", 0
str_fat_df_kb    db "  free KB: ", 0
str_fat_rm_usage db "[ERR] Use: rm <filename>", 0
str_fat_rm_ok    db "[FAT] deleted ", 0
str_fat_rename_usage db "[ERR] Use: rename <old> <new>", 0
str_fat_rename_ok db "[FAT] renamed to ", 0

%endif
