%include "config/memory.asm"

%ifndef UI_COCKPIT_ASM
%define UI_COCKPIT_ASM

left_mode       db 0
right_view      db 2
log_zoom        db 0
prev_valid      db 0
prev_regs       times 12 dd 0
cockpit_regs    times 12 dd 0
cockpit_line    times 96 db 0
cockpit_vals    times 16 dd 0
field_slot      dw 0
field_val       dd 0
log_top         dw 0
log_left        dw 0
log_width       dw 0
log_height      dw 0
log_start       dw 0

cockpit_init:
    mov     byte [left_mode], 0
    mov     byte [right_view], 2
    mov     byte [log_zoom], 0
    mov     byte [prev_valid], 0
    ret

vga_row_col:
    push    bx
    mov     bx, SCREEN_COLS
    mul     bx
    add     ax, cx
    shl     ax, 1
    pop     bx
    ret

vga_out:
    lodsb
    test    al, al
    jz      .done
    mov     [es:di], ax
    add     di, 2
    jmp     vga_out
.done:
    ret

cockpit_hex8:
    push    eax
    push    ecx
    mov     ecx, 8
.loop:
    rol     eax, 4
    push    eax
    and     al, 0x0F
    call    hex_nibble_to_ascii
    mov     [di], al
    inc     di
    pop     eax
    loop    .loop
    pop     ecx
    pop     eax
    ret

fill_attr  db 0
clr_top    dw 0
clr_col    dw 0
clr_w      dw 0
clr_h      dw 0
clr_attr   db 0

fill_area:
    pusha
    push    es
    mov     [clr_top], ax
    mov     [clr_h], bx
    mov     [clr_col], cx
    mov     [clr_w], dx
    mov     al, [fill_attr]
    mov     [clr_attr], al
    mov     ax, VGA_SEG
    mov     es, ax
    mov     bx, [clr_top]
.row_loop:
    mov     ax, [clr_top]
    add     ax, [clr_h]
    cmp     bx, ax
    jge     .done
    mov     ax, bx
    mov     cx, [clr_col]
    call    vga_row_col
    mov     di, ax
    mov     cx, [clr_w]
    mov     al, ' '
    mov     ah, [clr_attr]
    cld
    rep     stosw
    inc     bx
    jmp     .row_loop
.done:
    pop     es
    popa
    ret

cockpit_draw_field:
    pusha
    mov     [field_slot], bx
    mov     [field_val], eax
    mov     ah, [th_dim]
    call    vga_out
    push    di
    mov     eax, [field_val]
    mov     di, cockpit_line
    call    cockpit_hex8
    mov     byte [di], 0
    pop     di
    mov     dl, [th_bright]
    cmp     byte [prev_valid], 0
    je      .no_cmp
    mov     bx, [field_slot]
    shl     bx, 2
    mov     ecx, [prev_regs + bx]
    cmp     ecx, [field_val]
    je      .no_cmp
    mov     dl, [th_warn]
.no_cmp:
    mov     bx, [field_slot]
    shl     bx, 2
    mov     ecx, [field_val]
    mov     [prev_regs + bx], ecx
    mov     si, cockpit_line
    mov     ah, dl
    call    vga_out
    popa
    ret

cockpit_draw_left:
    pusha
    push    es
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     ax, VGA_SEG
    mov     es, ax
    cmp     byte [log_zoom], 1
    je      .done
    mov     al, [th_dim]
    mov     [fill_attr], al
    mov     ax, PANEL_START_ROW + 1
    mov     bx, 15
    mov     cx, 1
    mov     dx, 43
    call    fill_area
    cmp     byte [left_mode], 1
    jne     .disasm
    pop     es
    call    ui_redraw_payload_list
    popa
    ret
.disasm:
    call    dbg_ensure_init
    cmp     byte [work_mode], 1
    jne     .rm_ip
    mov     eax, [pm32_ctx + 32]
    jmp     .got_ip
.rm_ip:
    movzx   eax, word [dbg_ip]
.got_ip:
    mov     [field_val], eax
    mov     word [log_start], PANEL_START_ROW + 1
