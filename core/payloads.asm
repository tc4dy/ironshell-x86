%include "config/memory.asm"
%include "config/errors.asm"

%ifndef CORE_PAYLOADS_ASM
%define CORE_PAYLOADS_ASM

payload_dispatch:
    cmp     ax, 0
    je      payload_msgbox
    cmp     ax, 1
    je      payload_memwalk
    cmp     ax, 2
    je      payload_portprobe
    cmp     ax, 3
    je      payload_stacksmash
    cmp     ax, 4
    je      payload_nxprobe
    cmp     ax, 5
    je      payload_cpuinfo
    cmp     ax, 6
    je      payload_ivtdump
    cmp     ax, 7
    je      payload_memmap
    cmp     ax, 8
    je      payload_cmos
    cmp     ax, 9
    je      payload_pci
    cmp     ax, 10
    je      payload_ata
    cmp     ax, 11
    je      payload_a20
    cmp     ax, 12
    je      payload_smbios
    cmp     ax, 13
    je      payload_acpi
    cmp     ax, 14
    je      payload_pit
    cmp     ax, 15
    je      payload_keyboard
    cmp     ax, 16
    je      payload_speaker
    cmp     ax, 17
    je      payload_vga
    cmp     ax, 18
    je      payload_serial
    cmp     ax, 19
    je      payload_random
    cmp     ax, 20
    je      payload_paging
    stc
    ret

payload_msgbox:
    pusha
    push    es

    xor     ax, ax
    mov     es, ax

    mov     si, str_msgbox_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     word [es:SHELLCODE_BASE + 0], 0xC0B8
    mov     word [es:SHELLCODE_BASE + 2], 0xCB07

    mov     si, str_injected
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored

    call    far [cs:shellcode_ptr]

    mov     si, str_returned
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    pop     es
    popa
    clc
    ret

payload_memwalk:
    pusha
    push    es

    xor     ax, ax
    mov     es, ax

    mov     si, str_memwalk_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     cx, 16
    mov     bx, 0x0400

.row:
    push    cx
    push    bx

    mov     si, str_pfx_addr
    call    log_partial
    mov     ax, bx
    call    emit_hex_word

    mov     si, str_colon_sp
    call    log_partial

    mov     ax, [es:bx]
    call    emit_hex_word_nl

    pop     bx
    add     bx, 2
    pop     cx
    loop    .row

    pop     es
    popa
    clc
    ret

payload_portprobe:
    pusha

    mov     si, str_port_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     ax, [selected_idx]
    mov     bx, PAYLOAD_ARG_LEN
    mul     bx
    mov     si, payload_args
    add     si, ax
    cmp     byte [si], 0
    je      .default_port

    call    skip_spaces_si
    call    parse_hex_word_si
    jc      .default_port
    mov     [port_base], ax
    jmp     .probe

.default_port:
    mov     word [port_base], 0x03F8

.probe:
    mov     cx, 8
    mov     dx, [port_base]

.row:
    push    cx
    push    dx

    in      al, dx
    mov     bl, al

    mov     si, str_pfx_port
    call    log_partial
    pop     dx
    push    dx
    mov     ax, dx
    call    emit_hex_word
    mov     si, str_arrow
    call    log_partial
    mov     al, bl
    call    emit_hex_byte_nl

    pop     dx
    inc     dx
    pop     cx
    loop    .row

    popa
    clc
    ret

payload_stacksmash:
    pusha

    mov     si, str_stack_hdr
    mov     bl, LOG_SLOT_WARN
    call    log_colored

    mov     ax, ss
    push    ax
    mov     si, str_pfx_ss
    call    log_partial
    pop     ax
    call    emit_hex_word_nl

    mov     ax, sp
    push    ax
    mov     si, str_pfx_sp
    call    log_partial
    pop     ax
    call    emit_hex_word_nl

    mov     ax, [selected_idx]
    mov     bx, PAYLOAD_ARG_LEN
    mul     bx
    mov     si, payload_args
    add     si, ax
    cmp     byte [si], 0
    je      .default_depth

    call    skip_spaces_si
    call    parse_decimal_si
    jc      .default_depth
    cmp     ax, 0
    je      .default_depth
    cmp     ax, 16
    ja      .default_depth
    mov     [canary_depth], ax
    jmp     .do_canary

.default_depth:
    mov     word [canary_depth], 4

.do_canary:
    mov     si, str_canary_write
    mov     bl, LOG_SLOT_WARN
    call    log_colored

    mov     bp, sp
    mov     cx, [canary_depth]
    test    cx, cx
    jz      .corrupt

.push_canary:
    push    word 0xDEAD
    loop    .push_canary

    mov     cx, [canary_depth]
.check_canary:
    pop     ax
    cmp     ax, 0xDEAD
    jne     .corrupt
    loop    .check_canary

    mov     si, str_stack_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret

.corrupt:
    mov     sp, bp
    mov     word [last_error], ERR_SANDBOX_BLOCK
    mov     si, str_stack_corrupt
    call    log_error_msg
    popa
    stc
    ret

payload_nxprobe:
    pusha

    mov     si, str_nx_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    push    es
    xor     ax, ax
    mov     es, ax
    mov     byte [es:SHELLCODE_BASE], 0xCB
    pop     es

    mov     si, str_nx_exec
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    call    far [cs:shellcode_ptr]

    mov     si, str_nx_done
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret

payload_cpuinfo:
    pusha

    mov     si, str_cpu_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    call    sysinfo_check_cpuid
    jc      .no_cpuid

    mov     eax, 0x80000000
    cpuid
    cmp     eax, 0x80000004
    jb      .no_brand

    mov     eax, 0x80000002
    cpuid
    mov     [cpu_brand],      eax
    mov     [cpu_brand + 4],  ebx
    mov     [cpu_brand + 8],  ecx
    mov     [cpu_brand + 12], edx

    mov     eax, 0x80000003
    cpuid
    mov     [cpu_brand + 16], eax
    mov     [cpu_brand + 20], ebx
    mov     [cpu_brand + 24], ecx
    mov     [cpu_brand + 28], edx

    mov     eax, 0x80000004
    cpuid
    mov     [cpu_brand + 32], eax
    mov     [cpu_brand + 36], ebx
    mov     [cpu_brand + 40], ecx
    mov     [cpu_brand + 44], edx
    mov     byte [cpu_brand + 48], 0

    mov     si, str_pfx_brand
    call    log_partial
    mov     si, cpu_brand
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored
    jmp     .features

.no_brand:
    mov     si, str_no_brand
    mov     bl, LOG_SLOT_DIM
    call    log_colored
    jmp     .done

.no_cpuid:
    mov     si, str_cpuid_none
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    jmp     .done

.features:
    mov     eax, 1
    cpuid

    mov     si, str_pfx_step
    call    log_partial
    push    eax
    and     ax, 0x0F
    call    log_decimal
    call    emit_newline
    pop     eax

    test    edx, (1 << 25)
    jz      .no_sse
    mov     si, str_feat_sse
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.no_sse:
    test    edx, (1 << 26)
    jz      .no_sse2
    mov     si, str_feat_sse2
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.no_sse2:
    test    ecx, (1 << 28)
    jz      .done
    mov     si, str_feat_avx
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

.done:
    popa
    clc
    ret

payload_ivtdump:
    pusha
    push    es

    xor     ax, ax
    mov     es, ax

    mov     si, str_ivt_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     ax, [selected_idx]
    mov     bx, PAYLOAD_ARG_LEN
    mul     bx
    mov     si, payload_args
    add     si, ax
    cmp     byte [si], 0
    je      .default_count

    call    skip_spaces_si
    call    parse_decimal_si
    jc      .default_count
    cmp     ax, 0
    je      .default_count
    cmp     ax, 256
    ja      .default_count
    mov     [ivt_dump_count], ax
    jmp     .do_dump

.default_count:
    mov     word [ivt_dump_count], 16

.do_dump:
    xor     bx, bx
    mov     cx, [ivt_dump_count]

.row:
    push    cx
    push    bx

    mov     si, str_pfx_vec
    call    log_partial
    mov     ax, bx
    call    emit_hex_byte_inline

    mov     si, str_colon_sp
    call    log_partial

    mov     ax, [es:bx]
    call    emit_hex_word
    mov     si, str_colon
    call    log_partial
    mov     ax, [es:bx+2]
    call    emit_hex_word_nl

    pop     bx
    add     bx, 4
    pop     cx
    loop    .row

    pop     es
    popa
    clc
    ret

payload_memmap:
    pusha

    mov     si, str_memmap_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    call    sysinfo_e820
    jc      .e820_fail

    mov     cx, [e820_count]
    test    cx, cx
    jz      .e820_fail

    mov     si, str_e820_entries
    call    log_partial
    mov     ax, [e820_count]
    call    log_decimal
    call    emit_newline

    mov     bx, 0
    mov     di, e820_buf

.print_loop:
    cmp     bx, [e820_count]
    jge     .print_done

    push    bx
    push    di

    mov     si, str_e820_base
    call    log_partial
    mov     ax, [di + 2]
    call    emit_hex_word
    mov     ax, [di + 0]
    call    emit_hex_word

    mov     si, str_e820_len
    call    log_partial
    mov     ax, [di + 10]
    call    emit_hex_word
    mov     ax, [di + 8]
    call    emit_hex_word

    mov     si, str_e820_type
    call    log_partial

    mov     ax, [di + 16]
    cmp     ax, 1
    je      .type_usable
    cmp     ax, 2
    je      .type_reserved
    cmp     ax, 3
    je      .type_acpi
    cmp     ax, 4
    je      .type_acpi_nvs
    cmp     ax, 5
    je      .type_bad
    mov     si, str_e820_type_unk
    jmp     .type_done

.type_usable:
    mov     si, str_e820_type_use
    jmp     .type_done
.type_reserved:
    mov     si, str_e820_type_res
    jmp     .type_done
.type_acpi:
    mov     si, str_e820_type_acpi
    jmp     .type_done
.type_acpi_nvs:
    mov     si, str_e820_type_nvs
    jmp     .type_done
.type_bad:
    mov     si, str_e820_type_bad

.type_done:
    call    log_partial
    call    emit_newline

    pop     di
    pop     bx
    add     di, E820_ENTRY_SIZE
    inc     bx
    jmp     .print_loop

.print_done:
    popa
    clc
    ret

.e820_fail:
    mov     word [last_error], ERR_E820_FAIL
    mov     si, str_e820_fail
    call    log_error_msg

    call    sysinfo_conv_mem
    jc      .ram_fail

    mov     si, str_e820_fallback
    mov     bl, LOG_SLOT_WARN
    call    log_colored

    mov     si, str_ram_pfx
    call    log_partial
    mov     ax, [conv_mem_kb]
    call    log_decimal
    mov     si, str_kb
    mov     bl, LOG_SLOT_DIM
    call    log_colored

    popa
    clc
    ret

.ram_fail:
    mov     si, str_e820_no_mem
    call    log_error_msg
    popa
    stc
    ret

