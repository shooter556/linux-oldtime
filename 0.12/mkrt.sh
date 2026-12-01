#!/usr/bin/env bash
set -eu -o pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${OLDLINUX:-}
NG= HIST= OUT= FORCE=0

usage() {
    echo "Usage: $(basename "$0") -s|--source DIR -g|--netgems DIR -k|--history DIR -o|--output FLOPPY_IMAGE [-f|--force]"
    echo
    echo "Build rt1.flp (1.44M), phase 1 of rebuilding the root tools from source on"
    echo "Linux 0.12 with gcc 1.40: lib-0.12 source, 0.12 kernel headers, fileutils 3.1,"
    echo "textutils 1.1, tar 1.10, plus build helpers (tr, bison 1.14, echo.c), the stock"
    echo "libc-0.12.a for comparison, fread.c with the EOF fix from lib.patch.Z, and the"
    echo "guest script rt.sh. The image is a minix v1 filesystem (mkfs.minix -1 -n 14,"
    echo "filled through sudo mount -o loop)."
    echo
    echo "  -s, --source DIR   oldlinux-files tree (default: \$OLDLINUX)"
    echo "  -g, --netgems DIR  NetGems 1991 CD tree (its gnu/ holds the GNU sources)"
    echo "  -k, --history DIR  Linux history.git clone (tag 0.12 gives include/)"
    echo "  -o, --output FILE  floppy image to write"
    echo "  -f, --force        overwrite FILE if it exists"
    echo "  -h, --help         show this help"
    exit 1
}

[ $# -ge 1 ] || usage
while [ $# -gt 0 ]; do
    case "$1" in
        -s|--source) SRC=${2:?}; shift 2 ;;
        -g|--netgems) NG=${2:?}; shift 2 ;;
        -k|--history) HIST=${2:?}; shift 2 ;;
        -o|--output) OUT=${2:?}; shift 2 ;;
        -f|--force) FORCE=1; shift ;;
        *) usage ;;
    esac
done
[ -n "$OUT" ] && [ -n "$NG" ] && [ -n "$HIST" ] || usage
L=$SRC/libs/libc/libc-0.1x
B12=$SRC/Linux-0.12/binaries
for f in "$L/lib-0.12.tar.Z" "$L/libc-0.12.a.Z" "$L/include-0.11.tar.Z" "$L/lib.patch.Z" "$B12/usr.bin/tr.Z" "$B12/compilers/bison.tar.Z" \
         "$NG/gnu/fileutils-3.1.tar.Z" "$NG/gnu/textutils-1.1.tar.Z" "$NG/gnu/tar-1.10.tar.Z"; do
    [ -f "$f" ] || { echo "[ERROR] missing $f" >&2; exit 1; }
done
git -C "$HIST" rev-parse -q --verify 0.12 >/dev/null || { echo "[ERROR] no tag 0.12 in '$HIST'" >&2; exit 1; }
[ ! -e "$OUT" ] || [ $FORCE = 1 ] || { echo "[ERROR] $OUT exists (use -f)" >&2; exit 1; }
for c in compress mkfs.minix fsck.minix; do
    command -v $c >/dev/null || { echo "[ERROR] need $c" >&2; exit 1; }
done

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
R=$W/flp
mkdir -p "$R/include" "$W/x" "$W/mnt"

cp "$L/lib-0.12.tar.Z" "$L/libc-0.12.a.Z" "$B12/usr.bin/tr.Z" "$B12/compilers/bison.tar.Z" "$R/"
# minix v1 names are at most 14 characters
cp "$NG/gnu/fileutils-3.1.tar.Z" "$R/fu-3.1.tar.Z"
cp "$NG/gnu/textutils-1.1.tar.Z" "$R/tu-1.1.tar.Z"
cp "$NG/gnu/tar-1.10.tar.Z" "$R/"
cp "$HERE/rt.sh" "$R/rt.sh"

