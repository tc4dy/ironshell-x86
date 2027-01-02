%include "config/memory.asm"

BITS 16
ORG DISASM_OFF

a_modrm   equ 1
a_imm8    equ 2
a_immz    equ 4
a_imm16   equ 8
a_ptr     equ 16
a_extra8  equ 32
a_addr    equ 64

disasm_api:
disasm_line_entry: jmp strict near disasm_line
disasm_scan_entry: jmp strict near disasm_scan
disasm_mode_entry: jmp strict near disasm_set_mode

cur_addr   dw 0
srcbuf     times 24 db 0
outbuf     times 80 db 0
out_pos    dw 0
insn_len   db 0
opcode     db 0
opcode2    db 0
attr       db 0
modrm      db 0
has_sib    db 0
sib        db 0
disp_off   dw 0
disp_size  db 0
imm_off    dw 0
imm_size   db 0
extra_off  dw 0
extra_size db 0
pref_seg   db 0
pref_rep   db 0
pref_lock  db 0
op66       db 0
op67       db 0
op32       db 0
ad32       db 0
dis_mode   db 0
bad_insn   db 0
scan_addr  dw 0
scan_rem   dw 0
scan_flags db 0

disasm_line:
    push    bx
    push    cx
    push    dx
    push    si
    push    di
    push    bp
    push    ds
    push    es
    mov     bp, di
    push    ds
    push    es
    xor     dx, dx
    mov     ds, dx
    mov     dx, cs
    mov     es, dx
    mov     si, ax
    mov     di, srcbuf
    mov     cx, 15
    cld
    rep     movsb
    pop     es
    pop     ds
    mov     dx, cs
    mov     ds, dx
    mov     [cur_addr], ax
    call    decode_insn
    call    format_insn
    mov     di, bp
    mov     si, outbuf
    mov     cx, 62
.copy_out:
    lodsb
    mov     [es:di], al
    test    al, al
    jz      .copied
    inc     di
    dec     cx
    jnz     .copy_out
    mov     byte [es:di], 0
.copied:
    mov     al, [insn_len]
    xor     ah, ah
    pop     es
    pop     ds
    pop     bp
    pop     di
    pop     si
    pop     dx
    pop     cx
    pop     bx
    retf


disasm_set_mode:
    mov     [cs:dis_mode], al
    retf

decode_insn:
    mov     byte [bad_insn], 0
    mov     byte [pref_seg], 0
    mov     byte [pref_rep], 0
    mov     byte [pref_lock], 0
    mov     byte [op66], 0
    mov     byte [op67], 0
    mov     byte [has_sib], 0
    mov     word [disp_off], 0
    mov     byte [disp_size], 0
    mov     word [imm_off], 0
    mov     byte [imm_size], 0
    mov     word [extra_off], 0
    mov     byte [extra_size], 0
    mov     byte [attr], 0
    xor     si, si
.prefix:
    cmp     si, 15
    jae     .bad
    mov     al, [srcbuf + si]
    cmp     al, 0x26
    je      .seg
    cmp     al, 0x2E
    je      .seg
    cmp     al, 0x36
    je      .seg
    cmp     al, 0x3E
    je      .seg
    cmp     al, 0x64
    je      .seg
    cmp     al, 0x65
    je      .seg
    cmp     al, 0x66
    je      .p66
    cmp     al, 0x67
    je      .p67
    cmp     al, 0xF0
    je      .plock
    cmp     al, 0xF2
    je      .prep
    cmp     al, 0xF3
    je      .prep
    jmp     .got_opcode
.seg:
    mov     [pref_seg], al
    inc     si
    jmp     .prefix
.p66:
    mov     byte [op66], 1
    inc     si
    jmp     .prefix
.p67:
    mov     byte [op67], 1
    inc     si
    jmp     .prefix
.plock:
    mov     byte [pref_lock], 1
    inc     si
    jmp     .prefix
.prep:
    mov     [pref_rep], al
    inc     si
    jmp     .prefix
.got_opcode:
    mov     al, [op66]
    xor     al, [dis_mode]
    mov     [op32], al
    mov     al, [op67]
    xor     al, [dis_mode]
    mov     [ad32], al
    mov     al, [srcbuf + si]
    mov     [opcode], al
    inc     si
    cmp     al, 0x0F
    je      .two
    mov     bl, al
    xor     bh, bh
    mov     al, [op1_attr + bx]
    mov     [attr], al
    jmp     .after_opcode
.two:
    cmp     si, 15
    jae     .bad
    mov     al, [srcbuf + si]
    mov     [opcode2], al
    inc     si
    cmp     al, 0x38
    je      .three_38
    cmp     al, 0x3A
    je      .three_3a
    mov     bl, al
    xor     bh, bh
    mov     al, [op2_attr + bx]
    mov     [attr], al
    jmp     .after_opcode
.three_38:
    cmp     si, 15
    jae     .bad
    inc     si
    mov     byte [attr], a_modrm
    jmp     .after_opcode
.three_3a:
    cmp     si, 15
    jae     .bad
    inc     si
    mov     byte [attr], a_modrm | a_imm8
.after_opcode:
    test    byte [attr], a_modrm
    jz      .imm
    cmp     si, 15
    jae     .bad
    mov     al, [srcbuf + si]
    mov     [modrm], al
    inc     si
    call    parse_modrm
    cmp     byte [opcode], 0x0F
    je      .imm
    cmp     byte [opcode], 0xF6
    je      .grp_f6
    cmp     byte [opcode], 0xF7
    je      .grp_f7
    jmp     .imm
.grp_f6:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 1
    ja      .imm
    or      byte [attr], a_imm8
    jmp     .imm
.grp_f7:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 1
    ja      .imm
    or      byte [attr], a_immz
.imm:
    mov     al, [attr]
    test    al, a_addr
    jnz     .imm_addr
    test    al, a_imm8
    jnz     .imm8
    test    al, a_immz
    jnz     .immz
    test    al, a_imm16
    jnz     .imm16
    test    al, a_ptr
    jnz     .imm_ptr
    jmp     .finish
.imm_addr:
    mov     al, 2
    cmp     byte [op67], 0
    je      .do_imm
    mov     al, 4
    jmp     .do_imm
.imm8:
    mov     al, 1
    jmp     .do_imm
.immz:
    mov     al, 2
    cmp     byte [op66], 0
    je      .do_imm
    mov     al, 4
    jmp     .do_imm
.imm_ptr:
    mov     al, 4
    cmp     byte [op66], 0
    je      .do_imm
    mov     al, 6
    jmp     .do_imm
.imm16:
    mov     al, 2
.do_imm:
    call    set_imm_size
    test    byte [attr], a_extra8
    jz      .finish
    mov     [extra_off], si
    cmp     si, 15
    jae     .finish
    mov     byte [extra_size], 1
    inc     si
.finish:
    mov     ax, si
    mov     [insn_len], al
    ret
.bad:
    mov     byte [bad_insn], 1
    mov     byte [insn_len], 15
    ret

set_imm_size:
    mov     [imm_off], si
    xor     ah, ah
    mov     bx, si
    add     bx, ax
    cmp     bx, 15
    jbe     .store
    mov     bx, 15
    sub     bx, si
    mov     ax, bx
.store:
    mov     [imm_size], al
    add     si, ax
    ret

parse_modrm:
    mov     al, [modrm]
    mov     ah, al
    and     ah, 0xC0
    mov     cl, al
    and     cl, 0x07
    cmp     byte [op67], 0
    jne     .addr32
    cmp     ah, 0xC0
    je      .done
    cmp     ah, 0x00
    jne     .n0
    cmp     cl, 6
    je      .d16
    ret
.n0:
    cmp     ah, 0x40
    je      .d8
    jmp     .d16
.addr32:
    cmp     ah, 0xC0
    je      .done
    cmp     ah, 0x00
    jne     .a32n0
    cmp     cl, 4
    je      .sib0
    cmp     cl, 5
    je      .d32
    ret
.sib0:
    cmp     si, 15
    jae     .done
    mov     al, [srcbuf + si]
    mov     [sib], al
    mov     byte [has_sib], 1
    inc     si
    and     al, 0x07
    cmp     al, 5
    je      .d32
    ret
.a32n0:
    cmp     cl, 4
    jne     .a32ns
    cmp     si, 15
    jae     .done
    mov     al, [srcbuf + si]
    mov     [sib], al
    mov     byte [has_sib], 1
    inc     si
.a32ns:
    cmp     ah, 0x40
    je      .d8
    jmp     .d32
.d8:
    cmp     si, 15
    jae     .done
    mov     [disp_off], si
    mov     byte [disp_size], 1
    inc     si
    ret
.d16:
    cmp     si, 15
    jae     .done
    mov     [disp_off], si
    mov     byte [disp_size], 2
    add     si, 2
    cmp     si, 15
    jbe     .done
    mov     si, 15
    ret
