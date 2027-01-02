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
    pop     si
    pop     dx
    pop     cx
    pop     bx
    ret

parse_reg_token:
    mov     di, tokbuf
    xor     ax, ax
    mov     [di], ax
    mov     [di + 2], ax
    mov     di, tokbuf
    xor     cx, cx
.loop:
    mov     al, [si]
    test    al, al
    jz      .end
    cmp     al, ' '
    je      .end
    cmp     al, ','
    je      .end
    cmp     al, '+'
    je      .end
    cmp     al, '-'
    je      .end
    cmp     al, ']'
    je      .end
    cmp     al, '['
    je      .bad
    call    to_upper_al
    cmp     cx, 3
    jae     .bad
    mov     [di], al
    inc     di
    inc     si
    inc     cx
    jmp     .loop
.end:
    test    cx, cx
    jz      .bad
    call    lookup_reg
    ret
.bad:
    stc
    ret

parse_number:
    xor     eax, eax
    xor     cx, cx
    mov     bl, 0
    cmp     byte [si], '-'
    jne     .sign_done
    mov     bl, 1
    inc     si
.sign_done:
    cmp     byte [si], '0'
    jne     .digits
    cmp     byte [si + 1], 'x'
    je      .hex_prefix
    cmp     byte [si + 1], 'X'
    je      .hex_prefix
    jmp     .digits
.hex_prefix:
    add     si, 2
    jmp     .digits
.digits:
    cmp     byte [si], 0
    je      .finish
    cmp     byte [si], ' '
    je      .finish
    cmp     byte [si], ','
    je      .finish
    cmp     byte [si], ']'
    je      .finish
    cmp     byte [si], '+'
    je      .bad
    cmp     byte [si], '-'
    je      .bad
    push    eax
    call    hex_digit
    pop     eax
    jc      .bad
    shl     eax, 4
    or      eax, edx
    inc     cx
    cmp     cx, 8
    ja      .bad
    inc     si
    jmp     .digits
.finish:
    test    cx, cx
    jz      .bad
    test    bl, bl
    jz      .ok
    not     eax
    inc     eax
.ok:
    clc
    ret
.bad:
    stc
    ret

hex_digit:
    mov     al, [si]
    cmp     al, '0'
    jb      .bad
    cmp     al, '9'
    jbe      .num
    call    to_upper_al
    cmp     al, 'A'
    jb      .bad
    cmp     al, 'F'
    ja      .bad
    sub     al, 'A'
    add     al, 10
    jmp     .got
.num:
    sub     al, '0'
.got:
    xor     edx, edx
    mov     dl, al
    clc
    ret
.bad:
    stc
    ret

clear_operand:
    xor     ax, ax
    mov     [di], ax
    mov     [di + 2], ax
    mov     [di + 4], ax
    mov     [di + 6], ax
    mov     [di + 8], ax
    mov     [di + 10], ax
    ret

parse_operands:
    mov     di, op_a
    call    clear_operand
    call    skip_sp
    cmp     byte [si], 0
    jne     .has_args
    mov     di, op_b
    call    clear_operand
    clc
    ret
.has_args:
    mov     di, op_a
    call    parse_operand
    jc      .bad
    call    skip_sp
    cmp     byte [si], ','
    jne     .one
    inc     si
    call    skip_sp
    mov     di, op_b
    call    clear_operand
    mov     di, op_b
    call    parse_operand
    jc      .bad
    call    skip_sp
    cmp     byte [si], 0
    jne     .bad
    clc
    ret
.one:
    mov     di, op_b
    call    clear_operand
    cmp     byte [si], 0
    jne     .bad
    clc
    ret
.bad:
    stc
    ret

parse_operand:
    call    skip_sp
    cmp     byte [si], '['
    je      .mem
    cmp     byte [si], 0
    je      .bad
    mov     al, [si]
    cmp     al, '-'
    je      .imm
    cmp     al, '0'
    jb      .maybe_reg
    cmp     al, '9'
    jbe     .imm
.maybe_reg:
    push    di
    call    parse_reg_token
    pop     di
    jc      .bad
    mov     byte [di + o_type], 1
    mov     [di + o_size], al
    mov     [di + o_reg], ah
    clc
    ret
