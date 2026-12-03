#!/usr/bin/env bash
set -eu -o pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${OLDLINUX:-}
NG= HIST= WC= OUT= PH= FORCE=0

usage() {
    echo "Usage: $(basename "$0") -p|--phase 1|2|3 -s|--source DIR -k|--history DIR -g|--netgems DIR [-w|--walnut DIR] -o|--output FLOPPY_IMAGE [-f|--force]"
    echo
    echo "Build a 1.44M minix v1 floppy (mkfs.minix -1 -n 14, filled through sudo mount -o loop)"
    echo "for rebuilding the root tools from source on Linux 0.12 with gcc 1.40. Every floppy"
    echo "carries the same guest script rt.sh."
    echo "  phase 1 (rt1.flp), base and system tools. Needs -w."
    echo "    lib-0.12 source, 0.12 kernel headers, fileutils 3.1, textutils 1.1, tar 1.10, build"
    echo "    helpers (tr, bison 1.14, echo.c), the stock libc-0.12.a for comparison, fread.c with the"
    echo "    EOF fix from lib.patch.Z; compress 4.3d, fdisk 0.91 (+ hdreg.h from its ioctl.patch,"
    echo "    fdisk.c flushing its prompts), system-0.12 (mkfs mknod mkswap fsck), mount, umount, sync.c."
    echo "  phase 2 (rt2.flp), everyday tools:"
    echo "    shellutils 1.5, grep 1.5 (dfa.h without its size_t typedef), sed 1.08, stty 0.1,"
    echo "    uniq 5.2 (+ 4.3BSD-Reno getopt.c), update.c (reconstructed), gawk 2.11 (unpacked from"
    echo "    comp.sources.unix v22i087-102, + gawk-2.11-linux.diff); elvis 1.4 (+ elvis.mk, the"
    echo "    System-V settings of its Makefile.mix), file 1.x (Ian Darwin, v13i027-028), poeigl 1.2"
    echo "    (init, getty, login)."
    echo "  phase 3 (rt3.flp), bash and the boot floppy:"
    echo "    bash 1.10 with bash-1.10-linux.diff (the bash-1.12.lx changes) applied; the stock 0.12"
    echo "    kernel source (from -k) and the RAM root's /etc/rc, to build a boot floppy whose RAM"
    echo "    disk (blocks 256-1439) holds the install tools."
    echo
    echo "  -p, --phase N      1 to 3"
    echo "  -s, --source DIR   oldlinux-files tree (default: \$OLDLINUX)"
    echo "  -k, --history DIR  Linux history.git clone (tag 0.12 gives include/)"
    echo "  -g, --netgems DIR  NetGems 1991 CD tree (its gnu/ holds the GNU sources)"
    echo "  -w, --walnut DIR   Walnut Creek Source Code CD-ROM (March 1992) tree, or just its"
    echo "                     MSDOS/COMPRESS/COMP430S.ZIP below DIR"
    echo "  -o, --output FILE  floppy image to write"
    echo "  -f, --force        overwrite FILE if it exists"
    echo "  -h, --help         show this help"
    exit 1
}

[ $# -ge 1 ] || usage
while [ $# -gt 0 ]; do
    case "$1" in
        -p|--phase) PH=${2:?}; shift 2 ;;
        -s|--source) SRC=${2:?}; shift 2 ;;
        -w|--walnut) WC=${2:?}; shift 2 ;;
        -g|--netgems) NG=${2:?}; shift 2 ;;
        -k|--history) HIST=${2:?}; shift 2 ;;
        -o|--output) OUT=${2:?}; shift 2 ;;
        -f|--force) FORCE=1; shift ;;
        *) usage ;;
    esac
done
case "$PH" in 1|2|3) ;; *) usage ;; esac
[ -n "$OUT" ] && [ -n "$SRC" ] && [ -n "$HIST" ] && [ -n "$NG" ] || usage
[ $PH != 1 ] || [ -n "$WC" ] || usage
git -C "$HIST" rev-parse -q --verify 0.12 >/dev/null || { echo "[ERROR] no tag 0.12 in '$HIST'" >&2; exit 1; }
[ ! -e "$OUT" ] || [ $FORCE = 1 ] || { echo "[ERROR] $OUT exists (use -f)" >&2; exit 1; }
for c in compress mkfs.minix fsck.minix unzip patch python3; do
    command -v $c >/dev/null || { echo "[ERROR] need $c" >&2; exit 1; }