.line_loop:
    cmp     word [log_start], PANEL_END_ROW
    jge     .done
    mov     eax, [field_val]
    cmp     eax, 0x10000
    jae     .done
    mov     ax, [log_start]
    mov     cx, 1
    call    vga_row_col
    mov     di, ax
    mov     ax, VGA_SEG
    mov     es, ax
    call    cockpit_current_ip
    cmp     eax, [field_val]
    jne     .marker_blank
    mov     al, '>'
    mov     ah, [th_accent]
    jmp     .marker_out
.marker_blank:
    mov     al, ' '
    mov     ah, [th_dim]
.marker_out:
    mov     [es:di], ax
    add     di, 2
    push    di
    mov     eax, [field_val]
    mov     di, cockpit_line
    call    hex_word_to_str
    mov     byte [di], 0
    pop     di
    mov     si, cockpit_line
    mov     ah, [th_bright]
    call    vga_out
    mov     al, ':'
    mov     ah, [th_dim]
    mov     [es:di], ax
    add     di, 2
    push    di
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, disasm_buf
    mov     ax, [field_val]
    call    far [cs:disasm_ptr]
    mov     bx, STAGE2_SEG
    mov     ds, bx
    pop     di
    mov     [cockpit_vals], ax
    mov     bx, VGA_SEG
    mov     es, bx
    test    ax, ax
    jz      .done
    mov     si, disasm_buf
    mov     cx, 37
    mov     ah, [th_normal]
.copy_txt:
    lodsb
    test    al, al
    jz      .line_next
    mov     [es:di], ax
    add     di, 2
    dec     cx
    jnz     .copy_txt
.line_next:
    mov     eax, [field_val]
    movzx   ecx, word [cockpit_vals]
    add     eax, ecx
    mov     [field_val], eax
    inc     word [log_start]
    jmp     .line_loop
.done:
    pop     es
    popa
    ret

cockpit_current_ip:
    cmp     byte [work_mode], 1
    jne     .rm
    mov     eax, [pm32_ctx + 32]
    ret
.rm:
    movzx   eax, word [dbg_ip]
    ret

cockpit_draw_regs:
    pusha
    push    es
    mov     ax, STAGE2_SEG
    mov     ds, ax
    call    dbg_ensure_init
    cmp     byte [work_mode], 1
    jne     .rm_regs
    mov     eax, [pm32_ctx + 0]
    mov     [cockpit_regs + 0], eax
    mov     eax, [pm32_ctx + 4]
    mov     [cockpit_regs + 4], eax
    mov     eax, [pm32_ctx + 8]
    mov     [cockpit_regs + 8], eax
    mov     eax, [pm32_ctx + 12]
    mov     [cockpit_regs + 12], eax
    mov     eax, [pm32_ctx + 16]
    mov     [cockpit_regs + 16], eax
    mov     eax, [pm32_ctx + 20]
    mov     [cockpit_regs + 20], eax
    mov     eax, [pm32_ctx + 24]
    mov     [cockpit_regs + 24], eax
    mov     eax, [pm32_ctx + 28]
    mov     [cockpit_regs + 28], eax
    mov     eax, [pm32_ctx + 32]
    mov     [cockpit_regs + 32], eax
    mov     eax, [pm32_ctx + 36]
    mov     [cockpit_regs + 36], eax
    mov     eax, [pm32_ctx + 40]
    mov     [cockpit_regs + 40], eax
    movzx   eax, word [pm32_ctx + 56]
    mov     [cockpit_regs + 44], eax
    jmp     .clear