.imm:
    call    parse_number
    jc      .bad
    mov     byte [di + o_type], 2
    mov     dword [di + o_disp], eax
    clc
    ret
.mem:
    inc     si
    call    skip_sp
    cmp     byte [si], ']'
    je      .bad
    mov     al, [si]
    cmp     al, '-'
    je      .abs
    cmp     al, '0'
    jb      .base
    cmp     al, '9'
    jbe     .abs
.base:
    push    di
    call    parse_reg_token
    pop     di
    jc      .bad
    cmp     al, 16
    je      .base_ok
    cmp     al, 32
    jne     .bad
.base_ok:
    mov     [di + o_size], al
    mov     [di + o_base], ah
    call    skip_sp
    cmp     byte [si], '+'
    je      .plus
    cmp     byte [si], '-'
    je      .minus
    jmp     .close
.plus:
    inc     si
    push    di
    call    parse_number
    pop     di
    jc      .bad
    mov     byte [di + o_hasd], 1
    mov     dword [di + o_disp], eax
    jmp     .close
.minus:
    inc     si
    push    di
    call    parse_number
    pop     di
    jc      .bad
    neg     eax
    mov     byte [di + o_hasd], 1
    mov     dword [di + o_disp], eax
    jmp     .close
.abs:
    call    parse_number
    jc      .bad
    mov     byte [di + o_base], 0xFF
    mov     byte [di + o_hasd], 1
    mov     dword [di + o_disp], eax
.close:
    call    skip_sp
    cmp     byte [si], ']'
    jne     .bad
    inc     si
    mov     byte [di + o_type], 3
    clc
    ret
.bad:
    stc
    ret

emit_byte:
    push    bx
    mov     bx, [enc_len]
    cmp     bx, 23
    jae     .over
    mov     [enc_buf + bx], al
    inc     bx
    mov     [enc_len], bx
    pop     bx
    ret
.over:
    mov     byte [err_flag], 1
    pop     bx
    ret

emit_word:
    push    ax
    call    emit_byte
    pop     ax
    mov     al, ah
    call    emit_byte
    ret

emit_dword:
    push    ax
    push    cx
    mov     [tmp_dd], eax
    mov     cx, 4
    mov     al, [tmp_dd]
    call    emit_byte
    mov     al, [tmp_dd + 1]
    call    emit_byte
    mov     al, [tmp_dd + 2]
    call    emit_byte
    mov     al, [tmp_dd + 3]
    call    emit_byte
    pop     cx
    pop     ax
    ret

emit_prefix:
    push    ax
    push    bx
    cmp     al, 8
    je      .done
    mov     bl, 16
    cmp     byte [saved_mode], 0
    je      .have_def
    mov     bl, 32
.have_def:
    cmp     al, bl
    je      .done
    mov     al, 0x66
    call    emit_byte
.done:
    pop     bx
    pop     ax
    ret

emit_addr_prefix:
    push    ax
    push    bx
    test    al, al
    jz      .done
    mov     bl, 16
    cmp     byte [saved_mode], 0
    je      .have_def
    mov     bl, 32
.have_def:
    cmp     al, bl
    je      .done
    mov     al, 0x67
    call    emit_byte
.done:
    pop     bx
    pop     ax
    ret

emit_imm_sized:
    push    ax
    cmp     al, 8
    je      .b8
    cmp     al, 16
    je      .b16
    mov     eax, [tmp_dd]
    call    emit_dword
    pop     ax
    ret
.b8:
    mov     al, [tmp_dd]
    call    emit_byte
    pop     ax
    ret
.b16:
    mov     ax, [tmp_dd]
    call    emit_word
    pop     ax
    ret

is_signed8:
    cmp     eax, 0xFFFFFF80
    jl      .no
    cmp     eax, 0x7F
    jg      .no
    clc
    ret
.no:
    stc
    ret

addr_default:
    mov     al, 16
    cmp     byte [saved_mode], 0
    je      .done
    mov     al, 32
.done:
    ret

encode_modrm:
    push    bx
    push    cx
    push    dx
    push    si
    mov     si, bx
    mov     cl, al
    and     cl, 7
    shl     cl, 3
    cmp     byte [si + o_type], 1
    jne     .mem
    mov     al, cl
    or      al, 0xC0
    or      al, [si + o_reg]
    call    emit_byte
    jmp     .done
