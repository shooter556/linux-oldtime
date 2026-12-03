# Rebuild the root tools from source on Linux 0.12 (bash 1.12) with gcc 1.40.
# rt1.flp (phase 1): libc-0.12, fileutils 3.1, textutils 1.1, tar 1.10;
#                    compress 4.3d, fdisk 0.91, mkfs/mknod/mkswap/fsck, mount/umount, sync.
# rt2.flp (phase 2): shellutils 1.5, grep 1.5, sed 1.08, stty, uniq, update, gawk 2.11; elvis 1.4, file,
#                    poeigl 1.2.
# rt3.flp (phase 3): bash 1.10; boot floppy with a RAM root (0.12 kernel built with RAMDISK).
# The floppy is a minix fs in drive B:  mount /dev/fd1 /mnt; sh /mnt/rt.sh env -n
M=/mnt
DIR=/usr/src/rt

usage() {
  echo "usage: sh $M/rt.sh STEP -n|--dry-run|-a|--apply"
  echo "rt1.flp steps:"
  echo "  env        gccsw 1.40, overlay 0.12 headers on /usr/include (backup"
  echo "             $DIR/include-orig.tar), /usr/bin/tr, bison 1.14, /bin/echo from echo.c"
  echo "  libc       build lib-0.12 (string.h swapped to the int-strlen one meanwhile), compare"
  echo "             with libc-0.12.a, rebuild with the fread EOF fix, install as"
  echo "             /usr/local/lib/libc.a (backup libc.a.gccbin)"
  echo "  fileutils  configure + make fileutils-3.1 in $DIR"
  echo "  textutils  configure + make textutils-1.1 in $DIR (lib/regex.c without -O)"
  echo "  tar        make tar-1.10 in $DIR"
  echo "  compress   build compress 4.3d in $DIR/compress"
  echo "  fdisk      build fdisk 0.91 in $DIR/fdisk (hdreg.h with HDIO_REQ from its ioctl.patch,"
  echo "             fdisk.c with fflush after each prompt)"
  echo "  system     build mkfs mknod mkswap fsck mount umount sync in $DIR/system"
  echo "rt2.flp steps (after phase 1):"
  echo "  shellutils configure + make shellutils-1.5 (logname and test don't build, not needed)"
  echo "  grep       make grep and egrep in $DIR/grep-1.5 (dfa.h without its size_t typedefs)"
  echo "  sed        configure + make sed-1.08"
  echo "  misc       build stty, uniq (with 4.3BSD-Reno getopt.c) and update"
  echo "  gawk       make gawk-2.11 (Linux port already applied)"
  echo "  elvis      make elvis-1.4 with elvis.mk (System-V settings)"
  echo "  file       make file and magic in $DIR/file"
  echo "  poeigl     make poeigl 1.2 (init, agetty, login, who, last, write, ...) in $DIR/poe-IGL"
  echo "rt3.flp steps (after phases 1 and 2):"
  echo "  bash       make bash-1.10 (bash-1.12.lx changes already applied)"
  echo "  kernel     build the stock 0.12 kernel in $DIR/linux-0.12 with RAMDISK=1184,"
  echo "             ROOT_DEV=FLOPPY, SWAP_DEV=NONE and a US keyboard"
  echo "  bootdisk   (blank floppy in B, run from $DIR/rt.sh) make the RAM root on it, save it"
  echo "             as $DIR/rd.img, then write Image at block 0 and rd.img at block 256"
  echo "  -n, --dry-run  print commands only;  -a, --apply  really run"
  exit 1
}

run() {
  echo "+ $*"
  if [ $DRY = 0 ]; then eval "$*" || { echo "FAILED: $*"; exit 1; }; fi
}

# configure output: -D_POSIX_SOURCE (1K blocks), no -g (there is no libg.a)
fixmk() {
  run "sed -e 's/^DEFS = /DEFS = -D_POSIX_SOURCE /' -e 's/^CDEBUG = -g/CDEBUG =/' -e 's/^LDFLAGS = -g/LDFLAGS =/' Makefile > Makefile.rt"
  run "mv Makefile.rt Makefile"
}

chk() {  # grep 1.5 has no -q
  [ $DRY = 1 ] || [ "`grep -c \"$1\" $2`" != 0 ] || { echo "FAILED: no '$1' in $2"; exit 1; }
}

untar() {  # $1 file on the floppy, $2 directory it unpacks to
  run "cd $DIR"
  run "rm -rf $2"
  run "compress -d < $M/$1 | tar xf -"
  run "cd $DIR/$2"
}