.rm_regs:
    movzx   eax, word [dbg_ax]
    mov     [cockpit_regs + 0], eax
    movzx   eax, word [dbg_bx]
    mov     [cockpit_regs + 4], eax
    movzx   eax, word [dbg_cx]
    mov     [cockpit_regs + 8], eax
    movzx   eax, word [dbg_dx]
    mov     [cockpit_regs + 12], eax
    movzx   eax, word [dbg_si]
    mov     [cockpit_regs + 16], eax
    movzx   eax, word [dbg_di]
    mov     [cockpit_regs + 20], eax
    movzx   eax, word [dbg_bp]
    mov     [cockpit_regs + 24], eax
    movzx   eax, word [dbg_sp]
    mov     [cockpit_regs + 28], eax
    movzx   eax, word [dbg_ip]
    mov     [cockpit_regs + 32], eax
    movzx   eax, word [dbg_flags]
    mov     [cockpit_regs + 36], eax
    mov     dword [cockpit_regs + 40], 0
    movzx   eax, word [dbg_cs]
    mov     [cockpit_regs + 44], eax
.clear:
    mov     al, [th_dim]
    mov     [fill_attr], al
    mov     ax, PANEL_START_ROW + 1
    mov     bx, 7
    mov     cx, 46
    mov     dx, 33
    call    fill_area
    mov     ax, VGA_SEG
    mov     es, ax
    mov     ax, PANEL_START_ROW + 1
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_rm16
    cmp     byte [work_mode], 1
    jne     .mode_out
    mov     si, str_cp_pm32
.mode_out:
    mov     ah, [th_accent]
    call    vga_out
    mov     si, str_cp_cs
    mov     ah, [th_dim]
    call    vga_out
    push    di
    mov     ax, [cockpit_regs + 44]
    mov     di, cockpit_line
    call    hex_word_to_str
    mov     byte [di], 0
    pop     di
    mov     si, cockpit_line
    mov     ah, [th_bright]
    call    vga_out

    mov     ax, PANEL_START_ROW + 2
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_eax
    mov     eax, [cockpit_regs + 0]
    mov     bx, 0
    call    cockpit_draw_field
    mov     ax, PANEL_START_ROW + 2
    mov     cx, 59
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_ebx
    mov     eax, [cockpit_regs + 4]
    mov     bx, 1
    call    cockpit_draw_field

    mov     ax, PANEL_START_ROW + 3
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_ecx
    mov     eax, [cockpit_regs + 8]
    mov     bx, 2
    call    cockpit_draw_field
    mov     ax, PANEL_START_ROW + 3
    mov     cx, 59
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_edx
    mov     eax, [cockpit_regs + 12]
    mov     bx, 3
    call    cockpit_draw_field

    mov     ax, PANEL_START_ROW + 4
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_esi
    mov     eax, [cockpit_regs + 16]
    mov     bx, 4
    call    cockpit_draw_field
    mov     ax, PANEL_START_ROW + 4
    mov     cx, 59
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_edi
    mov     eax, [cockpit_regs + 20]
    mov     bx, 5
    call    cockpit_draw_field

    mov     ax, PANEL_START_ROW + 5
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_ebp
    mov     eax, [cockpit_regs + 24]
    mov     bx, 6
    call    cockpit_draw_field
    mov     ax, PANEL_START_ROW + 5
    mov     cx, 59
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_esp
    mov     eax, [cockpit_regs + 28]
    mov     bx, 7
    call    cockpit_draw_field

    mov     ax, PANEL_START_ROW + 6
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_eip
    mov     eax, [cockpit_regs + 32]
    mov     bx, 8
    call    cockpit_draw_field
    mov     ax, PANEL_START_ROW + 6
    mov     cx, 59
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_efl
    mov     eax, [cockpit_regs + 36]
    mov     bx, 9
    call    cockpit_draw_field

    mov     ax, PANEL_START_ROW + 7
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_cr2
    mov     eax, [cockpit_regs + 40]
    mov     bx, 10
    call    cockpit_draw_field
    mov     ax, PANEL_START_ROW + 7
    mov     cx, 59
    call    vga_row_col
    mov     di, ax
    mov     si, str_cp_ss
    mov     ah, [th_dim]
    call    vga_out
    push    di
    mov     ax, [cockpit_regs + 28]
    mov     di, cockpit_line
    call    hex_word_to_str
    mov     byte [di], 0
    pop     di
    mov     si, cockpit_line
    mov     ah, [th_bright]
    call    vga_out
    mov     byte [prev_valid], 1
    pop     es
    popa
    ret