.d32:
    cmp     si, 15
    jae     .done
    mov     [disp_off], si
    mov     byte [disp_size], 4
    add     si, 4
    cmp     si, 15
    jbe     .done
    mov     si, 15
.done:
    ret

out_reset:
    mov     word [out_pos], 0
    mov     byte [outbuf], 0
    ret

out_char:
    push    ax
    push    bx
    mov     bx, [out_pos]
    cmp     bx, 62
    jae     .skip
    mov     [outbuf + bx], al
    inc     bx
    mov     [out_pos], bx
    mov     byte [outbuf + bx], 0
.skip:
    pop     bx
    pop     ax
    ret

out_str:
    pusha
    cld
.loop:
    lodsb
    test    al, al
    jz      .done
    call    out_char
    jmp     .loop
.done:
    popa
    ret

out_nibble:
    pusha
    and     al, 0x0F
    cmp     al, 9
    jbe     .digit
    add     al, 7
.digit:
    add     al, '0'
    call    out_char
    popa
    ret

out_hex_byte:
    pusha
    mov     bl, al
    shr     al, 4
    call    out_nibble
    mov     al, bl
    call    out_nibble
    popa
    ret

out_hex_word:
    push    ax
    push    bx
    mov     al, ah
    call    out_hex_byte
    pop     bx
    pop     ax
    call    out_hex_byte
    ret

out_hex_dword:
    push    ax
    push    dx
    mov     ax, dx
    call    out_hex_word
    pop     dx
    pop     ax
    call    out_hex_word
    ret

out_hex_byte_prefixed:
    pusha
    mov     si, str_0x
    call    out_str
    call    out_hex_byte
    popa
    ret

out_hex_word_prefixed:
    pusha
    mov     si, str_0x
    call    out_str
    call    out_hex_word
    popa
    ret

out_hex_dword_prefixed:
    pusha
    mov     si, str_0x
    call    out_str
    call    out_hex_dword
    popa
    ret

out_reg8:
    pusha
    mov     bl, al
    xor     bh, bh
    mov     ax, bx
    mov     bx, 3
    mul     bx
    mov     si, reg8_names
    add     si, ax
    call    out_str
    popa
    ret

out_reg16:
    pusha
    mov     bl, al
    xor     bh, bh
    mov     ax, bx
    mov     bx, 3
    mul     bx
    mov     si, reg16_names
    add     si, ax
    call    out_str
    popa
    ret

out_reg32:
    pusha
    mov     bl, al
    xor     bh, bh
    mov     ax, bx
    mov     bx, 3
    mul     bx
    mov     si, reg32_names
    add     si, ax
    call    out_str
    popa
    ret

out_seg:
    pusha
    mov     bl, al
    xor     bh, bh
    mov     ax, bx
    mov     bx, 3
    mul     bx
    mov     si, seg_names
    add     si, ax
    call    out_str
    popa
    ret

out_cr:
    pusha
    mov     bl, al
    xor     bh, bh
    mov     ax, bx
    mov     bx, 4
    mul     bx
    mov     si, cr_names
    add     si, ax
    call    out_str
    popa
    ret

out_dr:
    pusha
    mov     bl, al
    xor     bh, bh
    mov     ax, bx
    mov     bx, 4
    mul     bx
    mov     si, dr_names
    add     si, ax
    call    out_str
    popa
    ret

out_reg_osz:
    pusha
    cmp     byte [op66], 0
    jne     .r32
    call    out_reg16
    jmp     .done
.r32:
    call    out_reg32
.done:
    popa
    ret

out_rm8:
    pusha
    mov     al, [modrm]
    mov     ah, al
    and     ah, 0xC0
    cmp     ah, 0xC0
    jne     .mem
    and     al, 7
    call    out_reg8
    jmp     .done
.mem:
    call    out_mem
.done:
    popa
    ret

out_rm16:
    pusha
    mov     al, [modrm]
    mov     ah, al
    and     ah, 0xC0
    cmp     ah, 0xC0
    jne     .mem
    and     al, 7
    call    out_reg16
    jmp     .done
.mem:
    call    out_mem
.done:
    popa
    ret

out_rm_osz:
    pusha
    mov     al, [modrm]
    mov     ah, al
    and     ah, 0xC0
    cmp     ah, 0xC0
    jne     .mem
    and     al, 7
    call    out_reg_osz
    jmp     .done
.mem:
    call    out_mem
.done:
    popa
    ret

out_regfield_byte:
    pusha
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_reg8
    popa
    ret

out_regfield_osz:
    pusha
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_reg_osz
    popa
    ret

out_regfield_seg:
    pusha
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_seg
    popa
    ret

out_disp_value:
    pusha
    cmp     byte [disp_size], 1
    je      .d8
    cmp     byte [disp_size], 2
    je      .d16
    cmp     byte [disp_size], 4
    je      .d32
    jmp     .done
.d8:
    mov     si, [disp_off]
    mov     al, [srcbuf + si]
    call    out_hex_byte_prefixed
    jmp     .done
.d16:
    mov     si, [disp_off]
    mov     ax, [srcbuf + si]
    call    out_hex_word_prefixed
    jmp     .done
.d32:
    mov     si, [disp_off]
    mov     ax, [srcbuf + si]
    mov     dx, [srcbuf + si + 2]
    call    out_hex_dword_prefixed
.done:
    popa
    ret

out_mem:
    pusha
    cmp     byte [pref_seg], 0
    je      .no_seg
    mov     al, [pref_seg]
    cmp     al, 0x26
    jne     .s1
    xor     al, al
    jmp     .sgo
.s1:
    cmp     al, 0x2E
    jne     .s2
    mov     al, 1
    jmp     .sgo
.s2:
    cmp     al, 0x36
    jne     .s3
    mov     al, 2
    jmp     .sgo
.s3:
    cmp     al, 0x3E
    jne     .s4
    mov     al, 3
    jmp     .sgo
.s4:
    cmp     al, 0x64
    jne     .s5
    mov     al, 4
    jmp     .sgo
.s5:
    mov     al, 5
.sgo:
    call    out_seg
    mov     si, str_colon
    call    out_str
.no_seg:
    mov     si, str_lbracket
    call    out_str
    cmp     byte [op67], 0
    jne     .addr32
    mov     al, [modrm]
    mov     ah, al
    and     ah, 0xC0
    mov     cl, al
    and     cl, 0x07
    cmp     ah, 0x00
    jne     .has_base
    cmp     cl, 6
    je      .only_disp
.has_base:
    mov     bl, cl
    xor     bh, bh
    shl     bx, 1
    mov     si, [addr16_table + bx]
    call    out_str
    cmp     byte [disp_size], 0
    je      .close
    mov     si, str_plus
    call    out_str
    call    out_disp_value
    jmp     .close
.only_disp:
    call    out_disp_value
.close:
    mov     si, str_rbracket
    call    out_str
    jmp     .done
.addr32:
    mov     al, [modrm]
    mov     ah, al
    and     ah, 0xC0
    mov     cl, al
    and     cl, 0x07
    cmp     cl, 4
    je      .sib
    cmp     ah, 0x00
    jne     .a32_base
    cmp     cl, 5
    je      .a32_only_disp
.a32_base:
    mov     al, cl
    call    out_reg32
    cmp     byte [disp_size], 0
    je      .close
    mov     si, str_plus
    call    out_str
    call    out_disp_value
    jmp     .close
.a32_only_disp:
    call    out_disp_value
    jmp     .close
.sib:
    mov     al, [sib]
    mov     bl, al
    and     bl, 7
    mov     cl, al
    shr     cl, 3
    and     cl, 7
    shr     al, 6
    mov     dl, al
    cmp     ah, 0x00
    jne     .sib_base
    cmp     bl, 5
    je      .sib_nobase
.sib_base:
    mov     al, bl
    call    out_reg32
    jmp     .sib_index
.sib_nobase:
    cmp     cl, 4
    je      .sib_disp_only
.sib_index:
    cmp     cl, 4
    je      .sib_donebase
    mov     si, str_plus
    call    out_str
    mov     al, cl
    call    out_reg32
    test    dl, dl
    jz      .sib_donebase
    cmp     dl, 1
    jne     .sc2
    mov     si, str_x2
    jmp     .sc_out
.sc2:
    cmp     dl, 2
    jne     .sc3
    mov     si, str_x4
    jmp     .sc_out
.sc3:
    mov     si, str_x8
.sc_out:
    call    out_str
.sib_donebase:
    cmp     byte [disp_size], 0
    je      .close
    mov     si, str_plus
    call    out_str
    call    out_disp_value
    jmp     .close
.sib_disp_only:
    call    out_disp_value
    jmp     .close
.done:
    popa
    ret

