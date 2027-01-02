# changelog

all notable changes to ironshell-x86 are documented in this file.

---

## [2.2.1] - hibrit motor ve canli kokpit

bu surumde 16 bit real mode kabuk ve 21 payload aynen korunurken yanina 32 bit ring 3 calisma motoru canli kokpit mini assembler ve zaman yolculugu eklendi

### eklenenler

- mode komutu ile rm16 ve pm32 arasinda gecis yapilabiliyor
- pm32 modunda raw step trace regs disasm asm ve poke 32 bit baglamda calisiyor
- ring 3 shellcode icin gdt idt tss ve kimlik eslemeli sayfalama kuruluyor
- cpuid ile pae ve nx varsa etkinlestiriliyor yoksa nx unavailable p5 legacy paging ve wx partial raporu yaziliyor
- page fault general protection invalid opcode ve divide hatalari yakalanip 16 bit kabuga guvenli donuluyor
- dort bolmeli canli kokpit eklendi solda canli disassembly ve editor sag ustte degisen yazmaclarin vurgulandigi panel sag altta stack hex ve log gorunumu var
- tab ile payload listesine gecis f2 ile alt gorunum degistirme f3 ile log buyutme f7 ve f8 ile step eklendi
- tablo tabanli tek gecisli mini assembler eklendi mov push pop xchg lea nop add sub inc dec xor and or cmp test jmp je jz jne jnz call ret int komutlarini destekliyor
- asm komutu once gecici tampona encode ediyor hata olursa hedef bellege hic yazmiyor
- zaman yolculugu icin 32 adimlik dongusel snapshot tamponu eklendi
- her adimda 4 kb shellcode sayfasi ve 4 kb kullanici stack sayfasi ile yazmac durumu e820 ile dogrulanan 1 mb uzeri bellege kaydediliyor
- her snapshot erisiminde a20 kontrol edilip gerekirse yeniden aciliyor ve unreal mode segment limitleri tazeleniyor
- undo komutu bellek yazmaclar ve calisma modunu geri yukluyor
- bpb tabanli modul tablosu ve 256 sektorluk reserved alan eklendi
- loader modul tablosundan okuma yapiyor fat surucusu tum ofsetleri bpb alanlarindan hesapliyor
- pm32 asm ve snap modulleri eklendi boyut ve checksum kontrolleri guncellendi
- seri testler yeni mod komutlari assembler snapshot ve 32 bit hata akislari icin genisletildi

### degisenler

- disk yerlesimi 256 reserved sektor ve yeni modul sektorlerine tasindi
- kokpit 80x25 icinde 45 sutun sol panel ve 35 sutun sag panel kullanacak sekilde yenilendi
- baslik cubugunda ironshell-x86 markasi one cikarildi
- 32 bit disassembler cikitisi 32 bit yazmac adlariyla duzeltildi
- nx raporu p5 icin dogru ifadelerle guncellendi

### duzeltilenler

- 32 bit yazmac adlarinin yanlis tablo adimiyla bozuk yazdirilmasi duzeltildi
- assembler tampon temizliginin yanlis segmenti hedeflemesi duzeltildi

## [2.2.1] - previous

### added

