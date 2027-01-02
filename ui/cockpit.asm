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