out_imm8:
    pusha
    mov     si, [imm_off]
    mov     al, [srcbuf + si]
    call    out_hex_byte_prefixed
    popa
    ret

out_immz:
    pusha
    cmp     byte [imm_size], 4
    jne     .word
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    mov     dx, [srcbuf + si + 2]
    call    out_hex_dword_prefixed
    jmp     .done
.word:
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    call    out_hex_word_prefixed
.done:
    popa
    ret

out_imm16:
    pusha
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    call    out_hex_word_prefixed
    popa
    ret

out_imm_ptr:
    pusha
    mov     si, [imm_off]
    cmp     byte [imm_size], 4
    jne     .ptr32
    mov     ax, [srcbuf + si + 2]
    call    out_hex_word_prefixed
    mov     si, str_colon
    call    out_str
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    call    out_hex_word_prefixed
    jmp     .done
.ptr32:
    mov     ax, [srcbuf + si + 4]
    call    out_hex_word_prefixed
    mov     si, str_colon
    call    out_str
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    mov     dx, [srcbuf + si + 2]
    call    out_hex_dword_prefixed
.done:
    popa
    ret

out_moffs:
    pusha
    mov     si, str_lbracket
    call    out_str
    cmp     byte [imm_size], 2
    jne     .d32
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    call    out_hex_word_prefixed
    jmp     .close
.d32:
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    mov     dx, [srcbuf + si + 2]
    call    out_hex_dword_prefixed
.close:
    mov     si, str_rbracket
    call    out_str
    popa
    ret

out_rel8_target:
    pusha
    mov     si, [imm_off]
    mov     al, [srcbuf + si]
    cbw
    mov     bx, [cur_addr]
    add     bx, ax
    mov     ax, [insn_len]
    xor     ah, ah
    add     bx, ax
    mov     ax, bx
    call    out_hex_word_prefixed
    popa
    ret

out_relz_target:
    pusha
    cmp     byte [imm_size], 2
    jne     .rel32
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
    jmp     .calc
.rel32:
    mov     si, [imm_off]
    mov     ax, [srcbuf + si]
.calc:
    mov     bx, [cur_addr]
    add     bx, ax
    mov     ax, [insn_len]
    xor     ah, ah
    add     bx, ax
    mov     ax, bx
    call    out_hex_word_prefixed
    popa
    ret

out_cc:
    pusha
    mov     bl, al
    xor     bh, bh
    shl     bx, 1
    mov     si, [cc_table + bx]
    call    out_str
    popa
    ret

out_alu_name:
    pusha
    mov     bl, al
    xor     bh, bh
    shl     bx, 1
    mov     si, [alu_table + bx]
    call    out_str
    popa
    ret

out_shift_name:
    pusha
    mov     bl, al
    xor     bh, bh
    shl     bx, 1
    mov     si, [shift_table + bx]
    call    out_str
    popa
    ret

out_comma_space:
    pusha
    mov     si, str_comma
    call    out_str
    popa
    ret

out_space:
    pusha
    mov     si, str_space
    call    out_str
    popa
    ret

out_reg_opsize_name:
    pusha
    cmp     byte [op66], 0
    jne     .r32
    mov     si, str_ax
    jmp     .go
.r32:
    mov     si, str_eax
.go:
    call    out_str
    popa
    ret

format_insn:
    call    out_reset
    cmp     byte [bad_insn], 0
    jne     .bad
    cmp     byte [pref_lock], 0
    je      .no_lock
    mov     si, str_lock
    call    out_str
.no_lock:
    cmp     byte [pref_rep], 0
    je      .no_rep
    cmp     byte [pref_rep], 0xF2
    je      .repne
    mov     si, str_rep
    call    out_str
    jmp     .no_rep
.repne:
    mov     si, str_repne
    call    out_str
.no_rep:
    cmp     byte [opcode], 0x0F
    je      format_two_byte
    jmp     format_one_byte
.bad:
    mov     si, str_db
    call    out_str
    mov     al, [srcbuf]
    call    out_hex_byte_prefixed
    ret

format_one_byte:
    mov     al, [opcode]
    cmp     al, 0x3F
    jbe     .low_3f
    cmp     al, 0x4F
    jbe     .range_40
    cmp     al, 0x5F
    jbe     .range_50
    cmp     al, 0x6F
    jbe     .range_60
    cmp     al, 0x7F
    jbe     .range_70
    cmp     al, 0x8F
    jbe     .range_80
    cmp     al, 0x9F
    jbe     .range_90
    cmp     al, 0xAF
    jbe     .range_a0
    cmp     al, 0xBF
    jbe     .range_b0
    cmp     al, 0xCF
    jbe     .range_c0
    cmp     al, 0xDF
    jbe     .range_d0
    cmp     al, 0xEF
    jbe     .range_e0
    jmp     .range_f0

.low_3f:
    mov     al, [opcode]
    mov     bl, al
    and     bl, 7
    cmp     bl, 6
    jae     .low_special
    mov     al, [opcode]
    shr     al, 3
    and     al, 7
    call    out_alu_name
    mov     al, [opcode]
    and     al, 7
    cmp     al, 0
    je      .alu_rm_r8
    cmp     al, 1
    je      .alu_rm_rosz
    cmp     al, 2
    je      .alu_r8_rm
    cmp     al, 3
    je      .alu_rosz_rm
    cmp     al, 4
    je      .alu_al_imm8
    jmp     .alu_ax_immz
.alu_rm_r8:
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_regfield_byte
    ret
.alu_rm_rosz:
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.alu_r8_rm:
    call    out_space
    call    out_regfield_byte
    call    out_comma_space
    call    out_rm8
    ret
.alu_rosz_rm:
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.alu_al_imm8:
    call    out_space
    mov     si, str_al
    call    out_str
    call    out_comma_space
    call    out_imm8
    ret
.alu_ax_immz:
    call    out_space
    call    out_reg_opsize_name
    call    out_comma_space
    call    out_immz
    ret
.low_special:
    mov     al, [opcode]
    cmp     al, 0x06
    je      .push_seg
    cmp     al, 0x07
    je      .pop_seg
    cmp     al, 0x0E
    je      .push_seg
    cmp     al, 0x16
    je      .push_seg
    cmp     al, 0x17
    je      .pop_seg
    cmp     al, 0x1E
    je      .push_seg
    cmp     al, 0x1F
    je      .pop_seg
    cmp     al, 0x27
    je      .daa
    cmp     al, 0x2F
    je      .das
    cmp     al, 0x37
    je      .aaa
    cmp     al, 0x3F
    je      .aas
    jmp     .unknown
.push_seg:
    mov     si, str_push
    call    out_str
    call    out_space
    mov     al, [opcode]
    shr     al, 3
    and     al, 3
    call    out_seg
    ret
.pop_seg:
    mov     si, str_pop
    call    out_str
    call    out_space
    mov     al, [opcode]
    shr     al, 3
    and     al, 3
    call    out_seg
    ret
.daa:
    mov     si, str_daa
    call    out_str
    ret
.das:
    mov     si, str_das
    call    out_str
    ret
.aaa:
    mov     si, str_aaa
    call    out_str
    ret
.aas:
    mov     si, str_aas
    call    out_str
    ret

.range_40:
    mov     al, [opcode]
    and     al, 7
    push    ax
    mov     al, [opcode]
    cmp     al, 0x48
    jb      .inc
    mov     si, str_dec
    jmp     .incdec_go
.inc:
    mov     si, str_inc
.incdec_go:
    call    out_str
    call    out_space
    pop     ax
    call    out_reg_osz
    ret

.range_50:
    mov     al, [opcode]
    and     al, 7
    push    ax
    mov     al, [opcode]
    cmp     al, 0x58
    jb      .push_r
    mov     si, str_pop
    jmp     .pushpop_go
.push_r:
    mov     si, str_push
.pushpop_go:
    call    out_str
    call    out_space
    pop     ax
    call    out_reg_osz
    ret

.range_60:
    mov     al, [opcode]
    cmp     al, 0x60
    je      .pusha
    cmp     al, 0x61
    je      .popa
    cmp     al, 0x62
    je      .bound
    cmp     al, 0x63
    je      .arpl
    cmp     al, 0x68
    je      .push_immz
    cmp     al, 0x69
    je      .imul_immz
    cmp     al, 0x6A
    je      .push_imm8
    cmp     al, 0x6B
    je      .imul_imm8
    cmp     al, 0x6C
    je      .insb
    cmp     al, 0x6D
    je      .insw
    cmp     al, 0x6E
    je      .outsb
    cmp     al, 0x6F
    je      .outsw
    jmp     .unknown
.pusha:
    cmp     byte [op66], 0
    jne     .pushad
    mov     si, str_pusha
    jmp     .pusha_go
.pushad:
    mov     si, str_pushad
.pusha_go:
    call    out_str
    ret
