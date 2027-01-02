%include "config/memory.asm"

BITS 16
ORG STAGE2_OFF

jmp     stage2_main

command_count       equ 41

%include "config/errors.asm"
%include "config/policies.asm"
%include "lib/string.asm"
%include "lib/math.asm"
%include "lib/serial.asm"
%include "lib/fat.asm"
%include "ui/screen.asm"
%include "ui/log.asm"
%include "ui/input.asm"
%include "ui/menu.asm"
%include "ui/cockpit.asm"
%include "core/sysinfo.asm"
%include "core/payloads.asm"

stage2_main:
    xor     ax, ax
    mov     ss, ax
    mov     sp, 0x7BFC

    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    cld

    mov     [engine_drive], dl
    mov     word [last_error], ERR_NONE

    call    serial_init
    call    fat_init
    jc      fat_boot_fail
    call    theme_init_defaults
    call    init_payloads
    call    log_init
    call    input_init
    call    cockpit_init

    call    ui_full_redraw
    call    run_env_checks
    call    shell_loop

    cli
    hlt

fat_boot_fail:
    cli
    hlt

theme_init_defaults:
    mov     byte [th_normal],   COL_DEFAULT
    mov     byte [th_bright],   COL_BRIGHT
    mov     byte [th_success],  COL_SUCCESS
    mov     byte [th_error],    COL_ERROR
    mov     byte [th_warn],     COL_WARN
    mov     byte [th_accent],   COL_ACCENT
    mov     byte [th_dim],      COL_DIM
    mov     byte [th_selected], COL_SELECTED
    mov     byte [th_title],    COL_TITLE
    mov     byte [th_status],   COL_STATUS
    ret

run_env_checks:
    call    log_separator
    mov     si, str_env_start
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    call    sysinfo_check_cpuid
    jc      .no_cpuid
    call    check_nx
    call    check_smep
    call    check_cpuid_vendor
.no_cpuid:

    call    check_ram
    call    check_a20
    call    log_separator
    ret

check_nx:
    pusha
    mov     eax, 0x80000000
    cpuid
    cmp     eax, 0x80000001
    jb      .unavail
    mov     eax, 0x80000001
    cpuid
    test    edx, (1 << 20)
    jz      .unavail
    test    edx, (1 << 6)
    jz      .unavail
    mov     si, str_nx_on
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     si, str_wx_on
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     byte [nx_active], 1
    popa
    ret
.unavail:
    mov     si, str_nx_off
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    mov     si, str_wx_off
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    mov     byte [nx_active], 0
    popa
    ret

check_smep:
    pusha
    mov     eax, 0
    cpuid
    cmp     eax, 7
    jb      .skip
    mov     eax, 7
    xor     ecx, ecx
    cpuid
    test    ebx, (1 << 7)
    jz      .off
    mov     si, str_smep_on
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    mov     byte [smep_active], 1
    popa
    ret
.off:
    mov     si, str_smep_off
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     byte [smep_active], 0
    popa
    ret
.skip:
    mov     byte [smep_active], 0
    popa
    ret

check_cpuid_vendor:
    pusha
    mov     eax, 0
    cpuid
    mov     [cpu_vendor], ebx
    mov     [cpu_vendor + 4], edx
    mov     [cpu_vendor + 8], ecx
    mov     byte [cpu_vendor + 12], 0

    mov     si, str_cpuid_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    mov     si, str_vendor_pfx
    call    log_partial
    mov     si, cpu_vendor
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored
    popa
    ret

check_ram:
    pusha
    call    sysinfo_conv_mem
    jc      .fail
    mov     si, str_ram_pfx
    call    log_partial
    mov     ax, [conv_mem_kb]
    call    log_decimal
    mov     si, str_kb
    mov     bl, LOG_SLOT_DIM
    call    log_colored
    popa
    ret
.fail:
    mov     si, str_ram_fail
    mov     bl, LOG_SLOT_ERROR
    call    log_colored
    popa
    ret

check_a20:
    pusha
    call    sysinfo_check_a20
    jc      .off
    mov     si, str_a20_on
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.off:
    mov     si, str_a20_off
    mov     bl, LOG_SLOT_ERROR
    call    log_colored
    popa
    ret

shell_loop:
    call    ui_draw_prompt
.main:
    mov     [recover_sp], sp
    call    input_readline
    call    dispatch_cmd
    jmp     .main

dispatch_cmd:
    pusha
    mov     si, input_buf
    cmp     byte [si], 0
    je      .done

    mov     di, cmd_run
    call    strcmp_ci
    jz      .run

    mov     di, cmd_list
    call    strcmp_ci
    jz      .list

    mov     di, cmd_info
    call    strcmp_ci
    jz      .info

    mov     di, cmd_clear
    call    strcmp_ci
    jz      .clear

    mov     di, cmd_help
    call    strcmp_ci
    jz      .help

    mov     di, cmd_sel
    call    strcmp_pfx
    jz      .select

    mov     di, cmd_sandbox
    call    strcmp_pfx
    jz      .sandbox

    mov     di, cmd_dump
    call    strcmp_pfx
    jz      .dump

    mov     di, cmd_mode
    call    strcmp_pfx
    jz      .mode

    mov     di, cmd_undo
    call    strcmp_pfx
    jz      .undo

    mov     di, cmd_asm
    call    strcmp_pfx
    jz      .asm

    mov     di, cmd_theme
    call    strcmp_pfx
    jz      .theme

    mov     di, cmd_filter
    call    strcmp_pfx
    jz      .filter

    mov     di, cmd_poke
    call    strcmp_pfx
    jz      .poke

    mov     di, cmd_fill
    call    strcmp_pfx
    jz      .fill

    mov     di, cmd_loadhex
    call    strcmp_pfx
    jz      .loadhex

    mov     di, cmd_hash
    call    strcmp_pfx
    jz      .hash

    mov     di, cmd_search
    call    strcmp_pfx
    jz      .search

    mov     di, cmd_diff
    call    strcmp_pfx
    jz      .diff

    mov     di, cmd_grep
    call    strcmp_pfx
    jz      .grep

    mov     di, cmd_logsave
    call    strcmp_pfx
    jz      .logsave

    mov     di, cmd_df
    call    strcmp_ci
    jz      .df

    mov     di, cmd_rm
    call    strcmp_pfx
    jz      .rm

    mov     di, cmd_del
    call    strcmp_pfx
    jz      .rm

    mov     di, cmd_rename
    call    strcmp_pfx
    jz      .rename

    mov     di, cmd_cp
    call    strcmp_pfx
    jz      .cp

    mov     di, cmd_mkdir
    call    strcmp_pfx
    jz      .mkdir

    mov     di, cmd_echo
    call    strcmp_pfx
    jz      .echo

    mov     di, cmd_runscript
    call    strcmp_pfx
    jz      .runscript

    mov     di, cmd_step
    call    strcmp_ci
    jz      .step

    mov     di, cmd_regs
    call    strcmp_ci
    jz      .regs

    mov     di, cmd_break
    call    strcmp_pfx
    jz      .break

    mov     di, cmd_trace
    call    strcmp_pfx
    jz      .trace

    mov     di, cmd_disasm
    call    strcmp_pfx
    jz      .disasm

    mov     di, cmd_raw
    call    strcmp_ci
    jz      .raw

    mov     di, cmd_ls
    call    strcmp_pfx
    jz      .ls

    mov     di, cmd_cat
    call    strcmp_pfx
    jz      .cat

    mov     di, cmd_load
    call    strcmp_pfx
    jz      .load

    mov     di, cmd_save
    call    strcmp_pfx
    jz      .save

    mov     di, cmd_themes
    call    strcmp_ci
    jz      .themes

    mov     di, cmd_filters
    call    strcmp_ci
    jz      .filters

    mov     di, cmd_errors
    call    strcmp_ci
    jz      .errors

    mov     si, str_err_unknown
    mov     word [last_error], ERR_BAD_ARG
    call    log_error_msg
    jmp     .done

.run:       call cmd_run_payload
            jmp .done
.list:      call cmd_list_payloads
            jmp .done
.info:      call cmd_show_info
            jmp .done
.clear:     call log_clear
            call ui_redraw_log_panel
            jmp .done
.help:      call cmd_show_help
            jmp .done
.select:    call cmd_select
            jmp .done
.sandbox:   call sandbox_command
            jmp .done
.dump:      call cmd_hexdump
            jmp .done
.mode:      call command_mode
            jmp .done
.undo:      call command_undo
            jmp .done
.asm:       call command_asm
            jmp .done
.theme:     call cmd_set_theme
            jmp .done
.filter:    call cmd_set_filter
            jmp .done
.poke:      call command_poke
            jmp .done
.fill:      call command_fill
            jmp .done
.loadhex:   call command_loadhex
            jmp .done
.hash:      call command_hash
            jmp .done
.search:    call command_search
            jmp .done
.diff:      call command_diff
            jmp .done
.grep:      call command_grep
            jmp .done
.logsave:   call command_logsave
            jmp .done
.df:        call fat_cmd_df
            jmp .done
.rm:        call fat_cmd_rm
            jmp .done
.rename:    call fat_cmd_rename
            jmp .done
.cp:        call fat_cmd_cp
            jmp .done
.mkdir:     call fat_cmd_mkdir
            jmp .done
.echo:      call command_echo
            jmp .done
.runscript: call command_runscript
            jmp .done
.step:      call command_step
            jmp .done
.regs:      call command_regs
            jmp .done
.break:     call command_break
            jmp .done
.trace:     call command_trace
            jmp .done
.disasm:    call command_disasm
            jmp .done
.raw:       call command_raw
            jmp .done
.ls:        call fat_cmd_ls
            jmp .done
.cat:       call fat_cmd_cat
            jmp .done
.load:      call fat_cmd_load
            jmp .done
.save:      call fat_cmd_save
            jmp .done
.themes:    call cmd_list_themes
            jmp .done
.filters:   call cmd_list_filters
            jmp .done
.errors:    call cmd_show_errors
            jmp .done

.done:
    call    cockpit_refresh
    popa
    ret

cmd_run_payload:
    pusha
    mov     ax, [selected_idx]
    cmp     ax, [payload_count]
    jge     .invalid

    call    log_separator
    mov     si, str_exec_dispatch
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    push    ax
    mov     si, str_pfx_target
    call    log_partial
    pop     ax
    push    ax

    mov     bx, PAYLOAD_NAME_LEN
    mul     bx
    mov     si, payload_names
    add     si, ax
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     si, str_sandbox_active
    mov     bl, LOG_SLOT_DIM
    call    log_colored

    pop     ax
    push    ax

    mov     si, str_pfx_args
    call    log_partial
    pop     ax
    push    ax

    mov     bx, PAYLOAD_ARG_LEN
    mul     bx
    mov     si, payload_args
    add     si, ax
    cmp     byte [si], 0
    jne     .show_args
    mov     si, str_no_args
.show_args:
    mov     bl, LOG_SLOT_DIM
    call    log_colored

    pop     ax

    mov     bx, ax
    mov     cl, [payload_flags + bx]
    xor     ch, ch
    push    cx
    push    ax
    call    sandbox_pre
    jc      .exec_blocked

    pop     ax
    pop     cx
    mov     [payload_sp], sp
    call    payload_dispatch
    mov     cl, 0
    jnc     .status_saved
    mov     cl, 1
.status_saved:
    cmp     sp, [cs:payload_sp]
    sete    al
    xor     al, 1
    call    sandbox_post
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    test    cl, cl
    jnz     .exec_err

    call    log_separator
    popa
    ret

.exec_blocked:
    pop     ax
    pop     cx
    mov     word [last_error], ERR_SANDBOX_BLOCK
    mov     si, str_exec_blocked
    call    log_error_msg
    call    log_separator
    popa
    ret

.exec_err:
    mov     si, str_exec_fail
    call    log_error_msg
    call    log_separator
    popa
    ret

.invalid:
    mov     word [last_error], ERR_NO_PAYLOAD
    mov     si, str_err_no_payload
    call    log_error_msg
    popa
    ret

sandbox_pre:
    push    bp
    mov     bp, sp
    call    fault_install
    mov     ax, [bp+6]
    push    ax
    mov     ax, [bp+4]
    push    ax
    call    far [sandbox_entry_ptr]
    jc      .blocked
    pop     bp
    ret
.blocked:
    pushf
    call    fault_uninstall
    popf
    pop     bp
    ret

sandbox_post:
    call    far [cs:sandbox_post_ptr]
    pushf
    call    fault_uninstall
    popf
    ret

sandbox_recover_cmd:
    call    far [cs:sandbox_recover_ptr]
    ret

fault_install:
    pusha
    push    es
    xor     ax, ax
    mov     es, ax
    mov     si, fault_vectors
    mov     di, fault_saved
    mov     cx, 7
.loop:
    mov     bl, [si]
    xor     bh, bh
    shl     bx, 2
    mov     ax, [es:bx]
    mov     [di], ax
    mov     ax, [es:bx + 2]
    mov     [di + 2], ax
    mov     word [es:bx], fault_handler
    mov     word [es:bx + 2], STAGE2_SEG
    inc     si
    add     di, 4
    loop    .loop
    pop     es
    popa
    ret

fault_uninstall:
    pusha
    push    ds
    push    es
    mov     ax, STAGE2_SEG
    mov     ds, ax
    xor     ax, ax
    mov     es, ax
    mov     si, fault_vectors
    mov     di, fault_saved
    mov     cx, 7
.loop:
    mov     bl, [si]
    xor     bh, bh
    shl     bx, 2
    mov     ax, [di]
    mov     [es:bx], ax
    mov     ax, [di + 2]
    mov     [es:bx + 2], ax
    inc     si
    add     di, 4
    loop    .loop
    pop     es
    pop     ds
    popa
    ret

fault_handler:
    cli
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    xor     ax, ax
    mov     ss, ax
    mov     sp, [recover_sp]
    sti
    call    sandbox_recover_cmd
    call    fault_uninstall
    mov     byte [dbg_running], 0
    mov     word [last_error], ERR_FAULT
    mov     si, str_fault_msg
    call    log_error_msg
    call    ui_draw_statusbar
    jmp     shell_loop

sandbox_set_policy_cmd:
    call    far [cs:sandbox_set_ptr]
    ret

sandbox_get_policy_cmd:
    call    far [cs:sandbox_get_ptr]
    ret

sandbox_get_score_cmd:
    call    far [cs:sandbox_score_ptr]
    ret

sandbox_reset_cmd:
    call    far [cs:sandbox_reset_ptr]
    ret

sandbox_get_violations_cmd:
    call    far [cs:sandbox_violations_ptr]
    ret

sandbox_get_exec_count_cmd:
    call    far [cs:sandbox_exec_count_ptr]
    ret

sandbox_get_log_count_cmd:
    call    far [cs:sandbox_log_count_ptr]
    ret

sandbox_get_log_entry_cmd:
    call    far [cs:sandbox_log_entry_ptr]
    ret