done
need() { for f; do [ -f "$f" ] || { echo "[ERROR] missing $f" >&2; exit 1; }; done; }

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
R=$W/flp
mkdir -p "$R" "$W/x" "$W/mnt"
cp "$HERE/rt.sh" "$R/rt.sh"

part1() {
    L=$SRC/libs/libc/libc-0.1x
    B12=$SRC/Linux-0.12/binaries
    need "$L/lib-0.12.tar.Z" "$L/libc-0.12.a.Z" "$L/include-0.11.tar.Z" "$L/lib.patch.Z" "$B12/usr.bin/tr.Z" "$B12/compilers/bison.tar.Z" \
         "$NG/gnu/fileutils-3.1.tar.Z" "$NG/gnu/textutils-1.1.tar.Z" "$NG/gnu/tar-1.10.tar.Z"
    mkdir "$R/include"

    cp "$L/lib-0.12.tar.Z" "$L/libc-0.12.a.Z" "$B12/usr.bin/tr.Z" "$B12/compilers/bison.tar.Z" "$R/"
    # minix v1 names are at most 14 characters
    cp "$NG/gnu/fileutils-3.1.tar.Z" "$R/fu-3.1.tar.Z"
    cp "$NG/gnu/textutils-1.1.tar.Z" "$R/tu-1.1.tar.Z"
    cp "$NG/gnu/tar-1.10.tar.Z" "$R/"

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
}
part2() {
    O=$SRC/bin-src
    Z=$WC/MSDOS/COMPRESS/COMP430S.ZIP
    need "$Z" "$O/system-0.12.tar.Z" "$O/mount.c.Z" "$O/umount.c.Z" "$O/fdisk-0.91.tar.Z"
    cp "$O/system-0.12.tar.Z" "$R/sys-0.12.tar.Z"
    cp "$O/fdisk-0.91.tar.Z" "$R/fd-0.91.tar.Z"
    cp "$O/mount.c.Z" "$O/umount.c.Z" "$R/"
    # compress 4.3d (Gloistein, 1990-01-18): the Unix build's files, DOS line ends and ^Z removed
    mkdir "$W/x/c43" "$W/x/compress"
    unzip -q -LL "$Z" -d "$W/x/c43"
    for f in compress.c compapi.c compusi.uni compress.h compress.fns makefile.uni compress.1 readme4.3 rev.hst; do
        tr -d '\r' < "$W/x/c43/$f" | sed 's/\x1a$//' > "$W/x/compress/$f"
    done
    grep -q 'compress.h,v 4.3d 90/01/18' "$W/x/compress/compress.h" || { echo "[ERROR] not compress 4.3d" >&2; exit 1; }
    tar --format=v7 --owner=0 --group=0 -cf - -C "$W/x" compress | compress -c > "$R/c43d.tar.Z"
    # fdisk 0.91 wants HDIO_REQ and struct hd_geometry, which its ioctl.patch adds to hdreg.h
    gzip -dc "$O/fdisk-0.91.tar.Z" | tar xOf - fdisk/ioctl.patch | grep -q '^+ #define HDIO_REQ 0x301' ||
        { echo "[ERROR] ioctl.patch: no HDIO_REQ" >&2; exit 1; }
    git -C "$HIST" show 0.12:include/linux/hdreg.h |
        awk '/^#endif/ && !d { print "#define HDIO_REQ 0x301"; print "struct hd_geometry {"
             print "\tunsigned char heads;"; print "\tunsigned char sectors;"; print "\tunsigned short cylinders;"
             print "};"; print ""; d = 1 } { print }' > "$R/hdreg.h"
    # libc-0.12 doesn't flush stdout before reading stdin: fdisk's prompts showed up only after the answer
    gzip -dc "$O/fdisk-0.91.tar.Z" | tar xOf - fdisk/fdisk.c |
        awk '$0 == "\t\tfputs(mesg, stdout);" { $0 = "\t\tfputs(mesg, stdout), fflush(stdout);"; n++ } { print } END { exit n != 1 }' > "$R/fdisk.c" ||
        { echo "[ERROR] fdisk.c not patched" >&2; exit 1; }
    printf '#include <unistd.h>\n\nint main(void)\n{\n\tsync();\n\treturn 0;\n}\n' > "$R/sync.c"
}
part3() {
    O=$SRC/bin-src
    V=$NG/usenet/comp.sources.unix/volume22
    GAWK_PARTS=$(for i in $(seq 87 102); do echo "$V/v22i$(printf %03d $i).Z"; done)
    need "$NG/gnu/shellutils-1.5.tar.Z" "$NG/gnu/sed-1.08.tar.Z" "$O/grep-1.5.tar.Z" "$O/stty.tar.Z" "$O/uniq.src.tar.Z" \
         "$HERE/update.c" "$HERE/getopt.c" "$HERE/gawk-2.11-linux.diff" $GAWK_PARTS
    cp "$NG/gnu/shellutils-1.5.tar.Z" "$R/su-1.5.tar.Z"
    cp "$NG/gnu/sed-1.08.tar.Z" "$O/grep-1.5.tar.Z" "$O/stty.tar.Z" "$R/"
    cp "$O/uniq.src.tar.Z" "$R/uniq.tar.Z"
    cp "$HERE/update.c" "$HERE/getopt.c" "$R/"
    # dfa.h's two "typedef int size_t" clash with the unsigned one in <string.h>
    gzip -dc "$O/grep-1.5.tar.Z" | tar xOf - grep-1.5/dfa.h |
        awk '$0 == "typedef int size_t;" { $0 = "/* size_t comes from <string.h> */"; n++ } { print } END { exit n != 2 }' > "$R/dfa.h" ||
        { echo "[ERROR] dfa.h not patched" >&2; exit 1; }
    # gawk 2.11 as posted to comp.sources.unix (Patch1 is only packing notes), plus the Linux port.
    # The shar parts are parsed, not run.
    mkdir "$W/x/gawk-2.11"
    python3 -I - "$W/x/gawk-2.11" $GAWK_PARTS <<'PYEOF'
import os, re, subprocess, sys
out, files = sys.argv[1], {}
for art in sys.argv[2:]:
    lines = subprocess.run(['gzip', '-dc', art], check=True, capture_output=True).stdout.decode('latin-1').split('\n')
    i = 0
    while i < len(lines):
        m = re.match(r"\s*sed \"s/\^X//\" >'([^']+)' <<'(\w+)'$", lines[i])
        if m:
            name, end, body = m.group(1), m.group(2), []
            i += 1
            while lines[i] != end:
                body.append(lines[i][1:] if lines[i].startswith('X') else lines[i])
                i += 1
            files[os.path.normpath(name)] = '\n'.join(body) + '\n'
        i += 1
for name, data in files.items():
    p = os.path.join(out, name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, 'w', encoding='latin-1').write(data)
for base in ('regex.c', 'support/texinfo.tex'):
    with open(os.path.join(out, base), 'w', encoding='latin-1') as f:
        for n in sorted(n for n in files if n.startswith(base + '.0')):
            f.write(files[n])
            os.remove(os.path.join(out, n))
PYEOF
    grep -q 'PATCHLEVEL	1' "$W/x/gawk-2.11/patchlevel.h" || { echo "[ERROR] gawk 2.11 not unpacked" >&2; exit 1; }
    patch -s -d "$W/x/gawk-2.11" -p1 < "$HERE/gawk-2.11-linux.diff"
    # the 7-part manual is not needed on the floppy
    rm -f "$W/x/gawk-2.11"/gawk.texinfo.0*
    tar --format=v7 --owner=0 --group=0 --sort=name -cf - -C "$W/x" gawk-2.11 | compress -c > "$R/gk-2.11.tar.Z"
}
part4() {
    need "$NG/gnu/bash-1.10.tar.Z" "$HERE/bash-1.10-linux.diff"
    gzip -dc "$NG/gnu/bash-1.10.tar.Z" | tar xf - -C "$W/x"
    patch -s -d "$W/x/bash-1.10" -p1 < "$HERE/bash-1.10-linux.diff"
    tar --format=v7 --owner=0 --group=0 --sort=name -cf - -C "$W/x" bash-1.10 | compress -c > "$R/ba-1.10.tar.Z"
}
part5() {
    V=$NG/usenet/comp.sources.unix/volume13
    need "$NG/gnu/elvis-1.4.tar.Z" "$V/v13i027.Z" "$V/v13i028.Z" "$SRC/Linux-0.12/sources/sbin/poeigl-1.2.tar.Z"
    cp "$NG/gnu/elvis-1.4.tar.Z" "$R/el-1.4.tar.Z"
    # poeigl 1.2 (Peter Orbaek, 1992-02-29): init, getty, login, who, last, write
    cp "$SRC/Linux-0.12/sources/sbin/poeigl-1.2.tar.Z" "$R/poe-1.2.tar.Z"
    # Makefile.mix with its System-V group enabled; the termcap functions are in libc, gcc is the cc
    gzip -dc "$NG/gnu/elvis-1.4.tar.Z" | tar xOf - elvis-1.4/Makefile.mix |
        awk '/^#---- These settings are recommended for System-V/ { s = 1; n++; print; next } /^#----/ { s = 0 }
             s && /^#LIBS=/ { $0 = "LIBS="; n++ } s && /^#CFLAGS=/ { print "CC=\tgcc"; n++ }
             s && /^#[A-Z0-9]+=/ { sub(/^#/, "") } { print } END { exit n != 3 }' > "$R/elvis.mk" ||
        { echo "[ERROR] elvis.mk not made" >&2; exit 1; }
    # file as posted to comp.sources.unix (Ian Darwin, file.c 1.14); the shar parts are parsed, not run
    mkdir "$W/x/file"
    python3 -I - "$W/x/file" "$V/v13i027.Z" "$V/v13i028.Z" <<'PYEOF'
import os, re, subprocess, sys
out = sys.argv[1]
for art in sys.argv[2:]:
    lines = subprocess.run(['gzip', '-dc', art], check=True, capture_output=True).stdout.decode('latin-1').split('\n')
    i = 0
    while i < len(lines):
        m = re.match(r"cat >(\S+) <<'(@@@End of \S+)'$", lines[i])
        if m:
            name, end, body = m.group(1), m.group(2), []
            i += 1
            while lines[i] != end:
                body.append(lines[i])
                i += 1
            p = os.path.join(out, name)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'w', encoding='latin-1').write('\n'.join(body) + '\n')
        i += 1
