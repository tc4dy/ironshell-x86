%include "config/memory.asm"

%ifndef UI_INPUT_ASM
%define UI_INPUT_ASM

INPUT_BUF_SIZE          equ 128
HIST_DEPTH              equ 16
HIST_ENTRY_SIZE         equ 64
HIST_NONE               equ 0xFFFF

input_init:
    pusha
    mov     word [hist_head], 0
    mov     word [hist_count], 0
    mov     word [hist_cursor], HIST_NONE

    mov     di, hist_buf
    mov     cx, HIST_DEPTH * HIST_ENTRY_SIZE
    xor     al, al
.clear_hist:
    mov     [di], al
    inc     di
    loop    .clear_hist

    call    input_clear
    popa
    ret

input_clear:
    pusha
    mov     di, input_buf
    mov     cx, INPUT_BUF_SIZE
    xor     al, al
.clear_buf:
    mov     [di], al
    inc     di
    loop    .clear_buf
    mov     word [input_len], 0
    popa
    ret

input_echo_char:
    pusha
    call    serial_putc
    mov     ah, 0x0E
    mov     bh, 0
    mov     bl, 0x07
    int     0x10
    popa
    ret

input_echo_backspace:
    pusha
    mov     ah, 0x0E
    mov     al, 0x08
    int     0x10
    mov     al, 0x20
    int     0x10
    mov     al, 0x08
    int     0x10
    mov     al, 0x08
    call    serial_putc
    mov     al, 0x20
    call    serial_putc
    mov     al, 0x08
    call    serial_putc
    popa
    ret

input_echo_newline:
    pusha
    mov     ah, 0x0E
    mov     al, 0x0D
    int     0x10
    mov     al, 0x0A
    int     0x10
    call    serial_newline
    popa
    ret

input_show_buffer:
    pusha
    mov     si, input_buf
    mov     cx, [input_len]
    test    cx, cx
    jz      .done
.loop:
    lodsb
    call    input_echo_char
    loop    .loop
.done:
    popa
    ret

hist_push:
    pusha
    mov     ax, [input_len]
    test    ax, ax
    jz      .done

    mov     ax, [hist_head]
    mov     bx, HIST_ENTRY_SIZE
    mul     bx
    mov     di, hist_buf
    add     di, ax

    mov     si, input_buf
    mov     cx, HIST_ENTRY_SIZE - 1
.copy:
    test    cx, cx
    jz      .term
    mov     al, [si]
    test    al, al
    jz      .term
    mov     [di], al
    inc     si
    inc     di
    dec     cx
    jmp     .copy
.term:
    mov     byte [di], 0

    inc     word [hist_head]
    cmp     word [hist_head], HIST_DEPTH
    jl      .head_ok
    mov     word [hist_head], 0
.head_ok:
    cmp     word [hist_count], HIST_DEPTH
    jge     .count_ok
    inc     word [hist_count]
.count_ok:
    mov     word [hist_cursor], HIST_NONE
.done:
    popa
    ret

hist_load_slot:
    pusha
    mov     bx, HIST_ENTRY_SIZE
    mul     bx
    mov     si, hist_buf
    add     si, ax

    mov     di, input_buf
    mov     cx, INPUT_BUF_SIZE
.clear:
    mov     byte [di], 0
    inc     di
    loop    .clear

    mov     di, input_buf
    mov     cx, HIST_ENTRY_SIZE
.copy:
    mov     al, [si]
    mov     [di], al
    test    al, al
    jz      .copied
    inc     si
    inc     di
    dec     cx
    jnz     .copy
    mov     byte [di], 0
.copied:
    mov     di, input_buf
    xor     cx, cx
.count:
    cmp     byte [di], 0
    je      .done
    inc     di
    inc     cx
    cmp     cx, INPUT_BUF_SIZE - 1
    jb      .count
.done:
    mov     [input_len], cx
    popa
    ret

hist_prev:
    pusha
    cmp     word [hist_count], 0
    je      .done
    mov     ax, [hist_cursor]
    cmp     ax, HIST_NONE
    jne     .have_cursor

    mov     ax, [hist_head]
    dec     ax
    jnc     .set_cursor
    mov     ax, HIST_DEPTH - 1
    jmp     .set_cursor

.have_cursor:
    cmp     word [hist_count], HIST_DEPTH
    jae     .full_prev
    test    ax, ax
    jz      .done
    dec     ax
    jmp     .set_cursor

.full_prev:
    cmp     ax, [hist_head]
    je      .done
    dec     ax
    jnc     .set_cursor
    mov     ax, HIST_DEPTH - 1
.set_cursor:
    mov     [hist_cursor], ax
    call    hist_load_slot
.done:
    popa
    ret

hist_next:
    pusha
    cmp     word [hist_count], 0
    je      .done
    mov     ax, [hist_cursor]
    cmp     ax, HIST_NONE
    je      .done

    mov     bx, [hist_head]
    dec     bx
    jnc     .newest_ok
    mov     bx, HIST_DEPTH - 1
.newest_ok:
    cmp     ax, bx
    je      .clear_line
    cmp     word [hist_count], HIST_DEPTH
    jb      .not_full
    inc     ax
    cmp     ax, HIST_DEPTH
    jb      .set_cursor
    xor     ax, ax
    jmp     .set_cursor
.not_full:
    inc     ax
    cmp     ax, [hist_count]
    jae     .clear_line
.set_cursor:
    mov     [hist_cursor], ax
    call    hist_load_slot
    jmp     .done
.clear_line:
    mov     word [hist_cursor], HIST_NONE
    call    input_clear