cmos_read:
    push    dx
    push    bx
    mov     bl, al
    or      al, 0x80
    mov     dx, 0x70
    out     dx, al
    mov     dx, 0x71
    in      al, dx
    mov     bh, al
    mov     dx, 0x70
    xor     al, al
    out     dx, al
    mov     al, bh
    pop     bx
    pop     dx
    ret

cmos_wait_update:
    push    cx
    mov     cx, 10000
.loop:
    mov     al, 0x0A
    call    cmos_read
    test    al, 0x80
    jz      .ok
    loop    .loop
    pop     cx
    stc
    ret
.ok:
    pop     cx
    clc
    ret

bcd_to_bin:
    push    bx
    mov     bl, al
    and     bl, 0x0F
    shr     al, 4
    mov     bh, 10
    mul     bh
    xor     bh, bh
    add     ax, bx
    pop     bx
    ret

cmos_normalize:
    push    bx
    test    byte [rtc_status], 0x04
    jnz     .done
    call    bcd_to_bin
.done:
    pop     bx
    ret

payload_cmos:
    pusha
    mov     si, str_rtc_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    call    cmos_wait_update
    jnc     .read
    mov     si, str_rtc_busy
    mov     bl, LOG_SLOT_WARN
    call    log_colored
.read:
    mov     al, 0x0B
    call    cmos_read
    mov     [rtc_status], al

    mov     al, 0x00
    call    cmos_read
    mov     [rtc_vals + 0], al
    mov     al, 0x02
    call    cmos_read
    mov     [rtc_vals + 1], al
    mov     al, 0x04
    call    cmos_read
    mov     [rtc_vals + 2], al
    mov     al, 0x07
    call    cmos_read
    mov     [rtc_vals + 3], al
    mov     al, 0x08
    call    cmos_read
    mov     [rtc_vals + 4], al
    mov     al, 0x09
    call    cmos_read
    mov     [rtc_vals + 5], al
    mov     al, 0x32
    call    cmos_read
    mov     [rtc_vals + 6], al

    mov     al, [rtc_vals + 0]
    call    cmos_normalize
    mov     [rtc_vals + 0], al
    mov     al, [rtc_vals + 1]
    call    cmos_normalize
    mov     [rtc_vals + 1], al
    mov     al, [rtc_vals + 2]
    mov     bl, al
    and     al, 0x7F
    call    cmos_normalize
    test    byte [rtc_status], 0x02
    jnz     .hour_ok
    cmp     al, 12
    jb      .hour_am
    sub     al, 12
.hour_am:
    test    bl, 0x80
    jz      .hour_ok
    add     al, 12
.hour_ok:
    mov     [rtc_vals + 2], al
    mov     al, [rtc_vals + 3]
    call    cmos_normalize
    mov     [rtc_vals + 3], al
    mov     al, [rtc_vals + 4]
    call    cmos_normalize
    mov     [rtc_vals + 4], al
    mov     al, [rtc_vals + 5]
    call    cmos_normalize
    mov     [rtc_vals + 5], al
    mov     al, [rtc_vals + 6]
    call    cmos_normalize
    cmp     al, 100
    jb      .cent_ok
    mov     al, 20
.cent_ok:
    mov     [rtc_vals + 6], al

    mov     si, str_rtc_date
    call    log_partial
    mov     al, [rtc_vals + 6]
    xor     ah, ah
    call    log_dec2
    mov     al, [rtc_vals + 5]
    xor     ah, ah
    call    log_dec2
    mov     si, str_dash
    call    log_partial
    mov     al, [rtc_vals + 4]
    xor     ah, ah
    call    log_dec2
    mov     si, str_dash
    call    log_partial
    mov     al, [rtc_vals + 3]
    xor     ah, ah
    call    log_dec2
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_rtc_time
    call    log_partial
    mov     al, [rtc_vals + 2]
    xor     ah, ah
    call    log_dec2
    mov     si, str_tight_colon
    call    log_partial
    mov     al, [rtc_vals + 1]
    xor     ah, ah
    call    log_dec2
    mov     si, str_tight_colon
    call    log_partial
    mov     al, [rtc_vals + 0]
    xor     ah, ah
    call    log_dec2
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    popa
    clc
    ret

pci_read32:
    push    dx
    mov     dx, 0xCF8
    out     dx, eax
    mov     dx, 0xCFC
    in      eax, dx
    pop     dx
    ret

payload_pci:
    pusha
    mov     si, str_pci_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     word [pci_count], 0
    mov     word [pci_bus], 0
.bus_loop:
    cmp     word [pci_bus], 16
    jae     .scan_done
    mov     byte [pci_dev], 0
.dev_loop:
    cmp     byte [pci_dev], 32
    jae     .next_bus
    mov     byte [pci_func], 0