sandbox_command:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .checks

    mov     di, sub_policy
    call    strcmp_pfx
    jz      .policy

    mov     di, sub_score
    call    strcmp_pfx
    jz      .score

    mov     di, sub_reset
    call    strcmp_pfx
    jz      .reset

    mov     di, sub_stats
    call    strcmp_pfx
    jz      .stats

    mov     di, sub_log
    call    strcmp_pfx
    jz      .log

    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_sandbox_sub
    call    log_error_msg
    jmp     .done

.checks:
    call    run_env_checks
    jmp     .done
.policy:
    call    cmd_sandbox_policy
    jmp     .done
.score:
    call    cmd_sandbox_score
    jmp     .done
.reset:
    call    cmd_sandbox_reset
    jmp     .done
.stats:
    call    cmd_sandbox_stats
    jmp     .done
.log:
    call    cmd_sandbox_log
    jmp     .done

.done:
    popa
    ret

cmd_sandbox_policy:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .show
    call    parse_decimal_si
    jc      .bad
    cmp     ax, POLICY_LOCKDOWN
    ja      .bad
    call    sandbox_set_policy_cmd
    jc      .bad
    mov     si, str_policy_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.show:
    mov     si, str_policy_hdr
    call    log_partial
    call    sandbox_get_policy_cmd
    xor     ah, ah
    call    log_decimal
    mov     si, str_policy_sep
    call    log_partial
    call    sandbox_policy_name
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_policy
    call    log_error_msg
    popa
    ret

cmd_sandbox_score:
    pusha
    mov     si, str_score_hdr
    call    log_partial
    call    sandbox_get_score_cmd
    xor     ah, ah
    call    log_decimal
    mov     si, str_score_suffix
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret

cmd_sandbox_reset:
    pusha
    call    sandbox_reset_cmd
    mov     si, str_reset_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret

cmd_sandbox_stats:
    pusha
    mov     si, str_stats_hdr
    call    log_partial
    call    sandbox_get_score_cmd
    xor     ah, ah
    call    log_decimal
    mov     si, str_stats_viol
    call    log_partial
    call    sandbox_get_violations_cmd
    call    log_decimal
    mov     si, str_stats_exec
    call    log_partial
    call    sandbox_get_exec_count_cmd
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret

cmd_sandbox_log:
    pusha
    call    sandbox_get_log_count_cmd
    test    ax, ax
    jz      .empty
    mov     [edit_count], ax
    xor     bp, bp
.loop:
    cmp     bp, [edit_count]
    jae     .done
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     ax, bp
    mov     di, sandbox_log_entry_buf
    call    sandbox_get_log_entry_cmd
    jc      .next
    mov     si, sandbox_log_entry_buf
    mov     bl, LOG_SLOT_WARN
    call    log_colored
.next:
    inc     bp
    jmp     .loop
.empty:
    mov     si, str_no_sb_log
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.done:
    popa
    ret

sandbox_policy_name:
    cmp     al, POLICY_ALLOW_ALL
    je      .allow
    cmp     al, POLICY_BLOCK_DANGER
    je      .block
    cmp     al, POLICY_AUDIT_ONLY
    je      .audit
    cmp     al, POLICY_LOCKDOWN
    je      .lockdown
    mov     si, str_policy_unknown
    ret
.allow:
    mov     si, str_policy_0
    ret
.block:
    mov     si, str_policy_1
    ret
.audit:
    mov     si, str_policy_2
    ret
.lockdown:
    mov     si, str_policy_3
    ret

theme_set_selected:
    push    ds
    push    es
    push    ax
    xor     ax, ax
    mov     ds, ax
    mov     es, ax
    pop     ax
    call    far [cs:theme_set_ptr]
    pop     es
    pop     ds
    ret

copy_theme_colors:
    push    ds
    push    es
    push    ax
    mov     ax, ds
    mov     es, ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    call    far [cs:theme_copy_ptr]
    pop     es
    pop     ds
    ret

filter_set_selected:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    call    far [cs:filter_set_ptr]
    pop     ds
    ret

filter_match_selected:
    push    ds
    push    ax
    xor     ax, ax
    mov     ds, ax
    pop     ax
    call    far [cs:filter_match_ptr]
    pop     ds
    ret

cmd_set_theme:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_decimal_si
    jc      .bad
    cmp     ax, 0
    je      .bad
    cmp     ax, 5
    ja      .bad

    push    ax
    call    theme_set_selected
    pop     ax
    jc      .bad
    mov     [active_theme_num], al

    mov     di, th_normal
    call    copy_theme_colors

    call    ui_full_redraw

    mov     si, str_theme_ok
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_THEME_INVALID
    mov     si, str_err_theme
    call    log_error_msg
    popa
    ret

cmd_set_filter:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_decimal_si
    jc      .bad
    cmp     ax, 7
    ja      .bad

    call    filter_set_selected
    jc      .bad
    mov     [active_filter_num], al

    call    ui_redraw_log_panel

    mov     si, str_filter_ok
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_FILTER_INVALID
    mov     si, str_err_filter
    call    log_error_msg
    popa
    ret

cmd_list_themes:
    pusha
    call    log_separator
    mov     si, str_themes_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_theme_1
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_theme_2
    call    log_colored
    mov     si, str_theme_3
    call    log_colored
    mov     si, str_theme_4
    call    log_colored
    mov     si, str_theme_5
    call    log_colored
    call    log_separator
    popa
    ret

cmd_list_filters:
    pusha
    call    log_separator
    mov     si, str_filters_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_filter_0
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_filter_1
    call    log_colored
    mov     si, str_filter_2
    call    log_colored
    mov     si, str_filter_3
    call    log_colored
    mov     si, str_filter_4
    call    log_colored
    mov     si, str_filter_5
    call    log_colored
    mov     si, str_filter_6
    call    log_colored
    mov     si, str_filter_7
    call    log_colored
    call    log_separator
    popa
    ret

cmd_show_errors:
    pusha
    call    log_separator
    mov     si, str_err_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_err_pfx
    call    log_partial
    mov     ax, [last_error]
    call    emit_hex_word_nl
    mov     si, str_err_desc
    call    log_partial
    mov     ax, [last_error]
    call    error_to_str
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    call    log_separator
    popa
    ret

error_to_str:
    cmp     ax, ERR_NONE
    je      .none
    cmp     ax, ERR_DISK
    je      .disk
    cmp     ax, ERR_BOUNDS
    je      .bounds
    cmp     ax, ERR_SANDBOX_BLOCK
    je      .sandbox
    cmp     ax, ERR_BAD_ARG
    je      .bad_arg
    cmp     ax, ERR_OOB
    je      .oob
    cmp     ax, ERR_NO_PAYLOAD
    je      .no_payload
    cmp     ax, ERR_BAD_ADDR
    je      .bad_addr
    cmp     ax, ERR_THEME_INVALID
    je      .theme
    cmp     ax, ERR_FILTER_INVALID
    je      .filter
    cmp     ax, ERR_E820_FAIL
    je      .e820
    cmp     ax, ERR_FAULT
    je      .fault
    mov     si, str_errstr_unknown
    ret
.none:      mov si, str_errstr_none
    ret
.disk:      mov si, str_errstr_disk
    ret
.bounds:    mov si, str_errstr_bounds
    ret
.sandbox:   mov si, str_errstr_sandbox
    ret
.bad_arg:   mov si, str_errstr_bad_arg
    ret
.oob:       mov si, str_errstr_oob
    ret
.no_payload: mov si, str_errstr_no_pl
    ret
.bad_addr:  mov si, str_errstr_bad_addr
    ret
.theme:     mov si, str_errstr_theme
    ret
.filter:    mov si, str_errstr_filter
    ret
.e820:      mov si, str_errstr_e820
    ret
.fault:     mov si, str_errstr_fault
    ret

cmd_list_payloads:
    pusha
    call    log_separator
    mov     si, str_list_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    xor     cx, cx
.loop:
    cmp     cx, [payload_count]
    jge     .done

    push    cx
    mov     ax, cx
    call    format_payload_line

    cmp     cx, [selected_idx]
    jne     .not_sel
    mov     bl, LOG_SLOT_SELECTED
    jmp     .do_log
.not_sel:
    mov     bl, LOG_SLOT_NORMAL
    push    bx
    mov     bx, cx
    cmp     byte [payload_flags + bx], 0x02
    pop     bx
    jne     .do_log
    mov     bl, LOG_SLOT_WARN
.do_log:
    push    bx
    mov     al, bl
    call    filter_match_selected
    pop     bx
    jc      .skip_line
    mov     si, fmt_line_buf
    call    log_colored
.skip_line:
    pop     cx
    inc     cx
    jmp     .loop

.done:
    call    log_separator
    popa
    ret

format_payload_line:
    pusha
    mov     di, fmt_line_buf
    cmp     ax, [selected_idx]
    jne     .unsel
    mov     byte [di], '*'
    jmp     .mark
.unsel:
    mov     byte [di], ' '
.mark:
    mov     byte [di + 1], '['
    add     di, 2
    push    ax
    call    uint_to_str
    dec     di
    pop     ax
    mov     byte [di], ']'
    inc     di
    mov     byte [di], ' '
    inc     di
    mov     cx, fmt_line_buf + LOG_LINE_LEN - 1
    sub     cx, di
    jle     .term
    push    ax
    mov     bx, PAYLOAD_NAME_LEN
    mul     bx
    mov     si, payload_names
    add     si, ax
    pop     ax
.name_copy:
    test    cx, cx
    jz      .name_done
    lodsb
    test    al, al
    jz      .name_done
    mov     [di], al
    inc     di
    dec     cx
    jmp     .name_copy
.name_done:
    push    bx
    mov     bx, ax
    cmp     byte [payload_flags + bx], EXEC_FLAG_DANGEROUS
    pop     bx
    jne     .pad
    cmp     cx, 5
    jb      .pad
    mov     byte [di], ' '
    mov     byte [di + 1], '['
    mov     byte [di + 2], '!'
    mov     byte [di + 3], '!'
    mov     byte [di + 4], ']'
    add     di, 5
    sub     cx, 5
.pad:
    test    cx, cx
    jz      .term
.pad_loop:
    mov     byte [di], ' '
    inc     di
    dec     cx
    jnz     .pad_loop
.term:
    mov     byte [di], 0
    popa
    ret

cmd_show_info:
    pusha
    call    log_separator
    mov     si, str_info_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_info_1
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_info_2
    call    log_colored
    mov     si, str_info_3
    call    log_colored
    mov     si, str_info_4
    call    log_colored
    mov     si, str_info_5
    call    log_colored
    mov     si, str_info_6
    call    log_colored
    mov     si, str_info_7
    call    log_colored
    call    log_separator
    popa
    ret

cmd_show_help:
    pusha
    call    log_separator
    mov     si, str_help_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_help_run
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_help_list
    call    log_colored
    mov     si, str_help_sel
    call    log_colored
    mov     si, str_help_sandbox
    call    log_colored
    mov     si, str_help_dump
    call    log_colored
    mov     si, str_help_info
    call    log_colored
    mov     si, str_help_clear
    call    log_colored
    mov     si, str_help_theme
    call    log_colored
    mov     si, str_help_themes
    call    log_colored
    mov     si, str_help_filter
    call    log_colored
    mov     si, str_help_filters
    call    log_colored
    mov     si, str_help_errors
    call    log_colored
    mov     si, str_help_write
    call    log_colored
    mov     si, str_help_hash
    call    log_colored
    mov     si, str_help_search
    call    log_colored
    mov     si, str_help_diff
    call    log_colored
    mov     si, str_help_grep
    call    log_colored
    mov     si, str_help_logsave
    call    log_colored
    mov     si, str_help_df
    call    log_colored
    mov     si, str_help_rm
    call    log_colored
    mov     si, str_help_rename
    call    log_colored
    mov     si, str_help_cp
    call    log_colored
    mov     si, str_help_mkdir
    call    log_colored
    mov     si, str_help_echo
    call    log_colored
    mov     si, str_help_runscript
    call    log_colored
    mov     si, str_help_step
    call    log_colored
    mov     si, str_help_regs
    call    log_colored
    mov     si, str_help_break
    call    log_colored
    mov     si, str_help_trace
    call    log_colored
    mov     si, str_help_disasm
    call    log_colored
    mov     si, str_help_raw
    call    log_colored
    mov     si, str_help_mode
    call    log_colored
    mov     si, str_help_undo
    call    log_colored
    mov     si, str_help_asm
    call    log_colored
    mov     si, str_help_ls
    call    log_colored
    mov     si, str_help_cat
    call    log_colored
    mov     si, str_help_load
    call    log_colored
    mov     si, str_help_save
    call    log_colored
    call    log_separator
    popa
    ret


command_mode:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .show
    mov     di, str_mode_rm16
    call    strcmp_ci
    jz      .set_rm
    mov     di, str_mode_pm32
    call    strcmp_ci
    jz      .set_pm
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_mode_usage
    call    log_error_msg
    popa
    ret
.set_rm:
    mov     byte [work_mode], 0
    call    disasm_mode_set
    mov     si, str_mode_now_rm
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.set_pm:
    mov     byte [work_mode], 1
    call    disasm_mode_set
    call    pm32_reset_cmd
    call    pm32_copy_ctx
    mov     si, str_mode_now_pm
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.show:
    cmp     byte [work_mode], 1
    je      .show_pm
    mov     si, str_mode_cur_rm
    jmp     .show_out
.show_pm:
    mov     si, str_mode_cur_pm
.show_out:
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret

pm32_reset_cmd:
    pusha
    call    far [cs:pm32_reset_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    popa
    ret

pm32_copy_ctx:
    pusha
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, pm32_ctx
    call    far [cs:pm32_get_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    popa
    ret

pm32_restore_ctx:
    pusha
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, pm32_ctx
    call    far [cs:pm32_set_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    popa
    ret

emit_hex_dword:
    pusha
    mov     cx, 8
.loop:
    rol     eax, 4
    push    eax
    push    cx
    and     al, 0x0F
    call    nibble_out
    pop     cx
    pop     eax
    loop    .loop
    popa
    ret

disasm_mode_set:
    pusha
    mov     al, [work_mode]
    call    far [cs:disasm_mode_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    popa
    ret

command_raw_pm32:
    pusha
    call    snapshot_take
    call    log_separator
    mov     si, str_raw_pm_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    call    pm32_reset_cmd
    call    far [cs:pm32_run_ptr]
    call    pm32_copy_ctx
    cmp     dword [pm32_ctx + 52], 0
    je      .ok
    mov     word [last_error], ERR_FAULT
    mov     si, str_pm32_fault
    call    log_partial
    mov     eax, [pm32_ctx + 44]
    call    emit_hex_dword
    mov     si, str_pm32_err
    call    log_partial
    mov     eax, [pm32_ctx + 48]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_ERROR
    call    log_colored
    mov     si, str_pm32_eip
    call    log_partial
    mov     eax, [pm32_ctx + 32]
    call    emit_hex_dword
    mov     si, str_pm32_cr2
    call    log_partial
    mov     eax, [pm32_ctx + 40]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_ERROR
    call    log_colored
    jmp     .done
.ok:
    mov     si, str_raw_pm_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.done:
    call    log_separator
    popa
    ret

command_step_pm32:
    pusha
    call    pm32_copy_ctx
    mov     eax, [pm32_ctx + 32]
    cmp     eax, SHELLCODE_BASE
    jb      .reset
    cmp     eax, SHELLCODE_LIMIT
    ja      .reset
    jmp     .go
.reset:
    call    pm32_reset_cmd
.go:
    call    snapshot_take
    call    far [cs:pm32_step_ptr]
    call    pm32_copy_ctx
    cmp     dword [pm32_ctx + 52], 2
    jne     .fault
    mov     si, str_dbg_step
    call    log_partial
    mov     ax, 0x001B
    call    emit_hex_word
    mov     si, str_tight_colon
    call    log_partial
    mov     eax, [pm32_ctx + 32]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    jmp     .done
.fault:
    mov     word [last_error], ERR_FAULT
    mov     si, str_pm32_step_fault
    call    log_error_msg
.done:
    call    ui_draw_statusbar
    popa
    ret

command_trace_pm32:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    mov     ax, 8
    cmp     byte [si], 0
    je      .count_ok
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    cmp     ax, 32
    ja      .bad
.count_ok:
    mov     [dbg_trace_left], ax
    call    pm32_copy_ctx
    mov     eax, [pm32_ctx + 32]
    cmp     eax, SHELLCODE_BASE
    jb      .reset
    cmp     eax, SHELLCODE_LIMIT
    ja      .reset
    jmp     .go
.reset:
    call    pm32_reset_cmd
.go:
    mov     word [dbg_trace_count], 0
    mov     byte [dbg_stop_reason], 1
.loop:
    cmp     word [dbg_trace_left], 0
    je      .stopped
    call    snapshot_take
    call    far [cs:pm32_step_ptr]
    call    pm32_copy_ctx
    mov     eax, [pm32_ctx + 32]
    call    dbg_record_ip32
    dec     word [dbg_trace_left]
    cmp     dword [pm32_ctx + 52], 2
    jne     .fault_stop
    mov     ax, [pm32_ctx + 32]
    cmp     byte [dbg_break_set], 0
    je      .loop
    cmp     ax, [dbg_break]
    je      .bp_stop
    jmp     .loop
.bp_stop:
    mov     byte [dbg_stop_reason], 2
    jmp     .stopped
.fault_stop:
    mov     byte [dbg_stop_reason], 4
    mov     word [last_error], ERR_FAULT
.stopped:
    mov     si, str_dbg_trace
    call    log_partial
    cmp     byte [dbg_stop_reason], 2
    je      .r_bp
    cmp     byte [dbg_stop_reason], 4
    je      .r_fault
    mov     si, str_dbg_reason_lim
    jmp     .r_out
.r_bp:
    mov     si, str_dbg_reason_bp
    jmp     .r_out
.r_fault:
    mov     si, str_dbg_reason_fault
.r_out:
    call    log_partial
    mov     si, str_dbg_at
    call    log_partial
    mov     eax, [pm32_ctx + 32]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    xor     bp, bp
.list_loop:
    cmp     bp, [dbg_trace_count]
    jae     .done
    mov     si, str_dbg_tr_item
    call    log_partial
    mov     si, dbg_trace_buf
    mov     ax, bp
    shl     ax, 1
    add     si, ax
    mov     ax, [si]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    inc     bp
    jmp     .list_loop
.done:
    call    ui_draw_statusbar
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_dbg_trace_usage
    call    log_error_msg
    popa
    ret

dbg_record_ip32:
    push    ax
    push    bx
    push    si
    mov     bx, [dbg_trace_count]
    cmp     bx, 32
    jae     .done
    mov     ax, bx
    shl     ax, 1
    mov     si, dbg_trace_buf
    add     si, ax
    mov     ax, [pm32_ctx + 32]
    mov     [si], ax
    inc     word [dbg_trace_count]
.done:
    pop     si
    pop     bx
    pop     ax
    ret

command_regs_pm32:
    pusha
    call    pm32_copy_ctx
    mov     si, str_dbg_regs_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_pm_eax
    call    log_partial
    mov     eax, [pm32_ctx + 0]
    call    emit_hex_dword
    mov     si, str_pm_ebx
    call    log_partial
    mov     eax, [pm32_ctx + 4]
    call    emit_hex_dword
    mov     si, str_pm_ecx
    call    log_partial
    mov     eax, [pm32_ctx + 8]
    call    emit_hex_dword
    mov     si, str_pm_edx
    call    log_partial
    mov     eax, [pm32_ctx + 12]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_pm_esi
    call    log_partial
    mov     eax, [pm32_ctx + 16]
    call    emit_hex_dword
    mov     si, str_pm_edi
    call    log_partial
    mov     eax, [pm32_ctx + 20]
    call    emit_hex_dword
    mov     si, str_pm_ebp
    call    log_partial
    mov     eax, [pm32_ctx + 24]
    call    emit_hex_dword
    mov     si, str_pm_esp
    call    log_partial
    mov     eax, [pm32_ctx + 28]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_pm_eip
    call    log_partial
    mov     eax, [pm32_ctx + 32]
    call    emit_hex_dword
    mov     si, str_pm_efl
    call    log_partial
    mov     eax, [pm32_ctx + 36]
    call    emit_hex_dword
    mov     si, str_pm_cr2l
    call    log_partial
    mov     eax, [pm32_ctx + 40]
    call    emit_hex_dword
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_pm_segs
    call    log_partial
    mov     ax, [pm32_ctx + 56]
    call    emit_hex_word
    mov     si, str_pm_ds
    call    log_partial
    mov     ax, [pm32_ctx + 58]
    call    emit_hex_word
    mov     si, str_pm_ss
    call    log_partial
    mov     ax, [pm32_ctx + 66]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     eax, [pm32_ctx + 32]
    cmp     eax, SHELLCODE_BASE
    jb      .done
    cmp     eax, SHELLCODE_LIMIT
    ja      .done
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, disasm_buf
    mov     ax, [pm32_ctx + 32]
    call    far [cs:disasm_ptr]
    test    ax, ax
    jz      .done
    mov     si, str_dbg_nextline
    call    log_partial
    mov     si, disasm_buf
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored
.done:
    popa
    ret

snapshot_take:
    pusha
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    cmp     byte [work_mode], 1
    jne     .rm_state
    call    pm32_copy_ctx
    mov     si, pm32_ctx
    mov     di, snap_state
    mov     cx, 96
    cld
    rep     movsb
    mov     byte [snap_state + 92], 1
    jmp     .send
.rm_state:
    mov     di, snap_state
    mov     cx, 96
    xor     al, al
    cld
    rep     stosb
    mov     ax, [dbg_ax]
    mov     [snap_state + 0], ax
    mov     ax, [dbg_bx]
    mov     [snap_state + 4], ax
    mov     ax, [dbg_cx]
    mov     [snap_state + 8], ax
    mov     ax, [dbg_dx]
    mov     [snap_state + 12], ax
    mov     ax, [dbg_si]
    mov     [snap_state + 16], ax
    mov     ax, [dbg_di]
    mov     [snap_state + 20], ax
    mov     ax, [dbg_bp]
    mov     [snap_state + 24], ax
    mov     ax, [dbg_sp]
    mov     [snap_state + 28], ax
    mov     ax, [dbg_ds]
    mov     [snap_state + 32], ax
    mov     ax, [dbg_es]
    mov     [snap_state + 36], ax
    mov     ax, [dbg_cs]
    mov     [snap_state + 40], ax
    mov     ax, [dbg_ip]
    mov     [snap_state + 44], ax
    mov     ax, [dbg_flags]
    mov     [snap_state + 48], ax
    mov     byte [snap_state + 92], 0
.send:
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     si, snap_state
    xor     al, al
    call    far [cs:snap_take_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    popa
    ret

command_undo:
    pusha
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    mov     di, snap_state
    call    far [cs:snap_undo_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    jc      .none
    cmp     byte [snap_state + 92], 1
    je      .pm
    mov     ax, [snap_state + 0]
    mov     [dbg_ax], ax
    mov     ax, [snap_state + 4]
    mov     [dbg_bx], ax
    mov     ax, [snap_state + 8]
    mov     [dbg_cx], ax
    mov     ax, [snap_state + 12]
    mov     [dbg_dx], ax
    mov     ax, [snap_state + 16]
    mov     [dbg_si], ax
    mov     ax, [snap_state + 20]
    mov     [dbg_di], ax
    mov     ax, [snap_state + 24]
    mov     [dbg_bp], ax
    mov     ax, [snap_state + 28]
    mov     [dbg_sp], ax
    mov     ax, [snap_state + 32]
    mov     [dbg_ds], ax
    mov     ax, [snap_state + 36]
    mov     [dbg_es], ax
    mov     ax, [snap_state + 40]
    mov     [dbg_cs], ax
    mov     ax, [snap_state + 44]
    mov     [dbg_ip], ax
    mov     ax, [snap_state + 48]
    mov     [dbg_flags], ax
    mov     si, str_undo_rm_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.pm:
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, snap_state
    call    far [cs:pm32_set_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    call    pm32_copy_ctx
    mov     si, str_undo_pm_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.none:
    mov     word [last_error], ERR_OOB
    mov     si, str_undo_none
    call    log_error_msg
    popa
    ret

command_asm:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    call    parse_hex_word_si
    jc      .usage
    mov     [edit_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    push    si
    mov     ax, STAGE2_SEG
    mov     es, ax
    pop     si
    mov     bx, [edit_addr]
    mov     al, [work_mode]
    call    far [cs:asm_line_ptr]
    mov     cx, STAGE2_SEG
    mov     ds, cx
    mov     es, cx
    jc      .bad
    mov     [edit_len], ax
    push    ax
    mov     si, str_asm_ok
    call    log_partial
    pop     ax
    call    log_decimal
    mov     si, str_asm_at
    call    log_partial
    mov     ax, [edit_addr]
    call    emit_hex_word
    mov     si, str_asm_bytes
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, disasm_buf
    mov     ax, [edit_addr]
    call    far [cs:disasm_ptr]
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    test    ax, ax
    jz      .done
    mov     si, str_asm_sep
    call    log_partial
    mov     si, disasm_buf
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored
    jmp     .done
.usage:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_asm_usage
    call    log_error_msg
    jmp     .done
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_asm_err
    call    log_error_msg
.done:
    popa
    ret

cmd_select:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_decimal_si
    jc      .bad

    cmp     ax, [payload_count]
    jge     .oob
    mov     [selected_idx], ax

    call    skip_decimal_si
    call    skip_spaces_si

    mov     ax, [selected_idx]
    mov     bx, PAYLOAD_ARG_LEN
    mul     bx
    mov     di, payload_args
    add     di, ax

    mov     cx, PAYLOAD_ARG_LEN - 1
.copy_arg:
    lodsb
    test    al, al
    jz      .arg_done
    mov     [di], al
    inc     di
    loop    .copy_arg
.arg_done:
    mov     byte [di], 0

    call    ui_redraw_payload_list
    mov     si, str_sel_ok
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_bad_idx
    call    log_error_msg
    popa
    ret
.oob:
    mov     word [last_error], ERR_OOB
    mov     si, str_err_oob
    call    log_error_msg
    popa
    ret

cmd_hexdump:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad

    push    es
    xor     bx, bx
    mov     es, bx
    mov     bx, ax

    mov     cx, 4
.row:
    push    cx
    push    bx

    call    log_new_line
    mov     ax, bx
    call    emit_hex_word
    mov     si, str_colon
    call    log_partial

    mov     cx, 8
.byte_loop:
    mov     al, [es:bx]
    call    emit_hex_byte_sp
    inc     bx
    loop    .byte_loop

    call    emit_newline
    pop     bx
    add     bx, 8
    pop     cx
    loop    .row

    pop     es
    popa
    clc
    ret
.bad:
    mov     word [last_error], ERR_BAD_ADDR
    mov     si, str_err_bad_addr
    call    log_error_msg
    popa
    stc
    ret

command_disasm:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [edit_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    mov     word [edit_count], 8
    cmp     byte [si], 0
    je      .start
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    cmp     ax, 32
    ja      .bad
    mov     [edit_count], ax
.start:
    xor     bp, bp
.loop:
    cmp     bp, [edit_count]
    jae     .done
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, disasm_buf
    mov     ax, [edit_addr]
    call    far [cs:disasm_ptr]
    test    ax, ax
    jz      .done
    mov     [edit_len], ax
    mov     si, str_disasm_pfx
    call    log_partial
    mov     ax, [edit_addr]
    call    emit_hex_word
    mov     si, str_colon
    call    log_partial
    mov     si, disasm_buf
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     ax, [edit_addr]
    add     ax, [edit_len]
    mov     [edit_addr], ax
    inc     bp
    jmp     .loop
.done:
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ADDR
    mov     si, str_err_disasm
    call    log_error_msg
    popa
    ret

command_raw:
    cmp     byte [work_mode], 1
    jne     .rm_path
    jmp     command_raw_pm32
.rm_path:
    pusha
    call    snapshot_take
    call    log_separator
    mov     si, str_raw_dispatch
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    mov     cx, EXEC_FLAG_SAFE
    xor     ax, ax
    push    cx
    push    ax
    call    sandbox_pre
    jc      .blocked
    pop     ax
    pop     cx

    mov     [payload_sp], sp
    call    far [cs:shellcode_ptr]
    mov     cl, 0
    jnc     .status_ok
    mov     cl, 1
.status_ok:
    cmp     sp, [cs:payload_sp]
    sete    al
    xor     al, 1
    call    sandbox_post
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    test    cl, cl
    jnz     .failed
    mov     si, str_raw_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    jmp     .done
.failed:
    mov     word [last_error], ERR_SANDBOX_BLOCK
    mov     si, str_raw_fail
    call    log_error_msg
    jmp     .done
.blocked:
    pop     ax
    pop     cx
    mov     word [last_error], ERR_SANDBOX_BLOCK
    mov     si, str_raw_blocked
    call    log_error_msg
.done:
    call    log_separator
    popa
    ret

command_poke:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [edit_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    cmp     ax, 0xFF
    ja      .bad
    mov     [edit_value], ax
    mov     bx, [edit_addr]
    mov     dl, al
    push    es
    xor     ax, ax
    mov     es, ax
    mov     [es:bx], dl
    pop     es
    mov     si, str_poke_ok
    call    log_partial
    mov     ax, [edit_addr]
    call    emit_hex_word
    mov     si, str_poke_at
    call    log_partial
    mov     ax, [edit_value]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_poke
    call    log_error_msg
    popa
    ret

command_fill:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [edit_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    cmp     ax, 0xFF
    ja      .bad
    mov     [edit_value], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    mov     [edit_count], ax
    mov     bx, [edit_addr]
    mov     cx, ax
    add     ax, bx
    jnc     .in_bounds
    cmp     ax, 0
    jne     .bad
.in_bounds:
    push    es
    xor     ax, ax
    mov     es, ax
    mov     di, bx
    mov     al, [edit_value]
    cld
    rep     stosb
    pop     es
    mov     si, str_fill_ok
    call    log_partial
    mov     ax, [edit_addr]
    call    emit_hex_word
    mov     si, str_fill_count
    call    log_partial
    mov     ax, [edit_count]
    call    log_decimal
    mov     si, str_fill_with
    call    log_partial
    mov     ax, [edit_value]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_fill
    call    log_error_msg
    popa
    ret

command_loadhex:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [edit_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .bad
    mov     bp, si
    xor     cx, cx
.validate:
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .validated
    mov     bl, [si]
    call    hex_nibble
    jc      .bad
    inc     si
    mov     bl, [si]
    test    bl, bl
    jz      .bad
    call    hex_nibble
    jc      .bad
    inc     si
    inc     cx
    jmp     .validate
.validated:
    test    cx, cx
    jz      .bad
    mov     [edit_count], cx
    mov     ax, [edit_addr]
    add     ax, cx
    jnc     .in_bounds
    cmp     ax, 0
    jne     .bad
.in_bounds:
    push    es
    xor     ax, ax
    mov     es, ax
    mov     di, [edit_addr]
    mov     si, bp
    mov     cx, [edit_count]
.write_loop:
    call    skip_spaces_si
    mov     bl, [si]
    call    hex_nibble
    mov     al, bl
    shl     al, 4
    inc     si
    mov     bl, [si]
    call    hex_nibble
    or      al, bl
    inc     si
    mov     [es:di], al
    inc     di
    dec     cx
    jnz     .write_loop
    pop     es
    call    dbg_state_reset
    mov     si, str_load_ok
    call    log_partial
    mov     ax, [edit_count]
    call    log_decimal
    mov     si, str_load_at
    call    log_partial
    mov     ax, [edit_addr]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_loadhex
    call    log_error_msg
    popa
    ret

command_hash:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [edit_addr], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .bad
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    mov     [hash_len], ax
    mov     bx, [edit_addr]
    add     ax, bx
    jnc     .range_ok
    cmp     ax, 0
    jne     .bad
.range_ok:
    push    es
    xor     ax, ax
    mov     es, ax
    mov     si, [edit_addr]
    mov     word [hash_crc], 0xFFFF
    mov     word [hash_sum], 0
    mov     cx, [hash_len]
.hash_loop:
    test    cx, cx
    jz      .hash_done
    mov     al, [es:si]
    inc     si
    xor     ah, ah
    add     [hash_sum], ax
    mov     bx, [hash_crc]
    xor     bh, al
    push    cx
    mov     cx, 8
.bit_loop:
    shl     bx, 1
    jnc     .no_poly
    xor     bx, 0x1021
.no_poly:
    loop    .bit_loop
    pop     cx
    mov     [hash_crc], bx
    dec     cx
    jmp     .hash_loop
.hash_done:
    pop     es
    mov     si, str_hash_hdr
    call    log_partial
    mov     ax, [hash_crc]
    call    emit_hex_word
    mov     si, str_hash_sum
    call    log_partial
    mov     ax, [hash_sum]
    call    emit_hex_word
    mov     si, str_hash_len
    call    log_partial
    mov     ax, [hash_len]
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    clc
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_hash
    call    log_error_msg
    popa
    stc
    ret

command_search:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    mov     di, search_pat
    xor     cx, cx
.pattern:
    mov     bl, [si]
    test    bl, bl
    jz      .pat_done
    cmp     bl, ' '
    je      .pat_done
    call    hex_nibble
    jc      .bad
    mov     al, bl
    shl     al, 4
    inc     si
    mov     bl, [si]
    test    bl, bl
    jz      .bad
    cmp     bl, ' '
    je      .bad
    call    hex_nibble
    jc      .bad
    or      al, bl
    inc     si
    cmp     cx, 32
    jae     .bad
    mov     [di], al
    inc     di
    inc     cx
    jmp     .pattern
.pat_done:
    test    cx, cx
    jz      .bad
    mov     [search_patlen], cx
    call    skip_spaces_si
    mov     word [search_start], 0
    mov     word [search_end], 0xFFFF
    cmp     byte [si], 0
    je      .range_ready
    call    parse_hex_word_si
    jc      .bad
    mov     [search_start], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .range_ready
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    mov     bx, [search_start]
    add     ax, bx
    jnc     .len_ok
    cmp     ax, 0
    jne     .bad
.len_ok:
    dec     ax
    mov     [search_end], ax
.range_ready:
    mov     ax, [search_end]
    xor     dx, dx
    add     ax, 1
    adc     dx, 0
    sub     ax, [search_patlen]
    sbb     dx, 0
    jc      .no_match
    test    dx, dx
    jnz     .no_match
    mov     [search_last], ax
    push    es
    xor     ax, ax
    mov     es, ax
    mov     ax, [search_start]
    mov     [search_cur], ax
    mov     word [search_count], 0
.cand:
    mov     si, [search_cur]
    mov     di, search_pat
    xor     bx, bx
.cmp_loop:
    mov     al, [es:si+bx]
    cmp     al, [di+bx]
    jne     .next
    inc     bx
    cmp     bx, [search_patlen]
    jb      .cmp_loop
    inc     word [search_count]
    cmp     word [search_count], 32
    ja      .next
    mov     si, str_search_hit
    call    log_partial
    mov     ax, [search_cur]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
.next:
    mov     ax, [search_cur]
    cmp     ax, [search_last]
    je      .scan_done
    inc     ax
    mov     [search_cur], ax
    jmp     .cand
.scan_done:
    pop     es
    cmp     word [search_count], 0
    je      .no_match
    mov     si, str_search_total
    call    log_partial
    mov     ax, [search_count]
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    jmp     .done
.no_match:
    mov     si, str_search_none
    mov     bl, LOG_SLOT_WARN
    call    log_colored
.done:
    popa
    clc
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_search
    call    log_error_msg
    popa
    stc
    ret

command_diff:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [diff_a1], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .bad
    mov     [diff_a2], ax
    call    skip_hex_digits_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .bad
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    mov     [diff_len], ax
    mov     bx, [diff_a1]
    add     ax, bx
    jnc     .r1_ok
    cmp     ax, 0
    jne     .bad
.r1_ok:
    mov     ax, [diff_len]
    mov     bx, [diff_a2]
    add     ax, bx
    jnc     .r2_ok
    cmp     ax, 0
    jne     .bad
.r2_ok:
    push    es
    xor     ax, ax
    mov     es, ax
    mov     word [diff_idx], 0
    mov     word [diff_count], 0
    mov     word [diff_shown], 0
.loop:
    mov     ax, [diff_idx]
    cmp     ax, [diff_len]
    jae     .done_scan
    mov     bx, ax
    mov     si, [diff_a1]
    add     si, bx
    mov     al, [es:si]
    mov     [diff_val1], al
    mov     di, [diff_a2]
    add     di, bx
    mov     al, [es:di]
    mov     [diff_val2], al
    mov     al, [diff_val1]
    cmp     al, [diff_val2]
    je      .next
    inc     word [diff_count]
    cmp     word [diff_shown], 32
    jae     .next
    inc     word [diff_shown]
    mov     si, str_diff_at
    call    log_partial
    mov     ax, [diff_a1]
    add     ax, bx
    call    emit_hex_word
    mov     si, str_diff_sep
    call    log_partial
    mov     al, [diff_val1]
    call    emit_hex_byte_inline
    mov     si, str_diff_ne
    call    log_partial
    mov     al, [diff_val2]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_WARN
    call    log_colored
.next:
    inc     word [diff_idx]
    jmp     .loop
.done_scan:
    pop     es
    cmp     word [diff_count], 0
    je      .same
    mov     si, str_diff_total
    call    log_partial
    mov     ax, [diff_count]
    call    log_decimal
    mov     si, str_diff_of
    call    log_partial
    mov     ax, [diff_len]
    call    log_decimal
    mov     si, str_diff_bytes
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    jmp     .done
.same:
    mov     si, str_diff_same
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.done:
    popa
    clc
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_diff
    call    log_error_msg
    popa
    stc
    ret

grep_line_contains:
    mov     si, grep_linebuf
    xor     bx, bx
.len_loop:
    cmp     byte [si + bx], 0
    je      .have_len
    inc     bx
    cmp     bx, LOG_LINE_LEN - 1
    jb      .len_loop
.have_len:
    cmp     bx, [grep_qlen]
    jb      .not_found
    mov     dx, bx
    sub     dx, [grep_qlen]
    xor     bp, bp
.pos_loop:
    cmp     bp, dx
    ja      .not_found
    mov     si, grep_linebuf
    add     si, bp
    mov     di, grep_query
    mov     cx, [grep_qlen]
.cmp_loop:
    mov     al, [si]
    call    to_upper
    mov     ah, al
    mov     al, [di]
    call    to_upper
    cmp     al, ah
    jne     .next_pos
    inc     si
    inc     di
    loop    .cmp_loop
    mov     al, 1
    ret
.next_pos:
    inc     bp
    jmp     .pos_loop
.not_found:
    xor     al, al
    ret

command_grep:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .bad
    mov     di, grep_query
    xor     cx, cx
.copy_q:
    mov     al, [si]
    test    al, al
    jz      .q_done
    cmp     cx, LOG_LINE_LEN - 1
    jae     .bad
    mov     [di], al
    inc     si
    inc     di
    inc     cx
    jmp     .copy_q
.q_done:
    mov     di, grep_query
    add     di, cx
.trim_q:
    cmp     di, grep_query
    je      .q_trimmed
    cmp     byte [di - 1], ' '
    jne     .q_trimmed
    dec     di
    dec     cx
    jmp     .trim_q
.q_trimmed:
    mov     byte [di], 0
    test    cx, cx
    jz      .bad
    mov     [grep_qlen], cx
    mov     ax, [log_line_count]
    mov     [grep_total], ax
    mov     word [grep_processed], 0
    mov     word [grep_index], 0
    mov     word [grep_matches], 0
    mov     word [grep_scrolled], 0
.scan_loop:
    mov     ax, [grep_processed]
    cmp     ax, [grep_total]
    jae     .scan_done
    mov     ax, [grep_index]
    mov     bx, LOG_LINE_LEN
    mul     bx
    mov     si, log_buf
    add     si, ax
    mov     di, grep_linebuf
    mov     cx, LOG_LINE_LEN
.copy_line:
    mov     al, [si]
    mov     [di], al
    inc     si
    inc     di
    loop    .copy_line
    mov     byte [grep_linebuf + LOG_LINE_LEN - 1], 0
    mov     di, grep_linebuf
.find_end:
    cmp     byte [di], 0
    je      .trim_line
    inc     di
    jmp     .find_end
.trim_line:
    cmp     di, grep_linebuf
    je      .line_trimmed
    cmp     byte [di - 1], ' '
    jne     .line_trimmed
    dec     di
    jmp     .trim_line
.line_trimmed:
    mov     byte [di], 0
    call    grep_line_contains
    test    al, al
    jz      .no_hit
    inc     word [grep_matches]
    mov     ax, [log_line_count]
    cmp     ax, LOG_MAX_LINES
    jb      .not_full
    mov     word [grep_scrolled], 1
    jmp     .emit_hit
.not_full:
    mov     word [grep_scrolled], 0
.emit_hit:
    mov     si, str_grep_indent
    call    log_partial
    mov     si, grep_linebuf
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    inc     word [grep_processed]
    cmp     word [grep_scrolled], 0
    jne     .scan_loop
    inc     word [grep_index]
    jmp     .scan_loop
.no_hit:
    inc     word [grep_processed]
    inc     word [grep_index]
    jmp     .scan_loop
.scan_done:
    cmp     word [grep_matches], 0
    je      .no_matches
    mov     si, str_grep_ok
    call    log_partial
    mov     ax, [grep_matches]
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    jmp     .done
.no_matches:
    mov     si, str_grep_none
    mov     bl, LOG_SLOT_WARN
    call    log_colored
.done:
    popa
    clc
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_err_grep
    call    log_error_msg
    popa
    stc
    ret

command_logsave:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    jne     .have_name
    mov     si, str_log_default
.have_name:
    call    fat_resolve_parent
    jc      .path_fail
    call    fat_stream_begin
    jc      .read_fail
    mov     ax, [log_line_count]
    mov     [logsave_total], ax
    mov     word [logsave_idx], 0
.line_loop:
    mov     ax, [logsave_idx]
    cmp     ax, [logsave_total]
    jae     .close
    mov     bx, LOG_LINE_LEN
    mul     bx
    mov     si, log_buf
    add     si, ax
    mov     di, si
.find_end:
    cmp     byte [di], 0
    je      .trim
    inc     di
    jmp     .find_end
.trim:
    cmp     di, si
    je      .trimmed
    cmp     byte [di - 1], ' '
    jne     .trimmed
    dec     di
    jmp     .trim
.trimmed:
    sub     di, si
    jz      .write_crlf
    mov     cx, di
    call    fat_stream_write_block
    jc      .write_fail
.write_crlf:
    mov     si, str_log_crlf
    mov     cx, 2
    call    fat_stream_write_block
    jc      .write_fail
    inc     word [logsave_idx]
    jmp     .line_loop
.close:
    call    fat_stream_close
    jc      .done
    mov     si, str_logsave_ok
    call    log_partial
    mov     ax, [fat_st_size]
    call    log_decimal
    mov     si, str_logsave_as
    call    log_partial
    mov     si, fat_namebuf
    call    fat_format_short
    mov     si, fat_dispbuf
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    jmp     .done
.path_fail:
    mov     si, str_fat_not_found
    call    log_error_msg
    jmp     .done
.read_fail:
    mov     si, str_fat_read_err
    call    log_error_msg
    jmp     .done
.write_fail:
    mov     si, str_fat_write_err
    call    log_error_msg
.done:
    popa
    ret

command_echo:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored
    popa
    ret

script_fill:
    inc     word [script_guard]
    cmp     word [script_guard], 256
    ja      .fail
    mov     ax, [script_cluster]
    cmp     ax, 2
    jb      .fail
    cmp     ax, 0xFF8
    jae     .fail
    call    fat_cluster_lba
    mov     bx, script_buf
    call    fat_read_sector
    jc      .fail
    mov     word [script_pos], 0
    clc
    ret
.fail:
    stc
    ret

script_next_byte:
    cmp     word [script_pos], 512
    jb      .in_buf
    cmp     word [script_remain], 0
    je      .eof
    mov     ax, [script_cluster]
    call    fat_next_cluster
    jc      .eof
    mov     [script_cluster], ax
    call    script_fill
    jc      .eof
.in_buf:
    cmp     word [script_remain], 0
    je      .eof
    mov     bx, [script_pos]
    mov     al, [script_buf + bx]
    inc     word [script_pos]
    dec     word [script_remain]
    clc
    ret
.eof:
    stc
    ret

script_run_lines:
    mov     word [script_line_len], 0
.read_char:
    call    script_next_byte
    jc      .at_end
    cmp     al, 13
    je      .read_char
    cmp     al, 10
    je      .line_ready
    cmp     al, 9
    jne     .store_char
    mov     al, ' '
.store_char:
    mov     bx, [script_line_len]
    cmp     bx, INPUT_BUF_SIZE - 1
    jae     .too_long
    mov     [input_buf + bx], al
    inc     word [script_line_len]
    jmp     .read_char
.at_end:
    cmp     word [script_line_len], 0
    jne     .line_ready
    ret
.line_ready:
    mov     bx, [script_line_len]
    test    bx, bx
    jz      .next_line
.trim_tail:
    mov     bx, [script_line_len]
    test    bx, bx
    jz      .next_line
    cmp     byte [input_buf + bx - 1], ' '
    jne     .trim_head
    dec     word [script_line_len]
    jmp     .trim_tail
.trim_head:
    xor     bx, bx
.find_head:
    cmp     bx, [script_line_len]
    jae     .next_line
    cmp     byte [input_buf + bx], ' '
    jne     .have_head
    inc     bx
    jmp     .find_head
.have_head:
    mov     al, [input_buf + bx]
    cmp     al, ';'
    je      .next_line
    cmp     al, '#'
    je      .next_line
    mov     ax, [script_line_len]
    sub     ax, bx
    mov     dx, ax
    mov     cx, ax
    mov     si, input_buf
    add     si, bx
    mov     di, input_buf
    cld
    rep     movsb
    mov     byte [di], 0
    mov     [input_len], dx
    call    dispatch_cmd
    inc     word [script_lines]
.next_line:
    mov     word [script_line_len], 0
    jmp     .read_char
.too_long:
    mov     si, str_script_long
    call    log_error_msg
    ret

command_runscript:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    je      .usage
    cmp     word [script_active], 0
    jne     .busy
    call    fat_resolve_parent
    jc      .notfound
    call    fat_find_entry
    jc      .notfound
    test    byte [fat_found_attr], 0x10
    jnz     .isdir
    cmp     word [fat_found_size + 2], 0
    jne     .toolarge
    mov     ax, [fat_found_size]
    mov     [script_remain], ax
    mov     word [script_pos], 0
    mov     word [script_guard], 0
    mov     word [script_lines], 0
    test    ax, ax
    jz      .empty_script
    mov     ax, [fat_found_cluster]
    mov     [script_cluster], ax
    call    script_fill
    jc      .readerr
.empty_script:
    mov     word [script_active], 1
    call    script_run_lines
    mov     word [script_active], 0
    call    input_clear
    mov     si, str_script_done
    call    log_partial
    mov     ax, [script_lines]
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    jmp     .done
.usage:
    mov     si, str_script_usage
    call    log_error_msg
    jmp     .done
.busy:
    mov     si, str_script_busy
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
.toolarge:
    mov     si, str_script_large
    call    log_error_msg
    jmp     .done
.readerr:
    mov     si, str_fat_read_err
    call    log_error_msg
.done:
    popa
    ret

dbg_state_reset:
    mov     byte [dbg_initialized], 0
    mov     byte [dbg_running], 0
    mov     word [dbg_trace_count], 0
    mov     byte [dbg_mode], 0
    ret

dbg_ensure_init:
    cmp     byte [dbg_initialized], 0
    jne     .done
    mov     word [dbg_ax], 0
    mov     word [dbg_bx], 0
    mov     word [dbg_cx], 0
    mov     word [dbg_dx], 0
    mov     word [dbg_si], 0
    mov     word [dbg_di], 0
    mov     word [dbg_bp], 0
    mov     word [dbg_ds], 0
    mov     word [dbg_es], 0
    mov     word [dbg_cs], 0
    mov     word [dbg_ip], SHELLCODE_BASE
    mov     word [dbg_sp], 0x6FFC
    mov     word [dbg_flags], 0x0002
    push    es
    xor     ax, ax
    mov     es, ax
    mov     word [es:0x6FFC], dbg_sentinel
    mov     word [es:0x6FFE], STAGE2_SEG
    pop     es
    mov     byte [dbg_initialized], 1
.done:
    ret

dbg_install_vectors:
    call    fault_install
    push    es
    xor     ax, ax
    mov     es, ax
    mov     word [es:4], dbg_step_handler
    mov     word [es:6], STAGE2_SEG
    pop     es
    mov     byte [dbg_running], 1
    ret

dbg_record_ip:
    mov     bx, [dbg_trace_count]
    cmp     bx, 32
    jae     .done
    mov     ax, bx
    shl     ax, 1
    mov     si, dbg_trace_buf
    add     si, ax
    mov     ax, [dbg_ip]
    mov     [si], ax
    inc     word [dbg_trace_count]
.done:
    ret

dbg_launch:
    call    snapshot_take
    cli
    push    es
    xor     ax, ax
    mov     es, ax
    mov     bx, [dbg_sp]
    sub     bx, 6
    mov     ax, [dbg_ip]
    mov     [es:bx], ax
    mov     ax, [dbg_cs]
    mov     [es:bx + 2], ax
    mov     ax, [dbg_flags]
    or      ax, 0x0100
    mov     [es:bx + 4], ax
    mov     di, bx
    sub     di, 18
    mov     ax, [dbg_ax]
    mov     [es:di], ax
    mov     ax, [dbg_bx]
    mov     [es:di + 2], ax
    mov     ax, [dbg_cx]
    mov     [es:di + 4], ax
    mov     ax, [dbg_dx]
    mov     [es:di + 6], ax
    mov     ax, [dbg_si]
    mov     [es:di + 8], ax
    mov     ax, [dbg_di]
    mov     [es:di + 10], ax
    mov     ax, [dbg_bp]
    mov     [es:di + 12], ax
    mov     ax, [dbg_ds]
    mov     [es:di + 14], ax
    mov     ax, [dbg_es]
    mov     [es:di + 16], ax
    pop     es
    mov     ax, di
    xor     bx, bx
    mov     ss, bx
    mov     sp, ax
    pop     ax
    pop     bx
    pop     cx
    pop     dx
    pop     si
    pop     di
    pop     bp
    pop     ds
    pop     es
    iret

dbg_sentinel:
    nop
    nop

dbg_step_handler:
    cli
    mov     [cs:dbg_ax], ax
    mov     [cs:dbg_bx], bx
    mov     [cs:dbg_cx], cx
    mov     [cs:dbg_dx], dx
    mov     [cs:dbg_si], si
    mov     [cs:dbg_di], di
    mov     [cs:dbg_bp], bp
    mov     [cs:dbg_ds], ds
    mov     [cs:dbg_es], es
    mov     bp, sp
    mov     ax, [bp]
    mov     [cs:dbg_ip], ax
    mov     ax, [bp + 2]
    mov     [cs:dbg_cs], ax
    mov     ax, [bp + 4]
    and     ax, 0xFEFF
    mov     [cs:dbg_flags], ax
    mov     ax, bp
    add     ax, 6
    mov     [cs:dbg_sp], ax
    mov     ax, STAGE2_SEG
    mov     ds, ax
    cmp     byte [dbg_mode], 1
    jne     .stop
    cmp     word [dbg_trace_left], 0
    je      .stop_limit
    cmp     word [dbg_cs], 0
    jne     .stop_return
    mov     ax, [dbg_ip]
    cmp     ax, SHELLCODE_BASE
    jb      .stop_return
    cmp     ax, SHELLCODE_LIMIT
    ja      .stop_return
    cmp     byte [dbg_break_set], 0
    je      .continue
    cmp     ax, [dbg_break]
    je      .stop_bp
.continue:
    call    dbg_record_ip
    dec     word [dbg_trace_left]
    jmp     dbg_launch
.stop_bp:
    mov     byte [dbg_stop_reason], 2
    jmp     .stop
.stop_return:
    mov     byte [dbg_stop_reason], 3
    jmp     .stop
.stop_limit:
    mov     byte [dbg_stop_reason], 1
.stop:
    mov     ax, STAGE2_SEG
    mov     ds, ax
    mov     es, ax
    xor     ax, ax
    mov     ss, ax
    mov     sp, [recover_sp]
    sti
    call    fault_uninstall
    mov     byte [dbg_running], 0
    call    dbg_report_stop
    call    ui_draw_statusbar
    jmp     shell_loop

dbg_report_stop:
    pusha
    cmp     byte [dbg_mode], 1
    je      .trace
    mov     si, str_dbg_step
    call    log_partial
    mov     ax, [dbg_cs]
    call    emit_hex_word
    mov     si, str_tight_colon
    call    log_partial
    mov     ax, [dbg_ip]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    jmp     .done
.trace:
    mov     si, str_dbg_trace
    call    log_partial
    cmp     byte [dbg_stop_reason], 2
    jne     .chk_ret
    mov     si, str_dbg_reason_bp
    jmp     .reason_out
.chk_ret:
    cmp     byte [dbg_stop_reason], 3
    jne     .chk_lim
    mov     si, str_dbg_reason_ret
    jmp     .reason_out
.chk_lim:
    mov     si, str_dbg_reason_lim
.reason_out:
    call    log_partial
    mov     si, str_dbg_at
    call    log_partial
    mov     ax, [dbg_cs]
    call    emit_hex_word
    mov     si, str_tight_colon
    call    log_partial
    mov     ax, [dbg_ip]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    xor     bp, bp
.trace_loop:
    cmp     bp, [dbg_trace_count]
    jae     .done
    mov     si, str_dbg_tr_item
    call    log_partial
    mov     si, dbg_trace_buf
    mov     ax, bp
    shl     ax, 1
    add     si, ax
    mov     ax, [si]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    inc     bp
    jmp     .trace_loop
.done:
    popa
    ret

command_step:
    cmp     byte [work_mode], 1
    jne     .rm_path
    jmp     command_step_pm32
.rm_path:
    pusha
    cmp     byte [dbg_running], 0
    jne     .busy
    cmp     byte [dbg_initialized], 0
    je      .go
    cmp     word [dbg_cs], 0
    jne     .reset
    mov     ax, [dbg_ip]
    cmp     ax, SHELLCODE_BASE
    jb      .reset
    cmp     ax, SHELLCODE_LIMIT
    ja      .reset
    jmp     .go
.reset:
    call    dbg_state_reset
.go:
    call    dbg_ensure_init
    call    dbg_install_vectors
    mov     byte [dbg_mode], 0
    mov     byte [dbg_stop_reason], 0
    call    dbg_launch
.busy:
    mov     si, str_dbg_busy
    call    log_error_msg
    popa
    ret

command_trace:
    cmp     byte [work_mode], 1
    jne     .rm_path
    jmp     command_trace_pm32
.rm_path:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    mov     ax, 8
    cmp     byte [si], 0
    je      .count_ok
    call    parse_decimal_si
    jc      .bad
    test    ax, ax
    jz      .bad
    cmp     ax, 32
    ja      .bad
.count_ok:
    mov     [dbg_trace_left], ax
    cmp     byte [dbg_running], 0
    jne     .busy
    cmp     byte [dbg_initialized], 0
    je      .go
    cmp     word [dbg_cs], 0
    jne     .reset
    mov     bx, [dbg_ip]
    cmp     bx, SHELLCODE_BASE
    jb      .reset
    cmp     bx, SHELLCODE_LIMIT
    ja      .reset
    jmp     .go
.reset:
    call    dbg_state_reset
.go:
    call    dbg_ensure_init
    call    dbg_install_vectors
    mov     byte [dbg_mode], 1
    mov     byte [dbg_stop_reason], 1
    mov     word [dbg_trace_count], 0
    call    dbg_record_ip
    dec     word [dbg_trace_left]
    call    dbg_launch
.busy:
    mov     si, str_dbg_busy
    call    log_error_msg
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_dbg_trace_usage
    call    log_error_msg
    popa
    ret

command_break:
    pusha
    mov     si, input_buf
    call    skip_cmd_token_si
    call    skip_spaces_si
    cmp     byte [si], 0
    jne     .set
    mov     byte [dbg_break_set], 0
    mov     si, str_dbg_brkclear
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    ret
.set:
    call    parse_hex_word_si
    jc      .bad
    mov     [dbg_break], ax
    mov     byte [dbg_break_set], 1
    mov     si, str_dbg_brkset
    call    log_partial
    mov     ax, [dbg_break]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    ret
.bad:
    mov     word [last_error], ERR_BAD_ARG
    mov     si, str_dbg_brkusage
    call    log_error_msg
    popa
    ret

command_regs:
    cmp     byte [work_mode], 1
    jne     .rm_path
    jmp     command_regs_pm32
.rm_path:
    pusha
    call    dbg_ensure_init
    mov     si, str_dbg_regs_hdr
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    mov     si, str_dbg_ax
    call    log_partial
    mov     ax, [dbg_ax]
    call    emit_hex_word
    mov     si, str_dbg_bx
    call    log_partial
    mov     ax, [dbg_bx]
    call    emit_hex_word
    mov     si, str_dbg_cx
    call    log_partial
    mov     ax, [dbg_cx]
    call    emit_hex_word
    mov     si, str_dbg_dx
    call    log_partial
    mov     ax, [dbg_dx]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_dbg_sp
    call    log_partial
    mov     ax, [dbg_sp]
    call    emit_hex_word
    mov     si, str_dbg_bp
    call    log_partial
    mov     ax, [dbg_bp]
    call    emit_hex_word
    mov     si, str_dbg_si
    call    log_partial
    mov     ax, [dbg_si]
    call    emit_hex_word
    mov     si, str_dbg_di
    call    log_partial
    mov     ax, [dbg_di]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_dbg_ds
    call    log_partial
    mov     ax, [dbg_ds]
    call    emit_hex_word
    mov     si, str_dbg_es
    call    log_partial
    mov     ax, [dbg_es]
    call    emit_hex_word
    mov     si, str_dbg_ss
    call    log_partial
    xor     ax, ax
    call    emit_hex_word
    mov     si, str_dbg_cs
    call    log_partial
    mov     ax, [dbg_cs]
    call    emit_hex_word
    mov     si, str_dbg_ip
    call    log_partial
    mov     ax, [dbg_ip]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_dbg_flags
    call    log_partial
    mov     ax, [dbg_flags]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    cmp     word [dbg_cs], 0
    jne     .done
    mov     ax, [dbg_ip]
    cmp     ax, SHELLCODE_BASE
    jb      .done
    cmp     ax, SHELLCODE_LIMIT
    ja      .done
    push    es
    mov     ax, STAGE2_SEG
    mov     es, ax
    mov     di, disasm_buf
    mov     ax, [dbg_ip]
    call    far [cs:disasm_ptr]
    pop     es
    test    ax, ax
    jz      .done
    mov     si, str_dbg_nextline
    call    log_partial
    mov     si, disasm_buf
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored
.done:
    popa
    ret

emit_hex_word:
    pusha
    push    ax
    mov     cl, 12
    shr     ax, cl
    call    nibble_out
    pop     ax
    push    ax
    mov     cl, 8
    shr     ax, cl
    and     al, 0x0F
    call    nibble_out
    pop     ax
    push    ax
    mov     cl, 4
    shr     ax, cl
    and     al, 0x0F
    call    nibble_out
    pop     ax
    and     al, 0x0F
    call    nibble_out
    popa
    ret

emit_hex_word_nl:
    call    emit_hex_word
    call    emit_newline
    ret

emit_hex_byte_nl:
    pusha
    push    ax
    shr     al, 4
    call    nibble_out
    pop     ax
    and     al, 0x0F
    call    nibble_out
    call    emit_newline
    popa
    ret

emit_hex_byte_sp:
    pusha
    push    ax
    shr     al, 4
    call    nibble_out
    pop     ax
    and     al, 0x0F
    call    nibble_out
    mov     si, str_space
    call    log_partial
    popa
    ret

emit_hex_byte_inline:
    pusha
    push    ax
    shr     al, 4
    call    nibble_out
    pop     ax
    and     al, 0x0F
    call    nibble_out
    popa
    ret

log_decimal:
    pusha
    mov     di, dec_buf
    call    uint_to_str
    mov     si, dec_buf
    call    log_partial
    popa
    ret

log_dec2:
    pusha
    cmp     ax, 10
    jae     .two
    push    ax
    mov     si, str_zero
    call    log_partial
    pop     ax
.two:
    call    log_decimal
    popa
    ret

nibble_out:
    pusha
    call    hex_nibble_to_ascii
    mov     [nibble_tmp], al
    mov     byte [nibble_tmp + 1], 0
    mov     si, nibble_tmp
    call    log_partial
    popa
    ret

log_colored:
    pusha
    cmp     byte [log_open], 0
    jne     .append
    call    log_new_line
.append:
    call    log_puts
    mov     di, [log_line_count]
    dec     di
    mov     [log_colors + di], bl
    mov     byte [log_open], 0
    call    serial_mirror_last_line
    call    ui_redraw_log_panel
    popa
    ret

log_error_msg:
    mov     bl, LOG_SLOT_ERROR
    call    log_colored
    ret

log_partial:
    pusha
    cmp     byte [log_open], 0
    jne     .append
    call    log_new_line
.append:
    call    log_puts
    popa
    ret

emit_newline:
    pusha
    mov     word [log_partial_col], 0
    cmp     byte [log_open], 0
    je      .redraw
    mov     di, [log_line_count]
    dec     di
    mov     bl, LOG_SLOT_NORMAL
    mov     [log_colors + di], bl
    mov     byte [log_open], 0
    call    serial_mirror_last_line
.redraw:
    call    ui_redraw_log_panel
    popa
    ret

serial_mirror_last_line:
    pusha
    mov     ax, [log_line_count]
    test    ax, ax
    jz      .done
    dec     ax
    mov     bx, LOG_LINE_LEN
    mul     bx
    mov     si, log_buf
    add     si, ax
    mov     di, si
    mov     cx, LOG_LINE_LEN - 1
.find_end:
    cmp     byte [di], 0
    je      .trim
    inc     di
    loop    .find_end
.trim:
    cmp     di, si
    je      .newline
    cmp     byte [di - 1], ' '
    jne     .emit
    dec     di
    jmp     .trim
.emit:
    mov     cx, di
    sub     cx, si
.print:
    test    cx, cx
    jz      .newline
    lodsb
    call    serial_putc
    dec     cx
    jmp     .print
.newline:
    call    serial_newline
.done:
    popa
    ret

log_separator:
    pusha
    mov     si, str_sep
    mov     bl, LOG_SLOT_DIM
    call    log_colored
    popa
    ret

ui_redraw_log_panel:
    jmp     cockpit_redraw_log
    pusha
    push    es
    cld
    mov     ax, VGA_SEG
    mov     es, ax

    mov     bx, PANEL_START_ROW + 1
.clear:
    cmp     bx, PANEL_END_ROW
    jge     .clear_done
    mov     di, bx
    imul    di, di, SCREEN_COLS
    add     di, RIGHT_PANEL_START + 1
    shl     di, 1
    mov     cx, SCREEN_COLS - RIGHT_PANEL_START - 2
    mov     ah, [th_dim]
    mov     al, 0x20
    rep     stosw
    inc     bx
    jmp     .clear
.clear_done:

    mov     ax, [log_line_count]
    mov     cx, PANEL_END_ROW - PANEL_START_ROW - 1
    cmp     ax, cx
    jl      .use_zero
    sub     ax, cx
    jmp     .set_start
.use_zero:
    xor     ax, ax
.set_start:
    mov     bx, [log_scroll_offset]
    cmp     bx, ax
    jbe     .offset_ok
    mov     bx, ax
    mov     [log_scroll_offset], bx
.offset_ok:
    sub     ax, bx

    mov     cx, ax
    mov     bx, PANEL_START_ROW + 1

.render:
    cmp     bx, PANEL_END_ROW
    jge     .done
    cmp     cx, [log_line_count]
    jge     .done

    push    ax
    push    bx
    mov     bx, cx
    mov     al, [log_colors + bx]
    call    filter_match_selected
    pop     bx
    pop     ax
    jc      .skip

    mov     ax, bx
    imul    ax, ax, SCREEN_COLS
    add     ax, RIGHT_PANEL_START + 1
    shl     ax, 1
    mov     di, ax

    push    bx
    push    cx
    mov     ax, cx
    mov     bx, LOG_LINE_LEN
    mul     bx
    mov     si, log_buf
    add     si, ax

    mov     bx, cx
    mov     al, [log_colors + bx]
    mov     bl, al
    xor     bh, bh
    mov     ah, [th_normal + bx]
    call    ui_vga_puts
    pop     cx
    pop     bx
    inc     bx
.skip:
    inc     cx
    jmp     .render

.done:
    pop     es
    popa
    ret

ui_full_redraw:
    call    cockpit_refresh
    ret

init_payloads:
    push    es
    push    ds
    pop     es
    cld
    pusha
    mov     di, payload_names
    mov     cx, MAX_PAYLOADS * PAYLOAD_NAME_LEN
    xor     al, al
    rep     stosb

    mov     di, payload_args
    mov     cx, MAX_PAYLOADS * PAYLOAD_ARG_LEN
    xor     al, al
    rep     stosb

    mov     word [payload_count], 0
    mov     word [selected_idx], 0
    mov     word [last_error], ERR_NONE

    mov     si, str_pl_msgbox
    mov     di, payload_names + 0 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 0], 0x01

    mov     si, str_pl_memwalk
    mov     di, payload_names + 1 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 1], 0x01

    mov     si, str_pl_portprobe
    mov     di, payload_names + 2 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 2], 0x01

    mov     si, str_pl_stacksmash
    mov     di, payload_names + 3 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 3], 0x02

    mov     si, str_pl_nxprobe
    mov     di, payload_names + 4 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 4], 0x01

    mov     si, str_pl_cpuinfo
    mov     di, payload_names + 5 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 5], 0x01

    mov     si, str_pl_ivtdump
    mov     di, payload_names + 6 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 6], 0x01

    mov     si, str_pl_memmap
    mov     di, payload_names + 7 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 7], 0x01

    mov     si, str_pl_cmos
    mov     di, payload_names + 8 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 8], 0x01

    mov     si, str_pl_pci
    mov     di, payload_names + 9 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 9], 0x01

    mov     si, str_pl_ata
    mov     di, payload_names + 10 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 10], 0x01

    mov     si, str_pl_a20
    mov     di, payload_names + 11 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 11], 0x01

    mov     si, str_pl_smbios
    mov     di, payload_names + 12 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 12], 0x01

    mov     si, str_pl_acpi
    mov     di, payload_names + 13 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 13], 0x01

    mov     si, str_pl_pit
    mov     di, payload_names + 14 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 14], 0x01

    mov     si, str_pl_keyboard
    mov     di, payload_names + 15 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 15], 0x01

    mov     si, str_pl_speaker
    mov     di, payload_names + 16 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 16], 0x01

    mov     si, str_pl_vga
    mov     di, payload_names + 17 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 17], 0x01

    mov     si, str_pl_serial
    mov     di, payload_names + 18 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 18], 0x01

    mov     si, str_pl_random
    mov     di, payload_names + 19 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 19], 0x01

    mov     si, str_pl_paging
    mov     di, payload_names + 20 * PAYLOAD_NAME_LEN
    call    strcpy_bounded_name
    mov     byte [payload_flags + 20], 0x01

    mov     word [payload_count], 21
    popa
    pop     es
    ret