.popa:
    cmp     byte [op66], 0
    jne     .popad
    mov     si, str_popa
    jmp     .popa_go
.popad:
    mov     si, str_popad
.popa_go:
    call    out_str
    ret
.bound:
    mov     si, str_bound
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.arpl:
    mov     si, str_arpl
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.push_immz:
    mov     si, str_push
    call    out_str
    call    out_space
    call    out_immz
    ret
.push_imm8:
    mov     si, str_push
    call    out_str
    call    out_space
    call    out_imm8
    ret
.imul_immz:
    mov     si, str_imul
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    call    out_comma_space
    call    out_immz
    ret
.imul_imm8:
    mov     si, str_imul
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    call    out_comma_space
    call    out_imm8
    ret
.insb:
    mov     si, str_insb
    call    out_str
    ret
.insw:
    cmp     byte [op66], 0
    jne     .insd
    mov     si, str_insw
    jmp     .ins_go
.insd:
    mov     si, str_insd
.ins_go:
    call    out_str
    ret
.outsb:
    mov     si, str_outsb
    call    out_str
    ret
.outsw:
    cmp     byte [op66], 0
    jne     .outsd
    mov     si, str_outsw
    jmp     .outs_go
.outsd:
    mov     si, str_outsd
.outs_go:
    call    out_str
    ret

.range_70:
    mov     al, [opcode]
    and     al, 0x0F
    push    ax
    mov     si, str_j
    call    out_str
    pop     ax
    call    out_cc
    call    out_space
    call    out_rel8_target
    ret

.range_80:
    mov     al, [opcode]
    cmp     al, 0x80
    je      .grp1_8
    cmp     al, 0x81
    je      .grp1_z
    cmp     al, 0x82
    je      .grp1_8
    cmp     al, 0x83
    je      .grp1_8
    cmp     al, 0x84
    je      .test_8
    cmp     al, 0x85
    je      .test_z
    cmp     al, 0x86
    je      .xchg_8
    cmp     al, 0x87
    je      .xchg_z
    cmp     al, 0x88
    je      .mov_rm_r8
    cmp     al, 0x89
    je      .mov_rm_rz
    cmp     al, 0x8A
    je      .mov_r8_rm
    cmp     al, 0x8B
    je      .mov_rz_rm
    cmp     al, 0x8C
    je      .mov_rm_sreg
    cmp     al, 0x8D
    je      .lea
    cmp     al, 0x8E
    je      .mov_sreg_rm
    jmp     .pop_rm
.grp1_8:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_alu_name
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_imm8
    ret
.grp1_z:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_alu_name
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_immz
    ret
.test_8:
    mov     si, str_test
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_regfield_byte
    ret
.test_z:
    mov     si, str_test
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.xchg_8:
    mov     si, str_xchg
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_regfield_byte
    ret
.xchg_z:
    mov     si, str_xchg
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.mov_rm_r8:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_regfield_byte
    ret
.mov_rm_rz:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.mov_r8_rm:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_regfield_byte
    call    out_comma_space
    call    out_rm8
    ret
.mov_rz_rm:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.mov_rm_sreg:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_seg
    ret
.lea:
    mov     si, str_lea
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_mem
    ret
.mov_sreg_rm:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_regfield_seg
    call    out_comma_space
    call    out_rm_osz
    ret
.pop_rm:
    mov     si, str_pop
    call    out_str
    call    out_space
    call    out_rm_osz
    ret

.range_90:
    mov     al, [opcode]
    cmp     al, 0x90
    je      .nop
    cmp     al, 0x97
    jbe     .xchg_ax
    cmp     al, 0x98
    je      .cbw
    cmp     al, 0x99
    je      .cwd
    cmp     al, 0x9A
    je      .call_far
    cmp     al, 0x9B
    je      .wait
    cmp     al, 0x9C
    je      .pushf
    cmp     al, 0x9D
    je      .popf
    cmp     al, 0x9E
    je      .sahf
    mov     si, str_lahf
    call    out_str
    ret
.nop:
    mov     si, str_nop
    call    out_str
    ret
.xchg_ax:
    mov     al, [opcode]
    and     al, 7
    push    ax
    mov     si, str_xchg
    call    out_str
    call    out_space
    call    out_reg_opsize_name
    call    out_comma_space
    pop     ax
    call    out_reg_osz
    ret
.call_far:
    mov     si, str_call
    call    out_str
    call    out_space
    call    out_imm_ptr
    ret
.wait:
    mov     si, str_wait
    call    out_str
    ret
.pushf:
    cmp     byte [op66], 0
    jne     .pushfd
    mov     si, str_pushf
    jmp     .pushf_go
.pushfd:
    mov     si, str_pushfd
.pushf_go:
    call    out_str
    ret
.popf:
    cmp     byte [op66], 0
    jne     .popfd
    mov     si, str_popf
    jmp     .popf_go
.popfd:
    mov     si, str_popfd
.popf_go:
    call    out_str
    ret
.sahf:
    mov     si, str_sahf
    call    out_str
    ret
.cbw:
    cmp     byte [op66], 0
    jne     .cwde
    mov     si, str_cbw
    jmp     .cbw_go
.cwde:
    mov     si, str_cwde
.cbw_go:
    call    out_str
    ret
.cwd:
    cmp     byte [op66], 0
    jne     .cdq
    mov     si, str_cwd
    jmp     .cwd_go
.cdq:
    mov     si, str_cdq
.cwd_go:
    call    out_str
    ret

.range_a0:
    mov     al, [opcode]
    cmp     al, 0xA0
    je      .mov_al_moffs
    cmp     al, 0xA1
    je      .mov_ax_moffs
    cmp     al, 0xA2
    je      .mov_moffs_al
    cmp     al, 0xA3
    je      .mov_moffs_ax
    cmp     al, 0xA4
    je      .movsb
    cmp     al, 0xA5
    je      .movsw
    cmp     al, 0xA6
    je      .cmpsb
    cmp     al, 0xA7
    je      .cmpsw
    cmp     al, 0xA8
    je      .test_al_imm
    cmp     al, 0xA9
    je      .test_ax_imm
    cmp     al, 0xAA
    je      .stosb
    cmp     al, 0xAB
    je      .stosw
    cmp     al, 0xAC
    je      .lodsb
    cmp     al, 0xAD
    je      .lodsw
    cmp     al, 0xAE
    je      .scasb
    mov     si, str_scasw
    cmp     byte [op66], 0
    je      .scas_go
    mov     si, str_scasd
.scas_go:
    call    out_str
    ret
.mov_al_moffs:
    mov     si, str_mov
    call    out_str
    call    out_space
    mov     si, str_al
    call    out_str
    call    out_comma_space
    call    out_moffs
    ret
.mov_ax_moffs:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_reg_opsize_name
    call    out_comma_space
    call    out_moffs
    ret
.mov_moffs_al:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_moffs
    call    out_comma_space
    mov     si, str_al
    call    out_str
    ret
.mov_moffs_ax:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_moffs
    call    out_comma_space
    call    out_reg_opsize_name
    ret
.movsb:
    mov     si, str_movsb
    call    out_str
    ret
.movsw:
    cmp     byte [op66], 0
    jne     .movsd
    mov     si, str_movsw
    jmp     .movs_go
.movsd:
    mov     si, str_movsd
.movs_go:
    call    out_str
    ret
.cmpsb:
    mov     si, str_cmpsb
    call    out_str
    ret
.cmpsw:
    cmp     byte [op66], 0
    jne     .cmpsd
    mov     si, str_cmpsw
    jmp     .cmps_go
.cmpsd:
    mov     si, str_cmpsd
.cmps_go:
    call    out_str
    ret
.test_al_imm:
    mov     si, str_test
    call    out_str
    call    out_space
    mov     si, str_al
    call    out_str
    call    out_comma_space
    call    out_imm8
    ret
.test_ax_imm:
    mov     si, str_test
    call    out_str
    call    out_space
    call    out_reg_opsize_name
    call    out_comma_space
    call    out_immz
    ret
.stosb:
    mov     si, str_stosb
    call    out_str
    ret
.stosw:
    cmp     byte [op66], 0
    jne     .stosd
    mov     si, str_stosw
    jmp     .stos_go
.stosd:
    mov     si, str_stosd
.stos_go:
    call    out_str
    ret
.lodsb:
    mov     si, str_lodsb
    call    out_str
    ret
.lodsw:
    cmp     byte [op66], 0
    jne     .lodsd
    mov     si, str_lodsw
    jmp     .lods_go
.lodsd:
    mov     si, str_lodsd
.lods_go:
    call    out_str
    ret
.scasb:
    mov     si, str_scasb
    call    out_str
    ret

.range_b0:
    mov     al, [opcode]
    cmp     al, 0xB8
    jb      .mov_r8_imm
    mov     al, [opcode]
    and     al, 7
    push    ax
    mov     si, str_mov
    call    out_str
    call    out_space
    pop     ax
    push    ax
    call    out_reg_osz
    call    out_comma_space
    call    out_immz
    pop     ax
    ret