.func_loop:
    cmp     byte [pci_func], 8
    jae     .next_dev

    mov     eax, 0x80000000
    xor     ebx, ebx
    mov     bx, [pci_bus]
    shl     ebx, 16
    or      eax, ebx
    xor     ebx, ebx
    mov     bl, [pci_dev]
    shl     ebx, 11
    or      eax, ebx
    xor     ebx, ebx
    mov     bl, [pci_func]
    shl     ebx, 8
    or      eax, ebx
    mov     [pci_base], eax
    call    pci_read32

    cmp     ax, 0xFFFF
    je      .next_func
    mov     [pci_vendor], ax
    shr     eax, 16
    mov     [pci_device], ax

    mov     eax, [pci_base]
    or      eax, 0x08
    call    pci_read32
    mov     ebx, eax
    shr     ebx, 24
    mov     [pci_class], bl
    mov     ebx, eax
    shr     ebx, 16
    mov     [pci_subclass], bl

    mov     si, str_pci_pfx
    call    log_partial
    mov     al, [pci_bus]
    call    emit_hex_byte_inline
    mov     si, str_pci_colon
    call    log_partial
    mov     al, [pci_dev]
    call    emit_hex_byte_inline
    mov     si, str_pci_dot
    call    log_partial
    mov     al, [pci_func]
    call    emit_hex_byte_inline
    mov     si, str_pci_space
    call    log_partial
    mov     ax, [pci_vendor]
    call    emit_hex_word
    mov     si, str_pci_colon
    call    log_partial
    mov     ax, [pci_device]
    call    emit_hex_word
    mov     si, str_pci_class
    call    log_partial
    mov     al, [pci_class]
    call    emit_hex_byte_inline
    mov     si, str_pci_colon
    call    log_partial
    mov     al, [pci_subclass]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    inc     word [pci_count]
    cmp     word [pci_count], 24
    jae     .limit

.next_func:
    inc     byte [pci_func]
    jmp     .func_loop
.next_dev:
    inc     byte [pci_dev]
    jmp     .dev_loop
.next_bus:
    inc     word [pci_bus]
    jmp     .bus_loop

.scan_done:
    cmp     word [pci_count], 0
    jne     .done
    mov     si, str_pci_none
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    jmp     .done
.limit:
    mov     si, str_pci_limit
    mov     bl, LOG_SLOT_WARN
    call    log_colored
.done:
    popa
    clc
    ret

ata_wait_ready:
    mov     dx, 0x1F7
    mov     cx, 0xFFFF
.loop:
    in      al, dx
    cmp     al, 0xFF
    je      .fail
    test    al, 0x80
    jnz     .next
    test    al, 0x01
    jnz     .fail
    test    al, 0x08
    jnz     .ok
.next:
    loop    .loop
.fail:
    stc
    ret
.ok:
    clc
    ret

ata_extract_string:
    push    di
    push    si
    push    cx
    mov     bx, di
.copy:
    mov     al, [si + 1]
    mov     [di], al
    inc     di
    mov     al, [si]
    mov     [di], al
    inc     di
    add     si, 2
    loop    .copy
    cmp     di, bx
    je      .term
    cmp     byte [di - 1], ' '
    jne     .term
    dec     di
    jmp     .copy_trim
.copy_trim:
    cmp     di, bx
    je      .term
    cmp     byte [di - 1], ' '
    jne     .term
    dec     di
    jmp     .copy_trim
.term:
    mov     byte [di], 0
    pop     cx
    pop     si
    pop     di
    ret

payload_ata:
    pusha
    mov     si, str_ata_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     dx, 0x1F6
    mov     al, 0xA0
    out     dx, al
    mov     dx, 0x3F6
    in      al, dx
    in      al, dx
    in      al, dx
    in      al, dx
    mov     dx, 0x1F2
    xor     al, al
    out     dx, al
    mov     dx, 0x1F3
    out     dx, al
    mov     dx, 0x1F4
    out     dx, al
    mov     dx, 0x1F5
    out     dx, al
    mov     dx, 0x1F7
    mov     al, 0xEC
    out     dx, al
    mov     dx, 0x1F7
    in      al, dx
    test    al, al
    jz      .fail
    mov     dx, 0x1F4
    in      al, dx
    mov     bl, al
    mov     dx, 0x1F5
    in      al, dx
    or      al, bl
    jnz     .fail
    call    ata_wait_ready
    jc      .fail

    push    es
    push    ds
    pop     es
    mov     di, ata_buf
    mov     cx, 256
    mov     dx, 0x1F0
    cld
    rep     insw
    pop     es

    mov     si, ata_buf + 54
    mov     di, ata_text
    mov     cx, 20
    call    ata_extract_string
    mov     si, str_ata_model
    call    log_partial
    cmp     byte [ata_text], 0
    jne     .model_ok
    mov     si, str_ata_none
    jmp     .model_out
.model_ok:
    mov     si, ata_text
.model_out:
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     si, ata_buf + 20
    mov     di, ata_text
    mov     cx, 10
    call    ata_extract_string
    mov     si, str_ata_serial
    call    log_partial
    cmp     byte [ata_text], 0
    jne     .serial_ok
    mov     si, str_ata_none
    jmp     .serial_out
.serial_ok:
    mov     si, ata_text
.serial_out:
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     si, str_ata_lba
    call    log_partial
    mov     ax, [ata_buf + 122]
    call    emit_hex_word
    mov     ax, [ata_buf + 120]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.fail:
    mov     si, str_ata_fail
    call    log_error_msg
    popa
    stc
    ret

payload_a20:
    pusha
    mov     si, str_a20_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    call    sysinfo_check_a20
    jc      .cur_off
    mov     si, str_a20_en
    jmp     .cur_out
.cur_off:
    mov     si, str_a20_dis
.cur_out:
    push    si
    mov     si, str_a20_cur
    call    log_partial
    pop     si
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     dx, 0x92
    in      al, dx
    mov     [a20_orig], al
    push    ax
    and     al, 0xFD
    out     dx, al
    pop     ax

    call    sysinfo_check_a20
    jc      .dis_ok
    mov     si, str_a20_nochange
    jmp     .dis_out
.dis_ok:
    mov     si, str_a20_ok
.dis_out:
    push    si
    mov     si, str_a20_disline
    call    log_partial
    pop     si
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     dx, 0x92
    mov     al, [a20_orig]
    or      al, 0x02
    out     dx, al

    call    sysinfo_check_a20
    jc      .en_fail
    mov     si, str_a20_ok
    jmp     .en_out