strcpy_bounded_name:
    push    cx
    mov     cx, PAYLOAD_NAME_LEN - 1
    call    strcpy_bounded
    pop     cx
    ret

engine_drive        db 0
nx_active           db 0
smep_active         db 0
cpuid_edx           dd 0
cpuid_ecx           dd 0
selected_idx        dw 0
payload_count       dw 0
payload_sp          dw 0
last_error          dw 0
canary_depth        dw 4
port_base           dw 0x03F8
ivt_dump_count      dw 16
edit_addr           dw 0
edit_value          dw 0
edit_count          dw 0
edit_len            dw 0
hash_crc            dw 0
hash_sum            dw 0
hash_len            dw 0
search_pat          times 32 db 0
search_patlen       dw 0
search_start        dw 0
search_end          dw 0
search_last         dw 0
search_cur          dw 0
search_count        dw 0
diff_a1             dw 0
diff_a2             dw 0
diff_len            dw 0
diff_idx            dw 0
diff_count          dw 0
diff_shown          dw 0
diff_val1           db 0
diff_val2           db 0
grep_query          times LOG_LINE_LEN db 0
grep_linebuf        times LOG_LINE_LEN db 0
grep_qlen           dw 0
grep_total          dw 0
grep_index          dw 0
grep_processed      dw 0
grep_matches        dw 0
grep_scrolled       dw 0
logsave_idx         dw 0
logsave_total       dw 0
script_active       dw 0
script_cluster      dw 0
script_pos          dw 0
script_remain       dw 0
script_guard        dw 0
script_line_len     dw 0
script_lines        dw 0
script_buf          times 512 db 0
dbg_initialized     db 0
dbg_running         db 0
dbg_mode            db 0
dbg_stop_reason     db 0
dbg_break_set       db 0
dbg_break           dw 0
dbg_ax              dw 0
dbg_bx              dw 0
dbg_cx              dw 0
dbg_dx              dw 0
dbg_si              dw 0
dbg_di              dw 0
dbg_bp              dw 0
dbg_sp              dw 0
dbg_ds              dw 0
dbg_es              dw 0
dbg_cs              dw 0
dbg_ip              dw 0
dbg_flags           dw 0
dbg_trace_left      dw 0
dbg_trace_count     dw 0
dbg_trace_buf       times 32 dw 0
active_theme_num    db 1
active_filter_num   db 0
status_buf          times 80 db 0
recover_sp          dw 0
fault_saved         times 28 db 0
fault_vectors       db 0, 1, 3, 4, 5, 6, 7
rtc_status          db 0
rtc_vals            times 7 db 0
pci_bus             dw 0
pci_dev             db 0
pci_func            db 0
pci_count           dw 0
pci_base            dd 0
pci_vendor          dw 0
pci_device          dw 0
pci_class           db 0
pci_subclass        db 0
ata_buf             times 512 db 0
ata_text            times 48 db 0
a20_orig            db 0
smbios_kind         db 0
smbios_seg          dw 0
smbios_off          dw 0
smbios_major        db 0
smbios_minor        db 0
smbios_len          dw 0
smbios_addr_lo      dw 0
smbios_addr_hi      dw 0
smbios_checksum_ok  db 0
acpi_eseg           dw 0
acpi_seg            dw 0
acpi_off            dw 0
acpi_rev            db 0
acpi_sum_ok         db 0
acpi_rsdt_lo        dw 0
acpi_rsdt_hi        dw 0
acpi_xsdt_lo        dd 0
acpi_xsdt_hi        dd 0
acpi_oem            times 8 db 0
pit_irr             db 0
pit_isr             db 0
pit_imr             db 0
pit_sirr            db 0
pit_sisr            db 0
pit_simr            db 0
pit_ch0             dw 0
pit_ch2             dw 0
pit_port61          db 0
kbd_status          db 0
kbd_data            db 0
spk_port            db 0
spk_on              db 0
vga_mode            db 0
vga_cols            db 0
vga_page            db 0
vga_row             db 0
vga_col             db 0
vga_shape           dw 0
vga_saved           dw 0
vga_ok              db 0
ser_mcr             db 0
ser_loop            db 0
ser_rx              db 0
ser_ok              db 0
rnd_idx             dw 0
rnd_varied          dw 0
rnd_tsc_ok          db 0
rnd_samples         times 8 dw 0
pg_cr0              dd 0
pg_cr4              dd 0
pg_edx              dd 0
pg_cr4_ok           db 0
e820_count          dw 0
conv_mem_kb         dw 0
e820_buf            times E820_BUF_MAX * E820_ENTRY_SIZE db 0