.mov_r8_imm:
    mov     al, [opcode]
    and     al, 7
    push    ax
    mov     si, str_mov
    call    out_str
    call    out_space
    pop     ax
    push    ax
    call    out_reg8
    call    out_comma_space
    call    out_imm8
    pop     ax
    ret

.range_c0:
    mov     al, [opcode]
    cmp     al, 0xC0
    je      .grp2_8
    cmp     al, 0xC1
    je      .grp2_z
    cmp     al, 0xC2
    je      .ret_imm16
    cmp     al, 0xC3
    je      .ret
    cmp     al, 0xC4
    je      .les
    cmp     al, 0xC5
    je      .lds
    cmp     al, 0xC6
    je      .mov_rm8_imm
    cmp     al, 0xC7
    je      .mov_rmz_imm
    cmp     al, 0xC8
    je      .enter
    cmp     al, 0xC9
    je      .leave
    cmp     al, 0xCA
    je      .retf_imm
    cmp     al, 0xCB
    je      .retf
    cmp     al, 0xCC
    je      .int3
    cmp     al, 0xCD
    je      .int_imm
    cmp     al, 0xCE
    je      .into
    mov     si, str_iret
    cmp     byte [op66], 0
    je      .iret_go
    mov     si, str_iretd
.iret_go:
    call    out_str
    ret
.grp2_8:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_shift_name
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_imm8
    ret
.grp2_z:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_shift_name
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_imm8
    ret
.ret_imm16:
    mov     si, str_ret
    call    out_str
    call    out_space
    call    out_imm16
    ret
.ret:
    mov     si, str_ret
    call    out_str
    ret
.les:
    mov     si, str_les
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_mem
    ret
.lds:
    mov     si, str_lds
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_mem
    ret
.mov_rm8_imm:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_imm8
    ret
.mov_rmz_imm:
    mov     si, str_mov
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_immz
    ret
.enter:
    mov     si, str_enter
    call    out_str
    call    out_space
    call    out_imm16
    call    out_comma_space
    mov     si, [extra_off]
    mov     al, [srcbuf + si]
    call    out_hex_byte_prefixed
    ret
.leave:
    mov     si, str_leave
    call    out_str
    ret
.retf_imm:
    mov     si, str_retf
    call    out_str
    call    out_space
    call    out_imm16
    ret
.retf:
    mov     si, str_retf
    call    out_str
    ret
.int3:
    mov     si, str_int3
    call    out_str
    ret
.int_imm:
    mov     si, str_int
    call    out_str
    call    out_space
    call    out_imm8
    ret
.into:
    mov     si, str_into
    call    out_str
    ret

.range_d0:
    mov     al, [opcode]
    cmp     al, 0xD0
    je      .shift_1_8
    cmp     al, 0xD1
    je      .shift_1_z
    cmp     al, 0xD2
    je      .shift_cl_8
    cmp     al, 0xD3
    je      .shift_cl_z
    cmp     al, 0xD4
    je      .aam
    cmp     al, 0xD5
    je      .aad
    cmp     al, 0xD6
    je      .salc
    cmp     al, 0xD7
    je      .xlat
    mov     si, str_fpu
    call    out_str
    ret
.shift_1_8:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_shift_name
    call    out_space
    call    out_rm8
    call    out_comma_space
    mov     si, str_one
    call    out_str
    ret
.shift_1_z:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_shift_name
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    mov     si, str_one
    call    out_str
    ret
.shift_cl_8:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_shift_name
    call    out_space
    call    out_rm8
    call    out_comma_space
    mov     si, str_cl
    call    out_str
    ret
.shift_cl_z:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_shift_name
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    mov     si, str_cl
    call    out_str
    ret
.aam:
    mov     si, str_aam
    call    out_str
    call    out_space
    call    out_imm8
    ret
.aad:
    mov     si, str_aad
    call    out_str
    call    out_space
    call    out_imm8
    ret
.salc:
    mov     si, str_salc
    call    out_str
    ret
.xlat:
    mov     si, str_xlat
    call    out_str
    ret

.range_e0:
    mov     al, [opcode]
    cmp     al, 0xE0
    je      .loopne
    cmp     al, 0xE1
    je      .loope
    cmp     al, 0xE2
    je      .loop
    cmp     al, 0xE3
    je      .jcxz
    cmp     al, 0xE4
    je      .in_al_imm
    cmp     al, 0xE5
    je      .in_ax_imm
    cmp     al, 0xE6
    je      .out_imm_al
    cmp     al, 0xE7
    je      .out_imm_ax
    cmp     al, 0xE8
    je      .call_rel
    cmp     al, 0xE9
    je      .jmp_rel
    cmp     al, 0xEA
    je      .jmp_far
    cmp     al, 0xEB
    je      .jmp_rel8
    cmp     al, 0xEC
    je      .in_al_dx
    cmp     al, 0xED
    je      .in_ax_dx
    cmp     al, 0xEE
    je      .out_dx_al
    mov     si, str_out
    call    out_str
    call    out_space
    mov     si, str_dx
    call    out_str
    call    out_comma_space
    call    out_reg_opsize_name
    ret
.loopne:
    mov     si, str_loopne
    call    out_str
    call    out_space
    call    out_rel8_target
    ret
.loope:
    mov     si, str_loope
    call    out_str
    call    out_space
    call    out_rel8_target
    ret
.loop:
    mov     si, str_loop
    call    out_str
    call    out_space
    call    out_rel8_target
    ret
.jcxz:
    mov     si, str_jcxz
    cmp     byte [op67], 0
    je      .jcxz_go
    mov     si, str_jecxz
.jcxz_go:
    call    out_str
    call    out_space
    call    out_rel8_target
    ret
.in_al_imm:
    mov     si, str_in
    call    out_str
    call    out_space
    mov     si, str_al
    call    out_str
    call    out_comma_space
    call    out_imm8
    ret
.in_ax_imm:
    mov     si, str_in
    call    out_str
    call    out_space
    call    out_reg_opsize_name
    call    out_comma_space
    call    out_imm8
    ret
.out_imm_al:
    mov     si, str_out
    call    out_str
    call    out_space
    call    out_imm8
    call    out_comma_space
    mov     si, str_al
    call    out_str
    ret
.out_imm_ax:
    mov     si, str_out
    call    out_str
    call    out_space
    call    out_imm8
    call    out_comma_space
    call    out_reg_opsize_name
    ret
.call_rel:
    mov     si, str_call
    call    out_str
    call    out_space
    call    out_relz_target
    ret
.jmp_rel:
    mov     si, str_jmp
    call    out_str
    call    out_space
    call    out_relz_target
    ret
.jmp_far:
    mov     si, str_jmp
    call    out_str
    call    out_space
    call    out_imm_ptr
    ret
.jmp_rel8:
    mov     si, str_jmp
    call    out_str
    call    out_space
    call    out_rel8_target
    ret
.in_al_dx:
    mov     si, str_in
    call    out_str
    call    out_space
    mov     si, str_al
    call    out_str
    call    out_comma_space
    mov     si, str_dx
    call    out_str
    ret
.in_ax_dx:
    mov     si, str_in
    call    out_str
    call    out_space
    call    out_reg_opsize_name
    call    out_comma_space
    mov     si, str_dx
    call    out_str
    ret
.out_dx_al:
    mov     si, str_out
    call    out_str
    call    out_space
    mov     si, str_dx
    call    out_str
    call    out_comma_space
    mov     si, str_al
    call    out_str
    ret

.range_f0:
    mov     al, [opcode]
    cmp     al, 0xF1
    je      .int1
    cmp     al, 0xF4
    je      .hlt
    cmp     al, 0xF5
    je      .cmc
    cmp     al, 0xF6
    je      .grp3_8
    cmp     al, 0xF7
    je      .grp3_z
    cmp     al, 0xF8
    je      .clc
    cmp     al, 0xF9
    je      .stc
    cmp     al, 0xFA
    je      .cli
    cmp     al, 0xFB
    je      .sti
    cmp     al, 0xFC
    je      .cld
    cmp     al, 0xFD
    je      .std
    cmp     al, 0xFE
    je      .grp4
    cmp     al, 0xFF
    je      .grp5
    jmp     .unknown
.int1:
    mov     si, str_int1
    call    out_str
    ret
.hlt:
    mov     si, str_hlt
    call    out_str
    ret
.cmc:
    mov     si, str_cmc
    call    out_str
    ret
.clc:
    mov     si, str_clc
    call    out_str
    ret
.stc:
    mov     si, str_stc
    call    out_str
    ret
.cli:
    mov     si, str_cli
    call    out_str
    ret