.en_fail:
    mov     si, str_a20_nochange
.en_out:
    push    si
    mov     si, str_a20_enline
    call    log_partial
    pop     si
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     dx, 0x92
    mov     al, [a20_orig]
    out     dx, al

    call    sysinfo_check_a20
    jc      .final_off
    mov     si, str_a20_en
    jmp     .final_out
.final_off:
    mov     si, str_a20_dis
.final_out:
    push    si
    mov     si, str_a20_finalline
    call    log_partial
    pop     si
    mov     bl, LOG_SLOT_ACCENT
    call    log_colored
    popa
    clc
    ret

payload_smbios:
    pusha
    push    es
    mov     si, str_smbios_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     ax, 0xF000
    mov     es, ax
    xor     bx, bx
    mov     cx, 0x1000
.scan:
    cmp     word [es:bx], 0x535F
    jne     .next
    cmp     word [es:bx + 2], 0x5F4D
    je      .found2
    cmp     word [es:bx + 2], 0x334D
    jne     .next
    cmp     byte [es:bx + 4], 0x5F
    je      .found3
.next:
    add     bx, 16
    loop    .scan
    pop     es
    mov     si, str_smbios_none
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret
.found2:
    mov     byte [smbios_kind], 2
    jmp     .found
.found3:
    mov     byte [smbios_kind], 3
.found:
    mov     word [smbios_seg], 0xF000
    mov     [smbios_off], bx
    mov     ax, [smbios_seg]
    mov     es, ax
    mov     bx, [smbios_off]
    cmp     byte [smbios_kind], 2
    jne     .parse3
    mov     al, [es:bx + 6]
    mov     [smbios_major], al
    mov     al, [es:bx + 7]
    mov     [smbios_minor], al
    mov     ax, [es:bx + 0x16]
    mov     [smbios_len], ax
    mov     ax, [es:bx + 0x18]
    mov     [smbios_addr_lo], ax
    mov     ax, [es:bx + 0x1A]
    mov     [smbios_addr_hi], ax
    mov     cl, [es:bx + 5]
    jmp     .checksum
.parse3:
    mov     al, [es:bx + 7]
    mov     [smbios_major], al
    mov     al, [es:bx + 8]
    mov     [smbios_minor], al
    mov     ax, [es:bx + 0x0C]
    mov     [smbios_len], ax
    mov     ax, [es:bx + 0x10]
    mov     [smbios_addr_lo], ax
    mov     ax, [es:bx + 0x12]
    mov     [smbios_addr_hi], ax
    mov     cl, [es:bx + 6]
.checksum:
    xor     ch, ch
    xor     dl, dl
    mov     si, bx
.sum_loop:
    test    cx, cx
    jz      .sum_done
    mov     al, [es:si]
    add     dl, al
    inc     si
    dec     cx
    jmp     .sum_loop
.sum_done:
    mov     byte [smbios_checksum_ok], 0
    test    dl, dl
    jnz     .sum_out
    mov     byte [smbios_checksum_ok], 1
.sum_out:
    pop     es

    mov     si, str_smbios_anchor
    call    log_partial
    cmp     byte [smbios_kind], 2
    jne     .anchor3
    mov     si, str_smbios_sm
    jmp     .anchor_go
.anchor3:
    mov     si, str_smbios_sm3
.anchor_go:
    call    log_partial
    mov     si, str_smbios_at
    call    log_partial
    mov     ax, [smbios_seg]
    call    emit_hex_word
    mov     si, str_pci_colon
    call    log_partial
    mov     ax, [smbios_off]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_smbios_ver
    call    log_partial
    mov     al, [smbios_major]
    xor     ah, ah
    call    log_decimal
    mov     si, str_pci_dot
    call    log_partial
    mov     al, [smbios_minor]
    xor     ah, ah
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_smbios_table
    call    log_partial
    mov     ax, [smbios_addr_hi]
    call    emit_hex_word
    mov     ax, [smbios_addr_lo]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_smbios_length
    call    log_partial
    mov     ax, [smbios_len]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_smbios_sum
    call    log_partial
    cmp     byte [smbios_checksum_ok], 0
    je      .sum_bad
    mov     si, str_a20_ok
    mov     bl, LOG_SLOT_SUCCESS
    jmp     .sum_print
.sum_bad:
    mov     si, str_smbios_bad
    mov     bl, LOG_SLOT_WARN
.sum_print:
    call    log_colored
    popa
    clc
    ret

acpi_sig_at:
    cmp     word [es:bx], 0x5352
    jne     .no
    cmp     word [es:bx + 2], 0x2044
    jne     .no
    cmp     word [es:bx + 4], 0x5450
    jne     .no
    cmp     word [es:bx + 6], 0x2052
    jne     .no
    clc
    ret
.no:
    stc
    ret

payload_acpi:
    pusha
    push    es
    mov     si, str_acpi_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    xor     ax, ax
    mov     es, ax
    mov     ax, [es:0x040E]
    mov     [acpi_eseg], ax
    test    ax, ax
    jz      .scan_bios
    mov     es, ax
    xor     bx, bx
    mov     cx, 64
.ebda_loop:
    call    acpi_sig_at
    jnc     .found
    add     bx, 16
    loop    .ebda_loop
.scan_bios:
    mov     ax, 0xF000
    mov     es, ax
    xor     bx, bx
    mov     cx, 0x1000