nibble_tmp          db 0, 0
cpu_vendor          times 13 db 0
cpu_brand           times 49 db 0
dec_buf             times 11 db 0
fmt_line_buf        times LOG_LINE_LEN + 2 db 0
payload_names       times MAX_PAYLOADS * PAYLOAD_NAME_LEN db 0
payload_args        times MAX_PAYLOADS * PAYLOAD_ARG_LEN db 0
payload_flags       times MAX_PAYLOADS db 0
sandbox_log_entry_buf times LOG_ENTRY_SIZE db 0
disasm_buf          times 64 db 0

th_normal           db COL_DEFAULT
th_bright           db COL_BRIGHT
th_success          db COL_SUCCESS
th_error            db COL_ERROR
th_warn             db COL_WARN
th_accent           db COL_ACCENT
th_dim              db COL_DIM
th_selected         db COL_SELECTED
th_title            db COL_TITLE
th_status           db COL_STATUS

sandbox_entry_ptr   dw SANDBOX_ORG + 0, 0x0000
sandbox_post_ptr    dw SANDBOX_ORG + 3, 0x0000
sandbox_set_ptr     dw SANDBOX_ORG + 6, 0x0000
sandbox_get_ptr     dw SANDBOX_ORG + 9, 0x0000
sandbox_score_ptr   dw SANDBOX_ORG + 12, 0x0000
sandbox_reset_ptr   dw SANDBOX_ORG + 15, 0x0000
sandbox_violations_ptr dw SANDBOX_ORG + 18, 0x0000
sandbox_exec_count_ptr dw SANDBOX_ORG + 21, 0x0000
sandbox_log_count_ptr  dw SANDBOX_ORG + 24, 0x0000
sandbox_log_entry_ptr  dw SANDBOX_ORG + 27, 0x0000
sandbox_recover_ptr    dw SANDBOX_ORG + 30, 0x0000
shellcode_ptr       dw SHELLCODE_BASE, 0x0000
disasm_ptr          dw 0x0000, DISASM_SEG
disasm_mode_ptr     dw 0x0006, DISASM_SEG
pm32_reset_ptr      dw PM32_OFF + 0, PM32_SEG
pm32_run_ptr        dw PM32_OFF + 3, PM32_SEG
pm32_step_ptr       dw PM32_OFF + 6, PM32_SEG
pm32_get_ptr        dw PM32_OFF + 9, PM32_SEG
pm32_set_ptr        dw PM32_OFF + 12, PM32_SEG
pm32_info_ptr       dw PM32_OFF + 15, PM32_SEG
asm_line_ptr        dw ASM_OFF, ASM_SEG
snap_init_ptr       dw SNAP_OFF + 0, SNAP_SEG
snap_take_ptr       dw SNAP_OFF + 3, SNAP_SEG
snap_undo_ptr       dw SNAP_OFF + 6, SNAP_SEG
snap_info_ptr       dw SNAP_OFF + 9, SNAP_SEG
snap_state          times 96 db 0
work_mode           db 0
pm32_ctx            times 96 db 0
theme_set_ptr       dw THEME_ORG + 0, 0x0000
theme_copy_ptr      dw THEME_ORG + 42, 0x0000
filter_set_ptr      dw FILTER_ORG + 0, 0x0000
filter_match_ptr    dw FILTER_ORG + 6, 0x0000

