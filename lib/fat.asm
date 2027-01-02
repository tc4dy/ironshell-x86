%include "config/memory.asm"

%ifndef LIB_FAT_ASM
%define LIB_FAT_ASM

fat_init:
    pusha
    push    ds
    push    es
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    xor     ax, ax
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .fail
    mov     si, fat_buf
    mov     ax, [si + 11]
    mov     [fat_bytes_sec], ax
    test    ax, ax
    jz      .fail
    mov     al, [si + 13]
    mov     [fat_spc], al
    test    al, al
    jz      .fail
    mov     ax, [si + 14]
    mov     [fat_rsvd], ax
    mov     al, [si + 16]
    mov     [fat_num_fats], al
    mov     ax, [si + 17]
    mov     [fat_root_entries], ax
    mov     ax, [si + 19]
    mov     [fat_total_secs], ax
    mov     ax, [si + 22]
    mov     [fat_fat_secs], ax
    test    ax, ax
    jz      .fail

    mov     ax, [fat_root_entries]
    shl     ax, 5
    xor     dx, dx
    mov     bx, [fat_bytes_sec]
    add     ax, bx
    dec     ax
    jc      .fail
    div     bx
    mov     [fat_root_secs], ax

    xor     ax, ax
    mov     al, [fat_num_fats]
    mul     word [fat_fat_secs]
    add     ax, [fat_rsvd]
    mov     [fat_root_lba], ax
    add     ax, [fat_root_secs]
    mov     [fat_data_lba], ax

    mov     ax, [fat_total_secs]
    sub     ax, [fat_data_lba]
    xor     dx, dx
    xor     bx, bx
    mov     bl, [fat_spc]
    div     bx
    add     ax, 2
    mov     [fat_max_cluster], ax
    add     ax, 2
    mov     [fat_guard_limit], ax
    pop     es
    pop     ds
    popa
    clc
    ret
.fail:
    pop     es
    pop     ds
    popa
    stc
    ret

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

fat_cmd_mkdir:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_resolve_parent
    jc      .notfound
    call    fat_find_entry
    jnc     .exists
    call    fat_load_table
    jc      .readerr
    call    fat_find_free_slot
    jc      .slotfail
    call    fat_alloc_cluster
    jc      .diskfull
    mov     [fat_mk_cluster], ax
    push    es
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, fat_buf
    mov     cx, 512
    xor     al, al
    cld
    rep     stosb
    pop     es
    mov     di, fat_buf
    mov     cx, 11
    mov     al, ' '
.fill_dot:
    mov     [di], al
    inc     di
    loop    .fill_dot
    mov     byte [fat_buf], '.'
    mov     byte [fat_buf + 11], 0x10
    mov     ax, [fat_mk_cluster]
    mov     [fat_buf + 26], ax
    mov     word [fat_buf + 28], 0
    mov     word [fat_buf + 30], 0
    mov     di, fat_buf + 32
    mov     cx, 11
    mov     al, ' '
.fill_dotdot:
    mov     [di], al
    inc     di
    loop    .fill_dotdot
    mov     byte [fat_buf + 32], '.'
    mov     byte [fat_buf + 33], '.'
    mov     byte [fat_buf + 43], 0x10
    mov     ax, [fat_cur_dir]
    mov     [fat_buf + 58], ax
    mov     word [fat_buf + 60], 0
    mov     word [fat_buf + 62], 0
    mov     ax, [fat_mk_cluster]
    call    fat_cluster_lba
    mov     [fat_mk_lba], ax
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .writeerr
    mov     ax, [fat_slot_lba]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .readerr
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     cx, 32
    xor     al, al