.sti:
    mov     si, str_sti
    call    out_str
    ret
.cld:
    mov     si, str_cld
    call    out_str
    ret
.std:
    mov     si, str_std
    call    out_str
    ret
.grp3_8:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 0
    je      .test_grp3_8
    cmp     al, 1
    je      .test_grp3_8
    call    out_grp3_name
    call    out_space
    call    out_rm8
    ret
.test_grp3_8:
    mov     si, str_test
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_imm8
    ret
.grp3_z:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 0
    je      .test_grp3_z
    cmp     al, 1
    je      .test_grp3_z
    call    out_grp3_name
    call    out_space
    call    out_rm_osz
    ret
.test_grp3_z:
    mov     si, str_test
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_immz
    ret
.grp4:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 0
    je      .inc8
    mov     si, str_dec
    jmp     .grp4_go
.inc8:
    mov     si, str_inc
.grp4_go:
    call    out_str
    call    out_space
    call    out_rm8
    ret
.grp5:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 0
    je      .incz
    cmp     al, 1
    je      .decz
    cmp     al, 2
    je      .callz
    cmp     al, 3
    je      .callf
    cmp     al, 4
    je      .jmpz
    cmp     al, 5
    je      .jmpf
    cmp     al, 6
    je      .pushz
    jmp     .unknown
.incz:
    mov     si, str_inc
    jmp     .grp5_op
.decz:
    mov     si, str_dec
    jmp     .grp5_op
.callz:
    mov     si, str_call
    jmp     .grp5_op
.callf:
    mov     si, str_call
    jmp     .grp5_op
.jmpz:
    mov     si, str_jmp
    jmp     .grp5_op
.jmpf:
    mov     si, str_jmp
    jmp     .grp5_op
.pushz:
    mov     si, str_push
.grp5_op:
    call    out_str
    call    out_space
    call    out_rm_osz
    ret
.unknown:
    mov     si, str_db
    call    out_str
    mov     si, str_space
    call    out_str
    mov     al, [srcbuf]
    call    out_hex_byte_prefixed
    ret

out_grp3_name:
    pusha
    cmp     al, 2
    jne     .n3
    mov     si, str_not
    jmp     .go
.n3:
    cmp     al, 3
    jne     .n4
    mov     si, str_neg
    jmp     .go
.n4:
    cmp     al, 4
    jne     .n5
    mov     si, str_mul
    jmp     .go
.n5:
    cmp     al, 5
    jne     .n6
    mov     si, str_imul
    jmp     .go
.n6:
    cmp     al, 6
    jne     .n7
    mov     si, str_div
    jmp     .go
.n7:
    mov     si, str_idiv
.go:
    call    out_str
    popa
    ret

format_two_byte:
    mov     al, [opcode2]
    cmp     al, 0x00
    je      .grp6
    cmp     al, 0x01
    je      .grp7
    cmp     al, 0x02
    je      .lar
    cmp     al, 0x03
    je      .lsl
    cmp     al, 0x06
    je      .clts
    cmp     al, 0x08
    je      .invd
    cmp     al, 0x09
    je      .wbinvd
    cmp     al, 0x0B
    je      .ud2
    cmp     al, 0x20
    je      .mov_from_cr
    cmp     al, 0x21
    je      .mov_from_dr
    cmp     al, 0x22
    je      .mov_to_cr
    cmp     al, 0x23
    je      .mov_to_dr
    cmp     al, 0x30
    je      .wrmsr
    cmp     al, 0x31
    je      .rdtsc
    cmp     al, 0x32
    je      .rdmsr
    cmp     al, 0x33
    je      .rdpmc
    cmp     al, 0x34
    je      .sysenter
    cmp     al, 0x35
    je      .sysexit
    cmp     al, 0x38
    je      .op38
    cmp     al, 0x3A
    je      .op3a
    cmp     al, 0x40
    jb      .check_etc
    cmp     al, 0x4F
    jbe     .cmov
    cmp     al, 0x80
    jb      .check_etc
    cmp     al, 0x8F
    jbe     .jcc_near
    cmp     al, 0x90
    jb      .check_etc
    cmp     al, 0x9F
    jbe     .setcc
    cmp     al, 0xA0
    je      .push_fs
    cmp     al, 0xA1
    je      .pop_fs
    cmp     al, 0xA2
    je      .cpuid
    cmp     al, 0xA3
    je      .bt
    cmp     al, 0xA4
    je      .shld_imm
    cmp     al, 0xA5
    je      .shld_cl
    cmp     al, 0xA8
    je      .push_gs
    cmp     al, 0xA9
    je      .pop_gs
    cmp     al, 0xAA
    je      .rsm
    cmp     al, 0xAB
    je      .bts
    cmp     al, 0xAC
    je      .shrd_imm
    cmp     al, 0xAD
    je      .shrd_cl
    cmp     al, 0xAF
    je      .imul2
    cmp     al, 0xB0
    je      .cmpxchg8
    cmp     al, 0xB1
    je      .cmpxchgz
    cmp     al, 0xB2
    je      .lss
    cmp     al, 0xB3
    je      .btr
    cmp     al, 0xB4
    je      .lfs
    cmp     al, 0xB5
    je      .lgs
    cmp     al, 0xB6
    je      .movzx8
    cmp     al, 0xB7
    je      .movzxz
    cmp     al, 0xBA
    je      .grp8
    cmp     al, 0xBB
    je      .btc
    cmp     al, 0xBC
    je      .bsf
    cmp     al, 0xBD
    je      .bsr
    cmp     al, 0xBE
    je      .movsx8
    cmp     al, 0xBF
    je      .movsxz
    cmp     al, 0xC0
    je      .xadd8
    cmp     al, 0xC1
    je      .xaddz
    cmp     al, 0xC8
    jb      .check_etc
    cmp     al, 0xCF
    jbe     .bswap
.check_etc:
    cmp     al, 0x77
    je      .emms
    cmp     al, 0x1F
    jbe     .generic_modrm
    cmp     al, 0x17
    jae     .generic_modrm
    jmp     .fallback
.generic_modrm:
    mov     si, str_op
    call    out_str
    call    out_space
    mov     si, str_0f
    call    out_str
    mov     al, [opcode2]
    call    out_hex_byte
    ret
.fallback:
    mov     si, str_op
    call    out_str
    call    out_space
    mov     si, str_0f
    call    out_str
    mov     al, [opcode2]
    call    out_hex_byte
    ret
.emms:
    mov     si, str_emms
    call    out_str
    ret
.grp6:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 0
    je      .sldt
    cmp     al, 1
    je      .str_m
    cmp     al, 2
    je      .lldt
    cmp     al, 3
    je      .ltr
    cmp     al, 4
    je      .verr
    cmp     al, 5
    je      .verw
    jmp     .fallback
.sldt:
    mov     si, str_sldt
    jmp     .grp6_go
.str_m:
    mov     si, str_str_m
    jmp     .grp6_go
.lldt:
    mov     si, str_lldt
    jmp     .grp6_go
.ltr:
    mov     si, str_ltr
    jmp     .grp6_go
.verr:
    mov     si, str_verr
    jmp     .grp6_go
.verw:
    mov     si, str_verw
.grp6_go:
    call    out_str
    call    out_space
    call    out_rm_osz
    ret
.grp7:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 0
    je      .sgdt
    cmp     al, 1
    je      .sidt
    cmp     al, 2
    je      .lgdt
    cmp     al, 3
    je      .lidt
    cmp     al, 4
    je      .smsw
    cmp     al, 5
    je      .lmsw
    cmp     al, 6
    je      .invlpg
    jmp     .fallback
.sgdt:
    mov     si, str_sgdt
    jmp     .grp7_go
.sidt:
    mov     si, str_sidt
    jmp     .grp7_go
.lgdt:
    mov     si, str_lgdt
    jmp     .grp7_go
.lidt:
    mov     si, str_lidt
    jmp     .grp7_go
.smsw:
    mov     si, str_smsw
    jmp     .grp7_go
.lmsw:
    mov     si, str_lmsw
    jmp     .grp7_go
.invlpg:
    mov     si, str_invlpg
.grp7_go:
    call    out_str
    call    out_space
    call    out_rm_osz
    ret
.lar:
    mov     si, str_lar
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.lsl:
    mov     si, str_lsl
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.clts:
    mov     si, str_clts
    call    out_str
    ret
.invd:
    mov     si, str_invd
    call    out_str
    ret
.wbinvd:
    mov     si, str_wbinvd
    call    out_str
    ret
.ud2:
    mov     si, str_ud2
    call    out_str
    ret
.mov_from_cr:
    mov     si, str_mov
    call    out_str
    call    out_space
    mov     al, [modrm]
    and     al, 7
    call    out_reg32
    call    out_comma_space
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_cr
    ret