str_sep             db "------------------------------------------------------", 0
str_env_start       db "[ENV] Running environment security checks...", 0
str_cpuid_none      db "  [CPUID]   Not supported on this CPU", 0
str_nx_on           db "  [NX] NX: enabled (PAE/NXE)", 0
str_nx_off          db "  [NX] NX: unavailable (P5, legacy paging)", 0
str_wx_on           db "  [W^X] W^X: enforced (NX + page RW/US)", 0
str_wx_off          db "  [W^X] W^X: partial (page RW/US only)", 0
str_smep_on         db "  [SMEP]    CPU supports SMEP, inactive in real mode", 0
str_smep_off        db "  [SMEP]    Not supported by CPU", 0
str_cpuid_hdr       db "  [CPUID]   Vendor identification complete", 0
str_vendor_pfx      db "    Vendor  : ", 0
str_ram_pfx         db "    RAM     : ", 0
str_ram_fail        db "  [RAM]     INT 12h query failed", 0
str_a20_on          db "  [A20]     ENABLED  -- 21-bit address space live", 0
str_a20_off         db "  [A20]     DISABLED -- 20-bit wrap-around active", 0
str_kb              db " KB conventional", 0
str_exec_dispatch   db "[EXEC] Dispatching selected payload...", 0
str_pfx_target      db "  Target  : ", 0
str_pfx_args        db "  Args    : ", 0
str_no_args         db "(none)", 0
str_sandbox_active  db "  Sandbox : active | pre-exec scan complete", 0
str_exec_fail       db "[ERR] Payload execution failed or was blocked.", 0
str_exec_blocked    db "[ERR] Sandbox blocked payload before execution.", 0
str_err_no_payload  db "[ERR] No valid payload selected. Use: sel <n>", 0
str_err_unknown     db "[ERR] Unknown command. Type 'help' for usage.", 0
str_list_hdr        db "[PAYLOADS] Available shellcode modules:", 0
str_info_hdr        db "[INFO] SX-SANDBOX System Information", 0
str_info_1          db "  Engine  : 16-bit real mode shellcode loader/sandbox", 0
str_info_2          db "  Stage2  : 0x1000  (this module, 128 sectors)", 0
str_info_3          db "  Sandbox : 0x9000  (protection layer, 16 sectors)", 0
str_info_4          db "  Payload : 0xA000  (runtime injection target)", 0
str_info_5          db "  Theme   : 0xB000  (theme engine, 2 sectors)", 0
str_info_6          db "  Filter  : 0xC000  (log filter, 2 sectors)", 0
str_info_7          db "  Disasm  : 0x2000  (disassembler, 24 sectors)", 0
str_help_hdr        db "[HELP] Command Reference:", 0
str_help_run        db "  run              Run selected payload via sandbox", 0
str_help_list       db "  list             List all available payload modules", 0
str_help_sel        db "  sel <n> [arg]    Select payload, optional argument", 0
str_help_sandbox    db "  sandbox policy n|score|stats|log|reset", 0
str_help_dump       db "  dump <hex>       Hexdump 32 bytes at hex address", 0
str_help_info       db "  info             Display memory and module layout", 0
str_help_clear      db "  clear            Clear the execution log panel", 0
str_help_theme      db "  theme <1-5>      Set color theme", 0
str_help_themes     db "  themes           List all available themes", 0
str_help_filter     db "  filter <0-7>     Filter log by color", 0
str_help_filters    db "  filters          List all available log filters", 0
str_help_errors     db "  errors           Show last error and description", 0
str_help_write      db "  poke fill loadhex  Edit memory", 0
str_help_hash       db "  hash <hex> <len>   CRC16 and sum of memory", 0
str_help_search     db "  search <hex> [s] [n] Search memory bytes", 0
str_help_diff       db "  diff <hex> <hex> <len> Compare memory", 0
str_help_grep       db "  grep <text>        Search the execution log", 0
str_help_logsave    db "  logsave [name]     Save execution log to FAT12", 0
str_help_df         db "  df                 Show free clusters on disk", 0
str_help_rm         db "  rm/del <name>      Delete a FAT12 file", 0
str_help_rename     db "  rename <old> <new> Rename a FAT12 file", 0
str_help_cp         db "  cp <src> <dst>     Copy a FAT12 file", 0
str_help_mkdir      db "  mkdir <dir>        Create a FAT12 directory", 0
str_help_echo       db "  echo <text>        Print text to the log", 0
str_help_runscript  db "  runscript <file>   Execute commands from a FAT12 file", 0
str_help_step       db "  step               Step one shellcode instruction", 0
str_help_regs       db "  regs               Show debugger registers", 0
str_help_break      db "  break [hex]        Set or clear breakpoint", 0
str_help_trace      db "  trace [n]          Step and record instructions", 0
str_help_disasm     db "  disasm <hex> [n]  Disassemble instructions", 0
str_help_raw        db "  raw               Run shellcode at 0xA000", 0
str_help_mode       db "  mode <rm16|pm32>   Switch execution mode", 0
str_help_undo       db "  undo               Restore previous snapshot", 0
str_help_asm        db "  asm <addr> <text>  Assemble one instruction", 0
str_help_ls         db "  ls                 List FAT12 root directory", 0
str_help_cat        db "  cat <name>         Print a FAT12 text file", 0
str_help_load       db "  load <name>        Load FAT12 file to 0xA000", 0
str_help_save       db "  save <name> a l    Save memory to FAT12 file", 0
str_mode_rm16       db "rm16", 0
str_mode_pm32       db "pm32", 0
str_mode_usage      db "[ERR] Use: mode <rm16|pm32>", 0
str_mode_now_rm     db "[MODE] real mode (16-bit)", 0
str_mode_now_pm     db "[MODE] protected mode (32-bit ring3)", 0
str_mode_cur_rm     db "[MODE] current: rm16", 0
str_mode_cur_pm     db "[MODE] current: pm32", 0
str_raw_pm_hdr      db "[RAW:PM32] Executing shellcode at 0xA000 in ring 3:", 0
str_raw_pm_ok       db "  [OK] shellcode returned from ring 3", 0
str_pm32_fault      db "  [PM32] fault vec=0x", 0
str_pm32_err        db " err=0x", 0
str_pm32_eip        db " eip=0x", 0
str_pm32_cr2        db " cr2=0x", 0
str_pm32_step_fault db "[PM32] CPU exception during step", 0
str_dbg_reason_fault db "fault", 0
str_pm_eax          db "  EAX=", 0
str_pm_ebx          db " EBX=", 0
str_pm_ecx          db " ECX=", 0
str_pm_edx          db " EDX=", 0
str_pm_esi          db "  ESI=", 0
str_pm_edi          db " EDI=", 0
str_pm_ebp          db " EBP=", 0
str_pm_esp          db " ESP=", 0
str_pm_eip          db "  EIP=", 0
str_pm_efl          db " EFLAGS=", 0
str_pm_cr2l         db " CR2=", 0
str_pm_segs         db "  CS=", 0
str_pm_ds           db " DS=", 0
str_pm_ss           db " SS=", 0
str_undo_none       db "[UNDO] no snapshot available", 0
str_undo_rm_ok      db "[UNDO] restored snapshot (rm16)", 0
str_undo_pm_ok      db "[UNDO] restored snapshot (pm32)", 0
str_asm_usage       db "[ERR] Use: asm <hexaddr> <instruction>", 0
str_asm_ok          db "[ASM] wrote ", 0
str_asm_at          db " bytes at 0x", 0
str_asm_bytes       db "", 0
str_asm_sep         db "  0x", 0
str_asm_err         db "[ASM] encoding error", 0
str_sel_ok          db "[OK] Payload selection updated.", 0
str_err_bad_idx     db "[ERR] Invalid index. Provide a decimal number.", 0
str_err_oob         db "[ERR] Index out of range.", 0
str_err_bad_addr    db "[ERR] Invalid address. Use hex: dump 7c00", 0
str_err_theme       db "[ERR] Invalid theme. Use: theme <1-5>", 0
str_err_filter      db "[ERR] Invalid filter. Use: filter <0-7>", 0
str_policy_hdr      db "[POLICY] Active policy: ", 0
str_policy_sep      db " - ", 0
str_policy_0        db "allow all", 0
str_policy_1        db "block dangerous", 0
str_policy_2        db "audit only", 0
str_policy_3        db "lockdown", 0
str_policy_unknown  db "unknown", 0
str_policy_ok       db "[OK] Sandbox policy updated.", 0
str_err_policy      db "[ERR] Invalid policy. Use: sandbox policy <0-3>", 0
str_err_sandbox_sub db "[ERR] Use: sandbox [policy|score|stats|log|reset]", 0
str_score_hdr       db "[SCORE] Sandbox integrity score: ", 0
str_score_suffix    db " / 100", 0
str_stats_hdr       db "[SANDBOX] score ", 0
str_stats_viol      db " violations ", 0
str_stats_exec      db " execs ", 0
str_no_sb_log       db "[OK] No sandbox violations logged.", 0
str_reset_ok        db "[OK] Sandbox state reset.", 0
str_theme_ok        db "[OK] Theme applied. Screen redrawn.", 0
str_filter_ok       db "[OK] Log filter updated.", 0
str_themes_hdr      db "[THEMES] Available color themes:", 0
str_theme_1         db "  1 - COLOR   : Full 16-color CGA palette (default)", 0
str_theme_2         db "  2 - MONO    : Monochrome white-on-black", 0
str_theme_3         db "  3 - HACKER  : Green phosphor terminal", 0
str_theme_4         db "  4 - RETRO   : Amber CRT display", 0
str_theme_5         db "  5 - STEALTH : Near-invisible dark mode", 0
str_filters_hdr     db "[FILTERS] Available log color filters:", 0
str_filter_0        db "  0 - ALL     : Show all log entries", 0
str_filter_1        db "  1 - INFO    : Show dim/accent entries only", 0
str_filter_2        db "  2 - WARN    : Show warning entries only", 0
str_filter_3        db "  3 - ERROR   : Show error entries only", 0
str_filter_4        db "  4 - SUCCESS : Show success entries only", 0
str_filter_5        db "  5 - ACCENT  : Show accent entries only", 0
str_filter_6        db "  6 - NORMAL  : Show normal text entries only", 0
str_filter_7        db "  7 - BRIGHT  : Show bright text entries only", 0
str_err_hdr         db "[ERRORS] Last error status:", 0
str_err_pfx         db "  Code : 0x", 0
str_err_desc        db "  Desc : ", 0
str_errstr_none     db "No error", 0
str_errstr_disk     db "Disk read failure", 0
str_errstr_bounds   db "Address out of bounds", 0
str_errstr_sandbox  db "Sandbox blocked execution", 0
str_errstr_bad_arg  db "Invalid argument or command", 0
str_errstr_oob      db "Index out of range", 0
str_errstr_no_pl    db "No payload selected", 0
str_errstr_bad_addr db "Invalid hex address", 0
str_errstr_theme    db "Invalid theme index (1-5)", 0
str_errstr_filter   db "Invalid filter index (0-7)", 0
str_errstr_e820     db "E820 memory map query failed", 0
str_errstr_unknown  db "Unknown error", 0
str_errstr_fault    db "CPU exception during payload execution", 0
str_fault_msg       db "[ERR] CPU exception in payload, execution aborted.", 0
str_msgbox_hdr      db "[PAYLOAD:MSGBOX] Writing probe stub to 0xA000...", 0
str_injected        db "  Shellcode written. Jumping to 0xA000...", 0
str_returned        db "  Returned cleanly. Registers intact.", 0
str_memwalk_hdr     db "[PAYLOAD:MEMWALK] Dumping BIOS Data Area (0x0400+):", 0
str_port_hdr        db "[PAYLOAD:PORTPROBE] Sampling I/O ports:", 0
str_stack_hdr       db "[PAYLOAD:STACKSMASH] Analyzing stack frame...", 0
str_canary_write    db "  Writing canary pattern 0xDEAD to stack...", 0
str_stack_ok        db "  All canaries intact. Stack integrity: PASS", 0
str_stack_corrupt   db "[ERR] Stack corruption detected! Canary mismatch.", 0
str_nx_hdr          db "[PAYLOAD:NXPROBE] Testing execute at 0xA000...", 0
str_nx_exec         db "  Writing RET stub at 0xA000 and executing...", 0
str_nx_done         db "  Data region executed. NX/DEP not enforced", 0
str_nx_blocked      db "  Direct execution attempt would fault.", 0
str_cpu_hdr         db "[PAYLOAD:CPUINFO] Enumerating CPU via CPUID leaves...", 0
str_ivt_hdr         db "[PAYLOAD:IVTDUMP] Dumping IVT at 0x0000:", 0
str_memmap_hdr      db "[PAYLOAD:MEMMAP] Querying E820 system memory map...", 0
str_e820_fail       db "[ERR] E820 unsupported or INT 15h failed.", 0
str_e820_fallback   db "  Falling back to INT 12h conventional memory query.", 0
str_e820_no_mem     db "[ERR] INT 12h also failed. Memory info unavailable.", 0
str_e820_entries    db "  E820 entries found: ", 0
str_e820_base       db "  BASE=0x", 0
str_e820_len        db " LEN=0x", 0
str_e820_type       db " TYPE=", 0
str_e820_type_use   db "USABLE", 0
str_e820_type_res   db "RESERVED", 0
str_e820_type_acpi  db "ACPI-RECLAIMABLE", 0
str_e820_type_nvs   db "ACPI-NVS", 0
str_e820_type_bad   db "BAD-MEMORY", 0
str_e820_type_unk   db "UNKNOWN", 0
str_no_brand        db "  Brand string not available (CPUID < 0x80000004)", 0
str_feat_sse        db "  [FEAT] SSE  supported", 0
str_feat_sse2       db "  [FEAT] SSE2 supported", 0
str_feat_avx        db "  [FEAT] AVX  supported", 0
str_pfx_addr        db "  [0x", 0
str_pfx_port        db "  PORT 0x", 0
str_pfx_ss          db "  SS: 0x", 0
str_pfx_sp          db "  SP: 0x", 0
str_pfx_brand       db "  Brand  : ", 0
str_pfx_step        db "  Step   : ", 0
str_pfx_vec         db "  VEC[0x", 0
str_colon_sp        db "]: ", 0
str_colon           db ": ", 0
str_arrow           db " -> 0x", 0
str_space           db " ", 0
str_zero            db "0", 0
str_dash            db "-", 0
str_tight_colon     db ":", 0
str_rtc_hdr         db "[PAYLOAD:CMOS] Reading CMOS real time clock:", 0
str_rtc_busy        db "  [RTC] update flag timeout, values may be unstable", 0
str_rtc_date        db "  Date   : ", 0
str_rtc_time        db "  Time   : ", 0
str_pci_hdr         db "[PAYLOAD:PCI] Scanning PCI configuration space:", 0
str_pci_pfx         db "  PCI ", 0
str_pci_colon       db ":", 0
str_pci_dot         db ".", 0
str_pci_space       db " ", 0
str_pci_class       db " class ", 0
str_pci_none        db "  [PCI] no devices found", 0
str_pci_limit       db "  [PCI] device display limit reached", 0
str_ata_hdr         db "[PAYLOAD:ATA] Probing primary master via IDENTIFY:", 0
str_ata_model       db "  Model  : ", 0
str_ata_serial      db "  Serial : ", 0
str_ata_lba         db "  LBA28  : 0x", 0
str_ata_none        db "(none)", 0
str_ata_fail        db "[ERR] ATA IDENTIFY failed or no drive present.", 0
str_a20_hdr         db "[PAYLOAD:A20] Testing A20 address gate:", 0
str_a20_cur         db "  Current : ", 0
str_a20_disline     db "  Disable : ", 0
str_a20_enline      db "  Enable  : ", 0
str_a20_finalline   db "  Final   : ", 0
str_a20_en          db "ENABLED", 0
str_a20_dis         db "DISABLED", 0
str_a20_ok          db "OK", 0
str_a20_nochange    db "no change", 0
str_smbios_hdr      db "[PAYLOAD:SMBIOS] Searching for SMBIOS entry point:", 0
str_smbios_none     db "[SMBIOS] No SMBIOS entry point found.", 0
str_smbios_anchor   db "  Anchor  : ", 0
str_smbios_sm       db "_SM_", 0
str_smbios_sm3      db "_SM3_", 0
str_smbios_at       db " at ", 0
str_smbios_ver      db "  Version : ", 0
str_smbios_table    db "  Table   : 0x", 0
str_smbios_length   db "  Length  : 0x", 0
str_smbios_sum      db "  Checksum: ", 0
str_smbios_bad      db "BAD", 0
str_acpi_hdr        db "[PAYLOAD:ACPI] Searching for ACPI RSDP:", 0
str_acpi_none       db "[ACPI] RSDP signature not found.", 0
str_acpi_found      db "  Found   : ", 0
str_acpi_rev        db "  Revision: ", 0
str_acpi_oem_line   db "  OEM ID  : ", 0
str_acpi_rsdt       db "  RSDT    : 0x", 0
str_acpi_xsdt       db "  XSDT    : 0x", 0
str_acpi_sum        db "  Checksum: ", 0
str_pit_hdr         db "[PAYLOAD:PIC/PIT] Reading interrupt and timer state:", 0
str_pit_m           db "  PIC M   : ", 0
str_pit_s           db "  PIC S   : ", 0
str_pit_imr         db "IMR=0x", 0
str_pit_irr         db " IRR=0x", 0
str_pit_isr         db " ISR=0x", 0
str_pit_ch0         db "  PIT ch0 : count=0x", 0
str_pit_ch2         db "  PIT ch2 : count=0x", 0
str_pit_61          db "  Port 61 : 0x", 0
str_empty           db 0
str_poke_ok         db "[OK] wrote 0x", 0
str_poke_at         db " <- 0x", 0
str_fill_ok         db "[OK] filled 0x", 0
str_fill_count      db " x ", 0
str_fill_with       db " with 0x", 0
str_load_ok         db "[OK] loaded ", 0
str_load_at         db " bytes at 0x", 0
str_err_poke        db "[ERR] Use: poke <hexaddr> <hexbyte>", 0
str_err_fill        db "[ERR] Use: fill <hexaddr> <hexbyte> <count>", 0
str_err_loadhex     db "[ERR] Use: loadhex <hexaddr> <hexbytes>", 0
str_err_hash        db "[ERR] Use: hash <hexaddr> <declen>", 0
str_hash_hdr        db "[HASH] CRC16=0x", 0
str_hash_sum        db " sum=0x", 0
str_hash_len        db " bytes=", 0
str_err_search      db "[ERR] Use: search <hexbytes> [start] [len]", 0
str_search_hit      db "  hit at 0x", 0
str_search_total    db "[SEARCH] total matches: ", 0
str_search_none     db "[SEARCH] no matches found.", 0
str_err_diff        db "[ERR] Use: diff <hexaddr1> <hexaddr2> <declen>", 0
str_diff_at         db "  0x", 0
str_diff_sep        db ": 0x", 0
str_diff_ne         db " != 0x", 0
str_diff_total      db "[DIFF] differences: ", 0
str_diff_of         db " / ", 0
str_diff_bytes      db " bytes", 0
str_diff_same       db "[DIFF] regions are identical.", 0
str_err_grep        db "[ERR] Use: grep <text>", 0
str_grep_indent     db "  ", 0
str_grep_ok         db "[GREP] matches: ", 0
str_grep_none       db "[GREP] no matches in log.", 0
str_log_default     db "LOG.TXT", 0
str_log_crlf        db 13, 10
str_logsave_ok      db "[LOG] saved ", 0
str_logsave_as      db " bytes as ", 0
str_script_usage    db "[ERR] Use: runscript <file>", 0
str_script_busy     db "[ERR] Nested runscript is not allowed.", 0
str_script_large    db "[ERR] Script file is too large.", 0
str_script_long     db "[ERR] Script line exceeds 127 bytes.", 0
str_script_done     db "[SCR] lines executed: ", 0
str_dbg_step        db "[DBG] step stopped at 0x", 0
str_dbg_trace       db "[DBG] trace stopped (", 0
str_dbg_reason_bp   db "breakpoint", 0
str_dbg_reason_ret  db "returned", 0
str_dbg_reason_lim  db "limit", 0
str_dbg_at          db ") at 0x", 0
str_dbg_tr_item     db "  0x", 0
str_dbg_busy        db "[ERR] Debugger is already running.", 0
str_dbg_brkset      db "[DBG] breakpoint set at 0x", 0
str_dbg_brkclear    db "[DBG] breakpoint cleared.", 0
str_dbg_brkusage    db "[ERR] Use: break [hexaddr]", 0
str_dbg_trace_usage db "[ERR] Use: trace [1-32]", 0
str_dbg_regs_hdr    db "[DBG] registers:", 0
str_dbg_ax          db "  AX=", 0
str_dbg_bx          db " BX=", 0
str_dbg_cx          db " CX=", 0
str_dbg_dx          db " DX=", 0
str_dbg_sp          db "  SP=", 0
str_dbg_bp          db " BP=", 0
str_dbg_si          db " SI=", 0
str_dbg_di          db " DI=", 0
str_dbg_ds          db "  DS=", 0
str_dbg_es          db " ES=", 0
str_dbg_ss          db " SS=", 0
str_dbg_cs          db " CS=", 0
str_dbg_ip          db " IP=", 0
str_dbg_flags       db "  FLAGS=", 0
str_dbg_nextline    db "  Next    : ", 0
str_err_disasm      db "[ERR] Use: disasm <hexaddr> [count]", 0
str_disasm_pfx      db "  0x", 0
str_raw_dispatch    db "[RAW] Executing shellcode at 0xA000 via sandbox:", 0
str_raw_ok          db "  [OK] shellcode returned with retf", 0
str_raw_fail        db "  [ERR] shellcode returned with carry set", 0
str_raw_blocked     db "  [ERR] sandbox blocked raw shellcode", 0