- added fat12 delete rename copy df and mkdir commands plus subdirectory path resolution
- added a fat stream writer with overwrite support for save logsave and cp
- added runscript and echo shell commands
- added step regs break and trace shellcode debugger commands
- added keyboard speaker vga serial random and paging payloads
- added hash search and diff memory analysis commands
- added grep and logsave log commands and normal and bright filter modes
- bumped version strings and readme references to 2.2.1
- sandbox command now accepts policy score and reset subcommands
- policy changes and score resets are reported in the execution log
- execution log lines are mirrored to com1 for headless debugging
- shell input accepts commands from com1 as well as the keyboard
- the shell prompt is mirrored to com1 so serial sessions stay delimited
- fixed an unbalanced es pop in the smbios payload
- added a serial integration test suite and a make test target
- added a raw shell command that executes injected shellcode via the sandbox
- loader now enables the a20 gate before loading the remaining modules
- serial output now uses a bounded transmit wait instead of spinning forever
- status bar now shows live policy score theme filter and payload selection
- tab completion now fills unique shell command prefixes
- disk image now carries a fat12 bpb and reserved boot and module sectors
- added fat12 sector reads and an ls command for the root directory
- build now places sample HELLO.TXT and RET.BIN files in the fat12 root
- added a cat command that follows fat12 cluster chains and prints text files
- added a load command that copies a fat12 file into the shellcode area
- sandbox opcode scan now uses the disassembler length decoder
- payload execution now installs cpu exception handlers and recovers to the shell
- loader verifies 16 bit checksums of all modules before transferring control
- added a save command that allocates fat12 clusters and writes files to disk
- poke fill and loadhex commands write bytes into physical memory
- sandbox stats and log commands expose counters and recorded violations
- sandbox scan now records io port access and blocks more privileged opcodes
- added a 16 bit disassembler module and the disasm shell command
- added a cmos payload that reads and prints the real time clock
- added a pci payload that scans configuration space and lists devices
- added an ata payload that reads model serial and lba fields with identify
- added an a20 payload that toggles the gate and reports wrap around state
- added an smbios payload that locates and validates the entry point
- added an acpi payload that locates and checks the rsdp signature
- added a pic pit payload that reports interrupt masks and timer counts
- expanded the stage2 load region to 64k and moved following modules to new lba sectors
- ivt snapshot and restore preserve the caller interrupt flag state

## [2.1.8] - previous

this release was mostly about fixing structural issues and hardening the sandbox environment. the old code was getting too big in single files and memory blocks were overlapping. we split everything up to enforce strict boundaries between subsystems.

### added

- refactored the source code into dedicated directories: boot/, config/, core/, lib/, and ui/. this replaces the old flat layout and makes isolated testing much easier.
- created config/memory.asm, config/errors.asm, and config/policies.asm to centralize memory addresses and error codes. this eliminates scattered hardcoded values across the codebase.
- implemented a serial debug module in lib/serial.asm. it allows printf-style debugging via com1 using qemu's -serial stdio flag, which is helpful for tracing execution without attaching gdb.
- added lba extended read support for disk operations inside lib/disk.asm.
- rewrote the stage1.asm boot sector to use lba (ah=42h) instead of the legacy chs method. it now includes a 3-attempt retry loop and resets the disk controller on failure.
- added cli and sti to the sandbox opcode scanner hard block list so payloads cannot disable interrupts anymore.
- added a semantic log color slot table. log lines now store which theme slot they belong to instead of a raw vga attribute, filters keep matching the right category under every theme and existing lines get recolored when the theme changes.
- added proper ds, es, ss and sp integrity reporting in sandbox post execution. sp mismatches are detected in stage2 and passed to the sandbox so the score drops once per real violation.
- added qemu verification for the full shell, all 15 payloads, theme switching, filtering and log buffer stress.

### changed

- relocated stage2.asm from 0x8000 to 0x10000 (segment 0x1000). the previous address was overlapping directly with the sandbox (0x9000), theme (0xb000), and filter (0xc000) modules, causing data corruption.
- hardened the sandbox significantly. the ivt snapshot and restore routines now wrap write operations in cli and sti. this prevents a hardware interrupt from crashing the system mid-rewrite.
- increased the opcode scan depth from 128 to 512 bytes. strict hard-blocks were also added for hlt, wrmsr, rdmsr, and lgdt regardless of the active policy.
- the register integrity check now verifies es and sp post-execution, in addition to ds and ss.
- theme.asm, filter.asm, and sandbox.asm now expose their functions through stable jmp near api tables. cross-segment calls use call far and retf, which is cleaner than hardcoding specific offsets.
- updated the makefile to validate binary sizes. for instance, stage1.bin must be exactly 512 bytes, or the build will abort. it also prints the sector counts for every generated module.
- cleaned up autosetup.sh to locate the root makefile directly, removing the recursive find scans.
- moved core/ivt.asm include in sandbox.asm to the end so sandbox_api sits at 0x9000 again, and changed all module jump table entries to strict near 3 byte jumps so stage2 pointers match exactly.
- shifted the disk layout to stop loader and stage2 from sharing sectors. loader sits at lba 1-4, stage2 at lba 5-68, sandbox at 69-84, theme at 85-86 and filter at 87-88.
- reduced sandbox log_max from 64 to 20 and capped sandbox.bin at 4096 bytes so the sandbox ends before the shellcode region at 0xa000.
- wrapped theme, filter and sandbox api access so each module runs with ds=0 without touching the caller segment, and moved far pointer calls to cs relative addresses.
- changed payload name length to 48 and trimmed the payload description strings so target and list lines fit in the log panel.
- rewrote the logging flow around a single open line state. log_colored, log_partial and emit_newline now all agree on which line is being written and new lines are only created when needed.
- updated the makefile to print real module sizes and fail sandbox builds over 4096 bytes.
- updated readme version history, file tree paths and changelog link, and bumped all version strings and the scheme asset to v2.1.8.