.mem:
    mov     al, [si + o_size]
    test    al, al
    jnz     .have_as
    call    addr_default
.have_as:
    mov     [addr_tmp], al
    cmp     al, 16
    je      .mem16
    mov     dl, [si + o_base]
    cmp     dl, 0xFF
    je      .abs32
    cmp     dl, 4
    je      .idx32
    cmp     dl, 5
    je      .bp32
    cmp     byte [si + o_hasd], 0
    jne     .reg32_disp
    mov     al, cl
    or      al, dl
    call    emit_byte
    jmp     .done
.bp32:
    mov     al, cl
    or      al, 0x45
    cmp     byte [si + o_hasd], 0
    je      .bp32_nodisp
    mov     eax, [si + o_disp]
    call    is_signed8
    jc      .bp32_d32
    mov     al, cl
    or      al, 0x45
    call    emit_byte
    mov     al, [si + o_disp]
    call    emit_byte
    jmp     .done
.bp32_d32:
    mov     al, cl
    or      al, 0x85
    call    emit_byte
    mov     eax, [si + o_disp]
    call    emit_dword
    jmp     .done
.bp32_nodisp:
    call    emit_byte
    xor     al, al
    call    emit_byte
    jmp     .done
.reg32_disp:
    mov     eax, [si + o_disp]
    call    is_signed8
    jc      .reg32_d32
    mov     al, cl
    or      al, 0x40
    or      al, dl
    call    emit_byte
    mov     al, [si + o_disp]
    call    emit_byte
    jmp     .done
.reg32_d32:
    mov     al, cl
    or      al, 0x80
    or      al, dl
    call    emit_byte
    mov     eax, [si + o_disp]
    call    emit_dword
    jmp     .done
.idx32:
    cmp     byte [si + o_hasd], 0
    jne     .idx32_disp
    mov     al, cl
    or      al, 0x04
    call    emit_byte
    mov     al, 0x24
    call    emit_byte
    jmp     .done
.idx32_disp:
    mov     eax, [si + o_disp]
    call    is_signed8
    jc      .idx32_d32
    mov     al, cl
    or      al, 0x44
    call    emit_byte
    mov     al, 0x24
    call    emit_byte
    mov     al, [si + o_disp]
    call    emit_byte
    jmp     .done
.idx32_d32:
    mov     al, cl
    or      al, 0x84
    call    emit_byte
    mov     al, 0x24
    call    emit_byte
    mov     eax, [si + o_disp]
    call    emit_dword
    jmp     .done
.abs32:
    mov     al, cl
    or      al, 0x05
    call    emit_byte
    mov     eax, [si + o_disp]
    call    emit_dword
    jmp     .done
.mem16:
    mov     dl, [si + o_base]
    cmp     dl, 0xFF
    je      .abs16
    cmp     dl, 3
    je      .m16_bx
    cmp     dl, 5
    je      .m16_bp
    cmp     dl, 6
    je      .m16_si
    cmp     dl, 7
    je      .m16_di
    mov     byte [err_flag], 1
    jmp     .done
.m16_bx:
    mov     dl, 7
    jmp     .m16_rm
.m16_bp:
    mov     dl, 6
    jmp     .m16_rm
.m16_si:
    mov     dl, 4
    jmp     .m16_rm
.m16_di:
    mov     dl, 5
.m16_rm:
    cmp     byte [si + o_hasd], 0
    jne     .m16_disp
    cmp     dl, 6
    je      .m16_bp_nodisp
    mov     al, cl
    or      al, dl
    call    emit_byte
    jmp     .done
.m16_bp_nodisp:
    mov     al, cl
    or      al, 0x46
    call    emit_byte
    xor     al, al
    call    emit_byte
    jmp     .done
.m16_disp:
    mov     eax, [si + o_disp]
    call    is_signed8
    jc      .m16_full
    mov     al, cl
    or      al, 0x40
    or      al, dl
    call    emit_byte
    mov     al, [si + o_disp]
    call    emit_byte
    jmp     .done
.m16_full:
    mov     al, cl
    or      al, 0x80
    or      al, dl
    call    emit_byte
    mov     ax, [si + o_disp]
    call    emit_word
    jmp     .done