mklibc() {  # lib-0.12 needs the kernel's int-strlen string.h
  run "cp $M/string.h.k /usr/include/string.h"
  run "(cd $DIR/lib-0.12/lib && make); s=\$?; cp $DIR/string.h.patched /usr/include/string.h; test \$s = 0"
}

[ $# = 2 ] || usage
CMD=$1
case "$2" in
  -n|--dry-run) DRY=1 ;;
  -a|--apply) DRY=0 ;;
  *) usage ;;
esac
[ "$CMD" = bootdisk ] || [ -f $M/rt.sh ] || { echo "mount the rt floppy first: mount /dev/fd1 $M"; exit 1; }
[ -d /usr/src ] || run "mkdir /usr/src"
[ -d $DIR ] || run "mkdir $DIR"

case $CMD in
env)
  case "`gcc -v 2>&1`" in
    *"version 1.40"*) ;;
    *) run "gccsw 1.40" ;;
  esac
  [ -f $DIR/include-orig.tar ] || run "cd /usr; tar cf $DIR/include-orig.tar include"
  run "cd $M/include; tar cf - . | (cd /usr/include; tar xf -)"
  run "compress -d < $M/tr.Z > /usr/bin/tr"
  run "chmod 755 /usr/bin/tr"
  [ -d /usr/gnu ] || run "mkdir /usr/gnu"
  [ -d /usr/gnu/lib ] || run "mkdir /usr/gnu/lib"
  run "cd $DIR; compress -d < $M/bison.tar.Z | tar xf - bison bison.simple bison.hairy"
  run "mv $DIR/bison /usr/local/bin/bison"
  run "mv $DIR/bison.simple $DIR/bison.hairy /usr/gnu/lib"
  run "gcc -O -o /bin/echo $M/echo.c"
  echo "next: sh $M/rt.sh libc --apply"
  ;;
libc)
  run "cd $DIR; rm -rf lib-0.12; mkdir lib-0.12; cd lib-0.12"
  run "compress -d < $M/lib-0.12.tar.Z | tar xf -"
  run "cp /usr/include/string.h $DIR/string.h.patched"
  mklibc
  run "rm -rf $DIR/cmp; mkdir $DIR/cmp $DIR/cmp/a $DIR/cmp/b"
  run "compress -d < $M/libc-0.12.a.Z > $DIR/cmp/libc-0.12.a"
  run "cd $DIR/cmp/a; ar x ../libc-0.12.a; cd $DIR/cmp/b; ar x $DIR/lib-0.12/lib/Libc.a"
  run "cd $DIR/cmp/a; for f in *; do cmp -s \$f ../b/\$f || echo \"DIFF \$f\"; done; ls | grep -c .; ls ../b | grep -c ."
  # estdio fread never sets EOF on its direct-read path (sort loops forever); lib.patch.Z
  # (Rommel, comp.os.minix 1991-10-03) has the fix, only its second hunk is missing in lib-0.12
  run "cp $M/fread.c $DIR/lib-0.12/lib/estdio/fread.c"
  mklibc
  run "cd $DIR/cmp/b; ar x $DIR/lib-0.12/lib/Libc.a fread.o; cmp -s fread.o ../a/fread.o || echo 'DIFF fread.o (patched)'"
  [ -f /usr/local/lib/libc.a.gccbin ] || run "cp /usr/local/lib/libc.a /usr/local/lib/libc.a.gccbin"
  run "cp $DIR/lib-0.12/lib/Libc.a /usr/local/lib/libc.a"
  echo "next: sh $M/rt.sh fileutils --apply"
  ;;
fileutils)
  untar fu-3.1.tar.Z fileutils-3.1
  run "CC=gcc sh ./configure"
  fixmk
  run "make"
  echo "next: sh $M/rt.sh textutils --apply"
  ;;
textutils)
  untar tu-1.1.tar.Z textutils-1.1
  run "CC=gcc sh ./configure"
  fixmk
  # gcc 1.40 -O dies in regexec ("insn not recognizable")
  run "cd lib; gcc -I. \`sed -n 's/^DEFS = //p' ../Makefile\` -c regex.c; cd .."
  run "make"
  echo "next: sh $M/rt.sh tar --apply"
  ;;
tar)
  untar tar-1.10.tar.Z tar-1.10
  # Linux has size_t, strstr, and valloc in libc; dirent.h lacks MAXNAMLEN; default archive is stdin/stdout
  # testpad is run from the build directory
  run "PATH=.:\$PATH make tar 'DEFS=-DUSG -DSIGNAL_VOID -DHAVE_SIZE_T -DMAXNAMLEN=255 -DHAVE_STRSTR -Dvalloc=tar_valloc' 'DEF_AR_FILE=\\\"-\\\"' COPTS=-O 'YACC=bison -y'"
  echo "next: sh $M/rt.sh compress --apply"
  ;;
