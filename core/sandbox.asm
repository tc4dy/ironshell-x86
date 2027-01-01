%include "config/memory.asm"
%include "config/errors.asm"
%include "config/policies.asm"

BITS 16
ORG SANDBOX_ORG

sandbox_api:
sandbox_api_entry:      jmp strict near sandbox_entry
sandbox_api_post_exec:  jmp strict near sandbox_post_exec
sandbox_api_set_policy: jmp strict near sandbox_set_policy
sandbox_api_get_policy: jmp strict near sandbox_get_policy
sandbox_api_get_score:  jmp strict near sandbox_get_score
sandbox_api_reset:      jmp strict near sandbox_reset
sandbox_api_get_violations: jmp strict near sandbox_get_violations
sandbox_api_get_exec_count: jmp strict near sandbox_get_exec_count
sandbox_api_get_log_count:  jmp strict near sandbox_get_log_count
sandbox_api_get_log_entry:  jmp strict near sandbox_get_log_entry

sandbox_entry:
    push    bp
    mov     bp, sp
    pusha
    push    ds
    push    es

    mov     bx, ds
    mov     cx, es
    mov     dx, ss

    xor     ax, ax
    mov     ds, ax
    mov     es, ax

    mov     [snap_ds], bx
    mov     [snap_es], cx
    mov     [snap_ss], dx

    mov     al, [bp+8]
    mov     [payload_flags], al

    mov     ax, [bp+6]
    mov     [payload_index], ax

    call    sb_pre_exec
    jc      .blocked

    inc     word [exec_count]
    call    sb_call_ivt_snapshot
    clc
    jmp     .exit

.blocked:
    stc

.exit:
    pop     es
    pop     ds
    popa
    pop     bp
    retf    4

sandbox_post_exec:
    push    bp
    mov     bp, sp
    pusha
    push    ds
    push    es

    mov     bl, al
    mov     bh, 0
    mov     cx, ds
    mov     dx, es
    mov     di, ss

    xor     ax, ax
    mov     ds, ax
    mov     es, ax

    call    sb_check_regs
    call    sb_call_ivt_diff
    call    sb_update_score

    pop     es
    pop     ds
    popa
    pop     bp
    retf

sandbox_set_policy:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    cmp     al, POLICY_LOCKDOWN
    ja      .reject
    mov     [active_policy], al
    clc
    jmp     .done
.reject:
    stc
.done:
    pop     ds
    retf

sandbox_get_policy:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    mov     al, [active_policy]
    pop     ds
    retf

sandbox_get_score:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    mov     al, [policy_score]
    pop     ds
    retf

sandbox_get_violations:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    mov     ax, [violation_count]
    pop     ds
    retf

sandbox_get_exec_count:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    mov     ax, [exec_count]
    pop     ds
    retf

sandbox_get_log_count:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    mov     ax, [sb_log_count]
    pop     ds
    retf

sandbox_get_log_entry:
    pusha
    push    ds
    mov     bx, ax
    xor     ax, ax
    mov     ds, ax
    cmp     bx, [sb_log_count]
    jae     .fail
    mov     ax, bx
    mov     bx, LOG_ENTRY_SIZE
    mul     bx
    mov     si, sb_log_buf
    add     si, ax
    inc     si
    mov     cx, LOG_ENTRY_SIZE - 1
.copy:
    mov     al, [si]
    mov     [es:di], al
    inc     si
    inc     di
    loop    .copy
    clc
    jmp     .done
.fail:
    stc
.done:
    pop     ds
    popa
    retf

sandbox_reset:
    pusha
    push    ds
    xor     ax, ax
    mov     ds, ax
    mov     byte [active_policy], POLICY_BLOCK_DANGER
    mov     byte [policy_score], 100
    mov     word [violation_count], 0
    mov     word [scored_violations], 0
    mov     word [exec_count], 0
    mov     byte [payload_flags], 0
    mov     word [payload_index], 0
    mov     word [sb_log_ptr], 0
    mov     word [sb_log_count], 0
    call    sb_call_ivt_clear
    pop     ds
    popa
    retf

sb_call_ivt_snapshot:
    push    ds
    push    es
    xor     ax, ax
    mov     ds, ax
    mov     es, ax
    call    far [ivt_snapshot_ptr]
    pop     es
    pop     ds
    ret

sb_call_ivt_diff:
    push    ds
    push    es
    xor     ax, ax
    mov     ds, ax
    mov     es, ax
    call    far [ivt_diff_ptr]
    jnc     .no_diff
    
    push    ax
    push    bx
    push    cx
    push    dx
    push    si
    push    di
    
    mov     si, msg_ivt_restored
    call    sb_log_violation
    inc     word [violation_count]
    
    pop     di
    pop     si
    pop     dx
    pop     cx
    pop     bx
    pop     ax