# 0.12 headers: the kernel's include/ over /usr/include. string.h stays the installed (size_t)
# one for gcc 2.0; the kernel's int-strlen one is used only while building libc.
git -C "$HIST" archive 0.12 include | tar xf - -C "$W/x"
mv "$W/x/include/string.h" "$R/string.h.k"
cp -r "$W/x/include/." "$R/include/"
# limits.h and grp.h are from include-0.11.tar.Z (what install.flp put in /usr/include),
# brought in line with 0.12: NGROUPS_MAX as the kernel's NGROUPS, setgroups as in unistd.h
gzip -dc "$L/include-0.11.tar.Z" | tar xf - -C "$W/x" include-0.12/limits.h include-0.12/grp.h
sed -e 's|^#define NGROUPS_MAX        0\t/\* supplemental group IDs not available \*/|#define NGROUPS_MAX       32|' \
    "$W/x/include-0.12/limits.h" > "$R/include/limits.h"
sed -e 's|^extern int EXFUN(setgroups, (size_t __n, CONST gid_t \*groups));|extern int EXFUN(setgroups, (int __n, gid_t *groups));|' \
    "$W/x/include-0.12/grp.h" > "$R/include/grp.h"
grep -q '^#define NGROUPS_MAX       32$' "$R/include/limits.h" || { echo "[ERROR] limits.h not patched" >&2; exit 1; }
grep -q 'EXFUN(setgroups, (int __n, gid_t \*groups))' "$R/include/grp.h" || { echo "[ERROR] grp.h not patched" >&2; exit 1; }
# textutils' system.h includes <memory.h> whenever STDC_HEADERS is set
printf '#ifndef _MEMORY_H\n#define _MEMORY_H\n#include <string.h>\n#endif\n' > "$R/include/memory.h"

# fread.c with the second hunk of lib.patch.Z (the first, readsize = 0, is already in lib-0.12):
# set _IOEOF when __ioread hits EOF
gzip -dc "$L/lib.patch.Z" | grep -q '^+     if (red == 0)$' || { echo "[ERROR] lib.patch.Z: no EOF hunk" >&2; exit 1; }
gzip -dc "$L/lib-0.12.tar.Z" | tar xf - -C "$W/x" lib/estdio/fread.c
awk '{ print } p && /^      ;$/ { print ""; print "    if (red == 0)"; print "      SETFLAG(fp, _IOEOF);"; n++ }
     { p = /^\t p \+= red, reed -= red\)$/ } END { exit n != 1 }' "$W/x/lib/estdio/fread.c" > "$R/fread.c" ||
    { echo "[ERROR] fread.c not patched" >&2; exit 1; }

# make runs simple commands without a shell, and 0.12 has echo only as a bash builtin
cat > "$R/echo.c" <<'EOF'
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv)
{
	int i = 1, nl = 1;

	if (argc > 1 && !strcmp(argv[1], "-n"))
		nl = 0, i++;
	for (; i < argc; i++) {
		write(1, argv[i], strlen(argv[i]));
		if (i < argc - 1)
			write(1, " ", 1);
	}
	if (nl)
		write(1, "\n", 1);
	return 0;
}
EOF

LONG=$(cd "$R" && find . -name '???????????????*' | head -1)
[ -z "$LONG" ] || { echo "[ERROR] name longer than 14: $LONG" >&2; exit 1; }
dd if=/dev/zero of="$W/flp.img" bs=1024 count=1440 status=none
mkfs.minix -1 -n 14 "$W/flp.img" 1440 >/dev/null
sudo mount -t minix -o loop "$W/flp.img" "$W/mnt"
trap 'mountpoint -q "$W/mnt" && sudo umount "$W/mnt"; rm -rf "$W"' EXIT
sudo cp -r "$R/." "$W/mnt/"
sudo chown -R 0:0 "$W/mnt"
df -k "$W/mnt" | tail -1 | awk '{print "used " $3 " / " $2 " KB"}'
sudo umount "$W/mnt"
fsck.minix -f "$W/flp.img" >/dev/null || { echo "[ERROR] fsck.minix failed" >&2; exit 1; }
mv "$W/flp.img" "$OUT"
echo "-> $OUT"