### removed

- removed the monolithic stage2.asm file. the tui logic now resides in ui/, and the payload logic is in core/.
- removed hardcoded offset calls such as theme_base + 42. all module communication now goes through the api jump tables.
- cleaned up dead code, orphaned color blocks, and obsolete shadow variables left over from previous iterations.

### fixed

- fixed a critical race condition in the ivt auto-restore routine. previously, a hardware interrupt firing during the table rewrite could lock up the system.
- fixed stack corruption in payload_memwalk caused by an unbalanced bx increment.
- fixed the command history bug in ui/input.asm. the di pointer was miscalculated after a scasb operation, corrupting strings when scrolling up or down.
- fixed stage1.asm drive number handling by saving dl to a dedicated memory location before any bios call could clobber it.
- fixed stage2 not assembling because max_payloads, payload_name_len and payload_arg_len were missing from config/policies.asm.
- fixed loader.asm and stage2.asm starting in the middle of included helper code instead of their real entry points. stage2 now has an entry jump at offset 0 and lib/disk.asm is included at the end of loader.asm.
- fixed sandbox, theme and filter api pointers pointing at the wrong jump table entries because nasm emitted 2 byte short jumps for jmp near entries.
- fixed theme and filter calls reading their own data with the wrong ds segment, which made themes and filters do nothing before.
- fixed sysinfo_check_a20 running with the stage2 ds value, testing the wrong address and returning the a20 state reversed. also fixed conv_mem_kb, e820_count and e820_buf being accessed at ds=0x1000 absolute offsets and corrupting stage2 code around offset 0x0500.
- fixed init_payloads clearing and filling payload_names with es=0 so the payload list stayed empty and low memory got overwritten.
- fixed log_putc losing the character in al after mul, log_new_line adding log_buf twice to di, log_partial writing to the next line, log_decimal never pointing di at dec_buf, uint_to_str not writing the terminating null, and format_payload_line putting a null byte between the index and the name.
- fixed themes and filters commands being caught by the theme and filter prefix checks first.
- fixed errors command clearing last_error at the start of every command before reading it.
- fixed dump and ivtdump using the ]: separator between offset and segment instead of just a colon.
- fixed history recall not redrawing the command line, pgup and pgdn scrolling in the wrong direction without redrawing the log panel, log scrolling edge cases and the status bar overflowing 80 columns.
- fixed title text overlapping the build label, the payload list drawing names with color 0 and overflowing into the log panel, the payload list losing rows after the first entry, and the bottom frame border being one column short.
- fixed payload_msgbox and payload_nxprobe calling 0xa000 with a near call so they jumped to cs:0xa000 instead of 0:0xa000. they now use a far call and a retf stub.
- fixed payload_memmap showing the upper half of the base address instead of the length field.
- fixed payload_portprobe stepping ports by 8 instead of 1.
- fixed payload_nxprobe skipping execution whenever the cpuid nx bit was present, even though real mode does not enforce nx.
- fixed payload_stacksmash leaving canaries on the stack when it hits the corrupt path.
- fixed sandbox audit only mode skipping bounds and opcode checks, sandbox score dropping on every post run from the cumulative violation count, and exec_count never being incremented.
- fixed sandbox_reset and sandbox policy and score api functions using the caller ds segment.
- fixed sandbox log buffer overlapping the shellcode area by shrinking it under 4096 bytes.

