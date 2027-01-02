import os
import select
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMAGE = os.path.join(ROOT, "ironshell.img")
QEMU = "qemu-system-i386"


class Machine:
    def __init__(self):
        self.sock_path = os.path.join(tempfile.gettempdir(), "ironshell-test-%d.sock" % os.getpid())
        self.image_path = os.path.join(tempfile.gettempdir(), "ironshell-test-%d.img" % os.getpid())
        if os.path.exists(self.sock_path):
            os.unlink(self.sock_path)
        if os.path.exists(self.image_path):
            os.unlink(self.image_path)
        shutil.copyfile(IMAGE, self.image_path)
        self.proc = subprocess.Popen(
            [
                QEMU,
                "-drive",
                "format=raw,file=%s" % self.image_path,
                "-m",
                "4M",
                "-cpu",
                "pentium",
                "-no-reboot",
                "-display",
                "none",
                "-monitor",
                "none",
                "-serial",
                "unix:%s,server,nowait" % self.sock_path,
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )
        deadline = time.time() + 5.0
        while not os.path.exists(self.sock_path):
            if self.proc.poll() is not None or time.time() > deadline:
                raise RuntimeError("qemu failed to start")
            time.sleep(0.02)
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(self.sock_path)
        self.sock.setblocking(False)
        self.buffer = b""
        self.wait_for(b"[A20]", 6.0)
        if b"sx-sandbox> " not in self.buffer:
            self.wait_for(b"sx-sandbox> ", 3.0)
        self.boot_output = self.buffer.decode("latin1")
        self.buffer = b""
        self.idle(0.05, 0.2)

    def read(self, timeout):
        end = time.time() + timeout
        data = b""
        while time.time() < end:
            ready, _, _ = select.select([self.sock], [], [], 0.01)
            if not ready:
                continue
            chunk = self.sock.recv(65536)
            if not chunk:
                break
            data += chunk
        return data

    def wait_for(self, needle, timeout):
        end = time.time() + timeout
        while time.time() < end:
            self.buffer += self.read(0.05)
            if needle in self.buffer:
                return self.buffer
        raise AssertionError("timeout waiting for %r in %r" % (needle, self.buffer[-400:]))

    def idle(self, quiet=0.15, limit=3.0):
        end = time.time() + limit
        last = time.time()
        while time.time() < end:
            ready, _, _ = select.select([self.sock], [], [], 0.02)
            if ready:
                chunk = self.sock.recv(65536)
                if not chunk:
                    break
                self.buffer += chunk
                last = time.time()
            elif time.time() - last >= quiet:
                break
        out = self.buffer.decode("latin1")
        self.buffer = b""
        return out

    def send(self, text, quiet=0.15, limit=5.0):
        self.buffer = b""
        self.sock.sendall((text + "\r").encode("ascii"))
        self.wait_for(b"sx-sandbox> ", limit)
        out = self.buffer.decode("latin1")
        self.buffer = b""
        out += self.idle(quiet, 0.3)
        return out

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass
        try:
            self.proc.terminate()
            self.proc.wait(timeout=2)
        except Exception:
            self.proc.kill()
        if os.path.exists(self.sock_path):
            os.unlink(self.sock_path)
        if os.path.exists(self.image_path):
            os.unlink(self.image_path)


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def run_tests():
    machine = Machine()
    results = []
    try:
        check("[CPUID]" in machine.boot_output or "[A20]" in machine.boot_output, "boot environment checks missing")
        out = machine.send("undo")
        check("no snapshot available" in out, out)

        out = machine.send("sandbox policy")
        check("Active policy: 1 - block dangerous" in out, out)

        out = machine.send("sandbox score")
        check("score: 100 / 100" in out, out)

        machine.send("sel 3")
        out = machine.send("run")
        check("Sandbox blocked payload before execution" in out, out)

        out = machine.send("sandbox stats")
        check("violations 1 execs 0" in out, out)

        out = machine.send("sandbox log")
        check("DANGEROUS" in out, out)

        machine.send("sandbox policy 0")
        out = machine.send("run")
        check("Stack integrity: PASS" in out, out)

        out = machine.send("sandbox reset")
        check("Sandbox state reset" in out, out)

        machine.send("poke a000 cb")
        out = machine.send("dump a000")
        check("A000: CB" in out, out)

        machine.send("fill a010 41 4")
        out = machine.send("dump a010")
        check("A010: 41 41 41 41" in out, out)

        machine.send("loadhex a020 b8341289e5")
        out = machine.send("disasm a020 2")
        check("0xA020: mov ax, 0x1234" in out, out)
        check("0xA023: mov bp, sp" in out, out)

        machine.send("loadhex a030 12345678")
        out = machine.send("hash a030 4")
        check("CRC16=0x30EC sum=0x0114 bytes=4" in out, out)
        out = machine.send("hash a030 0")
        check("Use: hash" in out, out)

        machine.send("loadhex a040 deadbeef")
        out = machine.send("search deadbeef a040 4")
        check("hit at 0xA040" in out and "total matches: 1" in out, out)
        out = machine.send("search 00ff a040 4")
        check("no matches found" in out, out)

        machine.send("loadhex a050 01020304")
        machine.send("loadhex a060 0102ff04")
        out = machine.send("diff a050 a060 4")
        check("0xA052: 0x03 != 0xFF" in out and "differences: 1 / 4 bytes" in out, out)
        out = machine.send("diff a050 a050 4")
        check("regions are identical" in out, out)

        machine.send("clear")
        machine.send("sandbox score")
        out = machine.send("grep sandbox integrity")
        check("matches: 1" in out and "Sandbox integrity score" in out, out)
        out = machine.send("grep zzznotfound")
        check("no matches in log" in out, out)

        machine.send("loadhex a000 b83412cb")
        out = machine.send("raw")
        check("shellcode returned with retf" in out, out)

        machine.send("fill a000 f4 1")
        out = machine.send("raw")
        check("sandbox blocked raw shellcode" in out, out)
        machine.send("loadhex a000 eccb")
        out = machine.send("raw")
        out = machine.send("sandbox log")
        check("I/O port access" in out, out)
        machine.send("loadhex a000 31c9f7f1cb")
        out = machine.send("raw")
        check("CPU exception in payload" in out, out)
        out = machine.send("errors")
        check("CPU exception during payload execution" in out, out)
        machine.send("sandbox reset")
        machine.send("fill a000 00 512")

        out = machine.send("sandbox policy 1")
        machine.send("sel 0")
        out = machine.send("run")
        check("Returned cleanly" in out, out)

        machine.send("sel 1")
        out = machine.send("run")
        check("BDA memory region" in out, out)

        machine.send("sel 2 03F8")
        out = machine.send("run")
        check("PORT 0x03F8" in out, out)

        machine.send("sel 4")
        out = machine.send("run")
        check("NXPROBE" in out and "not enforced" in out, out)

        machine.send("sel 5")
        out = machine.send("run")
        check("PAYLOAD:CPUINFO" in out and ("Brand  :" in out or "Brand string" in out), out)

        machine.send("sel 6 8")
        out = machine.send("run")
        check("VEC[0x00]" in out, out)

        machine.send("sel 7")
        out = machine.send("run")
        check("E820 entries found" in out or "conventional" in out, out)

        machine.send("sel 8")
        out = machine.send("run")
        check("Date   :" in out and "Time   :" in out, out)

        machine.send("sel 9")
        out = machine.send("run")
        check("PCI 00:" in out and "class" in out, out)

        machine.send("sel 10")
        out = machine.send("run")
        check("Model  :" in out and "LBA28" in out, out)

        machine.send("sel 11")
        out = machine.send("run")
        check("Current :" in out and "Final   :" in out, out)

        machine.send("sel 12")
        out = machine.send("run")
        check("Anchor  :" in out or "No SMBIOS" in out, out)

        machine.send("sel 13")
        out = machine.send("run")
        check("Revision:" in out or "not found" in out, out)

        machine.send("sel 14")
        out = machine.send("run")
        check("PIC M   :" in out and "PIT ch0" in out, out)

        machine.send("sel 15")
        out = machine.send("run")
        check("PAYLOAD:KEYBOARD" in out and "Status  :" in out and "Buffer  :" in out, out)

        machine.send("sel 16")
        out = machine.send("run")
        check("PAYLOAD:SPEAKER" in out and "Divisor : 0x04A9" in out and "Beep    :" in out, out)

        machine.send("sel 17")
        out = machine.send("run")
        check("PAYLOAD:VGA" in out and "Mode    : 0x" in out and "Cursor  :" in out and "VRAM    : PASS" in out, out)

        machine.send("sel 18")
        out = machine.send("run")
        check("PAYLOAD:SERIAL" in out and "MCR     : 0x" in out and "Loopback: PASS (0xA5)" in out, out)

        machine.send("sel 19")
        out = machine.send("run")
        check("PAYLOAD:RANDOM" in out and "Sample  : 0x" in out and "Entropy :" in out, out)

        machine.send("sel 20")
        out = machine.send("run")
        check("PAYLOAD:PAGING" in out and "CR0     : 0x" in out and "PG bit  :" in out and "Flags   : PSE=" in out, out)

        machine.send("theme 3")
        out = machine.send("themes")
        check("HACKER" in out, out)
        machine.send("theme 1")

        machine.send("filter 0")
        out = machine.send("filters")
        check("ALL" in out and "ERROR" in out and "NORMAL" in out and "BRIGHT" in out, out)
        out = machine.send("filter 6")
        check("Log filter updated" in out, out)
        out = machine.send("filter 9")
        check("Invalid filter" in out, out)
        machine.send("filter 0")

        out = machine.send("bogus")
        check("Unknown command" in out, out)
        out = machine.send("errors")
        check("Invalid argument" in out, out)

        out = machine.send("po\t")
        check("poke" in out and "Use: poke" in out, out)

        out = machine.send("ls")
        check("HELLO.TXT" in out and "RET.BIN" in out, out)

        out = machine.send("df")
        check("free clusters: 2590" in out and "free KB: 1295" in out, out)

        out = machine.send("cat hello.txt")
        check("hello from ironshell fat12" in out, out)

        out = machine.send("cat missing.txt")
        check("File not found" in out, out)

        out = machine.send("load ret.bin")
        check("loaded 4 bytes from RET.BIN" in out, out)
        out = machine.send("disasm a000 2")
        check("mov ax, 0x1234" in out and "retf" in out, out)

        out = machine.send("save out.bin a000 4")
        check("saved 4 bytes as OUT.BIN" in out, out)
        out = machine.send("ls")
        check("OUT.BIN" in out, out)
        out = machine.send("load out.bin")
        check("loaded 4 bytes from OUT.BIN" in out, out)
        machine.send("loadhex a010 11223344")
        out = machine.send("save out.bin a010 4")
        check("saved 4 bytes as OUT.BIN" in out, out)
        machine.send("load out.bin")
        out = machine.send("dump a000")
        check("A000: 11 22 33 44" in out, out)

        machine.send("clear")
        machine.send("sandbox score")
        out = machine.send("logsave testlog.txt")
        check("saved " in out and "as TESTLOG.TXT" in out, out)
        out = machine.send("cat testlog.txt")
        check("Sandbox integrity score" in out, out)
        out = machine.send("logsave testlog.txt")
        check("as TESTLOG.TXT" in out, out)
        out = machine.send("ls")
        check(out.count("TESTLOG.TXT") == 1, out)

        machine.send("save victim.bin a000 4")
        out = machine.send("rm victim.bin")
        check("deleted VICTIM.BIN" in out, out)
        out = machine.send("ls")
        check("VICTIM.BIN" not in out, out)
        out = machine.send("rm victim.bin")
        check("File not found" in out, out)
        machine.send("save victim2.bin a000 4")
        out = machine.send("del victim2.bin")
        check("deleted VICTIM2.BIN" in out, out)

        machine.send("save old.bin a000 4")
        out = machine.send("rename old.bin new.bin")
        check("renamed to NEW.BIN" in out, out)
        out = machine.send("ls")
        check("NEW.BIN" in out and "OLD.BIN" not in out, out)
        out = machine.send("load new.bin")
        check("loaded 4 bytes from NEW.BIN" in out, out)
        out = machine.send("rename new.bin hello.txt")
        check("File already exists" in out, out)
        out = machine.send("rename missing.bin x.bin")
        check("File not found" in out, out)

        out = machine.send("cp hello.txt copy.txt")
        check("copied 27 bytes to COPY.TXT" in out, out)
        out = machine.send("cat copy.txt")
        check("hello from ironshell fat12" in out, out)
        out = machine.send("cp copy.txt copy.txt")
        check("Source and destination are the same" in out, out)
        out = machine.send("cp ret.bin copy.txt")
        check("copied 4 bytes to COPY.TXT" in out, out)
        out = machine.send("load copy.txt")
        check("loaded 4 bytes from COPY.TXT" in out, out)
        out = machine.send("dump a000")
        check("A000: B8 34 12 CB" in out, out)

        out = machine.send("mkdir docs")
        check("created directory DOCS" in out, out)
        out = machine.send("ls")
        check("DOCS" in out and "<DIR>" in out, out)
        out = machine.send("ls docs")
        check("(empty)" in out, out)
        out = machine.send("mkdir docs")
        check("File already exists" in out, out)
        out = machine.send("mkdir missing/sub")
        check("File not found" in out, out)
        out = machine.send("cp hello.txt docs/h.txt")
        check("copied 27 bytes to H.TXT" in out, out)
        out = machine.send("ls docs")
        check("H.TXT" in out, out)
        out = machine.send("cat docs/h.txt")
        check("hello from ironshell fat12" in out, out)
        out = machine.send("mkdir docs/sub")
        check("created directory SUB" in out, out)
        out = machine.send("ls docs")
        check("SUB" in out and "<DIR>" in out, out)
        out = machine.send("save docs/sub/x.bin a000 4")
        check("saved 4 bytes as X.BIN" in out, out)
        out = machine.send("load docs/sub/x.bin")
        check("loaded 4 bytes from X.BIN" in out, out)
        out = machine.send("rename docs/sub docs/other")
        check("renamed to OTHER" in out, out)
        out = machine.send("load docs/other/x.bin")
        check("loaded 4 bytes from X.BIN" in out, out)
        out = machine.send("rename docs/other x.bin")
        check("Cross-directory rename is not supported" in out, out)
        out = machine.send("echo merhaba dunya")
        check("merhaba dunya" in out, out)

        script = b"; comment line\n\necho script_ok\nsandbox score\n"
        machine.send("loadhex a100 " + script.hex())
        out = machine.send("save test.scr a100 %d" % len(script))
        check("saved %d bytes as TEST.SCR" % len(script) in out, out)
        out = machine.send("runscript test.scr")
        check("script_ok" in out and "Sandbox integrity score" in out, out)
        check("lines executed: 2" in out, out)
        out = machine.send("runscript missing.scr")
        check("File not found" in out, out)

        machine.send("loadhex a000 b83412cb")
        out = machine.send("regs")
        check("[DBG] registers:" in out and "IP=A000" in out, out)
        out = machine.send("break a003")
        check("breakpoint set at 0xA003" in out, out)
        out = machine.send("step")
        check("[DBG] step stopped at 0x0000:A003" in out, out)
        out = machine.send("regs")
        check("AX=1234" in out and "IP=A003" in out and "retf" in out, out)
        out = machine.send("trace 1")
        check("[DBG] trace stopped (limit)" in out and "0xA003" in out, out)
        machine.send("loadhex a000 b83412cb")
        machine.send("break a003")
        out = machine.send("trace 8")
        check("[DBG] trace stopped (breakpoint)" in out and "0xA000" in out, out)
        out = machine.send("regs")
        check("AX=1234" in out and "IP=A003" in out, out)
        out = machine.send("break")
        check("breakpoint cleared" in out, out)
        out = machine.send("rm docs/h.txt")
        check("deleted H.TXT" in out, out)
        out = machine.send("ls docs")
        check("H.TXT" not in out and "OTHER" in out, out)


        check("NX: unavailable (P5, legacy paging)" in machine.boot_output, machine.boot_output)
        check("W^X: partial (page RW/US only)" in machine.boot_output, machine.boot_output)

        out = machine.send("mode")
        check("current: rm16" in out, out)
        out = machine.send("mode bogus")
        check("Use: mode <rm16|pm32>" in out, out)

        out = machine.send("asm a000 mov ax, 0x1234")
        check("wrote 3 bytes at 0xA000" in out, out)
        out = machine.send("dump a000")
        check("A000: B8 34 12" in out, out)
        out = machine.send("asm a000 nop")
        check("wrote 1 bytes at 0xA000" in out, out)
        out = machine.send("asm a003 mov [bx], ax")
        check("wrote 2 bytes at 0xA003" in out, out)
        out = machine.send("dump a000")
        check("A000: 90 34 12 89 07" in out, out)
        out = machine.send("asm a000 notamanemonic")
        check("encoding error" in out, out)
        out = machine.send("dump a000")
        check("A000: 90 34 12 89 07" in out, out)
        out = machine.send("asm a010 je 0xa030")
        check("wrote 2 bytes at 0xA010" in out, out)
        out = machine.send("dump a010")
        check("A010: 74 1E" in out, out)

        out = machine.send("mode pm32")
        check("protected mode (32-bit ring3)" in out, out)
        out = machine.send("mode")
        check("current: pm32" in out, out)
        out = machine.send("asm a000 mov eax, 0x12345678")
        check("wrote 5 bytes at 0xA000" in out, out)
        out = machine.send("asm a005 mov ebx, [eax+4]")
        check("wrote 3 bytes at 0xA005" in out, out)
        out = machine.send("asm a008 lea edx, [ebx]")
        check("wrote 2 bytes at 0xA008" in out, out)
        out = machine.send("disasm a000 3")
        check("mov eax, 0x12345678" in out and "mov ebx, [eax+0x04]" in out and "lea edx, [ebx]" in out, out)
        out = machine.send("asm a00a xor eax, eax")
        check("wrote 2 bytes at 0xA00A" in out, out)
        out = machine.send("dump a000")
        check("A000: B8 78 56 34 12 8B 58 04" in out and "A008: 8D 13 31 C0" in out, out)

        machine.send("loadhex a000 b83412000040cd80")
        out = machine.send("step")
        check("step stopped at 0x001B:0000A005" in out, out)
        out = machine.send("regs")
        check("EAX=00001234" in out and "EIP=0000A005" in out, out)
        out = machine.send("step")
        check("step stopped at 0x001B:0000A006" in out, out)
        out = machine.send("regs")
        check("EAX=00001235" in out and "EIP=0000A006" in out, out)
        out = machine.send("undo")
        check("restored snapshot (pm32)" in out, out)
        out = machine.send("regs")
        check("EAX=00001234" in out and "EIP=0000A005" in out, out)
        out = machine.send("trace 4")
        check("trace stopped" in out and "0xA006" in out, out)
        out = machine.send("raw")
        check("shellcode returned from ring 3" in out, out)

        machine.send("mode pm32")
        machine.send("loadhex a000 31c08900")
        machine.send("step")
        out = machine.send("step")
        check("CPU exception during step" in out, out)
        out = machine.send("undo")
        check("restored snapshot (pm32)" in out, out)
        out = machine.send("regs")
        check("EIP=0000A002" in out, out)
        out = machine.send("raw")
        check("fault vec=0x0000000E" in out and "cr2=0x00000000" in out, out)
        out = machine.send("undo")
        check("restored snapshot (pm32)" in out, out)

        machine.send("mode pm32")
        out = machine.send("break a006")
        machine.send("loadhex a000 b83412000040cd80")
        out = machine.send("trace 8")
        check("trace stopped (breakpoint)" in out and "0xA006" in out, out)
        machine.send("break")

        out = machine.send("mode rm16")
        check("real mode (16-bit)" in out, out)
        machine.send("loadhex a000 b83412cb")
        out = machine.send("step")
        check("step stopped at 0x0000:A003" in out, out)
        out = machine.send("undo")
        check("restored snapshot (rm16)" in out, out)
        out = machine.send("regs")
        check("AX=0000" in out and "IP=A000" in out, out)

        results.append("all serial test cases passed")
    finally:
        machine.close()
    for line in results:
        print(line)


if __name__ == "__main__":
    try:
        run_tests()
    except AssertionError as exc:
        print("FAIL:", exc)
        sys.exit(1)
