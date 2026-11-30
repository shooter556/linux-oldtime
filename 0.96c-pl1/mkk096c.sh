#!/usr/bin/env bash
set -eu -o pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
TAG=0.96c-patch1
# release date of 0.96c.pl1 (kernel history table, docs/history/0.96.html)
MTIME='1992-07-11 20:16:04'
SRC= OLF= OUT= FORCE=0

usage() {
    echo "Usage: $(basename "$0") -s|--source DIR -l|--oldlinux DIR -o|--output FLOPPY_IMAGE [-f|--force]"
    echo
    echo "Build k096c.flp, a 1.44M raw floppy for the installed 0.95 hard disk system:"
    echo "the guest script /tmp/k (from kinst.sh.in), then two compressed v7 tars:"
    echo "  kernel  usr/src/linux: $TAG from the history repo, files dated $MTIME;"
    echo "          Makefile: ROOT_DEV=/dev/hda2, KBD_US, HOSTCC without -static;"
    echo "          gcc 2.0 asm fixes in kernel/math/sqrt.c and kernel/blk_drv/scsi/seagate.c"
    echo "  libs    lib/libc.so.2.2 (MCC boot image) and lib/libm.so.2.2 (MCC util, 387 version),"
    echo "          the shared images that MCC's gcc 2.2.2d and its tools are linked against"
    echo "gcc 2.2.2d itself comes from MCC's comp-1 and comp-2 floppies, used as they are."
    echo
    echo "  -s, --source DIR    local clone of the Linux history repo"
    echo "                      https://git.kernel.org/pub/scm/linux/kernel/git/history/history.git"
    echo "  -l, --oldlinux DIR  oldlinux-files tree (for distributions/MCC/mcc-0.97-p2-12.full)"
    echo "  -o, --output FILE   floppy image to write"
    echo "  -f, --force         overwrite FILE if it exists"
    echo "  -h, --help          show this help"
    exit 1
}

[ $# -ge 1 ] || usage
while [ $# -gt 0 ]; do
    case "$1" in
        -s|--source) SRC=${2:?}; shift 2 ;;
        -l|--oldlinux) OLF=${2:?}; shift 2 ;;
        -o|--output) OUT=${2:?}; shift 2 ;;
        -f|--force) FORCE=1; shift ;;
        *) usage ;;
    esac
done
[ -n "$SRC" ] && [ -n "$OLF" ] && [ -n "$OUT" ] || usage
git -C "$SRC" rev-parse -q --verify "refs/tags/$TAG^{tree}" >/dev/null || { echo "[ERROR] no tag '$TAG' in '$SRC'" >&2; exit 1; }
MCC=$OLF/distributions/MCC/mcc-0.97-p2-12.full
[ -f "$MCC/boot.image.1440" ] && [ -f "$MCC/util.image.1440" ] || { echo "[ERROR] no MCC 0.97-p2-12 images under '$OLF'" >&2; exit 1; }
[ ! -e "$OUT" ] || [ $FORCE = 1 ] || { echo "[ERROR] $OUT exists (use -f)" >&2; exit 1; }
command -v compress >/dev/null || { echo "[ERROR] need ncompress (compress)" >&2; exit 1; }

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/k/usr/src" "$W/l/lib"

git -C "$SRC" archive --prefix=usr/src/linux/ "$TAG" | tar xf - -C "$W/k"

python3 -I - "$W/k/usr/src/linux" <<'PYEOF'
import sys, os
d = sys.argv[1]

def patch(rel, old, new):
    p = os.path.join(d, rel); s = open(p, encoding='latin-1').read()
    if s.count(old) != 1:
        sys.exit('[ERROR] patch target not unique in ' + rel)
    open(p, 'w', encoding='latin-1').write(s.replace(old, new))

patch('Makefile', '\nROOT_DEV = /dev/hdb1\n', '\nROOT_DEV = /dev/hda2\n')
patch('Makefile', '\nKEYBOARD = -DKBD_FINNISH -DKBDFLAGS=0\n', '\nKEYBOARD = -DKBD_US -DKBDFLAGS=0\n')
# gcc 2.0 for 0.12 is i386-gas-sysv: no -static
patch('Makefile', '\nHOSTCC\t=gcc -static\n', '\nHOSTCC\t=gcc\n')
# gcc 2.0 has no "b" (ebx) constraint, and an input register must not be clobbered;
# the asm only reads bx and cx as pointers
patch('kernel/math/sqrt.c', '::"b" ((long) a),"c" ((long) tmp)\n\t\t:"ax","bx","cx","dx");',
      '::"S" ((long) a),"c" ((long) tmp)\n\t\t:"ax","dx");')
