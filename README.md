![Logo](/assets/ironshell_x86_banner.svg)

# ironshell-x86 – Bare-Metal 16/32-bit Shellcode Sandbox & Debugger

**ironshell-x86** is a bare-metal x86 shellcode execution, analysis and debugging environment written in NASM Assembly. The shell, FAT12 filesystem and 21 payload modules stay in 16-bit real mode while an optional `pm32` engine runs user shellcode in a 32-bit protected-mode ring 3 sandbox with paging, exception recovery, a live 4-panel cockpit, a built-in mini assembler and time-travel undo. It boots directly from a raw disk image with no OS, runtime or libc.

[![Architecture](https://img.shields.io/badge/arch-x86%2016%2F32--bit-556B2F?style=flat-square)](#)
[![Language](https://img.shields.io/badge/language-NASM%20Assembly-7CFC00?style=flat-square)](#)
[![Mode](https://img.shields.io/badge/mode-Real%20Mode%20%2B%20Ring%203-2E8B57?style=flat-square)](#)
[![Sandbox](https://img.shields.io/badge/sandbox-v2.2.1-ADFF2F?style=flat-square)](#)
[![Payloads](https://img.shields.io/badge/payloads-21%20injectable%20modules-006400?style=flat-square)](#)
[![Boot](https://img.shields.io/badge/boot-MBR%20%2B%202--Stage%20Loader-00FF7F?style=flat-square)](#)

---

## [>] Features

- [+] **2-Stage Bootloader** — Stage 1 MBR loads the loader via LBA Extended Read (`AH=42h`) with a 3-attempt retry mechanism. Stage 2 loads the core engine, sandbox, theme, filter and disassembler modules from disk and verifies their checksums before jumping.
- [+] **Modular Directory Structure** — Code is strictly separated into `boot/`, `config/`, `core/`, `lib/`, and `ui/` for maintainability and isolated testing.
- [+] **Hybrid 4-Panel Cockpit** — 80×25 VGA focused layout with a 45-column live disassembly/editor pane, a 35-column register/flag pane with changed-value highlighting, and a lower focused view for live stack, hex dump or execution log. Tab toggles the payload list, F2 cycles stack/hex/log, F3 zooms the log, F7/F8 step and PgUp/PgDn scroll. Command history and the serial test prompt are preserved.
- [+] **Hybrid 16/32-bit Engine** — `mode rm16|pm32` switches analysis and shellcode execution context. The `pm32` path builds GDT/IDT/TSS, enters ring 3 with identity paging for the first 4 MiB, traps #PF/#GP/#UD/#DE and returns cleanly to the 16-bit shell with a full fault report. Hardware NX/PAE is detected at runtime; P5 falls back to legacy paging and reports `NX: unavailable (P5, legacy paging)` with `W^X: partial (page RW/US only)`.
- [+] **21 Injectable Payloads** — MSGBOX, MEMWALK, PORTPROBE, STACKSMASH, NXPROBE, CPUINFO, IVTDUMP, MEMMAP, CMOS, PCI, ATA, A20, SMBIOS, ACPI, PIC/PIT, KEYBOARD, SPEAKER, VGA, SERIAL, RANDOM, PAGING.
- [+] **Mode-Aware Disassembler** — Standalone module at `0x20000` decodes 16-bit real-mode and 32-bit protected-mode instructions from `disasm <hex> [count]` and the live editor pane.
- [+] **Built-in Mini Assembler** — Single-pass table-driven x86-16/x86-32 encoder for core shellcode instructions (MOV, PUSH, POP, XCHG, LEA, NOP, ADD, SUB, INC, DEC, XOR, AND, OR, CMP, TEST, JMP, JE/JZ, JNE/JNZ, CALL, RET, INT) with numeric hex/immediate targets. `asm <addr> <instruction>` encodes to a temporary buffer and writes only on success.
- [+] **Time-Travel Undo** — Before each step or trace instruction an 8 KiB snapshot (4 KiB shellcode page at `0xA000` plus 4 KiB user stack page at `0x6000`) and register state are stored in an E820-verified extended-memory ring buffer above 1 MiB. 32 entries wrap automatically, A20 is checked and restored on every access and `undo` restores memory, registers and execution mode even after a page fault or general protection fault.
- [+] **FAT12 Filesystem** — The disk image is a FAT12 volume with `ls`, `cat`, `load`, `save`, `rm`, `del`, `rename`, `cp`, `df`, `mkdir` and subdirectory path support.
- [+] **Analysis Tools** — Memory write commands (`poke`, `fill`, `loadhex`), memory inspection (`hash`, `search`, `diff`), raw shellcode execution (`raw`) and a serial integration test suite (`make test`).
- [+] **Script Runner** — `runscript <file>` executes FAT12 text scripts line by line; `echo` prints text for scripts and diagnostics.
- [+] **Interactive Debugger** — `step`, `regs`, `break` and `trace` single-step shellcode at `0xA000` using the trap flag and disassembler in both real mode and 32-bit ring 3 context.
- [+] **Log Tools** — `grep` searches the execution log, `logsave` writes it to FAT12 and eight filter categories are available.
- [+] **Sandbox v2.2.1** — 4 enforcement policies, instruction aware opcode scanning up to 512 bytes, CPU exception recovery, protected IVT snapshot and restore, and register integrity checks (SS, DS, ES, SP).
- [+] **Theme Engine** — 5 color themes (COLOR, MONO, HACKER, RETRO, STEALTH) loaded as a standalone module at `0xB000`, accessed via a stable API jump table.
- [+] **Log Filter System** — 8 filter modes (ALL, INFO, WARN, ERROR, SUCCESS, ACCENT, NORMAL, BRIGHT) loaded as a standalone module at `0xC000`.
- [+] **Hardware Analysis** — CPUID vendor/brand/feature detection, A20 gate test, E820 memory map, conventional memory sizing.
- [+] **Serial Debugging** — Integrated COM1 input and output for headless debugging via QEMU's `-serial stdio` flag. The shell accepts commands from COM1.
- [+] **Error Tracking** — Typed error codes with descriptions, accessible via the `errors` command.
- [+] **BPB-Driven Modular Disk Layout** — Reserved sector count is 256 and a BPB-based module table at sector 5 lets the loader read modules from fixed table entries with 16-bit checksum verification. `lib/fat.asm` computes FAT, root and data offsets dynamically from the boot sector BPB.
- [+] **Clean Build System** — NASM + QEMU Makefile with GDB debug stub, ndisasm disassembly, generated module table, checksum verification and hard binary size validation for all modules including `pm32`, `asm` and `snap`.

---

## Schematic of the Working and Execution Logic

![Scheme](/scheme.svg)

---

## [CD] Installation

### 1. Clone the repository

```bash
git clone https://github.com/tc4dy/ironshell-x86.git
cd ironshell-x86
```

### 2. Install dependencies

```bash
sudo apt install nasm qemu-system-x86
```

### 3. Build and run

```bash
make
make run
```

---

## Usage

```bash
make              # Build all binaries and assemble disk image
make run          # Launch in QEMU (terminal/curses mode)
make run-sdl      # Launch in QEMU (SDL window)
make debug        # Launch with GDB stub on port :1234
make test         # Run the serial integration test suite
make disasm       # Disassemble all binaries via ndisasm
make clean        # Remove all build artifacts
make check        # Verify required tools are installed
```

---

## [-<] Shell Commands

Once booted in QEMU, the interactive shell accepts:

| Command | Description |
|---|---|
| `list` | List all available payloads with index and risk flag |
| `sel <n> [arg]` | Select a payload by index; optional runtime argument |
| `run` | Execute the currently selected payload through the sandbox |
| `sandbox` | Re-run all sandbox environment checks |
| `sandbox policy [0-3]` | Show or change the active sandbox policy |
| `sandbox score` | Show the current sandbox integrity score |
| `sandbox stats` | Show score, violation count and execution count |
| `sandbox log` | Show recorded sandbox violation messages |
| `sandbox reset` | Reset policy, score, counters and sandbox state |
| `dump <hex>` | Hexdump 32 bytes at a given memory address |
| `poke <hex> <byte>` | Write one hex byte to a memory address |
| `fill <hex> <byte> <count>` | Fill memory with one byte for count bytes |
| `loadhex <hex> <bytes>` | Write hex byte string to memory |
| `disasm <hex> [count]` | Disassemble instructions at an address |
| `raw` | Execute shellcode at `0xA000` (rm16 sandbox or pm32 ring 3 depending on active mode) |
| `mode <rm16\|pm32>` | Show or switch execution and analysis mode |
| `asm <hex> <text>` | Assemble one x86-16/x86-32 instruction at an address |
| `undo` | Restore the most recent time-travel snapshot |
| `hash <hex> <len>` | Compute CRC16-CCITT and 16-bit sum of memory |
| `search <hex> [start] [len]` | Search memory for a byte pattern |
| `diff <hex> <hex> <len>` | Compare two memory regions |
| `ls [dir]` | List the FAT12 root or a subdirectory |
| `cat <name>` | Print a text file from FAT12 (paths supported) |
| `load <name>` | Load a FAT12 file into `0xA000` for `disasm` or `raw` |
| `save <name> <addr> <len>` | Save up to 4096 bytes from memory into a FAT12 file (overwrites) |
| `rm <name>` / `del <name>` | Delete a FAT12 file |
| `rename <old> <new>` | Rename a FAT12 file or directory |
| `cp <src> <dst>` | Copy a FAT12 file |
| `df` | Show free clusters and free KB on disk |
| `mkdir <dir>` | Create a FAT12 directory |
| `echo <text>` | Print text to the log |
| `runscript <file>` | Execute commands from a FAT12 file line by line |
| `grep <text>` | Search the execution log |
| `logsave [name]` | Save the execution log to a FAT12 file |
| `step` | Step one shellcode instruction at `0xA000` |
| `regs` | Show debugger registers and next instruction |
| `break [hex]` | Set or clear a debugger breakpoint |
| `trace [n]` | Step up to n instructions and record addresses |
| `info` | Display system memory layout and load addresses |
| `clear` | Clear the execution log panel |
| `theme <1-5>` | Apply a color theme |
| `themes` | List all available color themes |
| `filter <0-7>` | Set log output filter by color category |
| `filters` | List all available filter modes |
| `errors` | Display last error code and description |
| `help` | Show full command reference |

> **Tip:** Use ↑ / ↓ arrow keys to navigate command history. Use PgUp / PgDn to scroll the execution log panel.

---

## [pm32] Hybrid 16/32-bit Execution Engine

`mode pm32` switches `raw`, `step`, `trace`, `regs`, `disasm`, `asm` and `poke` into a 32-bit Protected Mode context. All 21 payloads remain 16-bit real mode and continue to run through `run` exactly as before.

The `core/pm32.asm` module loads at `0x24000` and builds a fresh GDT, IDT, TSS, page directory and page table for every execution. User shellcode runs at ring 3 with user pages for `0xA000` (code) and `0x6000` (stack); the kernel shell, IDT, GDT, TSS and page tables remain supervisor-only. Execution returns to the shell either through `int 0x80` / the exit trampoline at `0x4000` or through the fault path for `#PF`, `#GP`, `#UD`, `#DE` and related exceptions.

On CPUs with CPUID `0x80000001` PAE and NX support, the engine enables CR4.PAE and EFER.NXE and uses 64-bit PAE page-table entries with the NX bit set on data pages. On the default QEMU `-cpu pentium` target, the engine uses legacy 32-bit paging and reports:

```text
[NX] NX: unavailable (P5, legacy paging)
[W^X] W^X: partial (page RW/US only)
```

Ring 0 fault handling disables paging, switches to a 16-bit protected-mode descriptor and returns to real mode without relying on BIOS calls. The shell receives the fault vector, error code, EIP and CR2 for analysis.

---

## [cockpit] Live Cockpit, Mini Assembler and Time-Travel Undo

The 80×25 VGA cockpit uses a hybrid focused layout:

- Left pane (45 columns): live disassembly and code editor. `Tab` with an empty prompt toggles the classic payload list.
- Upper right pane (35 columns): live registers and EFLAGS/FLAGS; values that changed after a step are highlighted.
- Lower right pane (35 columns): focused view toggled with `F2` between live stack, hex dump at `0xA000` and the execution log. `F3` zooms the log over the content area.
- `F7` and `F8` submit a `step` command from the empty prompt. `PgUp`/`PgDn`, `list`/`sel`, command history and serial commands continue to work.

The mini assembler at `0x28000` is table-driven and single-pass. It accepts numeric hex/immediate targets (no symbolic labels) and supports core integer, move, stack, ALU, branch and interrupt instructions. Encoding happens in a module buffer first; a syntax error leaves target memory untouched.

`core/snap.asm` at `0x2C000` implements time-travel undo. Each snapshot stores 96 bytes of register/context state followed by the 4 KiB page at `0xA000` and the 4 KiB page at `0x6000`. The 32-entry ring buffer (256 KiB) is placed at an E820-verified address above 1 MiB. Access uses unreal-mode flat copies; A20 is verified and re-enabled if needed before every snapshot or restore, and conventional memory is never used for the ring.

---

## [-/] Payload Reference

| # | Name | Description | Risk |
|---|---|---|---|
| 0 | `MSGBOX` | Writes a small MOV/RET stub at 0xA000 and executes it | [+] Safe |
| 1 | `MEMWALK` | Walks and dumps the BIOS Data Area (0x0400+) | [+] Safe |
| 2 | `PORTPROBE` | Samples 8 I/O ports starting at the given hex port (default `0x03F8`) via `IN` | [+] Safe |
| 3 | `STACKSMASH` | Writes canary pattern to stack and verifies integrity | [!] Caution |
| 4 | `NXPROBE` | Tests NX/DEP enforcement by executing a RET stub at 0xA000 | [+] Safe |
| 5 | `CPUINFO` | Full CPUID enumeration — vendor, brand, stepping, SSE/AVX | [+] Safe |
| 6 | `IVTDUMP` | Dumps N Interrupt Vector Table entries; default 16 (INT 0–15) | [+] Safe |
| 7 | `MEMMAP` | Queries E820 system memory map via INT 15h; falls back to INT 12h | [+] Safe |
| 8 | `CMOS` | Reads CMOS RTC date and time registers | [+] Safe |
| 9 | `PCI` | Scans PCI configuration space buses 0 to 15 | [+] Safe |
| 10 | `ATA` | Probes the primary ATA master with IDENTIFY PIO | [+] Safe |
| 11 | `A20` | Toggles and verifies the A20 address gate | [+] Safe |
| 12 | `SMBIOS` | Searches F0000-FFFFF for an SMBIOS entry point | [+] Safe |
| 13 | `ACPI` | Searches EBDA and BIOS area for the ACPI RSDP | [+] Safe |
| 14 | `PIC/PIT` | Reads 8259 PIC masks and 8254 PIT counters | [+] Safe |
| 15 | `KEYBOARD` | Reads 8042 status, buffer and error flags | [+] Safe |
| 16 | `SPEAKER` | Tests PIT channel 2 and port 0x61 beep gate | [+] Safe |
| 17 | `VGA` | Probes VGA mode, cursor and VRAM read/write | [+] Safe |
| 18 | `SERIAL` | Runs a COM1 loopback test | [+] Safe |
| 19 | `RANDOM` | Samples CMOS, PIT and TSC entropy sources | [+] Safe |
| 20 | `PAGING` | Reads CR0/CR4 and CPUID paging feature flags | [+] Safe |

**Payload arguments** — use `sel <n> <arg>` before `run`:

| Payload | Argument | Example |
|---|---|---|
| `PORTPROBE` | Starting I/O port (hex) | `sel 2 03F8` |
| `STACKSMASH` | Canary depth (decimal, 1–16) | `sel 3 8` |
| `IVTDUMP` | Entry count (decimal, 1–256) | `sel 6 32` |

---

## Theme System

5 built-in color themes, switchable live without reboot:

| # | Name | Description |
|---|---|---|
| 1 | `COLOR` | Full 16-color CGA palette (default) |
| 2 | `MONO` | Monochrome white-on-black |
| 3 | `HACKER` | Green phosphor terminal |
| 4 | `RETRO` | Amber CRT display |
| 5 | `STEALTH` | Near-invisible dark mode |

```text
theme 3       # Switch to hacker green
themes        # List all themes
```

The theme engine loads as a standalone module at **0xB000**. All 10 UI color slots (normal, bright, success, error, warn, accent, dim, selected, title, status) are remapped on theme change, and the entire screen is redrawn immediately.

---

## [>_] Log Filter System

8 filter modes to control what the log panel shows:

| # | Name | Shows |
|---|---|---|
| 0 | `ALL` | All log entries (default) |
| 1 | `INFO` | Dim and accent entries only |
| 2 | `WARN` | Warning entries only |
| 3 | `ERROR` | Error entries only |
| 4 | `SUCCESS` | Success entries only |
| 5 | `ACCENT` | Accent-colored entries only |
| 6 | `NORMAL` | Normal text entries only |
| 7 | `BRIGHT` | Bright text entries only |

```text
filter 3      # Show errors only
filters       # List all filter modes
```

The filter engine loads as a standalone module at **0xC000**. Filtering is applied at render time — all log entries are preserved in the buffer regardless of the active filter.

---

## [#] Sandbox v2.2.1

The sandbox module (`core/sandbox.asm`) loads at `0x9000` and enforces one of four active policies:

| Policy | Value | Behavior |
|---|---|---|
| `POLICY_ALLOW_ALL` | `0x00` | All payloads execute without restriction |
| `POLICY_BLOCK_DANGER` | `0x01` | The payload flagged `DANGEROUS` (STACKSMASH) is blocked *(default)* |
| `POLICY_AUDIT_ONLY` | `0x02` | All payloads execute; violations are logged only |
| `POLICY_LOCKDOWN` | `0x03` | No execution permitted under any condition |

Pre-execution analysis (v2.2.1) includes:

- **CPUID detection** — verifies CPU supports CPUID before any feature query.
- **Opcode scanning** — decodes instructions with the 16-bit disassembler module and detects `IN`/`OUT`, `CLI`, `STI`, `HLT`, `WBINVD`, `RDMSR`/`WRMSR` across up to 512 bytes of payload. I/O access is recorded as a sandbox violation; privileged opcodes are hard blocked.
- **Hard blocks** — payloads containing `HLT` or privileged prefixes (`0x0F 0x01`, `0x0F 0x05`–`0x0F 0x0B`, `0x0F 0x20`, `0x0F 0x22`, `0x0F 0x30`, `0x0F 0x32`–`0x0F 0x35`) are blocked regardless of policy (system freeze risk).
- **IVT snapshot + auto-restore** — all 256 IVT entries are snapshotted before execution. Vector modifications are auto-restored with `CLI`/`STI` interrupt protection to prevent race conditions.
- **Exception Recovery** — CPU exception vectors 0, 1, 3, 4, 5, 6 and 7 are temporarily redirected to a recovery handler while payload code runs. Divide errors, invalid opcodes and similar faults abort the payload, restore sandbox state and return to the shell.
- **Register integrity** — verifies `SS`, `DS`, `ES`, and `SP` state post-execution; violations increment the policy score penalty.
- **Bounds check** — confirms payload dispatch address is within `0xA000–0xAFFF`.
- **Policy scoring** — a 0–100 score tracks cumulative violation weight across the session.

Every payload is pre-scanned by `sandbox_entry` before dispatch and post-audited by `sandbox_post_exec` after return.

---

## Memory Layout

```text
0x00000 – 0x003FF  Interrupt Vector Table (IVT)
0x00400 – 0x004FF  BIOS Data Area (BDA)
0x07C00 – 0x07DFF  boot/stage1.asm     MBR bootloader (512 bytes)
0x07E00 – 0x085FF  boot/loader.asm     Loader module (2048 bytes)
0x09000 – 0x0AFFF  core/sandbox.asm    Protection & analysis layer (4096 bytes)
0x0A000 – 0x0AFFF  [EXEC]              Shellcode injection target (4 KiB page)
0x0B000 – 0x0B3FF  lib/theme.asm       Theme engine (1024 bytes)
0x0B800 – 0x0BFFF  VGA Text Memory     (80×25, mode 0x03)
0x0C000 – 0x0C3FF  lib/filter.asm      Log filter module (1024 bytes)
0x10000 – 0x1FFFF  core/stage2.asm     Execution engine + TUI (65536 bytes)
0x20000 – 0x22FFF  lib/disasm.asm      Mode-aware disassembler (12288 bytes)
0x24000 – 0x27FFF  core/pm32.asm       Ring 3 protected-mode engine (16384 bytes)
0x28000 – 0x29FFF  core/asm.asm        Mini assembler (8192 bytes)
0x2C000 – 0x2DFFF  core/snap.asm       Time-travel snapshot engine (8192 bytes)
0x30000 – 0x33FFF  runtime paging tables, GDT/IDT/TSS and kernel stack
0x6000  – 0x6FFF  user stack page for pm32 execution and snapshots
above 1 MiB        E820-verified 32-entry time-travel ring buffer (256 KiB)

Disk image (FAT12, 2880 sectors):
  sectors 0        stage1 MBR + BPB
  sectors 1-4      loader
  sector  5        module table (IRMT)
  sectors 6-133    stage2
  sectors 134-149  sandbox
  sectors 150-151  theme
  sectors 152-153  filter
  sectors 154-177  disassembler
  sectors 178-209  pm32 engine
  sectors 210-225  mini assembler
  sectors 226-241  snapshot engine
  sectors 242-255  reserved
  sectors 256-264  FAT1
  sectors 265-273  FAT2
  sectors 274-287  root directory
  sectors 288-2879 data clusters
```

> **Note:** `stage2.asm` is relocated to `0x10000` (Segment `0x1000`). The loader reads the BPB-driven module table at sector 5, verifies each module checksum and loads the new `pm32`, `asm` and `snap` modules from the reserved area. `lib/fat.asm` derives FAT, root and data offsets from the processed BPB fields instead of hardcoded sector numbers.

---

## [i] Error Codes

The `errors` command shows the last typed error code and a plain-text description:

| Code | Name | Description |
|---|---|---|
| `0x00` | `ERR_NONE` | No error |
| `0x01` | `ERR_DISK` | Disk read failure during load |
| `0x02` | `ERR_BOUNDS` | Address outside permitted range |
| `0x03` | `ERR_SANDBOX_BLOCK` | Sandbox blocked execution |
| `0x04` | `ERR_BAD_ARG` | Invalid command argument |
| `0x05` | `ERR_OOB` | Index out of range |
| `0x06` | `ERR_NO_PAYLOAD` | No payload selected |
| `0x07` | `ERR_BAD_ADDR` | Invalid hex address for dump |
| `0x08` | `ERR_THEME_INVALID` | Theme index out of range (1–5) |
| `0x09` | `ERR_FILTER_INVALID` | Filter index out of range (0–7) |
| `0x0A` | `ERR_E820_FAIL` | E820 INT 15h memory query failed |
| `0x10` | `ERR_FAULT` | CPU exception during payload or pm32 step |

---

## Quick Start (Automated)

The fastest way to boot **ironshell-x86** is the automated setup script:

```bash
curl -fsSL https://raw.githubusercontent.com/tc4dy/ironshell-x86/main/autosetup.sh -o autosetup.sh
chmod +x autosetup.sh
./autosetup.sh
```

The script handles cloning, dependency installation, building, and launching QEMU in a single bash command.

### Script Options

| Flag | Description |
|---|---|
| `-k`, `--keep` | Preserve the temporary workspace on exit (useful for debugging) |
| `-h`, `--help` | Show usage information |

### Notes

- The temporary workspace is created with `mktemp -d -t ironshell-XXXXXX` and removed automatically on exit unless `-k` is passed.
- QEMU exits via `Ctrl+A` followed by `X` when running in curses mode.

---

## [dbg] Debug with GDB

```bash
make debug
```

Then in a second terminal:

```bash
gdb
(gdb) target remote :1234
(gdb) set architecture i8086
(gdb) break *0x7c00
(gdb) continue
```

Step through the MBR byte by byte, inspect registers, and trace the full boot sequence. Stage 2 entry is at `0x10000`; sandbox entry is at `0x9000`.

---

## Requirements

- `nasm` — Netwide Assembler
- `qemu-system-i386` — x86 system emulator
- `ndisasm` — for `make disasm`, included with NASM package

---

## File Structure

```text
ironshell-x86/
├── boot/
│   ├── stage1.asm          # MBR bootloader
│   └── loader.asm          # 2nd stage loader
├── config/
│   ├── errors.asm          # Error code definitions
│   ├── memory.asm          # Memory map and load addresses
│   └── policies.asm        # Sandbox policy constants
├── core/
│   ├── asm.asm             # Table-driven mini assembler
│   ├── ivt.asm             # IVT snapshot/diff routines
│   ├── payloads.asm        # 21 payload implementations
│   ├── pm32.asm            # Ring 3 protected-mode engine
│   ├── sandbox.asm         # Protection layer
│   ├── snap.asm            # Extended-memory time-travel ring
│   ├── stage2.asm          # Main execution engine
│   └── sysinfo.asm         # CPUID, A20, E820 checks
├── lib/
│   ├── disasm.asm          # 16-bit instruction disassembler
│   ├── disk.asm            # LBA disk I/O wrapper
│   ├── fat.asm             # FAT12 filesystem read and write helpers
│   ├── filter.asm          # Log filter engine
│   ├── math.asm            # Hex/Decimal conversion
│   ├── serial.asm          # COM1 serial output
│   ├── string.asm          # String manipulation
│   └── theme.asm           # Color theme engine
├── tools/
│   ├── mkfat.py            # FAT12 sample files and geometry
│   └── mkmodtable.py       # BPB module table generator
├── ui/
│   ├── cockpit.asm         # 4-panel live cockpit renderer
│   ├── input.asm           # Keyboard, special keys and history
│   ├── log.asm             # Ring buffer log
│   ├── menu.asm            # TUI frames and panels
│   └── screen.asm          # VGA text mode routines
├── assets/
│   ├── ironshell_x86_banner.svg
│   ├── scheme.png
│   ├── scheme2.2.1.svg
│   ├── update_scheme.png
│   └── readme.txt
├── scheme.svg
├── .gitignore
├── autosetup.sh
├── CHANGELOG.md
├── LICENSE
├── Makefile
└── README.md
```

---

## Version History

**v2.2.1** — current

### added

- hybrid mode command for rm16 and pm32
- ring 3 protected mode execution with gdt idt tss and paging
- runtime nx pae detection with p5 legacy fallback report
- four panel focused cockpit with live disasm regs stack hex log
- tab f2 f3 f7 f8 cockpit hotkeys and f3 log zoom
- table driven x86 16 and 32 bit mini assembler command
- extended memory time travel snapshots and undo command
- 32 step ring buffer with a20 check and unreal mode copies
- bpb based module table loader layout with 256 reserved sectors
- new pm32 asm and snap modules plus updated serial tests

**v2.2.1** — previous

### added

- added FAT12 delete, rename, copy, df, mkdir and subdirectory path support with overwrite stream writer.
- added `runscript` and `echo` commands for scripted execution.
- added `step`, `regs`, `break` and `trace` commands with a single-step debugger and disassembly view.
- added KEYBOARD, SPEAKER, VGA, SERIAL, RANDOM and PAGING payloads bringing the total to 21.
- added `hash`, `search` and `diff` memory analysis commands.
- added `grep` and `logsave` log tools plus NORMAL and BRIGHT filter modes.
- added sandbox policy, score, stats, log and reset subcommands plus a live status bar.
- added serial command input, prompt mirroring, bounded transmit waits and a QEMU integration test suite.
- added `poke`, `fill`, `loadhex`, `disasm` and `raw` shell commands with a standalone 16-bit disassembler module.
- added CMOS, PCI, ATA, A20, SMBIOS, ACPI and PIC/PIT payloads.
- added FAT12 filesystem support with `ls`, `cat`, `load` and `save`.
- added CPU exception recovery, loader A20 setup and module checksum verification.

**v2.1.8** — previous

### Architectural Changes

- Relocated `stage2.asm` to `0x10000` (Segment `0x1000`) to resolve critical memory overlaps with `sandbox`, `theme`, and `filter` modules.
- Refactored monolithic source files into a modular directory structure (`boot/`, `core/`, `lib/`, `ui/`, `config/`). Each module has a single responsibility, improving maintainability and isolated testing.
- Centralized all memory addresses, load offsets, and error codes into `config/*.asm`, eliminating hardcoded magic numbers across the codebase.
- Implemented stable `jmp near` API jump tables for `theme.asm`, `filter.asm`, and `sandbox.asm`. Cross-segment calls use `call far` and `retf` to enforce strict boundary execution.

### Security & Stability

- **IVT Race Condition Fixed:** Added `CLI`/`STI` interrupt protection around the IVT auto-restore routine. This prevents system crashes if a hardware interrupt fires while the table is being rewritten.
- **Opcode Scanner Hardened:** Increased scan depth from 128 to 512 bytes to catch larger payloads. Added strict hard-blocks for privileged instructions (`HLT`, `WRMSR`, `RDMSR`, `LGDT`, `WBINVD`) regardless of the active policy level.
- **Boot Sequence Hardened:** Replaced legacy CHS disk reads (`AH=02h`) with LBA Extended Read (`AH=42h`). Integrated a 3-attempt retry loop and disk reset (`AH=00h`) on failure to ensure reliable loading on modern BIOS/UEFI systems.
- **Register Integrity Expanded:** The sandbox now snapshots and verifies `ES` (Extra Segment) and `SP` (Stack Pointer) state post-execution, in addition to `DS` and `SS`. Any unauthorized modification increments the policy score penalty.
- **Payload Bounds Enforced:** Strict runtime checks ensure the payload dispatch address is always within the `0xA000–0xAFFF` executable region.
- **Serial Debugging Added:** Implemented COM1 routines (`lib/serial.asm`) to allow printf-style debugging via QEMU's `-serial stdio` flag, reducing reliance on GDB for simple traces.

### Fixes

- Fixed history navigation string corruption in `ui/input.asm` caused by `scasb` pointer miscalculation.
- Fixed stack corruption in `payload_memwalk` caused by an unbalanced `BX` increment.
- Fixed `stage1.asm` drive number handling by storing `DL` in a dedicated memory location (`BOOT_DRIVE_ADDR`) before any BIOS call could clobber it.
- Hardened the `Makefile` with strict byte-size validation for every module (e.g., `stage1.bin` must be exactly 512 bytes), aborting compilation if limits are exceeded.

### Build & Boot Fixes

- **Build Restored:** Restored the missing `MAX_PAYLOADS`, `PAYLOAD_NAME_LEN` and `PAYLOAD_ARG_LEN` constants in `config/policies.asm`; stage2 now assembles cleanly.
- **Entry Points Corrected:** Moved the stage2 entry jump to offset 0 and moved `lib/disk.asm` to the end of `loader.asm`, so the loader and stage2 execute their real entry points.
- **Disk Layout Fixed:** Loader now owns sectors 1–4, stage2 starts at LBA 5, sandbox at 69, theme at 85 and filter at 87; loader can no longer overlap stage2 on disk.
- **API Tables Stabilized:** Moved `core/ivt.asm` to the end of the sandbox build and forced 3-byte near jumps in all module API tables so `sandbox_entry`, `theme_copy_colors` and `filter_match` resolve to the correct offsets.
- **Sandbox Window Enforced:** Reduced sandbox `LOG_MAX` to 20 and limited `sandbox.bin` to 4096 bytes so the sandbox stays below `0xA000` and never overlaps the shellcode target.

### Runtime & UI Fixes

- **Theme & Filter Fixed:** Theme and filter calls now switch to `DS=0` around module calls, and log lines store semantic color slots so filtering works across every theme.
- **Log Engine Repaired:** Fixed line creation, partial logging, color storage, decimal/hex conversion, scrolling and buffer wrapping; logs now render, filter and recolor correctly with `clear` and history recall.
- **Commands Fixed:** `themes` and `filters` no longer get swallowed by prefix matching, `errors` keeps the last real error, history recall redraws the prompt, PgUp/PgDn scroll correctly, and `dump`/`ivtdump` use the right separators.
- **Payloads Fixed:** MSGBOX and NXPROBE use far calls with `retf` stubs, MEMMAP prints the real length field, PORTPROBE steps ports by one, NXPROBE always runs the real-mode execution probe, and STACKSMASH restores SP on its corrupt path.
- **Hardware Info Fixed:** A20 detection uses the correct segment and polarity, RAM and E820 buffers live inside stage2 data instead of absolute low-memory offsets, and E820 output shows correct base/length/type values.
- **Sandbox Logic Fixed:** Audit-only mode still scans bounds and opcodes, score penalties apply only to new violations, `exec_count` increments, DS/ES/SS/SP checks report real changes, and sandbox policy/score/reset APIs are DS-safe.
- **UI Polish:** Fixed title/build overlap, payload list colors and bounds, frame border width, status bar overflow, history redraw and log panel scrolling.
- **Verified in QEMU:** All 15 payloads, theme switching, filter modes, sandbox counters, history and a 22× log buffer stress run passed automated checks.

**v1.0** — Initial release

- 2-stage bootloader, 7 payloads, basic sandbox with 4 policies.
- For the full changelog across all versions, see [CHANGELOG.md](CHANGELOG.md).