.clear_entry:
    mov     [di], al
    inc     di
    dec     cx
    jnz     .clear_entry
    mov     si, fat_namebuf
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     cx, 11
.copy_name:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jnz     .copy_name
    mov     di, fat_buf
    add     di, [fat_slot_off]
    mov     byte [di + 11], 0x10
    mov     ax, [fat_mk_cluster]
    mov     [di + 26], ax
    mov     word [di + 28], 0
    mov     word [di + 30], 0
    mov     ax, [fat_slot_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .writeerr
    call    fat_sync_table
    jc      .writeerr
    mov     si, str_fat_mkdir_ok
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
    mov     si, str_fat_mkdir_usage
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
.exists:
    mov     si, str_fat_exists
    call    log_error_msg
    popa
    stc
    ret
.slotfail:
    mov     si, str_fat_no_slot
    call    log_error_msg
    popa
    stc
    ret
.diskfull:
    mov     si, str_fat_disk_full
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

fat_cmd_cp:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_resolve_parent
    jc      .notfound
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jnz     .isdir
    cmp     word [fat_found_size + 2], 0
    jne     .toolarge
    mov     ax, [fat_found_cluster]
    mov     [fat_cp_cluster], ax
    mov     ax, [fat_found_size]
    mov     [fat_cp_size], ax
    mov     si, fat_namebuf
    mov     di, fat_cp_srcname
    mov     cx, 11
.copy_src_name:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jnz     .copy_src_name
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
.skip_src:
    cmp     byte [si], 0
    je      .usage
    cmp     byte [si], ' '
    je      .src_done
    inc     si
    jmp     .skip_src
.src_done:
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_resolve_parent
    jc      .notfound
    mov     si, fat_namebuf
    mov     di, fat_cp_srcname
    mov     cx, 11
.same_check:
    mov     al, [si]
    cmp     al, [di]
    jne     .names_differ
    inc     si
    inc     di
    dec     cx
    jnz     .same_check
    jmp     .same_file
.names_differ:
    call    fat_stream_begin
    jc      .readerr
    mov     ax, [fat_cp_size]
    mov     [fat_cp_rem], ax
    test    ax, ax
    jz      .copy_done
    mov     word [fat_cp_guard], 0
.cluster_loop:
    cmp     word [fat_cp_rem], 0
    je      .copy_done
    cmp     word [fat_cp_guard], 256
    jae     .copy_done
    inc     word [fat_cp_guard]
    mov     ax, [fat_cp_cluster]
    cmp     ax, 2
    jb      .copy_done
    cmp     ax, 0xFF8
    jae     .copy_done
    call    fat_cluster_lba
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .copy_abort
    mov     cx, [fat_cp_rem]
    cmp     cx, 512
    jbe     .chunk_ok
    mov     cx, 512
.chunk_ok:
    mov     [fat_chunk], cx
    mov     si, fat_buf
    call    fat_stream_write_block
    jc      .copy_abort
    mov     ax, [fat_cp_rem]
    sub     ax, [fat_chunk]
    mov     [fat_cp_rem], ax
    cmp     ax, 0
    je      .copy_done
    mov     ax, [fat_cp_cluster]
    call    fat_next_cluster
    jc      .copy_done
    mov     [fat_cp_cluster], ax
    jmp     .cluster_loop
.copy_done:
    call    fat_stream_close
    jc      .done
    mov     si, str_fat_cp_ok
    call    log_partial
    mov     ax, [fat_cp_size]
    call    log_decimal
    mov     si, str_fat_cp_to
    call    log_partial
    mov     si, fat_namebuf
    call    fat_format_short
    mov     si, fat_dispbuf
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    jmp     .done
.copy_abort:
    mov     si, str_fat_read_err
    call    log_error_msg
    jmp     .done
.usage:
    mov     si, str_fat_cp_usage
    call    log_error_msg
    jmp     .done
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
    jmp     .done
.isdir:
    mov     si, str_fat_is_dir
    call    log_error_msg
    jmp     .done
.same_file:
    mov     si, str_fat_same_file
    call    log_error_msg
    jmp     .done
.toolarge:
    mov     si, str_fat_cp_large
    call    log_error_msg
    jmp     .done
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
.done:
    popa
    ret

fat_cmd_rename:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    fat_resolve_parent
    jc      .notfound
    mov     ax, [fat_cur_dir]
    mov     [fat_ren_dir], ax
    call    fat_find_entry
    jc      .notfound
    mov     ax, [fat_found_lba]
    mov     [fat_ren_lba], ax
    mov     ax, [fat_found_off]
    mov     [fat_ren_off], ax
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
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
    call    fat_resolve_parent
    jc      .notfound
    mov     ax, [fat_cur_dir]
    cmp     ax, [fat_ren_dir]
    jne     .cross_dir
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
.cross_dir:
    mov     si, str_fat_cross_dir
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
    call    fat_resolve_parent
    jc      .notfound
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
    cmp     ax, [fat_max_cluster]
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

fat_list_sector:
    mov     word [fat_off], 0
.entry:
    cmp     word [fat_off], 512
    jae     .nostop
    mov     bx, [fat_off]
    mov     si, fat_buf
    add     si, bx
    mov     al, [si]
    test    al, al
    jz      .stop
    cmp     al, 0xE5
    je      .next
    cmp     al, '.'
    je      .next
    mov     al, [si + 11]
    test    al, 0x08
    jnz     .next
    mov     ah, al
    and     ah, 0x0F
    cmp     ah, 0x0F
    je      .next
    mov     [fat_attr], al
    mov     ax, [si + 28]
    mov     [fat_size], ax
    call    fat_format_short
    mov     si, str_fat_ls_pfx
    call    log_partial
    mov     si, fat_dispbuf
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
.next:
    add     word [fat_off], 32
    jmp     .entry
.stop:
    stc
    ret
.nostop:
    clc
    ret

fat_list_dir:
    mov     word [fat_count], 0
    cmp     word [fat_cur_dir], 0
    jne     .subdir
    mov     word [fat_sec], 0
.root_loop:
    mov     ax, [fat_root_secs]
    cmp     word [fat_sec], ax
    jae     .done
    mov     ax, [fat_root_lba]
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .err
    call    fat_list_sector
    jc      .done
    inc     word [fat_sec]
    jmp     .root_loop
.subdir:
    mov     ax, [fat_cur_dir]
    mov     [fat_walk_cluster], ax
    mov     word [fat_walk_guard], 0
.cluster_loop:
    mov     ax, [fat_walk_cluster]
    cmp     ax, 2
    jb      .done
    cmp     ax, 0xFF8
    jae     .done
    inc     word [fat_walk_guard]
    mov     ax, [fat_guard_limit]
    cmp     word [fat_walk_guard], ax
    ja      .done
    mov     ax, [fat_walk_cluster]
    call    fat_cluster_lba
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .err
    call    fat_list_sector
    jc      .done
    mov     ax, [fat_walk_cluster]
    call    fat_next_cluster
    jc      .done
    mov     [fat_walk_cluster], ax
    jmp     .cluster_loop
.done:
    cmp     word [fat_count], 0
    jne     .ok
    mov     si, str_fat_empty
    mov     bl, LOG_SLOT_DIM
    call    log_colored
.ok:
    clc
    ret
.err:
    mov     si, str_fat_read_err
    call    log_error_msg
    stc
    ret

fat_cmd_ls:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .root
    call    fat_resolve_parent
    jc      .notfound
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jz      .notdir
    mov     ax, [fat_found_cluster]
    cmp     ax, 2
    jb      .notfound
    mov     [fat_cur_dir], ax
    mov     si, str_fat_dir_hdr
    jmp     .header
.root:
    mov     word [fat_cur_dir], 0
    mov     si, str_fat_ls_hdr
.header:
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    call    fat_list_dir
    popa
    ret
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
    popa
    stc
    ret
.notdir:
    mov     si, str_fat_not_dir
    call    log_error_msg
    popa
    stc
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

fat_parse_component_adv:
    push    ax
    push    cx
    push    di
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
    cmp     al, '/'
    je      .done
    cmp     al, '\'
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
    cmp     al, '/'
    je      .done
    cmp     al, '\'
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
    cmp     al, '/'
    je      .done
    cmp     al, '\'
    je      .done
    call    to_upper
    mov     [di], al
    inc     di
    inc     si
    dec     cx
    jmp     .ext
.done:
    pop     di
    pop     cx
    pop     ax
    ret

fat_resolve_parent:
    push    ax
    push    bx
    mov     word [fat_cur_dir], 0
.loop:
    mov     al, [si]
    test    al, al
    jz      .fail
    cmp     al, ' '
    je      .fail
    cmp     al, '/'
    je      .fail
    cmp     al, '\'
    je      .fail
    call    fat_parse_component_adv
    mov     al, [si]
    cmp     al, '/'
    je      .slash
    cmp     al, '\'
    je      .slash
    pop     bx
    pop     ax
    clc
    ret
.slash:
    inc     si
    call    fat_find_entry
    jc      .fail
    test    byte [fat_found_attr], 0x10
    jz      .fail
    mov     ax, [fat_found_cluster]
    cmp     ax, 2
    jb      .fail
    mov     [fat_cur_dir], ax
    jmp     .loop
.fail:
    pop     bx
    pop     ax
    stc
    ret

fat_find_entry:
    pusha
    mov     ax, [fat_cur_dir]
    test    ax, ax
    jz      .root_start
    mov     [fat_walk_cluster], ax
    mov     word [fat_walk_guard], 0
.cluster_loop:
    mov     ax, [fat_walk_cluster]
    cmp     ax, 2
    jb      .notfound
    cmp     ax, 0xFF8
    jae     .notfound
    inc     word [fat_walk_guard]
    mov     ax, [fat_guard_limit]
    cmp     word [fat_walk_guard], ax
    ja      .notfound
    mov     ax, [fat_walk_cluster]
    call    fat_cluster_lba
    mov     [fat_walk_lba], ax
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .notfound
    call    fat_find_in_sector
    jc      .next_cluster
    jmp     .found
.next_cluster:
    mov     ax, [fat_walk_cluster]
    call    fat_next_cluster
    jc      .notfound
    mov     [fat_walk_cluster], ax
    jmp     .cluster_loop
.root_start:
    mov     word     [fat_walk_sec], 0
.root_loop:
    mov     ax, [fat_root_secs]
    cmp     word [fat_walk_sec], ax
    jae     .notfound
    mov     ax, [fat_root_lba]
    add     ax, [fat_walk_sec]
    mov     [fat_walk_lba], ax
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .notfound
    call    fat_find_in_sector
    jc      .next_root
    jmp     .found
.next_root:
    inc     word [fat_walk_sec]
    jmp     .root_loop
.found:
    popa
    clc
    ret
.notfound:
    popa
    stc
    ret

fat_find_in_sector:
    mov     word [fat_off], 0
.entry:
    cmp     word [fat_off], 512
    jae     .miss
    mov     bx, [fat_off]
    mov     si, fat_buf
    add     si, bx
    cmp     byte [si], 0
    je      .miss
    cmp     byte [si], 0xE5
    je      .next
    mov     al, [si + 11]
    test    al, 0x08
    jnz     .next
    mov     ah, al
    and     ah, 0x0F
    cmp     ah, 0x0F
    je      .next
    mov     di, fat_namebuf
    mov     cx, 11
.cmp:
    mov     al, [si]
    cmp     al, [di]
    jne     .next
    inc     si
    inc     di
    dec     cx
    jnz     .cmp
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
    mov     ax, [fat_walk_lba]
    mov     [fat_found_lba], ax
    mov     ax, [fat_off]
    mov     [fat_found_off], ax
    clc
    ret
.next:
    add     word [fat_off], 32
    jmp     .entry
.miss:
    stc
    ret

fat_cluster_lba:
    sub     ax, 2
    add     ax, [fat_data_lba]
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
    add     ax, [fat_rsvd]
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
    call    fat_resolve_parent
    jc      .notfound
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
    call    fat_resolve_parent
    jc      .notfound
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
    call    dbg_state_reset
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
    cmp     word [fat_cur_dir], 0
    jne     .subdir
    mov     word [fat_sec], 0
.root_sec:
    mov     ax, [fat_root_secs]
    cmp     word [fat_sec], ax
    jae     .full
    mov     ax, [fat_root_lba]
    add     ax, [fat_sec]
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .full
    mov     word [fat_off], 0
.root_entry:
    cmp     word [fat_off], 512
    jae     .root_next
    mov     bx, [fat_off]
    mov     al, [fat_buf + bx]
    test    al, al
    jz      .found_root
    cmp     al, 0xE5
    je      .found_root
    add     word [fat_off], 32
    jmp     .root_entry
.found_root:
    mov     ax, [fat_sec]
    add     ax, [fat_root_lba]
    mov     [fat_slot_lba], ax
    mov     ax, [fat_off]
    mov     [fat_slot_off], ax
    popa
    clc
    ret
.root_next:
    inc     word [fat_sec]
    jmp     .root_sec
.subdir:
    mov     ax, [fat_cur_dir]
    mov     [fat_walk_cluster], ax
    mov     word [fat_walk_guard], 0
.sub_loop:
    mov     ax, [fat_walk_cluster]
    cmp     ax, 2
    jb      .full
    cmp     ax, 0xFF8
    jae     .extend
    inc     word [fat_walk_guard]
    mov     ax, [fat_guard_limit]
    cmp     word [fat_walk_guard], ax
    ja      .full
    mov     ax, [fat_walk_cluster]
    call    fat_cluster_lba
    mov     [fat_walk_lba], ax
    mov     bx, fat_buf
    call    fat_read_sector
    jc      .full
    mov     word [fat_off], 0
.sub_entry:
    cmp     word [fat_off], 512
    jae     .sub_next
    mov     bx, [fat_off]
    mov     al, [fat_buf + bx]
    test    al, al
    jz      .found_sub
    cmp     al, 0xE5
    je      .found_sub
    add     word [fat_off], 32
    jmp     .sub_entry
.found_sub:
    mov     ax, [fat_walk_lba]
    mov     [fat_slot_lba], ax
    mov     ax, [fat_off]
    mov     [fat_slot_off], ax
    popa
    clc
    ret
.sub_next:
    mov     ax, [fat_walk_cluster]
    mov     [fat_walk_last], ax
    call    fat_next_cluster
    jc      .full
    mov     [fat_walk_cluster], ax
    jmp     .sub_loop
.extend:
    call    fat_alloc_cluster
    jc      .full
    mov     [fat_walk_new], ax
    mov     bx, ax
    mov     ax, [fat_walk_last]
    call    fat_table_set
    mov     ax, [fat_walk_new]
    call    fat_cluster_lba
    mov     [fat_walk_lba], ax
    push    es
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, fat_buf
    mov     cx, 512
    xor     al, al
    cld
    rep     stosb
    pop     es
    mov     ax, [fat_walk_lba]
    mov     bx, fat_buf
    call    fat_write_sector
    jc      .full
    mov     ax, [fat_walk_lba]
    mov     [fat_slot_lba], ax
    mov     word [fat_slot_off], 0
    popa
    clc
    ret
.full:
    popa
    stc
    ret

fat_load_table:
    pusha
    mov     word [fat_sec], 0
.loop:
    mov     ax, [fat_fat_secs]
    cmp     word [fat_sec], ax
    jae     .ok
    mov     ax, [fat_rsvd]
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
    mov     ax, [fat_fat_secs]
    cmp     word [fat_sec], ax
    jae     .ok
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    mov     ax, [fat_rsvd]
    add     ax, [fat_sec]
    call    fat_write_sector
    jc      .fail
    mov     bx, fat_table
    mov     cx, [fat_sec]
    shl     cx, 9
    add     bx, cx
    mov     ax, [fat_rsvd]
    add     ax, [fat_fat_secs]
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
    cmp     dx, [fat_max_cluster]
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
    mov     ax, [fat_guard_limit]
    cmp     word [fat_chain_guard], ax
    ja      .done
    mov     ax, [fat_chain_cur]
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
    call    fat_resolve_parent
    jc      .notfound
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
    call    fat_stream_begin
    jc      .readerr
    mov     ax, [fat_save_len]
    mov     [fat_save_rem], ax
    mov     ax, [fat_save_addr]
    mov     [fat_save_ptr], ax
    push    es
    xor     ax, ax
    mov     es, ax
.chunk_loop:
    cmp     word [fat_save_rem], 0
    je      .chunks_done
    mov     cx, [fat_save_rem]
    cmp     cx, 512
    jbe     .chunk_len
    mov     cx, 512
.chunk_len:
    mov     [fat_chunk], cx
    mov     si, [fat_save_ptr]
    mov     di, fat_buf
    mov     bx, cx
.copy_loop:
    mov     al, [es:si]
    mov     [di], al
    inc     si
    inc     di
    dec     bx
    jnz     .copy_loop
    mov     ax, [fat_save_ptr]
    add     ax, [fat_chunk]
    mov     [fat_save_ptr], ax
    mov     ax, [fat_save_rem]
    sub     ax, [fat_chunk]
    mov     [fat_save_rem], ax
    mov     si, fat_buf
    mov     cx, [fat_chunk]
    call    fat_stream_write_block
    jc      .write_fail
    jmp     .chunk_loop
.chunks_done:
    pop     es
    call    fat_stream_close
    jc      .done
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
    jmp     .done
.usage:
    mov     si, str_fat_save_usage
    call    log_error_msg
    jmp     .done
.toolarge:
    mov     si, str_fat_too_large
    call    log_error_msg
    jmp     .done
.bad_range:
    mov     si, str_fat_bad_range
    call    log_error_msg
    jmp     .done
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
    jmp     .done
.write_fail:
    pop     es
    mov     si, str_fat_write_err
    call    log_error_msg
    jmp     .done
.notfound:
    mov     si, str_fat_not_found
    call    log_error_msg
.done:
    popa
    ret

fat_dap          db 0x10, 0
fat_dap_count    dw 1
fat_dap_off      dw 0
fat_dap_seg      dw 0
fat_dap_lba      dw 0
fat_dap_lba_mid  dw 0
fat_dap_lba_hi   dd 0
fat_bytes_sec    dw 0
fat_spc          db 0
fat_rsvd         dw 0
fat_num_fats     db 0
fat_root_entries dw 0
fat_total_secs   dw 0
fat_fat_secs     dw 0
fat_root_secs    dw 0
fat_root_lba     dw 0
fat_data_lba     dw 0
fat_max_cluster  dw 0
fat_guard_limit  dw 0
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
fat_cp_cluster   dw 0
fat_cp_size      dw 0
fat_cp_rem       dw 0
fat_cp_guard     dw 0
fat_cp_srcname   times 11 db 0
fat_cur_dir      dw 0
fat_walk_cluster dw 0
fat_walk_last    dw 0
fat_walk_new     dw 0
fat_walk_lba     dw 0
fat_walk_sec     dw 0
fat_walk_guard   dw 0
fat_ren_dir      dw 0
fat_mk_cluster   dw 0
fat_mk_lba       dw 0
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
str_fat_cp_usage db "[ERR] Use: cp <src> <dst>", 0
str_fat_cp_ok    db "[FAT] copied ", 0
str_fat_cp_to    db " bytes to ", 0
str_fat_same_file db "[ERR] Source and destination are the same.", 0
str_fat_cp_large db "[ERR] Source file is too large to copy.", 0
str_fat_cross_dir db "[ERR] Cross-directory rename is not supported.", 0
str_fat_dir_hdr  db "[FAT] directory listing:", 0
str_fat_not_dir  db "[ERR] Entry is not a directory.", 0
str_fat_no_slot  db "[ERR] No free directory slot.", 0
str_fat_mkdir_usage db "[ERR] Use: mkdir <dirname>", 0
str_fat_mkdir_ok db "[FAT] created directory ", 0

%endif