# gcc 2.0 takes only the short register names in a clobber list
s = 'seagate.c'
p = os.path.join(d, 'kernel/blk_drv/scsi', s); t = open(p, encoding='latin-1').read()
if t.count('"ebx", "ecx", "edi", "esi"); ') != 2:
    sys.exit('[ERROR] patch target not found twice in ' + s)
open(p, 'w', encoding='latin-1').write(t.replace('"ebx", "ecx", "edi", "esi"); ', '"bx", "cx", "di", "si"); '))
PYEOF

# a file of a Minix v1 image (7 direct zones + 1 indirect is enough here)
minixcat() {
    python3 -I - "$1" "$2" <<'PYEOF'
import sys, struct
img = open(sys.argv[1], 'rb').read()
B = lambda n: img[n*1024:(n+1)*1024]
ni, nz, im, zm = struct.unpack('<HHHH', B(1)[:8]); it = 2 + im + zm
def inode(n):
    n -= 1; b = B(it + n // 32); o = (n % 32) * 32
    m, u, s = struct.unpack('<HHI', b[o:o+8]); return s, struct.unpack('<9H', b[o+14:o+32])
def data(z, s):
    zs = list(z[:7]) + (list(struct.unpack('<512H', B(z[7]))) if z[7] else [])
    return b''.join(B(q) if q else b'\0'*1024 for q in zs[:(s+1023)//1024])[:s]
ino = 1
for name in sys.argv[2].strip('/').split('/'):
    s, z = inode(ino); dd = data(z, s)
    for o in range(0, len(dd), 16):
        n, nm = struct.unpack('<H14s', dd[o:o+16])
        if n and nm.rstrip(b'\0').decode('latin-1') == name: ino = n; break
    else: sys.exit('[ERROR] not found: ' + sys.argv[2])
s, z = inode(ino); sys.stdout.buffer.write(data(z, s))
PYEOF
}

# MCC's boot image: kernel, then from block 290 the 558-block Minix root fs
dd if="$MCC/boot.image.1440" of="$W/bootfs" bs=1024 skip=290 count=558 status=none
[ "$(od -An -tx2 -j1040 -N2 "$W/bootfs" | tr -d ' ')" = 137f ] || { echo "[ERROR] no Minix fs at block 290 of boot.image.1440" >&2; exit 1; }
minixcat "$W/bootfs" /lib/libc.so.2.2 > "$W/l/lib/libc.so.2.2"
minixcat "$MCC/util.image.1440" /tar.Z.files/hard.tar.Z | gzip -dc | tar xf - -C "$W/l" lib/libm.so.2.2
chmod 755 "$W/l/lib/"*

pack() { tar --format=v7 --owner=0 --group=0 --sort=name --mtime="$1" -cf - -C "$2" "$3" | compress -c > "$4"; }
pack "$MTIME" "$W/k" usr "$W/kernel.tar.Z"
# both images are dated so in MCC's archives
pack '1992-08-16 09:02' "$W/l" lib "$W/libs.tar.Z"

blocks() { echo $(( ($(stat -c%s "$1") + 1023) / 1024 )); }
SCRIPT_N=8
KER_O=$SCRIPT_N KER_N=$(blocks "$W/kernel.tar.Z")
LIB_O=$((KER_O + KER_N)) LIB_N=$(blocks "$W/libs.tar.Z")
[ $((LIB_O + LIB_N)) -le 1440 ] || { echo "[ERROR] needs $((LIB_O + LIB_N)) blocks > 1440" >&2; exit 1; }

sed -e "s/@SCRIPT_N@/$SCRIPT_N/; s/@KER_O@/$KER_O/; s/@KER_N@/$KER_N/; s/@LIB_O@/$LIB_O/; s/@LIB_N@/$LIB_N/" \
    "$HERE/kinst.sh.in" > "$W/k.sh"
! grep -n -E '@[A-Z_]+@' "$W/k.sh" || { echo "[ERROR] unreplaced placeholder" >&2; exit 1; }
[ $(blocks "$W/k.sh") -le $SCRIPT_N ] || { echo "[ERROR] script > $SCRIPT_N KB" >&2; exit 1; }

dd if=/dev/zero of="$OUT" bs=1024 count=1440 status=none
dd if="$W/k.sh" of="$OUT" bs=1024 conv=notrunc status=none
dd if="$W/kernel.tar.Z" of="$OUT" bs=1024 seek="$KER_O" conv=notrunc status=none
dd if="$W/libs.tar.Z" of="$OUT" bs=1024 seek="$LIB_O" conv=notrunc status=none
printf '%-9s %5s %5s\n' item skip count script 0 $SCRIPT_N kernel $KER_O $KER_N libs $LIB_O $LIB_N
echo "used $((LIB_O + LIB_N)) / 1440 blocks -> $OUT"
echo "kernel source files are dated $MTIME: the guest clock must be later than that"