compress)
  untar c43d.tar.Z compress
  run "cp compusi.uni compusi.c"
  # makefile.uni: CFLAGS=-DUNIX -DNDEBUG, linked with cc
  run "gcc -O -DUNIX -DNDEBUG -c compress.c compusi.c compapi.c"
  run "gcc -o compress compress.o compusi.o compapi.o"
  echo "next: sh $M/rt.sh fdisk --apply"
  ;;
fdisk)
  untar fd-0.91.tar.Z fdisk
  run "rm -f fdisk fdisk.o"
  run "mkdir linux; cp $M/hdreg.h linux/hdreg.h"
  # prompts flushed before reading the answer (libc-0.12 stdout is buffered)
  run "rm -f fdisk.c; cp $M/fdisk.c fdisk.c"
  run "make CC=gcc 'CFLAGS=-Wall -O -fcombine-regs -fstrength-reduce -I.'"
  echo "next: sh $M/rt.sh system --apply"
  ;;
system)
  untar sys-0.12.tar.Z system
  run "compress -d < $M/mount.c.Z > mount.c; compress -d < $M/umount.c.Z > umount.c; cp $M/sync.c sync.c"
  run "make mkfs mknod mkswap fsck"
  # same flags as the Makefile's CC
  run "for p in mount umount sync; do gcc -Wall -O -finline-functions -fstrength-reduce -o \$p \$p.c || exit 1; done"
  echo "done: the programs are in $DIR/{fileutils-3.1/src,textutils-1.1/src,tar-1.10,compress,fdisk,system}"
  ;;
shellutils)
  untar su-1.5.tar.Z shellutils-1.5
  run "CC=gcc sh ./configure"
  fixmk
  # logname needs getlogin() and test.c clashes with unistd.h; only basename and sleep are needed
  run "make -k; test -f src/basename -a -f src/sleep"
  echo "next: sh $M/rt.sh grep --apply"
  ;;
grep)
  untar grep-1.5.tar.Z grep-1.5
  run "rm -f dfa.h; cp $M/dfa.h dfa.h"
  # "make" alone would also run tests/regress.sh, which needs awk
  run "make CC=gcc 'CFLAGS=-O -DUSG' grep egrep"
  echo "next: sh $M/rt.sh sed --apply"
  ;;
sed)
  untar sed-1.08.tar.Z sed-1.08
  run "CC=gcc sh ./configure"
  run "sed -e 's/^CFLAGS = -g /CFLAGS = -O /' -e 's/^LDFLAGS = -g/LDFLAGS =/' Makefile > Makefile.rt"
  run "mv Makefile.rt Makefile"
  run "make"
  echo "next: sh $M/rt.sh misc --apply"
  ;;
misc)
  run "cd $DIR; rm -rf stty uniq update; mkdir stty update"
  # stty.tar.Z also holds Foard's binary, kept as stty.orig
  run "cd $DIR/stty; compress -d < $M/stty.tar.Z | tar xf -; mv stty stty.orig"
  run "gcc -O -o stty stty.c"
  # uniq's "-cdu123456789" option string needs a BSD getopt; lib-0.12 has GNU getopt
  run "cd $DIR; compress -d < $M/uniq.tar.Z | tar xf -; cd uniq; cp $M/getopt.c getopt.c"
  run "gcc -O -Dindex=strchr -Drindex=strrchr -o uniq uniq.c getopt.c"
  run "cd $DIR/update; cp $M/update.c update.c; gcc -O -o update update.c"
  echo "next: sh $M/rt.sh gawk --apply"
  ;;
gawk)
  untar gk-2.11.tar.Z gawk-2.11
  run "make gawk"
  echo "next: sh $M/rt.sh elvis --apply"
  ;;
bash)
  untar ba-1.10.tar.Z bash-1.10
  # newversion.c compares floats and gnulib has no __cmpsf2: let gcc use the 387
  run "gcc -m80387 -O -o newversion.aux newversion.c"
  # builtins/psize.sh pipes into sleep (shellutils, phase 2); mksysdefs' who, awk and id are optional
  run "PATH=$DIR/shellutils-1.5/src:\$PATH make CC=gcc 'SQUASH_BLANKS=cat -s'"
  echo "next: sh $M/rt.sh kernel --apply"
  ;;