.bios_loop:
    call    acpi_sig_at
    jnc     .found
    add     bx, 16
    loop    .bios_loop
    pop     es
    mov     si, str_acpi_none
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret
.found:
    mov     ax, es
    mov     [acpi_seg], ax
    mov     [acpi_off], bx
    mov     ax, [acpi_seg]
    mov     es, ax
    mov     bx, [acpi_off]

    xor     dl, dl
    mov     cx, 20
    mov     si, bx
.sum_loop:
    mov     al, [es:si]
    add     dl, al
    inc     si
    loop    .sum_loop
    mov     byte [acpi_sum_ok], 0
    test    dl, dl
    jnz     .sum_done
    mov     byte [acpi_sum_ok], 1
.sum_done:

    mov     al, [es:bx + 15]
    mov     [acpi_rev], al
    mov     ax, [es:bx + 16]
    mov     [acpi_rsdt_lo], ax
    mov     ax, [es:bx + 18]
    mov     [acpi_rsdt_hi], ax
    mov     ax, [es:bx + 24]
    mov     [acpi_xsdt_lo], ax
    mov     ax, [es:bx + 26]
    mov     [acpi_xsdt_lo + 2], ax
    mov     ax, [es:bx + 28]
    mov     [acpi_xsdt_hi], ax
    mov     ax, [es:bx + 30]
    mov     [acpi_xsdt_hi + 2], ax

    mov     di, acpi_oem
    mov     cx, 6
    mov     si, bx
    add     si, 9
.copy_oem:
    mov     al, [es:si]
    mov     [di], al
    inc si
    inc di
    loop    .copy_oem
    mov     byte [di], 0
.trim_oem:
    cmp     di, acpi_oem
    je      .oem_done
    cmp     byte [di - 1], ' '
    jne     .oem_done
    dec     di
    mov     byte [di], 0
    jmp     .trim_oem
.oem_done:
    pop     es

    mov     si, str_acpi_found
    call    log_partial
    mov     ax, [acpi_seg]
    call    emit_hex_word
    mov     si, str_pci_colon
    call    log_partial
    mov     ax, [acpi_off]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_acpi_rev
    call    log_partial
    mov     al, [acpi_rev]
    xor     ah, ah
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_acpi_oem_line
    call    log_partial
    mov     si, acpi_oem
    mov     bl, LOG_SLOT_BRIGHT
    call    log_colored

    mov     si, str_acpi_rsdt
    call    log_partial
    mov     ax, [acpi_rsdt_hi]
    call    emit_hex_word
    mov     ax, [acpi_rsdt_lo]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    cmp     byte [acpi_rev], 2
    jb      .no_xsdt
    mov     si, str_acpi_xsdt
    call    log_partial
    mov     ax, [acpi_xsdt_hi + 2]
    call    emit_hex_word
    mov     ax, [acpi_xsdt_hi]
    call    emit_hex_word
    mov     ax, [acpi_xsdt_lo + 2]
    call    emit_hex_word
    mov     ax, [acpi_xsdt_lo]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
.no_xsdt:
    mov     si, str_acpi_sum
    call    log_partial
    cmp     byte [acpi_sum_ok], 0
    je      .sum_bad
    mov     si, str_a20_ok
    mov     bl, LOG_SLOT_SUCCESS
    jmp     .sum_out
.sum_bad:
    mov     si, str_smbios_bad
    mov     bl, LOG_SLOT_WARN
.sum_out:
    call    log_colored
    popa
    clc
    ret

payload_pit:
    pusha
    mov     si, str_pit_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     dx, 0x20
    mov     al, 0x0A
    out     dx, al
    in      al, dx
    mov     [pit_irr], al
    mov     dx, 0x20
    mov     al, 0x0B
    out     dx, al
    in      al, dx
    mov     [pit_isr], al
    mov     dx, 0x21
    in      al, dx
    mov     [pit_imr], al

    mov     dx, 0xA0
    mov     al, 0x0A
    out     dx, al
    in      al, dx
    mov     [pit_sirr], al
    mov     dx, 0xA0
    mov     al, 0x0B
    out     dx, al
    in      al, dx
    mov     [pit_sisr], al
    mov     dx, 0xA1
    in      al, dx
    mov     [pit_simr], al

    mov     dx, 0x43
    mov     al, 0x00
    out     dx, al
    mov     dx, 0x40
    in      al, dx
    mov     bl, al
    in      al, dx
    mov     bh, al
    mov     [pit_ch0], bx

    mov     dx, 0x43
    mov     al, 0x80
    out     dx, al
    mov     dx, 0x42
    in      al, dx
    mov     bl, al
    in      al, dx
    mov     bh, al
    mov     [pit_ch2], bx

    mov     dx, 0x61
    in      al, dx
    mov     [pit_port61], al

    mov     si, str_pit_m
    call    log_partial
    mov     si, str_pit_imr
    call    log_partial
    mov     al, [pit_imr]
    call    emit_hex_byte_inline
    mov     si, str_pit_irr
    call    log_partial
    mov     al, [pit_irr]
    call    emit_hex_byte_inline
    mov     si, str_pit_isr
    call    log_partial
    mov     al, [pit_isr]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_pit_s
    call    log_partial
    mov     si, str_pit_imr
    call    log_partial
    mov     al, [pit_simr]
    call    emit_hex_byte_inline
    mov     si, str_pit_irr
    call    log_partial
    mov     al, [pit_sirr]
    call    emit_hex_byte_inline
    mov     si, str_pit_isr
    call    log_partial
    mov     al, [pit_sisr]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_pit_ch0
    call    log_partial
    mov     ax, [pit_ch0]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_pit_ch2
    call    log_partial
    mov     ax, [pit_ch2]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored

    mov     si, str_pit_61
    call    log_partial
    mov     al, [pit_port61]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret

payload_keyboard:
    pusha
    mov     si, str_kbd_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     dx, 0x64
    in      al, dx
    mov     [kbd_status], al
    mov     si, str_kbd_stat
    call    log_partial
    mov     al, [kbd_status]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_kbd_buf
    call    log_partial
    test    byte [kbd_status], 0x01
    jz      .buf_empty
    mov     dx, 0x60
    in      al, dx
    mov     [kbd_data], al
    mov     si, str_kbd_data
    call    log_partial
    mov     al, [kbd_data]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    jmp     .check_err
.buf_empty:
    mov     si, str_kbd_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
.check_err:
    mov     si, str_kbd_err
    call    log_partial
    mov     al, [kbd_status]
    and     al, 0xC0
    jz      .no_err
    mov     si, str_kbd_errset
    call    log_partial
    mov     al, [kbd_status]
    and     al, 0xC0
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret
.no_err:
    mov     si, str_kbd_errnone
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret

spk_delay:
    mov     cx, 0x0100
.outer:
    mov     dx, 0xFFFF
.inner:
    dec     dx
    jnz     .inner
    loop    .outer
    ret

payload_speaker:
    pusha
    mov     si, str_spk_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     dx, 0x61
    in      al, dx
    mov     [spk_port], al
    mov     si, str_spk_p61
    call    log_partial
    mov     al, [spk_port]
    call    emit_hex_byte_inline
    mov     si, str_spk_arrow
    call    log_partial
    mov     dx, 0x43
    mov     al, 0xB6
    out     dx, al
    mov     dx, 0x42
    mov     al, 0xA9
    out     dx, al
    mov     al, 0x04
    out     dx, al
    mov     dx, 0x61
    mov     al, [spk_port]
    or      al, 0x03
    out     dx, al
    in      al, dx
    mov     [spk_on], al
    mov     al, [spk_on]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    call    spk_delay
    mov     dx, 0x61
    mov     al, [spk_port]
    out     dx, al
    mov     si, str_spk_div
    call    log_partial
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_spk_beep
    call    log_partial
    mov     al, [spk_on]
    and     al, 0x03
    cmp     al, 0x03
    jne     .fail
    mov     si, str_spk_ok
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.fail:
    mov     si, str_spk_bad
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret

payload_vga:
    pusha
    mov     si, str_vga_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     ah, 0x0F
    int     0x10
    mov     [vga_mode], al
    mov     [vga_cols], ah
    mov     [vga_page], bh
    mov     ah, 0x03
    mov     bh, [vga_page]
    int     0x10
    mov     [vga_row], dh
    mov     [vga_col], dl
    mov     [vga_shape], cx
    push    es
    mov     ax, VGA_SEG
    mov     es, ax
    mov     ax, [es:3998]
    mov     [vga_saved], ax
    mov     ax, 0x075A
    mov     [es:3998], ax
    mov     ax, [es:3998]
    cmp     ax, 0x075A
    sete    byte [vga_ok]
    mov     ax, [vga_saved]
    mov     [es:3998], ax
    pop     es
    mov     si, str_vga_mode
    call    log_partial
    mov     al, [vga_mode]
    call    emit_hex_byte_inline
    mov     si, str_vga_cols
    call    log_partial
    mov     al, [vga_cols]
    xor     ah, ah
    call    log_decimal
    mov     si, str_vga_page
    call    log_partial
    mov     al, [vga_page]
    xor     ah, ah
    call    log_decimal
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_vga_cursor
    call    log_partial
    mov     al, [vga_row]
    xor     ah, ah
    call    log_decimal
    mov     si, str_vga_comma
    call    log_partial
    mov     al, [vga_col]
    xor     ah, ah
    call    log_decimal
    mov     si, str_vga_shape
    call    log_partial
    mov     ax, [vga_shape]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_vga_vram
    call    log_partial
    cmp     byte [vga_ok], 0
    je      .vram_fail
    mov     si, str_vga_pass
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.vram_fail:
    mov     si, str_vga_fail
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret

payload_serial:
    pusha
    mov     si, str_ser_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     byte [ser_ok], 0
    mov     dx, 0x3FC
    in      al, dx
    mov     [ser_mcr], al
    and     al, 0x0F
    or      al, 0x10
    mov     [ser_loop], al
    mov     dx, 0x3FC
    out     dx, al
    mov     cx, 16
.drain:
    mov     dx, 0x3FD
    in      al, dx
    test    al, 0x01
    jz      .drain_done
    mov     dx, 0x3F8
    in      al, dx
    loop    .drain
.drain_done:
    mov     cx, 0xFFFF
.wait_tx:
    mov     dx, 0x3FD
    in      al, dx
    test    al, 0x20
    jnz     .tx_ready
    loop    .wait_tx
    jmp     .restore
.tx_ready:
    mov     dx, 0x3F8
    mov     al, 0xA5
    out     dx, al
    mov     cx, 0xFFFF
.wait_rx:
    mov     dx, 0x3FD
    in      al, dx
    test    al, 0x01
    jnz     .rx_ready
    loop    .wait_rx
    jmp     .restore
.rx_ready:
    mov     dx, 0x3F8
    in      al, dx
    mov     [ser_rx], al
    cmp     al, 0xA5
    jne     .restore
    mov     byte [ser_ok], 1