.done:
    popa
    ret

input_readline:
    pusha
    call    input_clear

    xor     cx, cx
    mov     di, input_buf

.key:
    mov     ah, 0x01
    int     0x16
    jnz     .kbd_ready
    call    serial_try_getc
    jnc     .serial_ready
    jmp     .key

.kbd_ready:
    xor     ah, ah
    int     0x16
    jmp     .handle

.serial_ready:
    cmp     al, 0x0A
    je      .key
    cmp     al, 0x7F
    jne     .serial_ok
    mov     al, 0x08
.serial_ok:
    xor     ah, ah

.handle:
    cmp     al, 0x0D
    je      .enter
    cmp     al, 0x08
    je      .backspace
    cmp     al, 0x09
    je      .tab_key
    cmp     al, 0x00
    je      .special

    cmp     al, 0x20
    jb      .key
    cmp     al, 0x7E
    ja      .key

    cmp     cx, INPUT_BUF_SIZE - 1
    jge     .key

    mov     [di], al
    inc     di
    inc     cx
    call    input_echo_char
    jmp     .key

.tab_key:
    test    cx, cx
    jnz     .complete
    call    cockpit_toggle_left
    jmp     .key

.special:
    cmp     ah, 0x3C
    je      .toggle_view
    cmp     ah, 0x3D
    je      .toggle_zoom
    cmp     ah, 0x41
    je      .quick_step
    cmp     ah, 0x42
    je      .quick_step
    cmp     ah, 0x48
    je      .hist_up
    cmp     ah, 0x50
    je      .hist_down
    cmp     ah, 0x49
    je      .pgup
    cmp     ah, 0x51
    je      .pgdn
    jmp     .key

.toggle_view:
    call    cockpit_cycle_view
    jmp     .key
.toggle_zoom:
    call    cockpit_toggle_zoom
    jmp     .key
.quick_step:
    test    cx, cx
    jnz     .key
    mov     byte [input_buf], 's'
    mov     byte [input_buf + 1], 't'
    mov     byte [input_buf + 2], 'e'
    mov     byte [input_buf + 3], 'p'
    mov     byte [input_buf + 4], 0
    mov     word [input_len], 4
    call    input_show_buffer
    call    input_echo_newline
    jmp     .done

.hist_up:
    call    hist_prev
    jmp     .recall

.hist_down:
    call    hist_next
.recall:
    call    ui_draw_prompt
    call    input_show_buffer
    mov     cx, [input_len]
    mov     di, input_buf
    add     di, cx
    jmp     .key

.pgup:
    call    log_scroll_up
    call    ui_redraw_log_panel
    jmp     .key

.pgdn:
    call    log_scroll_down
    call    ui_redraw_log_panel
    jmp     .key

.backspace:
    test    cx, cx
    jz      .key
    dec     di
    dec     cx
    call    input_echo_backspace
    jmp     .key

.complete:
    mov     [input_len], cx
    call    input_complete
    mov     cx, [input_len]
    mov     di, input_buf
    add     di, cx
    jmp     .key

.enter:
    mov     byte [di], 0
    mov     [input_len], cx
    call    input_echo_newline
    test    cx, cx
    jz      .done
    call    hist_push
.done:
    popa
    ret

cmd_prefix_match:
    push    si
    push    di
    push    cx
    push    bx
.loop:
    test    cx, cx
    jz      .ok
    mov     al, [si]
    call    to_upper
    mov     bh, al
    mov     al, [di]
    call    to_upper
    cmp     al, bh
    jne     .no
    inc     si
    inc     di
    dec     cx
    jmp     .loop
.ok:
    mov     al, 1
    pop     bx
    pop     cx
    pop     di
    pop     si
    ret
.no:
    xor     al, al
    pop     bx
    pop     cx
    pop     di
    pop     si
    ret

input_complete:
    pusha
    mov     cx, [input_len]
    test    cx, cx
    jz      .done
    mov     si, input_buf
.scan_args:
    cmp     byte [si], ' '
    je      .done
    inc     si
    loop    .scan_args

    xor     bx, bx
    xor     dx, dx
    xor     bp, bp
.match_loop:
    cmp     bx, command_count
    jae     .matches_done
    mov     ax, bx
    shl     ax, 1
    mov     si, command_table
    add     si, ax
    mov     di, [si]
    mov     si, input_buf
    mov     cx, [input_len]
    call    cmd_prefix_match
    test    al, al
    jz      .next
    inc     dx
    mov     bp, di
.next:
    inc     bx
    jmp     .match_loop

.matches_done:
    cmp     dx, 1
    jne     .done
    mov     si, bp
    call    str_len
    cmp     cx, [input_len]
    jbe     .done
    mov     si, bp
    add     si, [input_len]
    mov     di, input_buf
    add     di, [input_len]
    mov     bx, [input_len]
.copy:
    lodsb
    test    al, al
    jz      .copied
    cmp     al, 'A'
    jb      .no_lower
    cmp     al, 'Z'
    ja      .no_lower
    add     al, 0x20
.no_lower:
    mov     [di], al
    inc     di
    inc     bx
    call    input_echo_char
    jmp     .copy
.copied:
    mov     [input_len], bx
    mov     byte [input_buf + bx], 0
.done:
    popa
    ret

input_len       dw 0
hist_head       dw 0
hist_count      dw 0
hist_cursor     dw 0
input_buf       times INPUT_BUF_SIZE db 0
hist_buf        times HIST_DEPTH * HIST_ENTRY_SIZE db 0

%endif