str_pl_msgbox       db "MSGBOX     - Segment register probe", 0
str_pl_memwalk      db "MEMWALK    - BDA memory region walker", 0
str_pl_portprobe    db "PORTPROBE  - I/O port sampler [arg: port]", 0
str_pl_stacksmash   db "STACKSMASH - Canary test [!] [arg: depth]", 0
str_pl_nxprobe      db "NXPROBE    - NX/DEP execution probe", 0
str_pl_cpuinfo      db "CPUINFO    - Full CPUID enumeration", 0
str_pl_ivtdump      db "IVTDUMP    - IVT vector dump [arg: count]", 0
str_pl_memmap       db "MEMMAP     - E820 system memory map", 0
str_pl_cmos         db "CMOS       - CMOS real time clock", 0
str_pl_pci          db "PCI        - PCI configuration scanner", 0
str_pl_ata          db "ATA        - ATA PIO identify probe", 0
str_pl_a20          db "A20        - A20 gate toggle test", 0
str_pl_smbios       db "SMBIOS     - SMBIOS entry point probe", 0
str_pl_acpi         db "ACPI       - ACPI RSDP locator", 0
str_pl_pit          db "PIC/PIT    - PIC and PIT state probe", 0
str_pl_keyboard     db "KEYBOARD   - 8042 controller test", 0
str_pl_speaker      db "SPEAKER    - PIT channel 2 speaker test", 0
str_pl_vga          db "VGA        - VGA mode and VRAM test", 0
str_pl_serial       db "SERIAL     - COM1 loopback test", 0
str_pl_random       db "RANDOM     - CMOS and PIT entropy probe", 0
str_pl_paging       db "PAGING     - CR0 and paging capability probe", 0
str_spk_hdr         db "[PAYLOAD:SPEAKER] Testing PIT channel 2:", 0
str_spk_p61         db "  Port 61 : 0x", 0
str_spk_arrow       db " -> 0x", 0
str_spk_div         db "  Divisor : 0x04A9 (1000 Hz)", 0
str_spk_beep        db "  Beep    : ", 0
str_spk_ok          db "OK (gate toggled, restored)", 0
str_spk_bad         db "gate bits not set", 0
str_vga_hdr         db "[PAYLOAD:VGA] Probing VGA text state:", 0
str_vga_mode        db "  Mode    : 0x", 0
str_vga_cols        db "  cols=", 0
str_vga_page        db " page=", 0
str_vga_cursor      db "  Cursor  : row=", 0
str_vga_comma       db " col=", 0
str_vga_shape       db " shape=0x", 0
str_vga_vram        db "  VRAM    : ", 0
str_vga_pass        db "PASS", 0
str_vga_fail        db "FAIL", 0
str_ser_hdr         db "[PAYLOAD:SERIAL] Testing COM1 loopback:", 0
str_ser_mcr         db "  MCR     : 0x", 0
str_ser_arrow       db " -> 0x", 0
str_ser_loopline    db "  Loopback: ", 0
str_ser_pass        db "PASS (0x", 0
str_ser_close       db ")", 0
str_ser_fail        db "FAIL", 0
str_rnd_hdr         db "[PAYLOAD:RANDOM] Sampling CMOS, PIT and TSC entropy:", 0
str_rnd_tsc         db "  TSC     : ", 0
str_rnd_yes         db "available", 0
str_rnd_no          db "not available", 0
str_rnd_sample      db "  Sample  : 0x", 0
str_rnd_ent         db "  Entropy : ", 0
str_rnd_pass        db "PASS (8 samples varied)", 0
str_rnd_stuck       db "WARN (samples identical)", 0
str_pg_hdr          db "[PAYLOAD:PAGING] Reading paging control state:", 0
str_pg_cr0          db "  CR0     : 0x", 0
str_pg_cr4          db "  CR4     : 0x", 0
str_pg_na           db "N/A", 0
str_pg_pgbit        db "  PG bit  : ", 0
str_pg_on           db "ON", 0
str_pg_off          db "OFF", 0
str_pg_feat         db "  Flags   : ", 0
str_pg_pse          db "PSE=", 0
str_pg_pae          db " PAE=", 0
str_pg_pge          db " PGE=", 0
str_pg_pse36        db " PSE36=", 0
str_pg_one          db "1", 0
str_pg_zero         db "0", 0
str_kbd_hdr         db "[PAYLOAD:KEYBOARD] Probing 8042 controller:", 0
str_kbd_stat        db "  Status  : 0x", 0
str_kbd_buf         db "  Buffer  : ", 0
str_kbd_empty       db "empty (OBF clear)", 0
str_kbd_data        db "pending 0x", 0
str_kbd_err         db "  Errors  : ", 0
str_kbd_errnone     db "none", 0
str_kbd_errset      db "status flags 0x", 0