PYEOF
    F=$W/x/file
    grep -q 'file.c,v 1.14 87/11/12' "$F/file.c" || { echo "[ERROR] file not unpacked" >&2; exit 1; }
    # gcc's cpp chokes on the apostrophe of `major' in a skipped #ifndef block
    awk "\$0 == \"\t\tto point at the file that defines the \`major' macro.\" { \$0 = \"\t\tto point at the file that defines the major macro.\"; n++ }
         { print } END { exit n != 1 }" "$F/fsmagic.c" > "$W/x/f.c" && mv "$W/x/f.c" "$F/fsmagic.c" ||
        { echo "[ERROR] fsmagic.c not patched" >&2; exit 1; }
    # link with $(CC); strtok and strchr are in libc (the Makefile says to drop those)
    awk '$0 == "\t\tcc $(CFLAGS) $(OBJS) -o $@" { $0 = "\t\t$(CC) $(CFLAGS) $(OBJS) -o $@"; n++ }
         /^LOCALSRCS = / { $0 = "LOCALSRCS = getopt.c strtol.c"; n++ } /^LOCALOBJS = / { $0 = "LOCALOBJS = getopt.o strtol.o"; n++ }
         { print } END { exit n != 3 }' "$F/Makefile" > "$W/x/f.mk" && mv "$W/x/f.mk" "$F/Makefile" ||
        { echo "[ERROR] file Makefile not patched" >&2; exit 1; }
    # the posting lost the newline after the first line of magdir/xenix
    awk '$0 ~ /folklore until proven0\tshort/ { sub(/proven0/, "proven\n0"); n++ } { print } END { exit n != 1 }' \
        "$F/magdir/xenix" > "$W/x/f.x" && mv "$W/x/f.x" "$F/magdir/xenix" ||
        { echo "[ERROR] magdir/xenix not patched" >&2; exit 1; }
    tar --format=v7 --owner=0 --group=0 --sort=name -cf - -C "$W/x" file | compress -c > "$R/file-1.tar.Z"
}
part6() {
    git -C "$HIST" archive --prefix=linux-0.12/ 0.12 | tar xf - -C "$W/x"
    tar --format=v7 --owner=0 --group=0 --sort=name -cf - -C "$W/x" linux-0.12 | compress -c > "$R/lx-0.12.tar.Z"
    # /etc/rc of the stock 0.12 root floppy
    printf '/etc/update &\n> /etc/mtab\necho " Ok. "\n' > "$R/rc"
}

# the disks follow the build order: base, then everyday tools, then bash and the boot disk
case $PH in
1) part1; part2 ;;
2) part3; part5 ;;
3) part4; part6 ;;
esac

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