.restore:
    mov     dx, 0x3FC
    mov     al, [ser_mcr]
    out     dx, al
    mov     si, str_ser_mcr
    call    log_partial
    mov     al, [ser_mcr]
    call    emit_hex_byte_inline
    mov     si, str_ser_arrow
    call    log_partial
    mov     al, [ser_loop]
    call    emit_hex_byte_inline
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_ser_loopline
    call    log_partial
    cmp     byte [ser_ok], 0
    je      .fail
    mov     si, str_ser_pass
    call    log_partial
    mov     al, [ser_rx]
    call    emit_hex_byte_inline
    mov     si, str_ser_close
    call    log_partial
    mov     si, str_empty
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.fail:
    mov     si, str_ser_fail
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret

payload_random:
    pusha
    mov     si, str_rnd_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     byte [rnd_tsc_ok], 0
    xor     eax, eax
    cpuid
    test    eax, eax
    jz      .no_cpuid
    mov     eax, 1
    cpuid
    test    edx, 0x10
    jz      .no_cpuid
    mov     byte [rnd_tsc_ok], 1
.no_cpuid:
    mov     word [rnd_idx], 0
.sample_loop:
    mov     dx, 0x43
    mov     al, 0x00
    out     dx, al
    mov     dx, 0x40
    in      al, dx
    mov     bl, al
    in      al, dx
    mov     bh, al
    mov     al, 0x00
    call    cmos_read
    xor     ah, ah
    xor     bx, ax
    cmp     byte [rnd_tsc_ok], 0
    je      .no_tsc
    rdtsc
    xor     eax, edx
    xor     ax, bx
    jmp     .store
.no_tsc:
    mov     ax, bx
.store:
    mov     bx, [rnd_idx]
    shl     bx, 1
    mov     [rnd_samples + bx], ax
    inc     word [rnd_idx]
    cmp     word [rnd_idx], 8
    jb      .sample_loop
    mov     ax, [rnd_samples]
    mov     word [rnd_varied], 0
    mov     cx, 1
.cmp_loop:
    mov     bx, cx
    shl     bx, 1
    cmp     [rnd_samples + bx], ax
    jne     .varied
    inc     cx
    cmp     cx, 8
    jb      .cmp_loop
    jmp     .print
.varied:
    mov     word [rnd_varied], 1
.print:
    mov     si, str_rnd_tsc
    call    log_partial
    cmp     byte [rnd_tsc_ok], 0
    je      .tsc_off
    mov     si, str_rnd_yes
    jmp     .tsc_out
.tsc_off:
    mov     si, str_rnd_no
.tsc_out:
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_rnd_sample
    call    log_partial
    mov     ax, [rnd_samples]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_rnd_ent
    call    log_partial
    cmp     word [rnd_varied], 0
    je      .stuck
    mov     si, str_rnd_pass
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    popa
    clc
    ret
.stuck:
    mov     si, str_rnd_stuck
    mov     bl, LOG_SLOT_WARN
    call    log_colored
    popa
    clc
    ret

payload_paging:
    pusha
    mov     si, str_pg_hdr
    mov     bl, LOG_SLOT_SUCCESS
    call    log_colored
    mov     eax, cr0
    mov     [pg_cr0], eax
    mov     word [pg_cr4], 0
    mov     word [pg_cr4 + 2], 0
    mov     byte [pg_cr4_ok], 0
    xor     eax, eax
    cpuid
    test    eax, eax
    jz      .print
    mov     eax, 1
    cpuid
    mov     [pg_edx], edx
    mov     ecx, eax
    shr     ecx, 8
    and     ecx, 0x0F
    cmp     ecx, 5
    jb      .print
    mov     eax, cr4
    mov     [pg_cr4], eax
    mov     byte [pg_cr4_ok], 1
.print:
    mov     si, str_pg_cr0
    call    log_partial
    mov     ax, [pg_cr0 + 2]
    call    emit_hex_word
    mov     ax, [pg_cr0]
    call    emit_hex_word
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_pg_cr4
    call    log_partial
    cmp     byte [pg_cr4_ok], 0
    je      .cr4_na
    mov     ax, [pg_cr4 + 2]
    call    emit_hex_word
    mov     ax, [pg_cr4]
    call    emit_hex_word
    jmp     .cr4_done
.cr4_na:
    mov     si, str_pg_na
    call    log_partial
.cr4_done:
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_pg_pgbit
    call    log_partial
    test    word [pg_cr0 + 2], 0x8000
    jnz     .pg_on
    mov     si, str_pg_off
    jmp     .pg_done
.pg_on:
    mov     si, str_pg_on
.pg_done:
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    mov     si, str_pg_feat
    call    log_partial
    mov     si, str_pg_pse
    call    log_partial
    test    word [pg_edx], 0x0008
    jz      .pse0
    mov     si, str_pg_one
    jmp     .pse1
.pse0:
    mov     si, str_pg_zero
.pse1:
    call    log_partial
    mov     si, str_pg_pae
    call    log_partial
    test    word [pg_edx], 0x0040
    jz      .pae0
    mov     si, str_pg_one
    jmp     .pae1
.pae0:
    mov     si, str_pg_zero
.pae1:
    call    log_partial
    mov     si, str_pg_pge
    call    log_partial
    test    word [pg_edx], 0x2000
    jz      .pge0
    mov     si, str_pg_one
    jmp     .pge1
.pge0:
    mov     si, str_pg_zero
.pge1:
    call    log_partial
    mov     si, str_pg_pse36
    call    log_partial
    test    word [pg_edx + 2], 0x0002
    jz      .pse360
    mov     si, str_pg_one
    jmp     .pse361
.pse360:
    mov     si, str_pg_zero
.pse361:
    call    log_partial
    mov     si, str_empty
    mov     bl, LOG_SLOT_NORMAL
    call    log_colored
    popa
    clc
    ret

%endif
