# Linux 0.12 — rebuild the root and install tools from source

[中文](#中文) | [English](#english)

---

## 中文

目标：做一张 boot 盘，启动后展开一个内存根盘，盘上放安装要用的全部工具。**盘上每个程序都要找得到源码，并且能在装好的 0.12 系统里用 gcc 1.40 编出来。** 这个目录记录逐个追查源码、在 0.12 上重新编译的过程。

整个过程分 3 个阶段，每个阶段一张 minix 格式的软盘，最后再用一张空盘做 boot 盘：
1. 先在主机上用 [l01run](../../tools/) 预跑一遍；
2. 再到 86Box 里的 0.12 硬盘系统（[../](../) 装好的那套）上编译和验证。

编出来的程序都放在 `/usr/src/rt` 下，不替换系统原有的命令（第 1 阶段的 `env` 步骤除外，见下）。

### 文件

| 文件 | 说明 |
|---|---|
| `mkrt.sh` | 主机端：`-p N`（1–3）生成第 N 阶段的软盘 `rtN.flp` |
| `rt.sh` | 软盘上的 guest 脚本（bash 1.12），每张盘用的是同一份 |
| `update.c` | 照 0.12 原版 `/bin/update` 反汇编还原的源码 |
| `getopt.c` | 4.3BSD-Reno 的 getopt（4.12，1990-06-01），uniq 用 |
| `gawk-2.11-linux.diff` | gawk 2.11 的 Linux 移植补丁 |
| `bash-1.10-linux.diff` | 把 bash-1.12.lx 的 Linux 改动移到 bash 1.10 上 |

主机需要：bash、git、gzip、tar、awk、`compress`（ncompress）、unzip、patch、python3、`mkfs.minix`/`fsck.minix`（util-linux），还要能 `sudo mount -t minix -o loop`（内核要有 minix 文件系统）。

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
| basename、sleep | shellutils 1.5 | Net Gems 1991 光盘 `gnu/shellutils-1.5.tar.Z` |
| grep、egrep | GNU grep 1.5 | oldlinux `bin-src/grep-1.5.tar.Z` |
| sed | GNU sed 1.08 | Net Gems 1991 光盘 `gnu/sed-1.08.tar.Z` |
| stty | 0.1（Foard） | oldlinux `bin-src/stty.tar.Z` |
| uniq | 4.3BSD-Reno 5.2 | oldlinux `bin-src/uniq.src.tar.Z`，配本目录的 `getopt.c` |
| update | — | 本目录的 `update.c`，从 0.12 的 `/bin/update` 反汇编还原（见下） |
| bash | 1.10 | Net Gems 1991 光盘 `gnu/bash-1.10.tar.Z`，打上本目录的 `bash-1.10-linux.diff` |
| elvis（vi） | 1.4（Steve Kirkendall，1990-12） | Net Gems 1991 光盘 `gnu/elvis-1.4.tar.Z`，用它 `Makefile.mix` 里的 System-V 设置 |
| file | Ian Darwin 1.x（file.c 1.14，1988） | Net Gems 1991 光盘 `usenet/comp.sources.unix/volume13/v13i027`–`v13i028` |
| gawk | 2.11 | Net Gems 1991 光盘 `usenet/comp.sources.unix/volume22/v22i087`–`v22i102`，打上 oldlinux `Linux-0.11/ports/gawk-diffs`（1991-12-11）整理成的 `gawk-2.11-linux.diff` |
| 内核 | 0.12 | 历史仓库 tag `0.12`，只改 Makefile 和键盘布局（见下） |

构建期间用到、这一轮还没有从源码重编的：`tr`（`Linux-0.12/binaries/usr.bin/tr.Z`）、bison 1.14（`compilers/bison.tar.Z`），以及自己写的 `/bin/echo`（0.12 的 echo 只是 bash 内建命令，make 直接执行命令时找不到）。

Net Gems 1991 的完整光盘可以在 [discmaster](http://discmaster.textfiles.com/) 找到（"Net Gems: The Best of 1991"）。compress 4.3d 的线索来自 [ncompress 的历史页面](https://vapier.github.io/ncompress/)。

### 生成软盘

```
./mkrt.sh -p 1 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -w /path/to/walnut-creek-mar92 -o rt1.flp
./mkrt.sh -p 2 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt2.flp
./mkrt.sh -p 3 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt3.flp
```

`-w` 指向光盘目录树，只要底下有 `MSDOS/COMPRESS/COMP430S.ZIP` 就行。单个文件可以直接从 archive.org 下载，不用下整张 ISO：`https://archive.org/download/CDROM_March92/CDROM_March92.cdr/MSDOS%2FCOMPRESS%2FCOMP430S.ZIP`。

三张盘分别用了约 1238K、939K、1095K（每张可用 1421K）。

### 第 1 阶段：基础库和系统工具

B 驱动器放 `rt1.flp`：

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh env -n            # 只列出要执行的命令
sh /mnt/rt.sh env --apply
sh /mnt/rt.sh libc --apply
sh /mnt/rt.sh fileutils --apply
sh /mnt/rt.sh textutils --apply
sh /mnt/rt.sh tar --apply
sh /mnt/rt.sh compress --apply
sh /mnt/rt.sh fdisk --apply
sh /mnt/rt.sh system --apply    # mkfs mknod mkswap fsck mount umount sync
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

### 第 2 阶段：常用工具、elvis、file

B 驱动器换成 `rt2.flp`：

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh shellutils --apply
sh /mnt/rt.sh grep --apply
sh /mnt/rt.sh sed --apply
sh /mnt/rt.sh misc --apply      # stty、uniq、update
sh /mnt/rt.sh gawk --apply
sh /mnt/rt.sh elvis --apply     # 编译时要用本阶段的 date
sh /mnt/rt.sh file --apply
umount /dev/fd1
```

### 第 3 阶段：bash 1.10 和 boot 盘

B 驱动器换成 `rt3.flp`：

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh bash --apply      # 编译时要用第 2 阶段的 sleep
sh /mnt/rt.sh kernel --apply
umount /dev/fd1
```

B 驱动器换成一张空盘，再运行（这一步用的是 `kernel` 拷到硬盘上的 rt.sh）：

```
sh /usr/src/rt/rt.sh bootdisk --apply
```

- `kernel`：解开原版 0.12 内核源码，Makefile 改成 `RAMDISK = -DRAMDISK=1184`、`ROOT_DEV=FLOPPY`、`SWAP_DEV=NONE`，键盘从芬兰布局改成 `KBD_US`，然后 `make Image`。
- `bootdisk`：
  1. 把下面的程序拷进 `/usr/src/rt/rd` 并 strip；
  2. 在 B 盘上 `mkfs /dev/fd1 1184`，拷进程序，建好 `/dev` 下的设备文件；
  3. 把这 1184 块存成 `/usr/src/rt/rd.img`；
  4. 在同一张盘的第 0 块写 `Image`，第 256 块起写 `rd.img`。
- 做好的盘放进 A 驱动器就能启动：内核把第 256 块起的内存盘读进内存，当作根文件系统。

内存根盘的内容（这张盘只用来往硬盘装系统，不是 live 系统，所以只放安装用得到的东西）：

| 目录 | 内容 |
|---|---|
| `/bin` | sh（bash 1.10）、fdisk、mkfs、mkswap、fsck、mknod、mount、umount、sync、tar、compress、grep、vi（elvis）、ls、cp、mv、rm、mkdir、ln、chmod、dd、cat |
| `/etc` | update、rc（原版 0.12 root 盘的那份）、termcap、mtab |
| `/dev` | hd0–hd8、tty、tty0–tty3、fd0、fd1、floppy0、floppy1 |
| 其他 | 空目录 mnt、tmp、usr |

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
- **常用工具**：basename、sleep、grep -n、egrep -c、sed -n、stty、uniq -c（相邻重复行计数）、uniq 的非法选项提示、gawk 的字段、求和都正常。
- **bash 1.10**：`$BASH_VERSION` 是 1.10.1，for 循环加管道、函数、`$[ ]`、case 都正常，大小 250880 字节。
- **elvis 1.4、file**：elvis 能正常编辑和存盘；file 能认出 a.out 可执行文件、C 源码、目录、块设备和文本。
- **boot 盘**：内核 `Image` 145920 字节。启动时显示 "Ram disk: 1212416 bytes"，读完 1184k 内存盘后挂成根，"30/1184 free blocks"，出现 " Ok." 和 `#` 提示符；`/bin`、`/dev` 的内容正确。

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
- **0.12 没有 awk**，sed 有。gawk 2.11 当年已经有人移植到 Linux（`Linux-0.11/ports/gawk-diffs`），这里把它加进来。
  - gawk 2.11 的源码只在 comp.sources.unix 第 22 卷（16 个 shar 分卷）里找到。mkrt.sh 用 python 解析分卷，不执行 shar。
  - `support/texinfo.tex.02` 比预期少 15 个字节，是传输中丢了控制字符，Patch1 里有说明，不影响编译。
  - gawk-diffs 里 Makefile 的部分对不上原版，所以按它的意思手工重做：注掉 Sun 的 MISSING，加一段 Linux 的 MISSING，`-O` 不带 `-g`。
- **shellutils 1.5 的 logname 和 test 编不过**：logname 要 `getlogin()`，lib-0.12 没有；test.c 跟 unistd.h 冲突。内存根盘只需要 basename 和 sleep，所以用 `make -k`。
- **grep 1.5 的 dfa.h 有两处 `typedef int size_t;`**，跟 `<string.h>` 里的 unsigned 定义冲突。用 `-traditional` 会让 string.h 编不过，所以直接删掉这两行。
- **uniq 要 BSD 的 getopt**：它的选项串是 `-cdu123456789`，lib-0.12 的 GNU getopt 会把开头的 `-` 当成 RETURN_IN_ORDER。改为跟 4.3BSD-Reno 的 getopt.c 一起编，另加 `-Dindex=strchr -Drindex=strrchr`。
- **update 找不到源码**：0.01 到 0.12 的 `/bin/update` 是同一个文件（md5 `7a59d491…`）。程序很简单：忽略 SIGTERM、SIGINT，关掉 0–19 号文件描述符，切到 `/`，然后每 30 秒 `sync()` 一次。按反汇编写回 C 后，用 gcc 1.40 -O 编出来的 0x88 字节代码，除了 11 个 call 的偏移，跟原版逐字节相同。

- **bash 的版本**：现在流传的 0.12 root 盘（`images/rootimage-0.12.Z`）上的 `/bin/sh`，跟 `bin-src/bash-1.12.tar.Z` 里 1992-03-01 的 bash 1.12 移植是同一个文件，1992 年 1 月原版的 sh 已经找不到了。0.11 root 盘上的是 bash 1.05。这里用当时更可能的 1.10（Net Gems 1991），配上 bash-1.12.lx 的 Linux 改动：
  - `general.c` 保留 1.10 原样，因为 lib-0.12 没有 `getdtablesize()`；
  - cpp-Makefile 里 Linux 的 `TERMCAP_LIB` 留空，lib-0.12 自带 tgetent 等函数；
  - `newversion.c` 要比较浮点数，gnulib 里没有 `__cmpsf2`，所以先用 `gcc -m80387` 编好 `newversion.aux`；
  - 0.12 没有 awk，Makefile 里的 `SQUASH_BLANKS` 改用它注释里给的 `cat -s`；
  - `builtins/psize.sh` 用 `sleep` 量管道大小，0.12 没有 sleep，借用第 2 阶段编出的那个。
- **elvis 1.4 就是 0.12 的 vi**：0.12 root 盘的 `/bin/vi` 与 `Linux-0.12/binaries/usr.bin/vi.Z` 是同一个文件，字符串是 `ELVIS 1.4`，编译日期 1992-01-15。重编出来的跟它三个段的大小完全一样，不同的只有编译日期和 libc 的错误信息表。linux-activists 1992-01-16 的 "VI for Linux" 讨论里说，elvis 不用补丁就能编过。
- **0.12 的 file 就是 comp.sources.unix v13 发布的那一版**：oldlinux `Linux-0.12/sources/usr.bin/file.tar.Z` 名字放在 sources 下，其实只有二进制和 magic，没有源码。二进制里的版本串（file.c 1.14、apprentice.c 1.8、fsmagic.c 1.8、softmagic.c 1.7）与 v13i027–028 一致。重编出来的 a.out 头和代码都跟原版相同，只有数据地址错开 4 个字节，来自 libc。改动有三处：
  - `fsmagic.c` 一个被跳过的 `#ifndef` 块里有 `` `major' ``，gcc 1.40 的 cpp 会因为单引号报错；
  - Makefile 的链接写死了 `cc`，改为 `$(CC)`；strtok、strchr 在 libc 里已有，按 Makefile 的说明从本地源文件列表里去掉；
  - 原帖 `magdir/xenix` 第一行丢了换行，补上。
- **0.12 原包的 magic 多了几条**：两条 bash 脚本、一条 bison 生成的 C 源码、`#/etc/magic` 文件头，应该是当年做 Linux 移植的人加的。这里的 magic 只由源码 `magdir/` 拼成。
- **bash 1.10 和 1.12 的算术展开里都不认 `$变量`**：`$((i*2))` 可以，`$(($i*2))`、`$(( $1 * 2 ))` 会报语法错误。0.12 原版的 sh 也一样。
- **0.12 内存盘的大小**：内存盘大小由 Makefile 的 `RAMDISK`（单位 KB）决定。启动时 `rd_load()` 从根设备的第 256 块读 minix 镜像，要求根设备是软盘（主设备号 2），读完后把根设备改成 0x0101。1.44M 盘去掉前 256 块，最多放 1184 块。
  - 扣掉 minix 的超级块、位图和 inode 表，再扣掉每个超过 7K 的文件的间接块，最初的程序清单超出了约 35 块。
  - 安装盘不需要 egrep、gawk、sed，去掉以后剩约 30 块空余。
- **grep 1.5 没有 `-q`**，也没有 `-E`（egrep 是同一份 grep.c 加 `-DEGREP` 单独编出来的）。rt.sh 里的检查改用 `grep -c`。
- **strip 提示 "cannot read string table size"**：bash 和 fdisk 链接时已经带了 `-s`，没有符号表。strip 只是提示一下，退出码仍是 0，不影响结果。
- **`ROOT_DEV=FLOPPY`** 让 tools/build 往 Image 里写 0，bootsect 再按软盘每道的扇区数自己选根设备（1.44M 盘是 0x21c）。
- **qemu 的软盘控制器跟 0.12 配合不了**：原版 boot + root 盘也会卡在读软盘上。主机预检改用 Bochs，最终验证在 86Box 上做。

### 下一步

- 安装流程：安装脚本，以及装到硬盘上的系统软件包软盘。
- 硬盘系统上的 magic 补上 0.12 原包多出的那几条（bash、bison、`#/etc/magic`）。

---

## English

Goal: a boot floppy that expands a RAM root holding every tool the installation needs. **Every program on it must have locatable source and build with gcc 1.40 on the installed 0.12 system.** This directory records tracking down each source and rebuilding it on 0.12.

The work is split into 3 phases, one minix floppy each, plus a blank floppy that becomes the boot floppy:
1. Each phase is first pre-checked on the host with [l01run](../../tools/).
2. It is then built and verified in 86Box on the 0.12 hard disk system installed by [../](../).

The results stay under `/usr/src/rt` and do not replace the installed commands (except for the phase 1 `env` step, below).

### Files

| File | Purpose |
|---|---|
| `mkrt.sh` | host: `-p N` (1–3) builds the phase N floppy `rtN.flp` |
| `rt.sh` | guest script, the same on every floppy (bash 1.12) |
| `update.c` | source reconstructed from a disassembly of the stock 0.12 `/bin/update` |
| `getopt.c` | 4.3BSD-Reno getopt (4.12, 1990-06-01), for uniq |
| `gawk-2.11-linux.diff` | Linux port of gawk 2.11 |
| `bash-1.10-linux.diff` | the bash-1.12.lx Linux changes carried over to bash 1.10 |

Host needs:
- bash, git, gzip, tar, awk, `compress` (ncompress), unzip, patch, python3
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
| basename, sleep | shellutils 1.5 | Net Gems 1991 CD `gnu/shellutils-1.5.tar.Z` |
| grep, egrep | GNU grep 1.5 | oldlinux `bin-src/grep-1.5.tar.Z` |
| sed | GNU sed 1.08 | Net Gems 1991 CD `gnu/sed-1.08.tar.Z` |
| stty | 0.1 (Foard) | oldlinux `bin-src/stty.tar.Z` |
| uniq | 4.3BSD-Reno 5.2 | oldlinux `bin-src/uniq.src.tar.Z`, with `getopt.c` from here |
| update | — | `update.c` here, reconstructed from 0.12's `/bin/update` (below) |
| bash | 1.10 | Net Gems 1991 CD `gnu/bash-1.10.tar.Z`, plus `bash-1.10-linux.diff` from here |
| elvis (vi) | 1.4 (Steve Kirkendall, 1990-12) | Net Gems 1991 CD `gnu/elvis-1.4.tar.Z`, with the System-V settings of its `Makefile.mix` |
| file | Ian Darwin 1.x (file.c 1.14, 1988) | Net Gems 1991 CD `usenet/comp.sources.unix/volume13/v13i027`–`v13i028` |
| gawk | 2.11 | Net Gems 1991 CD `usenet/comp.sources.unix/volume22/v22i087`–`v22i102`, plus `gawk-2.11-linux.diff` made from oldlinux `Linux-0.11/ports/gawk-diffs` (1991-12-11) |
| kernel | 0.12 | history tag `0.12`, with only the Makefile and keyboard layout changed (below) |

Some build helpers have not been rebuilt from source yet:
- `tr` (`Linux-0.12/binaries/usr.bin/tr.Z`)
- bison 1.14 (`compilers/bison.tar.Z`)
- a home-made `/bin/echo`: 0.12's echo is only a bash builtin, and make runs simple commands without a shell.

The full Net Gems 1991 CD is on [discmaster](http://discmaster.textfiles.com/) ("Net Gems: The Best of 1991"). The compress 4.3d lead came from the [ncompress history page](https://vapier.github.io/ncompress/).

### Building the floppies

```
./mkrt.sh -p 1 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -w /path/to/walnut-creek-mar92 -o rt1.flp
./mkrt.sh -p 2 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt2.flp
./mkrt.sh -p 3 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt3.flp
```

`-w` is any tree with `MSDOS/COMPRESS/COMP430S.ZIP` below it. A single file can be fetched from archive.org without the whole ISO: `https://archive.org/download/CDROM_March92/CDROM_March92.cdr/MSDOS%2FCOMPRESS%2FCOMP430S.ZIP`.

The three floppies use about 1238K, 939K and 1095K (1421K usable each).

### Phase 1: base and system tools

With `rt1.flp` in drive B:

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh env -n            # list the commands only
sh /mnt/rt.sh env --apply
sh /mnt/rt.sh libc --apply
sh /mnt/rt.sh fileutils --apply
sh /mnt/rt.sh textutils --apply
sh /mnt/rt.sh tar --apply
sh /mnt/rt.sh compress --apply
sh /mnt/rt.sh fdisk --apply
sh /mnt/rt.sh system --apply    # mkfs mknod mkswap fsck mount umount sync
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

### Phase 2: everyday tools, elvis, file

With `rt2.flp` in drive B:

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh shellutils --apply
sh /mnt/rt.sh grep --apply
sh /mnt/rt.sh sed --apply
sh /mnt/rt.sh misc --apply      # stty, uniq, update
sh /mnt/rt.sh gawk --apply
sh /mnt/rt.sh elvis --apply     # uses this phase's date
sh /mnt/rt.sh file --apply
umount /dev/fd1
```

### Phase 3: bash 1.10 and the boot floppy

With `rt3.flp` in drive B:

```
mount /dev/fd1 /mnt
sh /mnt/rt.sh bash --apply      # uses the phase 2 sleep
sh /mnt/rt.sh kernel --apply
umount /dev/fd1
```

Then put a blank floppy in drive B and run the copy of rt.sh that `kernel` left on the hard disk:

```
sh /usr/src/rt/rt.sh bootdisk --apply
```

- `kernel` unpacks the stock 0.12 kernel source, sets `RAMDISK = -DRAMDISK=1184`, `ROOT_DEV=FLOPPY` and `SWAP_DEV=NONE` in the Makefile, switches the keyboard from Finnish to `KBD_US`, and runs `make Image`.
- `bootdisk`:
  1. copies the programs below to `/usr/src/rt/rd` and strips them;
  2. runs `mkfs /dev/fd1 1184` on the floppy in B, copies the programs in and makes the device files in `/dev`;
  3. saves those 1184 blocks as `/usr/src/rt/rd.img`;
  4. writes `Image` at block 0 of the same floppy and `rd.img` from block 256.
- The finished floppy boots from drive A: the kernel loads the RAM disk from block 256 and mounts it as the root.

The RAM root holds only what an installation needs. It is an installer, not a live system:

| Directory | Contents |
|---|---|
| `/bin` | sh (bash 1.10), fdisk, mkfs, mkswap, fsck, mknod, mount, umount, sync, tar, compress, grep, vi (elvis), ls, cp, mv, rm, mkdir, ln, chmod, dd, cat |
| `/etc` | update, rc (the one from the stock 0.12 root), termcap, mtab |
| `/dev` | hd0–hd8, tty, tty0–tty3, fd0, fd1, floppy0, floppy1 |
| other | empty mnt, tmp, usr |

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
- **Everyday tools**: basename, sleep, grep -n, egrep -c, sed -n, stty, uniq -c (adjacent duplicates), uniq's illegal-option message, and gawk fields and sums all work.
- **bash 1.10**: `$BASH_VERSION` is 1.10.1; for loops with pipes, functions, `$[ ]` and case work. Size 250880 bytes.
- **elvis 1.4, file**: elvis edits and saves; file recognizes a.out executables, C source, directories, block devices and text.
- **Boot floppy**: the kernel `Image` is 145920 bytes. It prints "Ram disk: 1212416 bytes", loads the 1184k RAM disk and mounts it as the root with "30/1184 free blocks", then shows " Ok." and the `#` prompt. `/bin` and `/dev` are correct.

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
- **0.12 has no awk** (it does have sed). gawk 2.11 had already been ported to Linux (`Linux-0.11/ports/gawk-diffs`), so it is added here.
  - The only gawk 2.11 source found is comp.sources.unix volume 22 (16 shar parts). mkrt.sh parses the parts with python instead of running the shar.
  - `support/texinfo.tex.02` is 15 bytes short: control characters lost in transit, as Patch1 notes. The build does not need it.
  - The Makefile hunks of gawk-diffs do not fit the posted Makefile, so they were redone by hand to the same effect: Sun MISSING commented out, a Linux MISSING block, `-O` without `-g`.
- **shellutils 1.5 logname and test do not build**: logname needs `getlogin()`, missing from lib-0.12, and test.c clashes with unistd.h. The RAM root only needs basename and sleep, so `make -k` is used.
- **grep 1.5's dfa.h has two `typedef int size_t;`**, clashing with the unsigned one in `<string.h>`. `-traditional` breaks string.h, so the two lines are removed.
- **uniq needs a BSD getopt**: with its option string `-cdu123456789`, lib-0.12's GNU getopt takes the leading `-` as RETURN_IN_ORDER. It is built with the 4.3BSD-Reno getopt.c and `-Dindex=strchr -Drindex=strrchr`.
- **No source for update**: `/bin/update` is the same file from 0.01 through 0.12 (md5 `7a59d491…`). It ignores SIGTERM and SIGINT, closes fds 0–19, changes to `/` and calls `sync()` every 30 seconds. Rewritten in C from the disassembly and built with gcc 1.40 -O, its 0x88 code bytes match the original except for 11 call offsets.

- **bash version**: the `/bin/sh` on the 0.12 root image in circulation (`images/rootimage-0.12.Z`) is the same file as the 1992-03-01 bash 1.12 port in `bin-src/bash-1.12.tar.Z`; the January 1992 original is lost. The 0.11 root has bash 1.05. The more likely 1.10 (Net Gems 1991) is used here, with the Linux changes of bash-1.12.lx:
  - `general.c` stays as in 1.10, since lib-0.12 has no `getdtablesize()`;
  - Linux's `TERMCAP_LIB` in cpp-Makefile is empty, because lib-0.12 has tgetent and friends;
  - `newversion.c` compares floats and gnulib lacks `__cmpsf2`, so `newversion.aux` is built first with `gcc -m80387`;
  - 0.12 has no awk, so `SQUASH_BLANKS` is the `cat -s` the Makefile itself suggests;
  - `builtins/psize.sh` measures the pipe size with `sleep`, which 0.12 lacks; the phase 2 one is used.
- **elvis 1.4 is 0.12's vi**: the 0.12 root's `/bin/vi` is the same file as `Linux-0.12/binaries/usr.bin/vi.Z`, with the string `ELVIS 1.4` and a compile date of 1992-01-15. The rebuild has the same three segment sizes; only the compile date and libc's error-message table differ. The "VI for Linux" thread on linux-activists (1992-01-16) says elvis built without patches.
- **0.12's file is the comp.sources.unix v13 posting**: oldlinux `Linux-0.12/sources/usr.bin/file.tar.Z` sits under sources but holds only the binary and magic. The binary's version strings (file.c 1.14, apprentice.c 1.8, fsmagic.c 1.8, softmagic.c 1.7) match v13i027–028. The rebuild has the same a.out header and code; only the data addresses shift by 4 bytes, from libc. Three changes:
  - a skipped `#ifndef` block in `fsmagic.c` contains `` `major' ``, and gcc 1.40's cpp fails on the apostrophe;
  - the Makefile links with a hard-coded `cc`, now `$(CC)`; strtok and strchr are in libc, so they are dropped from the local sources, as the Makefile says;
  - the posting lost the newline after the first line of `magdir/xenix`.
- **0.12's magic has a few extra entries**: two for bash scripts, one for bison output, and a `#/etc/magic` header, probably added by whoever ported it. The magic here is built from `magdir/` only.
- **Arithmetic expansion in bash 1.10 and 1.12 does not take `$var`**: `$((i*2))` works, `$(($i*2))` and `$(( $1 * 2 ))` are syntax errors. The stock 0.12 sh behaves the same.
- **0.12 RAM disk size**: it is set by `RAMDISK` (in KB) in the Makefile. At boot `rd_load()` reads a minix image from block 256 of the root device, which must be a floppy (major 2), and then sets the root device to 0x0101. A 1.44M floppy minus the first 256 blocks leaves at most 1184 blocks.
  - After the minix super block, bitmaps, inode table and the indirect block of every file over 7K, the first program list was about 35 blocks too big.
  - The installer needs no egrep, gawk or sed; without them about 30 blocks are free.
- **grep 1.5 has no `-q`** and no `-E` (egrep is the same grep.c built with `-DEGREP`). rt.sh checks with `grep -c` instead.
- **strip says "cannot read string table size"** for bash and fdisk: they were linked with `-s` and have no symbols. strip still exits 0, so nothing is wrong.
- **`ROOT_DEV=FLOPPY`** makes tools/build write 0 into the Image, and bootsect then picks the floppy root from the sectors per track (0x21c for 1.44M).
- **qemu's floppy controller does not work with 0.12**: even the stock boot and root floppies hang reading the floppy. Host checks used Bochs instead, and the final check was in 86Box.

### Next

- The installation itself: an install script and the system package floppies for the hard disk.
- Add the extra entries of the 0.12 magic (bash, bison, `#/etc/magic`) on the hard disk system.
