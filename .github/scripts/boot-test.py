#!/usr/bin/env python3
"""Boot an ISO in QEMU and check that it reaches a desktop session.

    boot-test.py <iso|none> [--out DIR] [--timeout SECONDS] [--check SHELL]
                 [--disk FILE] [--tpm] [--vars FILE]

The kernel command line is in the signed UKI, so the test is injected through
systemd credentials (SMBIOS type 11), which systemd imports at boot:

- a unit, fdms-boot-test.service, pulled in by multi-user.target, that waits
  for boot to finish and for --check to succeed (default: the live user's
  niri session), then writes a report to the serial port and powers off
- the script it runs

The report (DIR/report.log, from a virtio-serial port) has the kernel, the
image version, the system state, failed units and the boot's errors, and
ends with "FDMS-BOOT-TEST: PASS" or "FAIL". DIR/serial.log is the console. When the VM does not get that far
before --timeout, a screenshot is saved as DIR/screen.png.

For an installation test: --disk adds a virtio disk (FILE, created sparse
when missing), --tpm a software TPM (swtpm, state kept in DIR/tpm), --vars
keeps the UEFI variables in FILE; a second run with "none" for the ISO then
boots what was installed.

Exits 0 on PASS, 1 otherwise. Needs qemu-system-x86_64, OVMF (without Secure
Boot: the UKI is signed with our own keys; see OVMF_CODE below) and /dev/kvm.
"""

import argparse
import base64
import json
import os
import pathlib
import re
import socket
import struct
import subprocess
import sys
import tempfile
import time
import zlib

# Ubuntu's (the CI runner); elsewhere set OVMF_CODE/OVMF_VARS or AAVMF_CODE/AAVMF_VARS
OVMF_CODE = os.environ.get("OVMF_CODE", "/usr/share/OVMF/OVMF_CODE_4M.fd")
OVMF_VARS = os.environ.get("OVMF_VARS", "/usr/share/OVMF/OVMF_VARS_4M.fd")
AAVMF_CODE = os.environ.get("AAVMF_CODE", "/usr/share/AAVMF/AAVMF_CODE.fd")
AAVMF_VARS = os.environ.get("AAVMF_VARS", "/usr/share/AAVMF/AAVMF_VARS.fd")
MARKER = "FDMS-BOOT-TEST:"

# The live ISO logs the passwordless "live" user straight into niri
DEFAULT_CHECK = "pgrep -u live -x niri >/dev/null && systemctl --user -M live@ is-active graphical-session.target"

UNIT = """\
[Unit]
Description=freedesktop-dms boot test
After=multi-user.target graphical.target

[Service]
# not oneshot: that would make it part of the boot it waits for
Type=exec
ExecStart=/bin/bash /run/credentials/@system/fdms-boot-test.sh
"""

SCRIPT = """\
#!/bin/bash
# Run by fdms-boot-test.service in the VM. The report goes to a port of its
# own; the serial console has systemd's messages.
exec >/dev/virtio-ports/fdms.report 2>&1
echo "{marker} started, kernel $(uname -r)"
timeout {wait} systemctl is-system-running --wait >/dev/null
state=$(systemctl is-system-running)
result=FAIL
for _ in $(seq 1 {tries}); do
    if {check}; then result=PASS; break; fi
    sleep 5
done
echo "== image"
grep -E '^(PRETTY_NAME|IMAGE_VERSION)=' /usr/lib/os-release
echo "== kernel: $(uname -r)"
echo "== system state: ${{state}}"
echo "== failed units"
systemctl --failed --no-legend --plain
echo "== check: {check_q}"
echo "== errors in this boot"
journalctl -b -p err -q --no-pager | tail -n 80
if [ "${{result}}" = FAIL ]; then
    echo "== journal (last 300 lines)"
    journalctl -b -q --no-pager -o short-monotonic | tail -n 300
fi
echo "{marker} ${{result}}"
sync
systemctl poweroff
"""


def credential(name, text):
    return ["-smbios", f"type=11,value=io.systemd.credential.binary:{name}={base64.b64encode(text.encode()).decode()}"]