cmd_run             db "RUN", 0
cmd_list            db "LIST", 0
cmd_info            db "INFO", 0
cmd_clear           db "CLEAR", 0
cmd_help            db "HELP", 0
cmd_sel             db "SEL", 0
cmd_sandbox         db "SANDBOX", 0
cmd_dump            db "DUMP", 0
cmd_mode            db "MODE", 0
cmd_undo            db "UNDO", 0
cmd_asm             db "ASM", 0
cmd_theme           db "THEME", 0
cmd_filter          db "FILTER", 0
cmd_themes          db "THEMES", 0
cmd_filters         db "FILTERS", 0
cmd_errors          db "ERRORS", 0
cmd_poke            db "POKE", 0
cmd_fill            db "FILL", 0
cmd_loadhex         db "LOADHEX", 0
cmd_hash            db "HASH", 0
cmd_search          db "SEARCH", 0
cmd_diff            db "DIFF", 0
cmd_grep            db "GREP", 0
cmd_logsave         db "LOGSAVE", 0
cmd_df              db "DF", 0
cmd_rm              db "RM", 0
cmd_del             db "DEL", 0
cmd_rename          db "RENAME", 0
cmd_cp              db "CP", 0
cmd_mkdir           db "MKDIR", 0
cmd_echo            db "ECHO", 0
cmd_runscript       db "RUNSCRIPT", 0
cmd_step            db "STEP", 0
cmd_regs            db "REGS", 0
cmd_break           db "BREAK", 0
cmd_trace           db "TRACE", 0
cmd_disasm          db "DISASM", 0
cmd_raw             db "RAW", 0
cmd_ls              db "LS", 0
cmd_cat             db "CAT", 0
cmd_load            db "LOAD", 0
cmd_save            db "SAVE", 0
command_table       dw cmd_run, cmd_list, cmd_info, cmd_clear, cmd_help
                    dw cmd_sel, cmd_sandbox, cmd_dump, cmd_theme, cmd_filter
                    dw cmd_themes, cmd_filters, cmd_errors, cmd_poke, cmd_fill
                    dw cmd_loadhex, cmd_hash, cmd_search, cmd_diff, cmd_grep, cmd_logsave, cmd_df, cmd_rm, cmd_del, cmd_rename, cmd_cp, cmd_mkdir, cmd_echo, cmd_runscript, cmd_step, cmd_regs, cmd_break, cmd_trace, cmd_disasm, cmd_raw, cmd_ls, cmd_cat
                    dw cmd_load, cmd_save, cmd_mode, cmd_undo, cmd_asm
sub_policy          db "POLICY", 0
sub_score           db "SCORE", 0
sub_reset           db "RESET", 0
sub_stats           db "STATS", 0
sub_log             db "LOG", 0

times STAGE2_MAX_BYTES - ($ - $$) db 0