.no_diff:
    pop     es
    pop     ds
    ret

sb_call_ivt_clear:
    push    ds
    push    es
    xor     ax, ax
    mov     ds, ax
    mov     es, ax
    call    far [ivt_clear_ptr]
    pop     es
    pop     ds
    ret

sb_pre_exec:
    pusha

    cmp     byte [active_policy], POLICY_LOCKDOWN
    je      .lockdown

    cmp     byte [active_policy], POLICY_AUDIT_ONLY
    je      .audit

    mov     al, [payload_flags]
    test    al, EXEC_FLAG_DANGEROUS
    jz      .bounds

    cmp     byte [active_policy], POLICY_ALLOW_ALL
    je      .bounds

    cmp     byte [active_policy], POLICY_BLOCK_DANGER
    je      .dangerous

    jmp     .bounds

.bounds:
    call    sb_check_bounds
    jc      .oob

    call    sb_scan_opcodes
    jc      .badop

    cmp     byte [scan_io_flag], 0
    je      .pass
    mov     si, msg_io_opcode
    call    sb_log_violation
    cmp     byte [active_policy], POLICY_ALLOW_ALL
    je      .pass
    inc     word [violation_count]

.pass:
    popa
    clc
    ret

.lockdown:
    mov     si, msg_lockdown
    call    sb_log_violation
    jmp     .fail

.dangerous:
    mov     si, msg_blocked_danger
    call    sb_log_violation
    jmp     .fail

.oob:
    mov     si, msg_oob
    call    sb_log_violation
    jmp     .fail

.badop:
    mov     si, msg_bad_opcode
    call    sb_log_violation
    jmp     .fail

.audit:
    test    byte [payload_flags], EXEC_FLAG_DANGEROUS
    jz      .audit_bounds
    mov     si, msg_audit_danger
    call    sb_log_violation
    inc     word [violation_count]
.audit_bounds:
    call    sb_check_bounds
    jc      .audit_oob
    jmp     .audit_scan
.audit_oob:
    mov     si, msg_oob
    call    sb_log_violation
    inc     word [violation_count]
.audit_scan:
    call    sb_scan_opcodes
    jc      .audit_badop
    cmp     byte [scan_io_flag], 0
    je      .audit_pass
    mov     si, msg_io_opcode
    call    sb_log_violation
    inc     word [violation_count]
    jmp     .audit_pass
.audit_badop:
    mov     si, msg_bad_opcode
    call    sb_log_violation
    inc     word [violation_count]
.audit_pass:
    popa
    clc
    ret

.fail:
    inc     word [violation_count]
    call    sb_update_score
    popa
    stc
    ret

sb_check_bounds:
    mov     ax, [payload_exec_addr]
    cmp     ax, SHELLCODE_BASE
    jb      .fail
    cmp     ax, SHELLCODE_LIMIT
    ja      .fail
    clc
    ret
.fail:
    stc
    ret

sb_scan_opcodes:
    push    es
    push    si
    push    cx
    push    bx

    xor     ax, ax
    mov     es, ax
    mov     byte [scan_io_flag], 0
    mov     si, SHELLCODE_BASE
    mov     cx, SCAN_DEPTH_MAX

.loop:
    test    cx, cx
    jz      .clean

    mov     al, [es:si]
    inc     si
    dec     cx

    cmp     al, 0xEE
    je      .io
    cmp     al, 0xEF
    je      .io
    cmp     al, 0xEC
    je      .io
    cmp     al, 0xED
    je      .io
    cmp     al, 0xF4
    je      .hlt_insn
    cmp     al, 0xFA
    je      .hlt_insn
    cmp     al, 0xFB
    je      .hlt_insn
    cmp     al, 0x0F
    je      .prefix_0f
    cmp     al, 0xCD
    je      .prefix_int
    jmp     .loop

.prefix_0f:
    test    cx, cx
    jz      .clean
    mov     al, [es:si]
    inc     si
    dec     cx
    cmp     al, 0x01
    je      .priv
    cmp     al, 0x05
    je      .priv
    cmp     al, 0x06
    je      .priv
    cmp     al, 0x07
    je      .priv
    cmp     al, 0x08
    je      .priv
    cmp     al, 0x09
    je      .priv
    cmp     al, 0x0B
    je      .priv
    cmp     al, 0x20
    je      .priv
    cmp     al, 0x22
    je      .priv
    cmp     al, 0x30
    je      .priv
    cmp     al, 0x32
    je      .priv
    cmp     al, 0x33
    je      .priv
    cmp     al, 0x34
    je      .priv
    cmp     al, 0x35
    je      .priv
    jmp     .loop