def write_png(ppm, png):
    """QEMU's screendump writes PPM (P6); convert it without extra tools."""
    data = ppm.read_bytes()
    m = re.match(rb"\s*(P6)\s+(\d+)\s+(\d+)\s+(\d+)\s", data)
    if not m:
        raise ValueError("invalid or truncated PPM header")
    width, height, maxval = int(m.group(2)), int(m.group(3)), int(m.group(4))
    if width <= 0 or height <= 0 or maxval != 255:
        raise ValueError(f"unsupported PPM header: {width}x{height} maxval={maxval}")
    pixels = data[m.end():]
    if len(pixels) < width * height * 3:
        raise ValueError(f"truncated PPM pixel data: got {len(pixels)} of {width * height * 3} bytes")
    raw = b"".join(b"\0" + pixels[y * width * 3:(y + 1) * width * 3] for y in range(height))

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    png.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def qmp(path, *commands, timeout=10):
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(timeout)
        s.connect(str(path))
        with s.makefile("rw") as f:
            f.readline()  # greeting
            for cmd in ({"execute": "qmp_capabilities"}, *commands):
                f.write(json.dumps(cmd) + "\n")
                f.flush()
                while "return" not in (reply := json.loads(f.readline())) and "error" not in reply:
                    pass


def build_qemu_cmd(args, fw_code, vars_, extra, serial, report_log, qmp_sock, script):
    creds = [
        *credential("systemd.extra-unit.fdms-boot-test.service", UNIT),
        *credential("systemd.unit-dropin.multi-user.target", "[Unit]\nWants=fdms-boot-test.service\n"),
        *credential("fdms-boot-test.sh", script),
        *[arg for c in args.credential for arg in credential(*c.split("=", 1))],
    ]
    common = [
        "-m", args.memory, "-smp", "4", "-no-reboot",
        "-drive", f"if=pflash,format=raw,readonly=on,file={fw_code}",
        "-drive", f"if=pflash,format=raw,file={vars_}",
        *extra,
        "-display", "none",
        "-serial", f"file:{serial}",
        "-device", "virtio-serial-pci",
        "-chardev", f"file,id=report,path={report_log}",
        "-device", "virtserialport,chardev=report,name=fdms.report",
        "-qmp", f"unix:{qmp_sock},server=on,wait=off",
        "-netdev", "user,id=net0",
        "-device", "virtio-net-pci,netdev=net0,romfile=",
        *creds,
    ]
    if args.arch == "aarch64":
        # linux-aurora uses 16 KiB pages (CONFIG_ARM64_16K_PAGES=y). Standard
        # server ARM64 CPUs (e.g. Neoverse N1/N2 on cloud runners) lack 16K
        # stage-1 granule support in hardware, so only auto-select KVM on a
        # 16K host; multi-threaded TCG always supports 16K guests.
        host_16k = os.sysconf("SC_PAGE_SIZE") == 16384
        use_kvm = args.accel == "kvm" or (
            args.accel == "auto" and host_16k and os.access("/dev/kvm", os.R_OK | os.W_OK)
        )
        if use_kvm:
            accel_args = ["-enable-kvm", "-machine", "virt,gic-version=host", "-cpu", "host"]
        else:
            # neoverse-n2 supports 16 KiB pages (TGran16) with 48-bit VA,
            # avoiding QEMU 8.2's -cpu max LPA2+16K prefetch abort in
            # free_initmem(), and pauth=off avoids slow software QARMA under TCG.
            accel_args = [
                "-accel", "tcg,thread=multi",
                "-machine", "virt,gic-version=3",
                "-cpu", "neoverse-n2,pauth=off",
            ]
        return [
            "qemu-system-aarch64",
            *accel_args,
            "-device", "virtio-gpu-pci",
            *common,
        ]
    return [
        "qemu-system-x86_64", "-enable-kvm",
        "-machine", "q35,smm=on" if args.secure_firmware else "q35",
        *(["-global", "driver=cfi.pflash01,property=secure,value=on"] if args.secure_firmware else []),
        "-cpu", "host",
        "-device", "virtio-vga",
        *common,
    ]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("iso", help='the ISO to boot, or "none" to boot from --disk')
    ap.add_argument("--arch", choices=["x86_64", "aarch64"], default="x86_64",
                    help="guest architecture (default: x86_64)")
    ap.add_argument("--accel", choices=["auto", "kvm", "tcg"], default="auto",
                    help="QEMU accelerator for aarch64 (default: auto, falls back to TCG without /dev/kvm)")
    ap.add_argument("--out", default="boot-test")
    ap.add_argument("--timeout", type=int, default=900, help="seconds until the VM must have reported")
    ap.add_argument("--check", default=DEFAULT_CHECK, help="shell condition, run in the VM, that must succeed")
    ap.add_argument("--memory", default="6G")
    ap.add_argument("--disk", help="virtio disk image (created sparse, 64G, when missing)")
    ap.add_argument("--tpm", action="store_true", help="software TPM 2.0, state in DIR/tpm")
    ap.add_argument("--vars", help="UEFI variable store to keep (copied from OVMF_VARS/AAVMF_VARS when missing)")
    ap.add_argument("--secure-firmware", action="store_true",
                    help="firmware with Secure Boot support (SMM; OVMF_CODE must be a secure build); "
                         "a fresh --vars is in Setup Mode")
    ap.add_argument("--usb", action="store_true",
                    help="attach the ISO as a USB stick (as on real hardware) instead of a CD-ROM")
    ap.add_argument("--credential", action="append", default=[], metavar="NAME=VALUE",
                    help="extra system credential, e.g. cryptsetup.passphrase=<recovery key>")
    args = ap.parse_args()

    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    serial, report_log = out / "serial.log", out / "report.log"
    serial.unlink(missing_ok=True)
    report_log.unlink(missing_ok=True)
    # leave a third of the time for the check after boot has finished
    wait = args.timeout * 2 // 3
    script = SCRIPT.format(marker=MARKER, wait=wait, tries=max(1, args.timeout // 3 // 5),
                           check=args.check, check_q=re.sub(r"[\\'\"$`]", "", args.check))

    fw_code = AAVMF_CODE if args.arch == "aarch64" else OVMF_CODE
    fw_vars = AAVMF_VARS if args.arch == "aarch64" else OVMF_VARS

    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)
        vars_ = pathlib.Path(args.vars) if args.vars else tmp / "OVMF_VARS.fd"
        if not vars_.exists():
            vars_.write_bytes(pathlib.Path(fw_vars).read_bytes())
        qmp_sock = tmp / "qmp.sock"
        extra = []
        if args.iso != "none" and args.usb:
            extra += ["-device", "qemu-xhci,id=xhci",
                      "-drive", f"if=none,id=stick,file={args.iso},format=raw,readonly=on",
                      "-device", "usb-storage,bus=xhci.0,drive=stick,removable=on"]
        elif args.iso != "none" and args.arch == "aarch64":
            extra += ["-device", "virtio-scsi-pci,id=scsi0",
                      "-drive", f"if=none,id=cd0,file={args.iso},format=raw,readonly=on",
                      "-device", "scsi-cd,bus=scsi0.0,drive=cd0"]
        elif args.iso != "none":
            extra += ["-drive", f"file={args.iso},media=cdrom,readonly=on"]
        if args.disk:
            disk = pathlib.Path(args.disk)
            if not disk.exists():
                with open(disk, "wb") as f:
                    f.truncate(64 << 30)
            extra += ["-drive", f"file={disk},format=raw,if=virtio,cache=unsafe"]
        swtpm = None
        vm = None
        try:
            if args.tpm:
                state = out / "tpm"
                state.mkdir(exist_ok=True)
                sock = tmp / "swtpm.sock"
                swtpm = subprocess.Popen(["swtpm", "socket", "--tpm2", "--tpmstate", f"dir={state}",
                                          "--ctrl", f"type=unixio,path={sock}"])
                for _ in range(50):
                    if sock.exists():
                        break
                    time.sleep(0.1)
                tpm_dev = "tpm-tis-device" if args.arch == "aarch64" else "tpm-crb"
                extra += ["-chardev", f"socket,id=chrtpm,path={sock}",
                          "-tpmdev", "emulator,id=tpm0,chardev=chrtpm", "-device", f"{tpm_dev},tpmdev=tpm0"]
            cmd = build_qemu_cmd(args, fw_code, vars_, extra, serial, report_log, qmp_sock, script)
            start = time.monotonic()
            vm = subprocess.Popen(cmd)
            try:
                vm.wait(timeout=args.timeout + 120)
            except subprocess.TimeoutExpired:
                print(f"No report after {args.timeout + 120} s; taking a screenshot", file=sys.stderr)
                try:
                    qmp(qmp_sock, {"execute": "screendump", "arguments": {"filename": str(tmp / "screen.ppm")}})
                    write_png(tmp / "screen.ppm", out / "screen.png")
                except (OSError, ValueError) as e:
                    print(f"Screenshot failed: {e}", file=sys.stderr)
                vm.kill()
                vm.wait()
            elapsed = int(time.monotonic() - start)
        finally:
            if vm and vm.poll() is None:
                vm.kill()
                vm.wait()
            if swtpm:
                if swtpm.poll() is None:
                    swtpm.terminate()
                try:
                    swtpm.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    swtpm.kill()
                    swtpm.wait()

    report = report_log.read_text(errors="replace") if report_log.exists() else ""
    print(report or "(the test unit never ran: no report; see serial.log)")
    passed = f"{MARKER} PASS" in report
    print(f"Boot test {'passed' if passed else 'FAILED'} after {elapsed} s")
    sys.exit(0 if passed else 1)


if __name__ == "__main__":
    main()
