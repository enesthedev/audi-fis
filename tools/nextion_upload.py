#!/usr/bin/env python3
"""Upload a .tft file to a Nextion display over a USB-serial adapter (macOS/Linux).

Pure Python, no pyserial needed. Implements the Nextion upload protocol v1.2
(the one Nextion Editor uses), with v1.1 as a fallback:
  connect -> whmi-wris <size>,<baud>,1 -> 4096-byte blocks.
  After a block the display answers 0x05 (next block) or 0x08 + 4-byte little-endian
  offset: "this part is already identical on my flash, continue from offset".
  So an upload of a TFT that differs only a little from the one on the display can
  skip the unchanged part (the display decides how much; the rest is sent normally).
  v1.1 (--v11, or automatic fallback): whmi-wri, every block is sent.

Usage (macOS Terminal):
  python3 nextion_upload.py MinikssB5-v3-red.tft            # auto-detects /dev/cu.usbserial*
  python3 nextion_upload.py MinikssB5-v3-red.tft /dev/cu.usbserial-1410
  python3 nextion_upload.py MinikssB5-v3-red.tft --v11      # old protocol, full upload
"""
import glob
import os
import select
import struct
import sys
import termios
import time

FF3 = b"\xff\xff\xff"
BAUDS = [115200, 9600, 57600, 38400, 19200, 4800, 2400]
SPEED = {b: getattr(termios, "B%d" % b) for b in BAUDS}
UPLOAD_BAUD = 115200
BLOCK = 4096


def open_port(path, baud):
    fd = os.open(path, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    attrs = termios.tcgetattr(fd)
    attrs[0] = 0                                                  # iflag
    attrs[1] = 0                                                  # oflag
    attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL       # cflag
    attrs[3] = 0                                                  # lflag
    attrs[4] = attrs[5] = SPEED[baud]
    termios.tcsetattr(fd, termios.TCSANOW, attrs)
    termios.tcflush(fd, termios.TCIOFLUSH)
    return fd


def read_for(fd, seconds):
    end = time.time() + seconds
    data = b""
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], max(0.0, end - time.time()))
        if r:
            try:
                data += os.read(fd, 4096)
            except BlockingIOError:
                pass
    return data


def wait_byte(fd, want, timeout):
    end = time.time() + timeout
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], max(0.0, end - time.time()))
        if r:
            chunk = os.read(fd, 64)
            if want in chunk:
                return True
    return False


def read_exact(fd, n, timeout):
    end = time.time() + timeout
    data = b""
    while len(data) < n and time.time() < end:
        r, _, _ = select.select([fd], [], [], max(0.0, end - time.time()))
        if r:
            try:
                data += os.read(fd, n - len(data))
            except BlockingIOError:
                pass
    return data


def wait_ack(fd, timeout):
    """v1.2 block answer: ('next', None) for 0x05, ('skip', offset) for 0x08 + offset, (None, None) on timeout."""
    end = time.time() + timeout
    while time.time() < end:
        b = read_exact(fd, 1, max(0.0, end - time.time()))
        if b == b"\x05":
            return "next", None
        if b == b"\x08":
            raw = read_exact(fd, 4, 5)   # bazi yazilimlar konum baytlarini gecikmeli yollar
            if len(raw) != 4:
                return None, None
            return "skip", struct.unpack("<I", raw)[0]
    return None, None


def send(fd, text):
    os.write(fd, text.encode("ascii") + FF3)


def connect(path):
    for baud in BAUDS:
        fd = open_port(path, baud)
        send(fd, "")                      # flush any partial command on the display
        send(fd, "DRAKJHSUYDGBNCJHGJKSHBDN")
        send(fd, "connect")
        reply = read_for(fd, 0.6)
        if b"comok" in reply:
            print("Ekran bulundu @ %d baud: %s" % (baud, reply.split(b"\xff")[0].decode(errors="replace")))
            return fd, baud
        os.close(fd)
    return None, None