.mov_from_dr:
    mov     si, str_mov
    call    out_str
    call    out_space
    mov     al, [modrm]
    and     al, 7
    call    out_reg32
    call    out_comma_space
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_dr
    ret
.mov_to_cr:
    mov     si, str_mov
    call    out_str
    call    out_space
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_cr
    call    out_comma_space
    mov     al, [modrm]
    and     al, 7
    call    out_reg32
    ret
.mov_to_dr:
    mov     si, str_mov
    call    out_str
    call    out_space
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    call    out_dr
    call    out_comma_space
    mov     al, [modrm]
    and     al, 7
    call    out_reg32
    ret
.wrmsr:
    mov     si, str_wrmsr
    call    out_str
    ret
.rdtsc:
    mov     si, str_rdtsc
    call    out_str
    ret
.rdmsr:
    mov     si, str_rdmsr
    call    out_str
    ret
.rdpmc:
    mov     si, str_rdpmc
    call    out_str
    ret
.sysenter:
    mov     si, str_sysenter
    call    out_str
    ret
.sysexit:
    mov     si, str_sysexit
    call    out_str
    ret
.op38:
    mov     si, str_op
    call    out_str
    call    out_space
    mov     si, str_0f38
    call    out_str
    ret
.op3a:
    mov     si, str_op
    call    out_str
    call    out_space
    mov     si, str_0f3a
    call    out_str
    ret
.cmov:
    mov     al, [opcode2]
    and     al, 0x0F
    push    ax
    mov     si, str_cmov
    call    out_str
    pop     ax
    call    out_cc
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.jcc_near:
    mov     al, [opcode2]
    and     al, 0x0F
    push    ax
    mov     si, str_j
    call    out_str
    pop     ax
    call    out_cc
    call    out_space
    call    out_relz_target
    ret
.setcc:
    mov     al, [opcode2]
    and     al, 0x0F
    push    ax
    mov     si, str_set
    call    out_str
    pop     ax
    call    out_cc
    call    out_space
    call    out_rm8
    ret
.push_fs:
    mov     si, str_push
    call    out_str
    call    out_space
    mov     al, 4
    call    out_seg
    ret
.pop_fs:
    mov     si, str_pop
    call    out_str
    call    out_space
    mov     al, 4
    call    out_seg
    ret
.push_gs:
    mov     si, str_push
    call    out_str
    call    out_space
    mov     al, 5
    call    out_seg
    ret
.pop_gs:
    mov     si, str_pop
    call    out_str
    call    out_space
    mov     al, 5
    call    out_seg
    ret
.cpuid:
    mov     si, str_cpuid
    call    out_str
    ret
.rsm:
    mov     si, str_rsm
    call    out_str
    ret
.bt:
    mov     si, str_bt
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.bts:
    mov     si, str_bts
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.btr:
    mov     si, str_btr
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.btc:
    mov     si, str_btc
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.shld_imm:
    mov     si, str_shld
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_imm8
    ret
.shld_cl:
    mov     si, str_shld
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    call    out_comma_space
    mov     si, str_cl
    call    out_str
    ret
.shrd_imm:
    mov     si, str_shrd
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_imm8
    ret
.shrd_cl:
    mov     si, str_shrd
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    call    out_comma_space
    mov     si, str_cl
    call    out_str
    ret
.imul2:
    mov     si, str_imul
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.cmpxchg8:
    mov     si, str_cmpxchg
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_regfield_byte
    ret
.cmpxchgz:
    mov     si, str_cmpxchg
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.lss:
    mov     si, str_lss
    jmp     .load_far
.lfs:
    mov     si, str_lfs
    jmp     .load_far
.lgs:
    mov     si, str_lgs
.load_far:
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_mem
    ret
.movzx8:
    mov     si, str_movzx
    jmp     .movzx_go
.movzxz:
    mov     si, str_movzx
    jmp     .movzx_zgo
.movzx_go:
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm8
    ret
.movzx_zgo:
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm16
    ret
.movsx8:
    mov     si, str_movsx
    jmp     .movsx_go
.movsxz:
    mov     si, str_movsx
    jmp     .movsx_zgo
.movsx_go:
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm8
    ret
.movsx_zgo:
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm16
    ret
.grp8:
    mov     al, [modrm]
    shr     al, 3
    and     al, 7
    cmp     al, 4
    je      .g8_bt
    cmp     al, 5
    je      .g8_bts
    cmp     al, 6
    je      .g8_btr
    cmp     al, 7
    je      .g8_btc
    jmp     .fallback
.g8_bt:
    mov     si, str_bt
    jmp     .g8_go
.g8_bts:
    mov     si, str_bts
    jmp     .g8_go
.g8_btr:
    mov     si, str_btr
    jmp     .g8_go
.g8_btc:
    mov     si, str_btc
.g8_go:
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_imm8
    ret
.bsf:
    mov     si, str_bsf
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.bsr:
    mov     si, str_bsr
    call    out_str
    call    out_space
    call    out_regfield_osz
    call    out_comma_space
    call    out_rm_osz
    ret
.xadd8:
    mov     si, str_xadd
    call    out_str
    call    out_space
    call    out_rm8
    call    out_comma_space
    call    out_regfield_byte
    ret
.xaddz:
    mov     si, str_xadd
    call    out_str
    call    out_space
    call    out_rm_osz
    call    out_comma_space
    call    out_regfield_osz
    ret
.bswap:
    mov     si, str_bswap
    call    out_str
    call    out_space
    mov     al, [opcode2]
    and     al, 7
    call    out_reg32
    ret

disasm_scan:
    push    bx
    push    cx
    push    dx
    push    si
    push    di
    push    ds
    push    es
    mov     bx, ax
    mov     si, cx
    mov     ax, cs
    mov     ds, ax
    mov     [scan_addr], bx
    mov     [scan_rem], si
    mov     byte [scan_flags], 0
.scan_loop:
    cmp     word [scan_rem], 0
    je      .scan_done
    mov     ax, [scan_addr]
    mov     si, ax
    push    ds
    push    es
    xor     dx, dx
    mov     ds, dx
    mov     dx, cs
    mov     es, dx
    mov     di, srcbuf
    mov     cx, 15
    cld
    rep     movsb
    pop     es
    pop     ds
    call    decode_insn
    mov     al, [opcode]
    cmp     al, 0xF4
    je      .mark_hard
    cmp     al, 0xFA
    je      .mark_hard
    cmp     al, 0xFB
    je      .mark_hard
    cmp     al, 0xE4
    je      .mark_io
    cmp     al, 0xE5
    je      .mark_io
    cmp     al, 0xE6
    je      .mark_io
    cmp     al, 0xE7
    je      .mark_io
    cmp     al, 0xEC
    je      .mark_io
    cmp     al, 0xED
    je      .mark_io
    cmp     al, 0xEE
    je      .mark_io
    cmp     al, 0xEF
    je      .mark_io
    cmp     al, 0x6C
    je      .mark_io
    cmp     al, 0x6D
    je      .mark_io
    cmp     al, 0x6E
    je      .mark_io
    cmp     al, 0x6F
    je      .mark_io
    cmp     al, 0x0F
    jne     .advance
    mov     al, [opcode2]
    cmp     al, 0x01
    je      .mark_hard
    cmp     al, 0x05
    je      .mark_hard
    cmp     al, 0x06
    je      .mark_hard
    cmp     al, 0x07
    je      .mark_hard
    cmp     al, 0x08
    je      .mark_hard
    cmp     al, 0x09
    je      .mark_hard
    cmp     al, 0x0B
    je      .mark_hard
    cmp     al, 0x20
    je      .mark_hard
    cmp     al, 0x22
    je      .mark_hard
    cmp     al, 0x30
    je      .mark_hard
    cmp     al, 0x32
    je      .mark_hard
    cmp     al, 0x33
    je      .mark_hard
    cmp     al, 0x34
    je      .mark_hard
    cmp     al, 0x35
    je      .mark_hard
    jmp     .advance
.mark_hard:
    or      byte [scan_flags], 1
    jmp     .advance
.mark_io:
    or      byte [scan_flags], 2
.advance:
    mov     bx, [scan_rem]
    mov     al, [insn_len]
    xor     ah, ah
    cmp     bx, ax
    jbe     .scan_finish
    sub     bx, ax
    mov     [scan_rem], bx
    add     [scan_addr], ax
    jmp     .scan_loop
.scan_finish:
    mov     word [scan_rem], 0
.scan_done:
    mov     al, [scan_flags]
    xor     ah, ah
    pop     es
    pop     ds
    pop     di
    pop     si
    pop     dx
    pop     cx
    pop     bx
    retf