.abs16:
    mov     al, cl
    or      al, 0x06
    call    emit_byte
    mov     ax, [si + o_disp]
    call    emit_word
.done:
    pop     si
    pop     dx
    pop     cx
    pop     bx
    ret

encode_insn:
    mov     di, str_m_nop
    call    mn_eq
    jz      .do_nop
    mov     di, str_m_ret
    call    mn_eq
    jz      .do_ret
    mov     di, str_m_retf
    call    mn_eq
    jz      .do_retf
    mov     di, str_m_int
    call    mn_eq
    jz      .do_int
    mov     di, str_m_push
    call    mn_eq
    jz      .do_push
    mov     di, str_m_pop
    call    mn_eq
    jz      .do_pop
    mov     di, str_m_xchg
    call    mn_eq
    jz      .do_xchg
    mov     di, str_m_lea
    call    mn_eq
    jz      .do_lea
    mov     di, str_m_mov
    call    mn_eq
    jz      .do_mov
    mov     di, str_m_inc
    call    mn_eq
    jz      .do_inc
    mov     di, str_m_dec
    call    mn_eq
    jz      .do_dec
    mov     di, str_m_jmp
    call    mn_eq
    jz      .do_jmp
    mov     di, str_m_je
    call    mn_eq
    jz      .do_je
    mov     di, str_m_jz
    call    mn_eq
    jz      .do_je
    mov     di, str_m_jne
    call    mn_eq
    jz      .do_jne
    mov     di, str_m_jnz
    call    mn_eq
    jz      .do_jne
    mov     di, str_m_call
    call    mn_eq
    jz      .do_call
    call    encode_alu
    jc      .unknown
    clc
    ret
.unknown:
    stc
    ret
.need_no_ops:
    cmp     byte [op_a + o_type], 0
    jne     .err
    cmp     byte [op_b + o_type], 0
    jne     .err
    clc
    ret
.err:
    stc
    ret
.do_nop:
    call    .need_no_ops
    jc      .err
    mov     al, 0x90
    call    emit_byte
    clc
    ret
.do_ret:
    call    .need_no_ops
    jc      .err
    mov     al, 0xC3
    call    emit_byte
    clc
    ret
.do_retf:
    call    .need_no_ops
    jc      .err
    mov     al, 0xCB
    call    emit_byte
    clc
    ret
.do_int:
    cmp     byte [op_b + o_type], 0
    jne     .err
    cmp     byte [op_a + o_type], 2
    jne     .err
    mov     eax, [op_a + o_disp]
    cmp     eax, 0xFF
    ja      .err
    mov     [tmp_dd], eax
    mov     al, 0xCD
    call    emit_byte
    mov     al, [tmp_dd]
    call    emit_byte
    clc
    ret
.do_push:
    cmp     byte [op_b + o_type], 0
    jne     .err
    cmp     byte [op_a + o_type], 1
    je      .push_reg
    cmp     byte [op_a + o_type], 2
    jne     .err
    mov     eax, [op_a + o_disp]
    call    is_signed8
    jc      .push_imm_big
    mov     [tmp_dd], eax
    mov     al, 0x6A
    call    emit_byte
    mov     al, [tmp_dd]
    call    emit_byte
    clc
    ret
.push_imm_big:
    mov     eax, [op_a + o_disp]
    mov     [tmp_dd], eax
    call    addr_default
    push    ax
    mov     al, 0x68
    call    emit_byte
    pop     ax
    call    emit_imm_sized
    clc
    ret
.push_reg:
    mov     al, [op_a + o_size]
    cmp     al, 8
    je      .err
    call    emit_prefix
    mov     al, 0x50
    add     al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.do_pop:
    cmp     byte [op_b + o_type], 0
    jne     .err
    cmp     byte [op_a + o_type], 1
    jne     .err
    mov     al, [op_a + o_size]
    cmp     al, 8
    je      .err
    call    emit_prefix
    mov     al, 0x58
    add     al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.do_xchg:
    cmp     byte [op_a + o_type], 1
    jne     .err
    cmp     byte [op_b + o_type], 1
    jne     .err
    mov     al, [op_a + o_size]
    cmp     al, [op_b + o_size]
    jne     .err
    call    emit_prefix
    mov     al, 0x87
    cmp     byte [op_a + o_size], 8
    jne     .xchg_go
    mov     al, 0x86