def start_upload(port, size, v12):
    """Connect and send the upload command. Returns the fd (at UPLOAD_BAUD, display ready) or None."""
    fd, baud = connect(port)
    if fd is None:
        sys.exit("Ekran cevap vermedi. TX/RX kablolarini capraz bagladiginizdan ve ekranin beslendiginden emin olun.")
    if v12:
        send(fd, "whmi-wris %d,%d,1" % (size, UPLOAD_BAUD))
    else:
        send(fd, "whmi-wri %d,%d,0" % (size, UPLOAD_BAUD))
    time.sleep(0.05)
    if baud != UPLOAD_BAUD:
        os.close(fd)
        fd = open_port(port, UPLOAD_BAUD)
    if wait_byte(fd, b"\x05", 5):
        return fd
    os.close(fd)
    return None


def write_all(fd, block):
    view = memoryview(block)
    while view:
        try:
            n = os.write(fd, view)
            view = view[n:]
        except BlockingIOError:
            select.select([], [fd], [], 1)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    v12 = "--v11" not in sys.argv
    if not args:
        print(__doc__)
        sys.exit(1)
    tft = args[0]
    if len(args) > 1:
        port = args[1]
    else:
        ports = sorted(glob.glob("/dev/cu.usbserial*") + glob.glob("/dev/cu.PL2303*") + glob.glob("/dev/ttyUSB*"))
        if not ports:
            sys.exit("Seri port bulunamadi. Adaptor takili mi, surucusu yuklu mu? (ls /dev/cu.*)")
        port = ports[0]
    size = os.path.getsize(tft)
    print("Port: %s   Dosya: %s (%d bayt)" % (port, tft, size))

    fd = start_upload(port, size, v12)
    if fd is None and v12:
        # eski ekran yazilimi v1.2'yi bilmiyor olabilir: v1.1 ile tam yukleme
        print("Ekran v1.2 (atlamali) yuklemeyi kabul etmedi, v1.1 (tam yukleme) deneniyor...")
        time.sleep(1)
        v12 = False
        fd = start_upload(port, size, v12)
    if fd is None:
        sys.exit("Ekran yuklemeyi kabul etmedi (0x05 gelmedi).")
    print("Protokol: %s" % ("v1.2 (degismeyen kisim atlanabilir)" if v12 else "v1.1 (tam yukleme)"))

    pos = 0          # dosyada siradaki blogun baslangici
    sent = 0         # gercekten gonderilen bayt
    skipped = 0      # ekranin "zaten ayni" dedigi bayt
    start = time.time()
    with open(tft, "rb") as f:
        while pos < size:
            f.seek(pos)
            block = f.read(BLOCK)
            write_all(fd, block)
            sent += len(block)
            pos += len(block)
            if v12:
                kind, off = wait_ack(fd, 5)
                if kind is None:
                    sys.exit("\nBlok onayi gelmedi (%d/%d bayt). Ekrani yeniden baslatip tekrar deneyin." % (pos, size))
                # 0x08 + konum (ESPHome ile ayni): konum > 0 ise oradan devam, 0 = sirayla devam
                if kind == "skip" and off > 0:
                    if off > pos:
                        skipped += min(off, size) - pos
                    pos = off
            elif not wait_byte(fd, b"\x05", 5):
                sys.exit("\nBlok onayi gelmedi (%d/%d bayt). Ekrani yeniden baslatip tekrar deneyin." % (pos, size))
            pct = min(pos, size) * 100 // size
            rate = sent / max(0.001, time.time() - start) / 1024
            sys.stdout.write("\rYukleniyor: %3d%%  (gonderilen %d, atlanan %d / %d bayt, %.1f KB/s)" % (pct, sent, skipped, size, rate))
            sys.stdout.flush()
    print("\nTamam (%.0f sn). Ekran kendini yeniden baslatacak." % (time.time() - start))
    os.close(fd)


if __name__ == "__main__":
    main()