cockpit_draw_lower:
    pusha
    push    es
    mov     ax, STAGE2_SEG
    mov     ds, ax
    cmp     byte [log_zoom], 1
    je      .done
    cmp     byte [right_view], 2
    je      .log
    cmp     byte [right_view], 1
    je      .hex
    jmp     .stack
.log:
    call    cockpit_redraw_log
    jmp     .done
.hex:
    mov     al, [th_dim]
    mov     [fill_attr], al
    mov     ax, PANEL_START_ROW + 9
    mov     bx, 7
    mov     cx, 46
    mov     dx, 33
    call    fill_area
    mov     ax, VGA_SEG
    mov     es, ax
    mov     word [log_start], PANEL_START_ROW + 9
    mov     dword [cockpit_regs + 0], SHELLCODE_BASE
.hex_loop:
    cmp     word [log_start], PANEL_END_ROW
    jge     .done
    push    ds
    xor     ax, ax
    mov     ds, ax
    mov     si, [cockpit_regs + 0]
    mov     cx, 8
    xor     bx, bx
    mov     di, cockpit_vals
.hex_fetch:
    mov     al, [ds:si]
    mov     [di], al
    inc     si
    inc     di
    loop    .hex_fetch
    pop     ds
    mov     ax, VGA_SEG
    mov     es, ax
    mov     ax, [log_start]
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    mov     ax, [cockpit_regs + 2]
    mov     si, cockpit_line
    push    di
    mov     di, cockpit_line
    call    hex_word_to_str
    mov     byte [di], ':'
    inc     di
    mov     byte [di], ' '
    inc     di
    xor     bx, bx
.hex_build:
    mov     al, [cockpit_vals + bx]
    call    hex_byte_to_str
    mov     byte [di], ' '
    inc     di
    inc     bx
    cmp     bx, 8
    jb      .hex_build
    mov     byte [di], 0
    pop     di
    mov     si, cockpit_line
    mov     ah, [th_normal]
    call    vga_out
    add     dword [cockpit_regs + 0], 8
    inc     word [log_start]
    jmp     .hex_loop
.stack:
    mov     al, [th_dim]
    mov     [fill_attr], al
    mov     ax, PANEL_START_ROW + 9
    mov     bx, 7
    mov     cx, 46
    mov     dx, 33
    call    fill_area
    mov     ax, VGA_SEG
    mov     es, ax
    mov     word [log_start], PANEL_START_ROW + 9
    cmp     byte [work_mode], 1
    jne     .stk_rm
    mov     eax, [pm32_ctx + 28]
    jmp     .stk_have
.stk_rm:
    movzx   eax, word [dbg_sp]
.stk_have:
    and     eax, 0xFFFFFFFC
    mov     [cockpit_regs + 0], eax
.stk_loop:
    cmp     word [log_start], PANEL_END_ROW
    jge     .done
    push    ds
    xor     ax, ax
    mov     ds, ax
    mov     si, [cockpit_regs + 0]
    mov     eax, [ds:si]
    mov     [cockpit_vals], eax
    mov     eax, [ds:si + 4]
    mov     [cockpit_vals + 4], eax
    pop     ds
    mov     ax, VGA_SEG
    mov     es, ax
    mov     ax, [log_start]
    mov     cx, 46
    call    vga_row_col
    mov     di, ax
    push    di
    mov     di, cockpit_line
    mov     ax, [cockpit_regs + 2]
    call    hex_word_to_str
    mov     byte [di], ':'
    inc     di
    mov     byte [di], ' '
    inc     di
    mov     eax, [cockpit_vals]
    call    cockpit_hex8
    mov     byte [di], ' '
    inc     di
    mov     eax, [cockpit_vals + 4]
    call    cockpit_hex8
    mov     byte [di], 0
    pop     di
    mov     si, cockpit_line
    mov     ah, [th_normal]
    call    vga_out
    add     dword [cockpit_regs + 0], 8
    inc     word [log_start]
    jmp     .stk_loop
