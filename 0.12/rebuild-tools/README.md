# Linux 0.12 — rebuild the root and install tools from source

[中文](#中文) | [English](#english)

---

## 中文

目标：做一张 boot 盘，启动后展开一个内存根盘，盘上放安装要用的全部工具。**盘上每个程序都要找得到源码，并且能在装好的 0.12 系统里用 gcc 1.40 编出来。** 这个目录记录逐个追查源码、在 0.12 上重新编译的过程。

整个过程分阶段进行，每个阶段一张 minix 格式的软盘：
1. 先在主机上用 [l01run](../../tools/) 预跑一遍；
2. 再到 86Box 里的 0.12 硬盘系统（[../](../) 装好的那套）上编译和验证。

编出来的程序都放在 `/usr/src/rt` 下，不替换系统原有的命令。

### 文件

| 文件 | 说明 |
|---|---|
| `mkrt.sh` | 主机端：`-p 1` 生成 `rt1.flp`，`-p 2` 生成 `rt2.flp` |
| `rt.sh` | 软盘上的 guest 脚本（bash 1.12），两张盘用的是同一份 |

主机需要：bash、git、gzip、tar、awk、`compress`（ncompress）、unzip、`mkfs.minix`/`fsck.minix`（util-linux），还要能 `sudo mount -t minix -o loop`（内核要有 minix 文件系统）。

### 源码来源

| 程序 | 版本 | 来源 |
|---|---|---|
| libc | lib-0.12（Linus） | oldlinux `libs/libc/libc-0.1x/lib-0.12.tar.Z`，另打 `lib.patch.Z` 里的 fread 修复（见下） |
| 头文件 | 0.12 | 历史仓库 tag `0.12` 的 `include/`；`limits.h`、`grp.h` 取自 `include-0.11.tar.Z` 并按 0.12 修正；另加一个 `memory.h` 桩 |
| fileutils | 3.1 | Net Gems 1991 光盘 `gnu/fileutils-3.1.tar.Z` |
| textutils | 1.1 | Net Gems 1991 光盘 `gnu/textutils-1.1.tar.Z`（md5 `a72b8ba633be07b6c778cb242facee62`） |
| tar | GNU 1.10 | Net Gems 1991 光盘 `gnu/tar-1.10.tar.Z` |
| compress | 4.3d（Don Gloistein，1990-01-18） | Walnut Creek Source Code CD-ROM（1992 年 3 月，[archive.org CDROM_March92](https://archive.org/details/CDROM_March92)）`MSDOS/COMPRESS/COMP430S.ZIP` |
| fdisk | 0.91（Owen LeBlanc，1992-04） | oldlinux `bin-src/fdisk-0.91.tar.Z` |
| mkfs、mknod、mkswap、fsck | 0.12（Linus） | oldlinux `bin-src/system-0.12.tar.Z` |
| mount、umount | 0.12（Linus） | oldlinux `bin-src/mount.c.Z`、`umount.c.Z` |
| sync | — | 本目录自己写的 `sync.c`，只调用 `sync()` |

构建期间用到、这一轮还没有从源码重编的：`tr`（`Linux-0.12/binaries/usr.bin/tr.Z`）、bison 1.14（`compilers/bison.tar.Z`），以及自己写的 `/bin/echo`（0.12 的 echo 只是 bash 内建命令，make 直接执行命令时找不到）。

Net Gems 1991 的完整光盘可以在 [discmaster](http://discmaster.textfiles.com/) 找到（"Net Gems: The Best of 1991"）。compress 4.3d 的线索来自 [ncompress 的历史页面](https://vapier.github.io/ncompress/)。

### 生成软盘

```
./mkrt.sh -p 1 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt1.flp
./mkrt.sh -p 2 -s /path/to/oldlinux-files -k /path/to/history -w /path/to/walnut-creek-mar92 -o rt2.flp
```

`-w` 指向光盘目录树，只要底下有 `MSDOS/COMPRESS/COMP430S.ZIP` 就行。单个文件可以直接从 archive.org 下载，不用下整张 ISO：`https://archive.org/download/CDROM_March92/CDROM_March92.cdr/MSDOS%2FCOMPRESS%2FCOMP430S.ZIP`。

### 第 1 阶段：libc、fileutils、textutils、tar

B 驱动器放 `rt1.flp`：

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh env -n            # 只列出要执行的命令
sh /mnt/rt.sh env --apply
sh /mnt/rt.sh libc --apply
sh /mnt/rt.sh fileutils --apply
sh /mnt/rt.sh textutils --apply
sh /mnt/rt.sh tar --apply
umount /dev/fd1
```

- `env` 会改动系统：
  - 切换到 gcc 1.40；
  - 把 0.12 内核头文件覆盖到 `/usr/include`，原来的先备份成 `/usr/src/rt/include-orig.tar`；
  - 装上 tr、bison 1.14 和 `/bin/echo`。
- `libc` 的步骤：
  1. 先用原样的 lib-0.12 编一遍，和官方 `libc-0.12.a` 逐个成员比对。
  2. 再换上修过的 `fread.c` 重编。
  3. 装成 `/usr/local/lib/libc.a`，原来的 libc 备份成 `libc.a.gccbin`。

### 第 2 阶段：安装用的系统工具

装完第 1 阶段后，B 驱动器换成 `rt2.flp`：

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh compress --apply
sh /mnt/rt.sh fdisk --apply
sh /mnt/rt.sh system --apply
umount /dev/fd1
```

### 验证结果（86Box）

- **libc**：231 个成员里，只有 `_f_pow10.o`、`_f_tvc.o` 跟官方 libc-0.12.a 不同，其余逐字节一致。
  - 这两个文件的差别是接近 1e307/1e308 的几个浮点常量。主机模拟器和 86Box 上的结果一样，所以不是模拟器的浮点问题，原因还没查清。
  - 打上 fread 补丁后，`fread.o` 自然也不同了。
- **fileutils、textutils、tar**：`ls -l`、`cat -n`、`head`、`sort`，以及 `tar cvf`/`tvf` 都正常。
- **compress 4.3d**：
  - 跟 ncompress 互相压缩、解压都正常，而且压缩输出逐字节相同；
  - 跟系统原有的 compress 也能互相解压。
- **mkfs、fsck、mount、umount、mknod、mkswap、sync**：在一张空软盘上 mkfs → fsck → mount → 拷文件 → umount → fsck，全部正常。
- **fdisk**：能正确显示分区表。

### 发现和坑

- **lib-0.12 的 fread 读到文件尾时不设 EOF 标志**：大块读取直接走 `read()` 的那条分支，`read` 返回 0 时没有设 `_IOEOF`。用 `feof()` 判断结束的程序会死循环，textutils 的 sort 就是这样。
  - 官方 libc-0.12.a 也有这个 bug。
  - 修复早就有：同目录的 `lib.patch.Z`，是 Kai Uwe Rommel 1991-10-03 发在 comp.os.minix 上的补丁，1992-01-16 被转到 linux-activists。它的第一处改动 lib-0.12 里已经有了，只缺第二处 `if (red == 0) SETFLAG(fp, _IOEOF);`。
- **fdisk 0.91 的提示总要等输入以后才显示**：libc-0.12 在读 stdin 之前不会刷新 stdout。`read_char` 里改成 `fputs(mesg, stdout), fflush(stdout);`，跟 [0.95](../../0.95/) 的修法相同。
  - 它的另一个 bug（拿扇区数跟 65535 比，误报 "Linux cannot currently use N sectors"）不影响使用，没有修。
- **fdisk 0.91 需要 `HDIO_REQ` 和 `struct hd_geometry`**：按它自带的 `ioctl.patch` 补进一份本地 `linux/hdreg.h`。0.12 内核没有这个 ioctl，所以 fdisk 会提示 "unable to get disk geometry"，属于正常现象。
- **compress 的版本**：0.11 root 盘（`images/rootimage-0.11-20040305`）里的 compress 是 `compress,v 4.3 88/12/26 don`。
  - 这张盘是 2004 年拼起来的，compress、mount、mkfs 等文件的日期都是 2004 年，0.11 和 0.12 的原始二进制集里都没有 compress。
  - 0.12 的 root 盘上根本没有 compress、tar、mount、mkfs、fdisk。
  - 4.3d 是 Gloistein 这条线的最后一版，当年没在 Usenet 发过，只在 FTP 和 CompuServe 上流传。它跟 88/12/26 那一版的用法和提示完全一样，只有 `-V` 的版本输出不同。
  - 4.3BSD 自带的 compress 是另一条线（4.0 加 Berkeley 修改，版本 5.9），跟它无关。
- **0.11 root 盘上的 mount、umount、mkfs、mknod，跟用 system-0.12 源码编出来的程序代码逐条指令一致**，不同的只是链接进来的 libc。mkfs 和 mknod 改用旧的 gccbin libc 链接后，整个文件只差 2 个字节。
- **fileutils 2.x 和 3.1**：0.12 原版 root 盘上的 ls、cp、cat 等其实是 fileutils 2.x。
  - 证据：没有 version.o；touch 链接的是 posixtime.o；文本工具也还在包里。
  - 2.x 的源码没找到。这里改用 0.12 发布时已经出了的 fileutils 3.1，文本工具从 textutils 1.1 编。
- **`-D_POSIX_SOURCE`**：原版 `ls -s` 按 512 字节一块计数，说明当年编译时定义了 `_POSIX_SOURCE`。不定义的话，fileutils 会缺 `NINDIR`，textutils 会缺 `BSIZE`。
- **生成的 Makefile 要去掉 `-g`**：0.12 没有 `libg.a`。
- **textutils 的 `lib/regex.c` 不能加 `-O`**：gcc 1.40 会报 "insn not recognizable" 后退出。
- **tar 1.10 的编译参数**：
  - 需要 `-DUSG -DSIGNAL_VOID -DHAVE_SIZE_T -DMAXNAMLEN=255 -DHAVE_STRSTR -Dvalloc=tar_valloc`、`YACC='bison -y'`；
  - 默认归档设成 `-`，跟原版一样从 stdin 读、往 stdout 写；
  - `testpad` 要在当前目录运行，所以 PATH 里要有 `.`。
- **minix v1 的文件名最长 14 个字符，超出的部分会被悄悄截掉**。所以软盘上的文件名都缩短了，比如 `fu-3.1.tar.Z`、`sys-0.12.tar.Z`。
- **0.12 没有 `/dev/zero`**。

### 下一步

- **第 3 阶段**：内存根盘上的工具：bash 1.12、grep 1.5、sed 1.08、basename（shellutils 1.5）、stty、uniq、update。
- **第 4 阶段**：elvis 1.4（vi）、file。
- **最后**：带 RAMDISK 的内核 boot 盘，加上用以上程序做成的内存根盘。

---

## English

Goal: a boot floppy that expands a RAM root holding every tool the installation needs. **Every program on it must have locatable source and build with gcc 1.40 on the installed 0.12 system.** This directory records tracking down each source and rebuilding it on 0.12.

The work is split into phases, one minix floppy each:
1. Each phase is first pre-checked on the host with [l01run](../../tools/).
2. It is then built and verified in 86Box on the 0.12 hard disk system installed by [../](../).

The results stay under `/usr/src/rt` and do not replace the installed commands.

### Files

| File | Purpose |
|---|---|
| `mkrt.sh` | host: `-p 1` builds `rt1.flp`, `-p 2` builds `rt2.flp` |
| `rt.sh` | guest script on both floppies (bash 1.12) |

Host needs:
- bash, git, gzip, tar, awk, `compress` (ncompress), unzip
- `mkfs.minix`/`fsck.minix` (util-linux)
- `sudo mount -t minix -o loop`, which needs minix fs in the kernel

### Sources

| Program | Version | Source |
|---|---|---|
| libc | lib-0.12 (Linus) | oldlinux `libs/libc/libc-0.1x/lib-0.12.tar.Z`, plus the fread fix from `lib.patch.Z` (below) |
| headers | 0.12 | `include/` of history tag `0.12`; `limits.h`, `grp.h` from `include-0.11.tar.Z` brought in line with 0.12; a `memory.h` stub |
| fileutils | 3.1 | Net Gems 1991 CD `gnu/fileutils-3.1.tar.Z` |
| textutils | 1.1 | Net Gems 1991 CD `gnu/textutils-1.1.tar.Z` (md5 `a72b8ba633be07b6c778cb242facee62`) |
| tar | GNU 1.10 | Net Gems 1991 CD `gnu/tar-1.10.tar.Z` |
| compress | 4.3d (Don Gloistein, 1990-01-18) | Walnut Creek Source Code CD-ROM (March 1992, [archive.org CDROM_March92](https://archive.org/details/CDROM_March92)) `MSDOS/COMPRESS/COMP430S.ZIP` |
| fdisk | 0.91 (Owen LeBlanc, 1992-04) | oldlinux `bin-src/fdisk-0.91.tar.Z` |
| mkfs, mknod, mkswap, fsck | 0.12 (Linus) | oldlinux `bin-src/system-0.12.tar.Z` |
| mount, umount | 0.12 (Linus) | oldlinux `bin-src/mount.c.Z`, `umount.c.Z` |
| sync | — | `sync.c` written here, it just calls `sync()` |

Some build helpers have not been rebuilt from source yet:
- `tr` (`Linux-0.12/binaries/usr.bin/tr.Z`)
- bison 1.14 (`compilers/bison.tar.Z`)
- a home-made `/bin/echo`: 0.12's echo is only a bash builtin, and make runs simple commands without a shell.

The full Net Gems 1991 CD is on [discmaster](http://discmaster.textfiles.com/) ("Net Gems: The Best of 1991"). The compress 4.3d lead came from the [ncompress history page](https://vapier.github.io/ncompress/).

### Building the floppies

```
./mkrt.sh -p 1 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt1.flp
./mkrt.sh -p 2 -s /path/to/oldlinux-files -k /path/to/history -w /path/to/walnut-creek-mar92 -o rt2.flp
```

`-w` is any tree with `MSDOS/COMPRESS/COMP430S.ZIP` below it. A single file can be fetched from archive.org without the whole ISO: `https://archive.org/download/CDROM_March92/CDROM_March92.cdr/MSDOS%2FCOMPRESS%2FCOMP430S.ZIP`.

### Phase 1: libc, fileutils, textutils, tar

With `rt1.flp` in drive B:

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh env -n            # list the commands only
sh /mnt/rt.sh env --apply
sh /mnt/rt.sh libc --apply
sh /mnt/rt.sh fileutils --apply
sh /mnt/rt.sh textutils --apply
sh /mnt/rt.sh tar --apply
umount /dev/fd1
```

- `env` changes the system:
  - switches to gcc 1.40;
  - overlays the 0.12 kernel headers on `/usr/include`, after backing it up to `/usr/src/rt/include-orig.tar`;
  - installs tr, bison 1.14 and `/bin/echo`.
- `libc`:
  1. builds the stock lib-0.12 and compares it member by member with the official `libc-0.12.a`;
  2. rebuilds it with the fixed `fread.c`;
  3. installs it as `/usr/local/lib/libc.a`, with a backup in `libc.a.gccbin`.

### Phase 2: system tools for the installation

After phase 1, with `rt2.flp` in drive B:

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh compress --apply
sh /mnt/rt.sh fdisk --apply
sh /mnt/rt.sh system --apply
umount /dev/fd1
```

### Results (86Box)

- **libc**: of 231 members, only `_f_pow10.o` and `_f_tvc.o` differ from the official libc-0.12.a. The rest are byte-identical.
  - The difference is in a few float constants near 1e307/1e308. The host emulator and 86Box give the same result, so it is not an emulation problem. The cause is still open.
  - `fread.o` differs too once the fread patch is applied, as expected.
- **fileutils, textutils, tar**: `ls -l`, `cat -n`, `head`, `sort` and `tar cvf`/`tvf` all work.
- **compress 4.3d**:
  - round-trips both ways with ncompress, and its output is byte-identical to ncompress;
  - it also reads and writes files compatible with the system's existing compress.
- **mkfs, fsck, mount, umount, mknod, mkswap, sync**: mkfs → fsck → mount → copy → umount → fsck on a blank floppy all work.
- **fdisk**: shows the partition table correctly.

### Findings and pitfalls

- **lib-0.12's fread never sets EOF**: its direct-`read()` path does not set `_IOEOF` when `read` returns 0. Programs that loop until `feof()` hang; textutils sort does.
  - The official libc-0.12.a has the same bug.
  - The fix is `lib.patch.Z` in the same directory: Kai Uwe Rommel, comp.os.minix, 1991-10-03, reposted to linux-activists on 1992-01-16. lib-0.12 already has its first hunk; only `if (red == 0) SETFLAG(fp, _IOEOF);` is missing.
- **fdisk 0.91 printed its prompts only after the answer**: libc-0.12 does not flush stdout before reading stdin. `read_char` now does `fputs(mesg, stdout), fflush(stdout);`, the same fix as in [0.95](../../0.95/).
  - Its other bug, comparing the sector count with 65535 and warning "Linux cannot currently use N sectors", is harmless and left alone.
- **fdisk 0.91 needs `HDIO_REQ` and `struct hd_geometry`**: these come from its own `ioctl.patch`, in a local `linux/hdreg.h`. The 0.12 kernel lacks that ioctl, so fdisk reports "unable to get disk geometry"; this is expected.
- **compress version**: the compress on the 0.11 root image (`images/rootimage-0.11-20040305`) is `compress,v 4.3 88/12/26 don`.
  - That image was put together in 2004; its compress, mount, mkfs and some others are dated 2004. Neither the original 0.11 nor the 0.12 binary sets have a compress.
  - The 0.12 root has no compress, tar, mount, mkfs or fdisk at all.
  - 4.3d is the last of Gloistein's line. It was never posted to Usenet, only spread through FTP and CompuServe. Its usage and messages match 88/12/26; only the `-V` output differs.
  - 4.3BSD's compress is a separate line (4.0 plus Berkeley changes, version 5.9).
- **The 0.11 root's mount, umount, mkfs and mknod have instruction-identical code to builds from system-0.12**: only the linked libc differs. Linking mkfs and mknod against the old gccbin libc leaves a 2-byte difference.
- **fileutils 2.x and 3.1**: the stock 0.12 root's ls, cp, cat and so on are fileutils 2.x.
  - Evidence: no version.o, touch links posixtime.o, and the text tools are still bundled.
  - No 2.x source was found. fileutils 3.1, current when 0.12 came out, is used instead, and the text tools are built from textutils 1.1.
- **`-D_POSIX_SOURCE`**: the original `ls -s` counts 512-byte blocks, which means `_POSIX_SOURCE` was defined. Without it fileutils misses `NINDIR` and textutils misses `BSIZE`.
- **The generated Makefiles must drop `-g`**: 0.12 has no `libg.a`.
- **textutils `lib/regex.c` must be built without `-O`**: gcc 1.40 dies with "insn not recognizable".
- **tar 1.10 build settings**:
  - needs `-DUSG -DSIGNAL_VOID -DHAVE_SIZE_T -DMAXNAMLEN=255 -DHAVE_STRSTR -Dvalloc=tar_valloc` and `YACC='bison -y'`;
  - the default archive is `-` (stdin/stdout), like the original;
  - `testpad` runs from the build directory, so `.` must be in PATH.
- **minix v1 names longer than 14 characters are silently truncated**, hence the short floppy names such as `fu-3.1.tar.Z` and `sys-0.12.tar.Z`.
- **0.12 has no `/dev/zero`**.

### Next

- **Phase 3**: RAM-root tools: bash 1.12, grep 1.5, sed 1.08, basename (shellutils 1.5), stty, uniq, update.
- **Phase 4**: elvis 1.4 (vi), file.
- **Finally**: a RAMDISK kernel boot floppy plus a RAM root image built from these programs.