.prefix_int:
    test    cx, cx
    jz      .clean
    inc     si
    dec     cx
    jmp     .loop

.io:
    mov     byte [scan_io_flag], 1
    jmp     .loop

.hlt_insn:
    pop     bx
    pop     cx
    pop     si
    pop     es
    stc
    ret

.priv:
    pop     bx
    pop     cx
    pop     si
    pop     es
    stc
    ret

.clean:
    pop     bx
    pop     cx
    pop     si
    pop     es
    clc
    ret

sb_check_regs:
    pusha
    push    ds
    push    es

    xor     ax, ax
    mov     ds, ax
    mov     es, ax

    test    bx, bx
    jz      .sp_ok
    mov     si, msg_sp_changed
    call    sb_log_violation
    inc     word [violation_count]
.sp_ok:
    cmp     cx, [snap_ds]
    je      .ds_ok
    mov     si, msg_ds_changed
    call    sb_log_violation
    inc     word [violation_count]
.ds_ok:
    cmp     dx, [snap_es]
    je      .es_ok
    mov     si, msg_es_changed
    call    sb_log_violation
    inc     word [violation_count]
.es_ok:
    cmp     di, [snap_ss]
    je      .ss_ok
    mov     si, msg_ss_changed
    call    sb_log_violation
    inc     word [violation_count]
.ss_ok:
    pop     es
    pop     ds
    popa
    ret

sb_update_score:
    pusha

    mov     ax, [violation_count]
    cmp     ax, [scored_violations]
    je      .done

    mov     bx, ax
    sub     bx, [scored_violations]
    mov     [scored_violations], ax

.deduct:
    mov     al, [policy_score]
    cmp     al, 5
    jb      .zero
    sub     al, 5
    jmp     .store
.zero:
    xor     al, al
.store:
    mov     [policy_score], al
    dec     bx
    jnz     .deduct

.done:
    popa
    ret

sb_log_violation:
    pusha
    push    ds
    push    es

    xor     ax, ax
    mov     ds, ax
    mov     es, ax
    cld

    mov     ax, [sb_log_ptr]
    cmp     ax, LOG_MAX * LOG_ENTRY_SIZE
    jge     .full

    mov     di, sb_log_buf
    add     di, ax

    mov     byte [di], 0x01
    inc     di

    mov     cx, LOG_ENTRY_SIZE - 2

.copy:
    lodsb
    test    al, al
    jz      .pad
    stosb
    loop    .copy
    jmp     .term

.pad:
    xor     al, al
    rep     stosb

.term:
    mov     byte [di], 0
    add     word [sb_log_ptr], LOG_ENTRY_SIZE
    inc     word [sb_log_count]

.full:
    pop     es
    pop     ds
    popa
    ret

active_policy       db POLICY_BLOCK_DANGER
policy_score        db 100
violation_count     dw 0
scored_violations   dw 0
exec_count          dw 0
sb_log_ptr          dw 0
sb_log_count        dw 0

payload_flags       db 0
payload_index       dw 0
payload_exec_addr   dw SHELLCODE_BASE

snap_ss             dw 0
snap_ds             dw 0
snap_es             dw 0
scan_io_flag        db 0

ivt_snapshot_ptr    dw  ivt_snapshot, SANDBOX_SEG
ivt_diff_ptr        dw  ivt_diff_restore, SANDBOX_SEG
ivt_clear_ptr       dw  ivt_clear_snapshot, SANDBOX_SEG

sb_log_buf          times LOG_MAX * LOG_ENTRY_SIZE db 0

msg_blocked_danger  db "Payload flagged DANGEROUS, blocked by policy", 0
msg_lockdown        db "Execution denied, LOCKDOWN policy active", 0
msg_oob             db "Payload address outside permitted region", 0
msg_bad_opcode      db "Privileged opcode detected in payload scan", 0
msg_io_opcode       db "I/O port access detected in payload scan", 0
msg_audit_danger    db "[AUDIT] dangerous payload allowed by policy", 0
msg_ivt_restored    db "IVT modified, auto-restored to snapshot", 0
msg_ds_changed      db "Data segment register modified by payload", 0
msg_es_changed      db "Extra segment register modified by payload", 0
msg_sp_changed      db "Stack pointer modified by payload", 0
msg_ss_changed      db "Stack segment register modified by payload", 0

%include "core/ivt.asm"

times SANDBOX_MAX_BYTES - ($ - $$) db 0