.done:
    pop     es
    popa
    ret

cockpit_redraw_log:
    pusha
    push    es
    mov     ax, STAGE2_SEG
    mov     ds, ax
    cmp     byte [log_zoom], 1
    jne     .normal
    mov     word [log_top], PANEL_START_ROW + 1
    mov     word [log_left], 1
    mov     word [log_width], 78
    mov     word [log_height], 15
    jmp     .draw
.normal:
    cmp     byte [right_view], 2
    jne     .exit
    mov     word [log_top], PANEL_START_ROW + 9
    mov     word [log_left], 46
    mov     word [log_width], 33
    mov     word [log_height], 7
.draw:
    mov     al, [th_dim]
    mov     [fill_attr], al
    mov     ax, [log_top]
    mov     bx, [log_height]
    mov     cx, [log_left]
    mov     dx, [log_width]
    call    fill_area
    mov     ax, VGA_SEG
    mov     es, ax
    mov     ax, [log_line_count]
    mov     cx, [log_height]
    cmp     ax, cx
    jle     .zero
    sub     ax, cx
    jmp     .have
.zero:
    xor     ax, ax
.have:
    mov     bx, [log_scroll_offset]
    cmp     bx, ax
    jbe     .ok
    mov     bx, ax
    mov     [log_scroll_offset], bx
.ok:
    sub     ax, bx
    mov     [log_start], ax
    xor     bp, bp
.render:
    cmp     bp, [log_height]
    jge     .exit
    mov     ax, [log_start]
    cmp     ax, [log_line_count]
    jge     .exit
    mov     bx, ax
    mov     al, [log_colors + bx]
    call    filter_match_selected
    jc      .skip
    push    bp
    mov     ax, [log_top]
    add     ax, bp
    mov     cx, [log_left]
    call    vga_row_col
    mov     di, ax
    pop     bp
    mov     ax, [log_start]
    mov     bx, LOG_LINE_LEN
    mul     bx
    mov     si, log_buf
    add     si, ax
    mov     ax, [log_start]
    mov     bx, ax
    mov     al, [log_colors + bx]
    xor     ah, ah
    add     ax, th_normal
    mov     bx, ax
    mov     ah, [bx]
    mov     cx, [log_width]
.copy:
    lodsb
    test    al, al
    jz      .skip
    mov     [es:di], ax
    add     di, 2
    dec     cx
    jnz     .copy
.skip:
    inc     word [log_start]
    inc     bp
    jmp     .render
.exit:
    pop     es
    popa
    ret

cockpit_toggle_left:
    xor     byte [left_mode], 1
    call    cockpit_draw_left
    ret

cockpit_cycle_view:
    inc     byte [right_view]
    cmp     byte [right_view], 3
    jb      .ok
    mov     byte [right_view], 0
.ok:
    call    cockpit_draw_lower
    ret

cockpit_toggle_zoom:
    xor     byte [log_zoom], 1
    call    cockpit_refresh
    ret

cockpit_refresh:
    pusha
    call    ui_draw_frame
    cmp     byte [log_zoom], 1
    jne     .normal
    call    cockpit_redraw_log
    jmp     .tail
.normal:
    call    cockpit_draw_left
    call    cockpit_draw_regs
    call    cockpit_draw_lower
.tail:
    call    ui_draw_statusbar
    call    ui_draw_prompt
    popa
    ret

str_cp_rm16     db "MODE RM16", 0
str_cp_pm32     db "MODE PM32", 0
str_cp_cs       db " CS=", 0
str_cp_cr2      db "CR2=", 0
str_cp_ss       db "SP=", 0
str_cp_eax      db "EAX=", 0
str_cp_ebx      db "EBX=", 0
str_cp_ecx      db "ECX=", 0
str_cp_edx      db "EDX=", 0
str_cp_esi      db "ESI=", 0
str_cp_edi      db "EDI=", 0
str_cp_ebp      db "EBP=", 0
str_cp_esp      db "ESP=", 0
str_cp_eip      db "EIP=", 0
str_cp_efl      db "EFL=", 0

%endif