op1_attr:
    db 0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00
    db 0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00
    db 0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00
    db 0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00,0x01,0x01,0x01,0x01,0x02,0x04,0x00,0x00
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    db 0x00,0x00,0x01,0x01,0x00,0x00,0x00,0x00,0x04,0x05,0x02,0x03,0x00,0x00,0x00,0x00
    db 0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02
    db 0x03,0x05,0x03,0x03,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x10,0x00,0x00,0x00,0x00,0x00
    db 0x40,0x40,0x40,0x40,0x00,0x00,0x00,0x00,0x02,0x04,0x00,0x00,0x00,0x00,0x00,0x00
    db 0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04
    db 0x03,0x03,0x08,0x00,0x01,0x01,0x03,0x05,0x28,0x00,0x08,0x00,0x00,0x02,0x00,0x00
    db 0x01,0x01,0x01,0x01,0x02,0x02,0x00,0x00,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x02,0x04,0x04,0x10,0x02,0x00,0x00,0x00,0x00
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x01

op2_attr:
    db 0x01,0x01,0x01,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x00,0x03
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x03,0x03,0x03,0x03,0x01,0x01,0x01,0x00,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04,0x04
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x00,0x00,0x00,0x01,0x03,0x01,0x00,0x00,0x00,0x00,0x00,0x01,0x03,0x01,0x01,0x01
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x03,0x01,0x01,0x01,0x01,0x01
    db 0x01,0x01,0x03,0x01,0x03,0x03,0x03,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01
    db 0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01,0x01

reg8_names db "al",0,"cl",0,"dl",0,"bl",0,"ah",0,"ch",0,"dh",0,"bh",0
reg16_names db "ax",0,"cx",0,"dx",0,"bx",0,"sp",0,"bp",0,"si",0,"di",0
reg32_names db "eax",0,"ecx",0,"edx",0,"ebx",0,"esp",0,"ebp",0,"esi",0,"edi",0
seg_names db "es",0,"cs",0,"ss",0,"ds",0,"fs",0,"gs",0,"??",0,"??",0
cr_names db "cr0",0,"cr1",0,"cr2",0,"cr3",0,"cr4",0,"cr5",0,"cr6",0,"cr7",0
dr_names db "dr0",0,"dr1",0,"dr2",0,"dr3",0,"dr4",0,"dr5",0,"dr6",0,"dr7",0

addr16_0 db "bx+si",0
addr16_1 db "bx+di",0
addr16_2 db "bp+si",0
addr16_3 db "bp+di",0
addr16_4 db "si",0
addr16_5 db "di",0
addr16_6 db "bp",0
addr16_7 db "bx",0
addr16_table dw addr16_0, addr16_1, addr16_2, addr16_3, addr16_4, addr16_5, addr16_6, addr16_7

cc_0 db "o",0
cc_1 db "no",0
cc_2 db "b",0
cc_3 db "nb",0
cc_4 db "z",0
cc_5 db "nz",0
cc_6 db "be",0
cc_7 db "a",0
cc_8 db "s",0
cc_9 db "ns",0
cc_10 db "p",0
cc_11 db "np",0
cc_12 db "l",0
cc_13 db "ge",0
cc_14 db "le",0
cc_15 db "g",0
cc_table dw cc_0, cc_1, cc_2, cc_3, cc_4, cc_5, cc_6, cc_7, cc_8, cc_9, cc_10, cc_11, cc_12, cc_13, cc_14, cc_15

alu_0 db "add",0
alu_1 db "or",0
alu_2 db "adc",0
alu_3 db "sbb",0
alu_4 db "and",0
alu_5 db "sub",0
alu_6 db "xor",0
alu_7 db "cmp",0
alu_table dw alu_0, alu_1, alu_2, alu_3, alu_4, alu_5, alu_6, alu_7

sh_0 db "rol",0
sh_1 db "ror",0
sh_2 db "rcl",0
sh_3 db "rcr",0
sh_4 db "shl",0
sh_5 db "shr",0
sh_6 db "shl",0
sh_7 db "sar",0
shift_table dw sh_0, sh_1, sh_2, sh_3, sh_4, sh_5, sh_6, sh_7

str_0x db "0x",0
str_comma db ", ",0
str_space db " ",0
str_colon db ":",0
str_lbracket db "[",0
str_rbracket db "]",0
str_plus db "+",0
str_x2 db "*2",0
str_x4 db "*4",0
str_x8 db "*8",0
str_lock db "lock ",0
str_rep db "rep ",0
str_repne db "repne ",0
str_db db "db",0
str_al db "al",0
str_ax db "ax",0
str_eax db "eax",0
str_cl db "cl",0
str_dx db "dx",0
str_one db "1",0
str_j db "j",0
str_set db "set",0
str_cmov db "cmov",0
str_push db "push",0
str_pop db "pop",0
str_inc db "inc",0
str_dec db "dec",0
str_daa db "daa",0
str_das db "das",0
str_aaa db "aaa",0
str_aas db "aas",0
str_pusha db "pusha",0
str_pushad db "pushad",0
str_popa db "popa",0
str_popad db "popad",0
str_bound db "bound",0
str_arpl db "arpl",0
str_imul db "imul",0
str_insb db "insb",0
str_insw db "insw",0
str_insd db "insd",0
str_outsb db "outsb",0
str_outsw db "outsw",0
str_outsd db "outsd",0
str_test db "test",0
str_xchg db "xchg",0
str_mov db "mov",0
str_lea db "lea",0
str_nop db "nop",0
str_call db "call",0
str_wait db "wait",0
str_pushf db "pushf",0
str_pushfd db "pushfd",0
str_popf db "popf",0
str_popfd db "popfd",0
str_sahf db "sahf",0
str_lahf db "lahf",0
str_cbw db "cbw",0
str_cwde db "cwde",0
str_cwd db "cwd",0
str_cdq db "cdq",0
str_movsb db "movsb",0
str_movsw db "movsw",0
str_movsd db "movsd",0
str_cmpsb db "cmpsb",0
str_cmpsw db "cmpsw",0
str_cmpsd db "cmpsd",0
str_stosb db "stosb",0
str_stosw db "stosw",0
str_stosd db "stosd",0
str_lodsb db "lodsb",0
str_lodsw db "lodsw",0
str_lodsd db "lodsd",0
str_scasb db "scasb",0
str_scasw db "scasw",0
str_scasd db "scasd",0
str_ret db "ret",0
str_retf db "retf",0
str_les db "les",0
str_lds db "lds",0
str_enter db "enter",0
str_leave db "leave",0
str_int3 db "int3",0
str_int db "int",0
str_into db "into",0
str_iret db "iret",0
str_iretd db "iretd",0
str_aam db "aam",0
str_aad db "aad",0
str_salc db "salc",0
str_xlat db "xlat",0
str_fpu db "fpu",0
str_loopne db "loopne",0
str_loope db "loope",0
str_loop db "loop",0
str_jcxz db "jcxz",0
str_jecxz db "jecxz",0
str_in db "in",0
str_out db "out",0
str_jmp db "jmp",0
str_int1 db "int1",0
str_hlt db "hlt",0
str_cmc db "cmc",0
str_clc db "clc",0
str_stc db "stc",0
str_cli db "cli",0
str_sti db "sti",0
str_cld db "cld",0
str_std db "std",0
str_not db "not",0
str_neg db "neg",0
str_mul db "mul",0
str_div db "div",0
str_idiv db "idiv",0
str_op db "op",0
str_0f db "0f",0
str_0f38 db "0f38",0
str_0f3a db "0f3a",0
str_emms db "emms",0
str_sldt db "sldt",0
str_str_m db "str",0
str_lldt db "lldt",0
str_ltr db "ltr",0
str_verr db "verr",0
str_verw db "verw",0
str_sgdt db "sgdt",0
str_sidt db "sidt",0
str_lgdt db "lgdt",0
str_lidt db "lidt",0
str_smsw db "smsw",0
str_lmsw db "lmsw",0
str_invlpg db "invlpg",0
str_lar db "lar",0
str_lsl db "lsl",0
str_clts db "clts",0
str_invd db "invd",0
str_wbinvd db "wbinvd",0
str_ud2 db "ud2",0
str_wrmsr db "wrmsr",0
str_rdtsc db "rdtsc",0
str_rdmsr db "rdmsr",0
str_rdpmc db "rdpmc",0
str_sysenter db "sysenter",0
str_sysexit db "sysexit",0
str_cpuid db "cpuid",0
str_rsm db "rsm",0
str_bt db "bt",0
str_bts db "bts",0
str_btr db "btr",0
str_btc db "btc",0
str_shld db "shld",0
str_shrd db "shrd",0
str_cmpxchg db "cmpxchg",0
str_lss db "lss",0
str_lfs db "lfs",0
str_lgs db "lgs",0
str_movzx db "movzx",0
str_movsx db "movsx",0
str_bsf db "bsf",0
str_bsr db "bsr",0
str_xadd db "xadd",0
str_bswap db "bswap",0

times DISASM_MAX_BYTES - ($ - $$) db 0