.xchg_go:
    call    emit_byte
    mov     al, 0xC0
    mov     bl, [op_b + o_reg]
    shl     bl, 3
    or      al, bl
    or      al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.do_lea:
    cmp     byte [op_a + o_type], 1
    jne     .err
    cmp     byte [op_b + o_type], 3
    jne     .err
    mov     al, [op_a + o_size]
    cmp     al, 8
    je      .err
    push    ax
    call    emit_prefix
    pop     ax
    mov     al, [op_b + o_size]
    call    emit_addr_prefix
    mov     al, 0x8D
    call    emit_byte
    mov     al, [op_a + o_reg]
    mov     bx, op_b
    call    encode_modrm
    clc
    ret
.do_mov:
    cmp     byte [op_a + o_type], 1
    je      .mov_a_reg
    cmp     byte [op_a + o_type], 3
    je      .mov_a_mem
    jmp     .err
.mov_a_reg:
    cmp     byte [op_b + o_type], 2
    je      .mov_reg_imm
    cmp     byte [op_b + o_type], 1
    je      .mov_reg_reg
    cmp     byte [op_b + o_type], 3
    je      .mov_reg_mem
    jmp     .err
.mov_a_mem:
    cmp     byte [op_b + o_type], 1
    jne     .err
    mov     al, [op_b + o_size]
    push    ax
    call    emit_prefix
    pop     ax
    mov     al, [op_a + o_size]
    call    emit_addr_prefix
    mov     al, 0x88
    cmp     byte [op_b + o_size], 8
    je      .mov_mem_r_op
    mov     al, 0x89
.mov_mem_r_op:
    call    emit_byte
    mov     al, [op_b + o_reg]
    mov     bx, op_a
    call    encode_modrm
    clc
    ret
.mov_reg_imm:
    mov     al, [op_a + o_size]
    mov     edx, [op_b + o_disp]
    mov     [tmp_dd], edx
    call    emit_prefix
    cmp     byte [op_a + o_size], 8
    jne     .mov_ri_big
    mov     al, 0xB0
    add     al, [op_a + o_reg]
    call    emit_byte
    mov     al, [tmp_dd]
    call    emit_byte
    clc
    ret
.mov_ri_big:
    mov     al, 0xB8
    add     al, [op_a + o_reg]
    call    emit_byte
    mov     al, [op_a + o_size]
    call    emit_imm_sized
    clc
    ret
.mov_reg_reg:
    mov     al, [op_a + o_size]
    cmp     al, [op_b + o_size]
    jne     .err
    call    emit_prefix
    mov     al, 0x89
    cmp     byte [op_a + o_size], 8
    jne     .mov_rr_op
    mov     al, 0x88
.mov_rr_op:
    call    emit_byte
    mov     al, 0xC0
    mov     bl, [op_b + o_reg]
    shl     bl, 3
    or      al, bl
    or      al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.mov_reg_mem:
    mov     al, [op_a + o_size]
    push    ax
    call    emit_prefix
    pop     ax
    mov     al, [op_b + o_size]
    call    emit_addr_prefix
    mov     al, 0x8A
    cmp     byte [op_a + o_size], 8
    je      .mov_rm_op
    mov     al, 0x8B
.mov_rm_op:
    call    emit_byte
    mov     al, [op_a + o_reg]
    mov     bx, op_b
    call    encode_modrm
    clc
    ret
.do_inc:
    mov     al, 1
    jmp     .incdec
.do_dec:
    xor     al, al
.incdec:
    cmp     byte [op_b + o_type], 0
    jne     .err
    cmp     byte [op_a + o_type], 1
    jne     .err
    mov     bl, al
    cmp     byte [op_a + o_size], 8
    je      .inc8
    mov     al, [op_a + o_size]
    call    emit_prefix
    mov     al, 0x40
    test    bl, bl
    jz      .inc32
    mov     al, 0x48
.inc32:
    add     al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.inc8:
    mov     al, 0xFE
    call    emit_byte
    mov     al, 0xC0
    test    bl, bl
    jz      .inc8m
    or      al, 0x08
