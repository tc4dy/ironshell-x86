%include "config/memory.asm"

%ifndef UI_LOG_ASM
%define UI_LOG_ASM

LOG_LINE_LEN            equ 54
LOG_MAX_LINES           equ 200

log_init:
    call    log_clear
    ret

log_scroll_shift:
    pusha
    mov     si, log_buf + LOG_LINE_LEN
    mov     di, log_buf
    mov     cx, (LOG_MAX_LINES - 1) * LOG_LINE_LEN
.shift_text:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    loop    .shift_text

    mov     si, log_colors + 1
    mov     di, log_colors
    mov     cx, LOG_MAX_LINES - 1
.shift_colors:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    loop    .shift_colors

    dec     word [log_line_count]
    cmp     word [log_scroll_offset], 0
    je      .done
    dec     word [log_scroll_offset]
.done:
    popa
    ret

log_new_line:
    pusha
    mov     ax, [log_line_count]
    cmp     ax, LOG_MAX_LINES
    jl      .have_room
    call    log_scroll_shift
    mov     ax, [log_line_count]
.have_room:
    mov     bx, LOG_LINE_LEN
    mul     bx
    mov     di, log_buf
    add     di, ax
    mov     cx, LOG_LINE_LEN
    mov     al, 0x20
.fill:
    mov     [di], al
    inc     di
    loop    .fill
    mov     byte [di - 1], 0
    mov     di, [log_line_count]
    mov     byte [log_colors + di], LOG_SLOT_NORMAL
    mov     word [log_partial_col], 0
    mov     byte [log_open], 1
    inc     word [log_line_count]
    popa
    ret

log_putc:
    pusha
    mov     bl, al
    cmp     word [log_partial_col], LOG_LINE_LEN - 1
    jge     .done
    mov     ax, [log_line_count]
    test    ax, ax
    jz      .done
    dec     ax
    mov     cx, LOG_LINE_LEN
    mul     cx
    mov     di, log_buf
    add     di, ax
    mov     ax, [log_partial_col]
    add     di, ax
    mov     [di], bl
    inc     word [log_partial_col]
.done:
    popa
    ret

log_puts:
    pusha
.loop:
    lodsb
    test    al, al
    jz      .done
    call    log_putc
    jmp     .loop
.done:
    popa
    ret

log_puts_colored:
    pusha
    push    bx
    call    log_puts
    pop     bx
    mov     di, [log_line_count]
    test    di, di
    jz      .done
    dec     di
    mov     [log_colors + di], bl
.done:
    popa
    ret

log_add_string:
    pusha
    call    log_new_line
    call    log_puts
    popa
    ret

log_add_string_colored:
    pusha
    push    bx
    call    log_new_line
    call    log_puts
    pop     bx
    mov     di, [log_line_count]
    dec     di
    mov     [log_colors + di], bl
    mov     byte [log_open], 0
    popa
    ret

log_clear:
    pusha
    mov     word [log_line_count], 0
    mov     word [log_scroll_offset], 0
    mov     word [log_partial_col], 0
    mov     byte [log_open], 0

    mov     di, log_buf
    mov     cx, LOG_MAX_LINES * LOG_LINE_LEN
    xor     al, al
.clear_text:
    mov     [di], al
    inc     di
    loop    .clear_text

    mov     di, log_colors
    mov     cx, LOG_MAX_LINES
.clear_colors:
    mov     [di], al
    inc     di
    loop    .clear_colors

    popa
    ret

log_scroll_up:
    pusha
    mov     ax, [log_line_count]
    mov     cx, PANEL_END_ROW - PANEL_START_ROW - 1
    cmp     ax, cx
    jle     .done
    sub     ax, cx
    cmp     word [log_scroll_offset], ax
    jge     .done
    inc     word [log_scroll_offset]
.done:
    popa
    ret

log_scroll_down:
    pusha
    cmp     word [log_scroll_offset], 0
    je      .done
    dec     word [log_scroll_offset]
.done:
    popa
    ret

log_line_count      dw 0
log_scroll_offset   dw 0
log_partial_col     dw 0
log_open            db 0
log_buf             times LOG_MAX_LINES * LOG_LINE_LEN db 0
log_colors          times LOG_MAX_LINES db 0

%endif