### notes

- the payload body still executes outside the sandbox envelope. the sandbox pre-scans and post-audits, but it does not provide hardware-level isolation (such as vt-x or strict segment limits). this remains out of scope for the mvp.
- stage2 is padded to 32768 bytes. any additions to core/stage2.asm must be monitored via the makefile size output to prevent overlapping into the sandbox segment at 0x9000.

---

## [2.1.6] - previous

this cycle focused on module integration, jump tables, disk layout correctness and cleanup across all subsystems. the goal was to make the previously disconnected modules actually talk to each other through a stable interface, and to remove dead code that had accumulated from earlier prototypes.

### added

- api jump tables at the top of filter.asm, theme.asm, and sandbox.asm. each entry is a fixed-size near jmp, so stage 2 can call any exported function by a stable offset without recalculating positions every time a module grows.
- theme_copy_colors api in theme.asm, copies all 10 color slots in one call.
- filter_api_match binding so stage 2's log filter queries the filter module's own active_filter state instead of keeping a shadow copy.
- theme_api_set binding so cmd_set_theme applies themes through the theme module and immediately redraws the full screen with the new palette.
- sandbox_api_entry and sandbox_api_post_exec bindings so sandbox_pre and sandbox_post route through the sandbox jump table.
- sender-side push ds and pop es fix in payload_memmap so e820 queries write into the stage 2 buffer instead of the ivt neighborhood.
- changelog.md (this file) so the readme stays focused on the current version.

### changed

- all exported module functions in filter.asm, theme.asm, and sandbox.asm now return with retf because stage 2 calls them via call far [ptr]. internal helpers remain near ret.
- sandbox_post now resolves sandbox_post_exec at sandbox_entry + 3 instead of the fragile hardcoded 0x902e.
- stage1.asm reads 4 sectors (2048 bytes) for the loader instead of 2, giving the loader room to grow without a silent partial load.
- cmd_set_filter writes into the filter module directly, so the filter engine and the shell share one source of truth for the active filter.
- payload_msgbox shellcode bytes were reordered to produce a valid mov ax, imm; ret stub at 0xa000 instead of an accidental memory write.
- readme rewritten to match actual code behavior across every subsystem, including corrected sector counts, load addresses, and sandbox wording.

### removed

- dead theme_apply_color inline color blocks (.color, .mono, .hacker, .retro, .stealth, .done) that were orphaned after the theme engine moved to a standalone module at 0xb000.
- the hardcoded sandbox_post equ 0x902e constant, replaced by an offset from sandbox_entry through the sandbox jump table.
- stage 2's shadow active_filter and active_theme_id variables. both subsystems now keep their own state inside their own module segment.
- the runtime shellcode disk load in loader.asm. payloads write their own stub into 0xa000 at execution time, so there was nothing to load.
- redundant clc and jc guard in cmd_run_payload, replaced with a real call sandbox_pre, which is now reachable and functional.

### fixed

- theme_apply_color now saves and restores ds and es around the far calls into the theme module, so it can be called safely from any context.
- cmd_set_filter no longer diverges from the filter module's state.
- sandbox_post no longer risks jumping to the wrong offset when the sandbox module's internal layout shifts.
- sandbox_entry now returns with retf 4, matching the far call from sandbox_pre and correctly cleaning up its two stack arguments.
- filter_match and filter_get_name now preserve bx across calls.
- filter_get_name clears dx before mul for cleanliness.
- loader lba values in makefile for theme and filter now match what loader.asm actually reads (87 and 89, not 83 and 85).
- makefile disasm target now uses the correct stage 2 origin (0x8000) and includes theme and filter binaries.
- makefile help memory layout text now reflects the real module placement.

### notes

- the sandbox pre-scans and post-audits every payload, but the payload body itself still executes outside the sandbox envelope. tightening that boundary is scheduled for a later cycle.
- the loader and stage 2 memory window is tight. if the loader grows past 2048 bytes, both the stage 1 read count and loader_max_bytes need to change together, and the stage 2 origin may need to move.

---

## [1.0] - initial release

- two-stage bootloader.
- seven payloads.
- basic sandbox with four policy levels.