.inc8m:
    or      al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.do_jmp:
    call    rel_target
    jc      .err
    mov     al, 0xE9
    call    emit_byte
    call    addr_default
    cmp     al, 16
    je      .jmp16
    mov     eax, [tmp_dd]
    call    emit_dword
    clc
    ret
.jmp16:
    mov     ax, [tmp_dd]
    call    emit_word
    clc
    ret
.do_call:
    call    rel_target
    jc      .err
    mov     al, 0xE8
    call    emit_byte
    call    addr_default
    cmp     al, 16
    je      .call16
    mov     eax, [tmp_dd]
    call    emit_dword
    clc
    ret
.call16:
    mov     ax, [tmp_dd]
    call    emit_word
    clc
    ret
.do_je:
    mov     byte [jcc_op], 0x74
    jmp     .jcc
.do_jne:
    mov     byte [jcc_op], 0x75
.jcc:
    call    rel_target_short
    jc      .jcc_near
    mov     al, [jcc_op]
    call    emit_byte
    mov     al, [tmp_dd]
    call    emit_byte
    clc
    ret
.jcc_near:
    call    rel_target_near
    jc      .err
    mov     al, 0x0F
    call    emit_byte
    mov     al, 0x84
    cmp     byte [jcc_op], 0x74
    je      .jccn_go
    mov     al, 0x85
.jccn_go:
    call    emit_byte
    call    addr_default
    cmp     al, 16
    je      .jccn16
    mov     eax, [tmp_dd]
    call    emit_dword
    clc
    ret
.jccn16:
    mov     ax, [tmp_dd]
    call    emit_word
    clc
    ret

rel_target:
    cmp     byte [op_b + o_type], 0
    jne     .bad
    cmp     byte [op_a + o_type], 2
    jne     .bad
    mov     eax, [op_a + o_disp]
    movzx   ebx, word [cur_addr]
    add     ebx, 3
    call    addr_default
    cmp     al, 16
    je      .done16
    add     ebx, 2
.done16:
    mov     ecx, eax
    sub     ecx, ebx
    mov     [tmp_dd], ecx
    clc
    ret
.bad:
    stc
    ret

rel_target_short:
    cmp     byte [op_b + o_type], 0
    jne     .bad
    cmp     byte [op_a + o_type], 2
    jne     .bad
    mov     eax, [op_a + o_disp]
    movzx   ebx, word [cur_addr]
    add     ebx, 2
    mov     ecx, eax
    sub     ecx, ebx
    mov     eax, ecx
    call    is_signed8
    jc      .bad
    mov     [tmp_dd], ecx
    clc
    ret
.bad:
    stc
    ret

rel_target_near:
    cmp     byte [op_b + o_type], 0
    jne     .bad
    cmp     byte [op_a + o_type], 2
    jne     .bad
    mov     eax, [op_a + o_disp]
    movzx   ebx, word [cur_addr]
    add     ebx, 4
    call    addr_default
    cmp     al, 16
    je      .done16
    add     ebx, 2
.done16:
    mov     ecx, eax
    sub     ecx, ebx
    mov     [tmp_dd], ecx
    clc
    ret
.bad:
    stc
    ret

encode_alu:
    mov     byte [alu_kind], 0
    mov     di, str_m_add
    call    mn_eq
    jz      .alu_add
    mov     di, str_m_or
    call    mn_eq
    jz      .alu_or
    mov     di, str_m_and
    call    mn_eq
    jz      .alu_and
    mov     di, str_m_sub
    call    mn_eq
    jz      .alu_sub
    mov     di, str_m_xor
    call    mn_eq
    jz      .alu_xor
    mov     di, str_m_cmp
    call    mn_eq
    jz      .alu_cmp
    mov     di, str_m_test
    call    mn_eq
    jz      .alu_test
    stc
    ret
.alu_add:
    mov     byte [alu_base], 0x00
    mov     byte [alu_ext], 0
    jmp     .alu_go
.alu_or:
    mov     byte [alu_base], 0x08
    mov     byte [alu_ext], 1
    jmp     .alu_go
.alu_and:
    mov     byte [alu_base], 0x20
    mov     byte [alu_ext], 4
    jmp     .alu_go