elvis)
  untar el-1.4.tar.Z elvis-1.4
  run "cp $M/elvis.mk Makefile"
  # the compile date goes in through `date` (shellutils, phase 2)
  run "PATH=$DIR/shellutils-1.5/src:\$PATH make"
  echo "next: sh $M/rt.sh file --apply"
  ;;
file)
  untar file-1.tar.Z file
  run "make CC=gcc file magic"
  echo "next: sh $M/rt.sh poeigl --apply"
  ;;
poeigl)
  untar poe-1.2.tar.Z poe-IGL
  # the 0.12 headers have no MAXPATHLEN; Le Blanc's MCC patch (1992-03-02) defines it as _POSIX_PATH_MAX
  run "make 'CFLAGS=-O -I. -DMAXPATHLEN=255'"
  echo "done: the programs are in $DIR/{shellutils-1.5/src,grep-1.5,sed-1.08,stty,uniq,update,gawk-2.11,elvis-1.4,file,poe-IGL}"
  ;;
kernel)
  untar lx-0.12.tar.Z linux-0.12
  run "sed -e 's/^RAMDISK = #-DRAMDISK=512\$/RAMDISK = -DRAMDISK=1184/' -e 's|^ROOT_DEV=/dev/hd6\$|ROOT_DEV=FLOPPY|' -e 's|^SWAP_DEV=/dev/hd2\$|SWAP_DEV=NONE|' Makefile > Makefile.rt"
  run "mv Makefile.rt Makefile"
  chk '^RAMDISK = -DRAMDISK=1184$' Makefile; chk '^ROOT_DEV=FLOPPY$' Makefile; chk '^SWAP_DEV=NONE$' Makefile
  run "sed 's/^#define KBD_FINNISH\$/#define KBD_US/' kernel/chr_drv/keyboard.S > keyboard.rt"
  run "mv keyboard.rt kernel/chr_drv/keyboard.S"
  chk '^#define KBD_US$' kernel/chr_drv/keyboard.S
  run "make Image"
  # the next step needs drive B for the blank floppy
  run "cp $M/rt.sh $M/rc $DIR/"
  echo "next: umount /dev/fd1; put a blank floppy in drive B; sh $DIR/rt.sh bootdisk --apply"
  ;;
bootdisk)
  R=$DIR/rd
  S=$DIR/system
  run "rm -rf $R; mkdir $R $R/bin $R/etc"
  for p in bash-1.10/bash:sh fdisk/fdisk system/mkfs system/mkswap system/fsck system/mknod system/mount \
           system/umount system/sync tar-1.10/tar compress/compress grep-1.5/grep elvis-1.4/elvis:vi \
           fileutils-3.1/src/ls fileutils-3.1/src/cp fileutils-3.1/src/mv fileutils-3.1/src/rm \
           fileutils-3.1/src/mkdir fileutils-3.1/src/ln fileutils-3.1/src/chmod fileutils-3.1/src/dd \
           textutils-1.1/src/cat update/update:../etc/update; do
    case $p in
      *:*) src=${p%%:*} dst=${p#*:} ;;
      *) src=$p dst=`basename $p` ;;
    esac
    run "cp $DIR/$src $R/bin/$dst; strip $R/bin/$dst"
  done
  run "cp $DIR/rc /etc/termcap $R/etc/"
  run "$S/mkfs /dev/fd1 1184"
  run "$S/mount /dev/fd1 /mnt"
  run "cd $R; tar cf - . | (cd /mnt; tar xf -)"
  run "cd /mnt; mkdir dev mnt tmp usr; > etc/mtab"
  run "cd /mnt/dev; for i in 0 1 2 3 4 5 6 7 8; do $S/mknod hd\$i b 3 \$i || exit 1; done"
  run "cd /mnt/dev; $S/mknod tty c 5 0 && $S/mknod tty0 c 4 0 && $S/mknod tty1 c 4 1 && $S/mknod tty2 c 4 2 && $S/mknod tty3 c 4 3"
  run "cd /mnt/dev; $S/mknod fd0 b 2 28 && $S/mknod fd1 b 2 29 && $S/mknod floppy0 b 2 28 && $S/mknod floppy1 b 2 29 && chmod 600 *"
  run "cd /; ls -lR /mnt; $S/umount /dev/fd1"
  run "$S/fsck /dev/fd1"
  run "dd if=/dev/fd1 of=$DIR/rd.img bs=1024 count=1184"
  run "dd if=$DIR/linux-0.12/Image of=/dev/fd1 bs=1024"
  run "dd if=$DIR/rd.img of=/dev/fd1 bs=1024 seek=256"
  run "sync"
  echo "done: boot from the floppy in B (put it in drive A)"
  ;;
*) usage ;;
esac
exit 0
