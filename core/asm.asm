%include "config/memory.asm"

BITS 16
ORG 0

asm_api:
asm_line_entry:
    jmp     near asm_line

o_type  equ 0
o_size  equ 1
o_reg   equ 2
o_base  equ 3
o_hasd  equ 4
o_disp  equ 6

saved_mode   db 0
cur_addr     dw 0
enc_len      dw 0
tmp_len      dw 0
tmp_dd       dd 0
err_flag     db 0
srcbuf       times 72 db 0
mn_buf       times 10 db 0
tokbuf       times 8 db 0
op_a         times 12 db 0
op_b         times 12 db 0
enc_buf      times 24 db 0

reg_table:
    db "AL",0,0,8,0
    db "CL",0,0,8,1
    db "DL",0,0,8,2
    db "BL",0,0,8,3
    db "AH",0,0,8,4
    db "CH",0,0,8,5
    db "DH",0,0,8,6
    db "BH",0,0,8,7
    db "AX",0,0,16,0
    db "CX",0,0,16,1
    db "DX",0,0,16,2
    db "BX",0,0,16,3
    db "SP",0,0,16,4
    db "BP",0,0,16,5
    db "SI",0,0,16,6
    db "DI",0,0,16,7
    db "EAX",0,32,0
    db "ECX",0,32,1
    db "EDX",0,32,2
    db "EBX",0,32,3
    db "ESP",0,32,4
    db "EBP",0,32,5
    db "ESI",0,32,6
    db "EDI",0,32,7

str_m_nop    db "NOP",0
str_m_ret    db "RET",0
str_m_retf   db "RETF",0
str_m_int    db "INT",0
str_m_push   db "PUSH",0
str_m_pop    db "POP",0
str_m_xchg   db "XCHG",0
str_m_lea    db "LEA",0
str_m_mov    db "MOV",0
str_m_add    db "ADD",0
str_m_sub    db "SUB",0
str_m_inc    db "INC",0
str_m_dec    db "DEC",0
str_m_xor    db "XOR",0
str_m_and    db "AND",0
str_m_or     db "OR",0
str_m_cmp    db "CMP",0
str_m_test   db "TEST",0
str_m_jmp    db "JMP",0
str_m_je     db "JE",0
str_m_jz     db "JZ",0
str_m_jne    db "JNE",0
str_m_jnz    db "JNZ",0
str_m_call   db "CALL",0

asm_line:
    push    ds
    push    es
    push    ax
    push    bx
    mov     ax, ASM_SEG
    mov     ds, ax
    pop     bx
    mov     [cur_addr], bx
    pop     ax
    mov     [saved_mode], al
    mov     byte [err_flag], 0
    mov     word [enc_len], 0
    push    si
    pop     si
    xor     di, di
.copy_src:
    cmp     di, 70
    jae     .copy_done
    mov     al, [es:si]
    mov     [srcbuf + di], al
    inc     si
    inc     di
    test    al, al
    jz      .copy_done
    jmp     .copy_src
.copy_done:
    mov     byte [srcbuf + 71], 0
    cld
    mov     si, srcbuf
    call    skip_sp
    call    parse_mn
    jc      .fail
    call    parse_operands
    jc      .fail
    call    encode_insn
    jc      .fail
    cmp     byte [err_flag], 0
    jne     .fail
    mov     ax, [enc_len]
    test    ax, ax
    jz      .fail
    push    es
    xor     bx, bx
    mov     es, bx
    mov     di, [cur_addr]
    mov     si, enc_buf
    mov     cx, [enc_len]
    cld
    rep     movsb
    pop     es
    mov     ax, [enc_len]
    clc
    jmp     .done
.fail:
    xor     ax, ax
    stc
.done:
    pop     es
    pop     ds
    retf

skip_sp:
    cmp     byte [si], ' '
    jne     .done
    inc     si
    jmp     skip_sp
.done:
    ret

to_upper_al:
    cmp     al, 'a'
    jb      .done
    cmp     al, 'z'
    ja      .done
    sub     al, 0x20
.done:
    ret

parse_mn:
    mov     di, mn_buf
    xor     cx, cx
.loop:
    mov     al, [si]
    test    al, al
    jz      .done
    cmp     al, ' '
    je      .done
    cmp     al, ','
    je      .done
    cmp     al, '['
    je      .bad
    call    to_upper_al
    cmp     cx, 8
    jae     .bad
    mov     [di], al
    inc     di
    inc     si
    inc     cx
    jmp     .loop
.done:
    test    cx, cx
    jz      .bad
    mov     byte [di], 0
    call    skip_sp
    clc
    ret
.bad:
    stc
    ret

mn_eq:
    push    si
    push    di
    mov     si, mn_buf
.loop:
    mov     al, [si]
    mov     bl, [di]
    cmp     al, bl
    jne     .no
    test    al, al
    jz      .yes
    inc     si
    inc     di
    jmp     .loop
.yes:
    pop     di
    pop     si
    xor     ax, ax
    ret
.no:
    pop     di
    pop     si
    or      ax, 1
    ret

lookup_reg:
    push    bx
    push    cx
    push    dx
    push    si
    push    di
    mov     bx, reg_table
    mov     cx, 24
.entry:
    push    cx
    mov     di, bx
    mov     si, tokbuf
    mov     cx, 4
.cmp:
    mov     al, [si]
    cmp     al, [di]
    jne     .next
    inc     si
    inc     di
    loop    .cmp
    mov     al, [bx + 4]
    mov     ah, [bx + 5]
    pop     cx
    clc
    jmp     .done
.next:
    pop     cx
    add     bx, 6
    loop    .entry
    stc
.done:
    pop     di