.alu_sub:
    mov     byte [alu_base], 0x28
    mov     byte [alu_ext], 5
    jmp     .alu_go
.alu_xor:
    mov     byte [alu_base], 0x30
    mov     byte [alu_ext], 6
    jmp     .alu_go
.alu_cmp:
    mov     byte [alu_base], 0x38
    mov     byte [alu_ext], 7
    jmp     .alu_go
.alu_test:
    mov     byte [alu_kind], 1
    mov     byte [alu_base], 0x84
    mov     byte [alu_ext], 0
.alu_go:
    cmp     byte [op_a + o_type], 1
    je      .a_reg
    cmp     byte [op_a + o_type], 3
    je      .a_mem
    stc
    ret
.a_reg:
    cmp     byte [op_b + o_type], 1
    je      .rr
    cmp     byte [op_b + o_type], 2
    je      .ri
    cmp     byte [op_b + o_type], 3
    je      .rm
    stc
    ret
.a_mem:
    cmp     byte [op_b + o_type], 1
    jne     .bad
    mov     al, [op_b + o_size]
    push    ax
    call    emit_prefix
    pop     ax
    mov     al, [op_a + o_size]
    call    emit_addr_prefix
    mov     al, [alu_base]
    cmp     byte [alu_kind], 0
    je      .mrow_notest
    mov     al, 0x84
.mrow_notest:
    cmp     byte [op_b + o_size], 8
    je      .mrow_byte
    inc     al
.mrow_byte:
    call    emit_byte
    mov     al, [op_b + o_reg]
    mov     bx, op_a
    call    encode_modrm
    clc
    ret
.rr:
    mov     al, [op_a + o_size]
    cmp     al, [op_b + o_size]
    jne     .bad
    call    emit_prefix
    mov     al, [alu_base]
    cmp     byte [alu_kind], 0
    je      .rr_notest
    mov     al, 0x84
.rr_notest:
    cmp     byte [op_a + o_size], 8
    je      .rr_byte
    inc     al
.rr_byte:
    call    emit_byte
    mov     al, 0xC0
    mov     bl, [op_b + o_reg]
    shl     bl, 3
    or      al, bl
    or      al, [op_a + o_reg]
    call    emit_byte
    clc
    ret
.ri:
    mov     al, [op_a + o_size]
    mov     edx, [op_b + o_disp]
    mov     [tmp_dd], edx
    call    emit_prefix
    cmp     byte [op_a + o_size], 8
    jne     .ri_big
    mov     al, 0x80
    cmp     byte [alu_kind], 0
    je      .ri8_op
    mov     al, 0xF6
.ri8_op:
    call    emit_byte
    mov     al, [alu_ext]
    shl     al, 3
    or      al, 0xC0
    or      al, [op_a + o_reg]
    call    emit_byte
    mov     al, [tmp_dd]
    call    emit_byte
    clc
    ret
.ri_big:
    mov     al, 0x81
    cmp     byte [alu_kind], 0
    je      .rib_op
    mov     al, 0xF7
.rib_op:
    call    emit_byte
    mov     al, [alu_ext]
    shl     al, 3
    or      al, 0xC0
    or      al, [op_a + o_reg]
    call    emit_byte
    mov     al, [op_a + o_size]
    call    emit_imm_sized
    clc
    ret
.rm:
    mov     al, [op_a + o_size]
    push    ax
    call    emit_prefix
    pop     ax
    mov     al, [op_b + o_size]
    call    emit_addr_prefix
    mov     al, [alu_base]
    cmp     byte [alu_kind], 0
    jne     .rm_test
    add     al, 2
    jmp     .rm_sz
.rm_test:
    mov     al, 0x84
.rm_sz:
    cmp     byte [op_a + o_size], 8
    je      .rm_byte
    inc     al
.rm_byte:
    call    emit_byte
    mov     al, [op_a + o_reg]
    mov     bx, op_b
    call    encode_modrm
    clc
    ret
.bad:
    stc
    ret

alu_kind  db 0
alu_base  db 0
alu_ext   db 0
addr_tmp  db 0
jcc_op    db 0

times ASM_MAX_BYTES - ($ - $$) db 0
