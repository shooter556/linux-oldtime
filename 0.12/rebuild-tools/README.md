# Linux 0.12 — rebuild the root and install tools from source

[中文](#中文) | [English](#english)

---

## 中文

目标：做一张 boot 盘，启动后展开一个内存根盘，盘上放安装要用的全部工具。**盘上每个程序都要找得到源码，并且能在装好的 0.12 系统里用 gcc 1.40 编出来。** 这个目录记录逐个追查源码、在 0.12 上重新编译的过程。

整个过程分 3 个阶段，每个阶段一张 minix 格式的软盘，最后再用一张空盘做 boot 盘。编译和验证都在 86Box 里的 0.12 硬盘系统（[../](../) 装好的那套）上进行。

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

### 源码来源和版本考证

**拿什么当“原版”**：
- 现在流传的 0.12 root 盘 oldlinux `Linux-0.12/images/rootimage-0.12.Z`；
- `Linux-0.12/binaries/` 下当年单独发布的二进制；
- 0.12 root 盘上没有的程序，参考 0.11 root 盘 `images/rootimage-0.11-20040305`，但这张盘是 2004 年拼起来的，只能作参考。

**怎么考证**：看二进制里的版本字符串、RCS 标识和 a.out 段大小，再跟找到的源码在 0.12 上编出来的结果对比。tsx-11 1992-01-17 的目录显示，当时随 0.12 发布源码的只有 Linux 专用的部分（system-0.12、mount、umount、stty、df、libc），GNU 工具都是原样编译的，所以只要找到同版本的原版源码就行。

**怎么选**：
1. 有同版本的源码，就用同版本；
2. 同版本源码已经找不到的，用 0.12（1992 年 1 月）发布时已经有的、最接近的版本；
3. 什么源码都没有的，按反汇编还原。

#### 总表

| 程序 | 0.12 原版 | 这里用的 | 一致程度 | 来源 |
|---|---|---|---|---|
| libc | libc-0.12.a | lib-0.12 + fread 修复 | 同版本 | oldlinux `libs/libc/libc-0.1x/lib-0.12.tar.Z`、`lib.patch.Z` |
| 头文件 | 0.12 内核 include | 同左，补 3 个文件 | 同版本 | 历史仓库 tag `0.12`；oldlinux `libs/libc/libc-0.1x/include-0.11.tar.Z` |
| ls、cp、mv、rm 等 | fileutils 2.x | fileutils 3.1 | 原版源码已失传，用 0.12 发布时的最新版 | Net Gems 1991 `gnu/fileutils-3.1.tar.Z` |
| cat、head、cut 等 | fileutils 2.x 自带 | textutils 1.1 | 同上 | Net Gems 1991 `gnu/textutils-1.1.tar.Z`（md5 `a72b8ba633be07b6c778cb242facee62`） |
| tar | 0.12 没有；0.11 盘上是 GNU tar 1.10 | GNU tar 1.10 | 同版本 | Net Gems 1991 `gnu/tar-1.10.tar.Z` |
| compress | 0.12 没有；0.11 盘上是 4.3（88/12/26） | 4.3d（90/01/18） | 同一条线，最接近的有源码版本 | Walnut Creek Source Code CD-ROM（1992-03，[archive.org CDROM_March92](https://archive.org/details/CDROM_March92)）`MSDOS/COMPRESS/COMP430S.ZIP` |
| fdisk | 没有能分区的 fdisk | 0.91（1992-04） | 晚于 0.12，是最早能分区的版本 | oldlinux `bin-src/fdisk-0.91.tar.Z` |
| mkfs、mknod、mkswap、fsck | system-0.12 | 同左 | 同版本 | oldlinux `bin-src/system-0.12.tar.Z` |
| mount、umount | 0.12 | 同左 | 同版本 | oldlinux `bin-src/mount.c.Z`、`umount.c.Z` |
| sync | 没有 | 自己写 | — | mkrt.sh 生成的 `sync.c` |
| update | 只有二进制 | 反汇编还原 | 代码逐字节一致 | 本目录 `update.c` |
| basename、sleep、date | shellutils 1.5 | 同左 | 同版本 | Net Gems 1991 `gnu/shellutils-1.5.tar.Z` |
| grep、egrep | GNU grep 1.5 | 同左 | 同版本 | oldlinux `bin-src/grep-1.5.tar.Z` |
| sed | GNU sed 1.08 | 同左 | 同版本，大小相同 | Net Gems 1991 `gnu/sed-1.08.tar.Z` |
| stty | 0.1（Foard） | 同左 | 同版本 | oldlinux `bin-src/stty.tar.Z` |
| uniq | 4.3BSD-Reno uniq.c 5.2 | 同左 | 同版本 | oldlinux `bin-src/uniq.src.tar.Z`，配本目录 `getopt.c` |
| gawk | root 盘没有；`binaries/usr.bin/gawk` 是 2.11 | 2.11 + Linux 移植补丁 | 同版本，text 段大小相同 | Net Gems 1991 `usenet/comp.sources.unix/volume22/v22i087`–`v22i102`；oldlinux `Linux-0.11/ports/gawk-diffs` |
| sh | 1992 年 1 月的原版已失传 | bash 1.10 + bash-1.12.lx 的 Linux 改动 | 推测的版本 | Net Gems 1991 `gnu/bash-1.10.tar.Z`；本目录 `bash-1.10-linux.diff` |
| vi | elvis 1.4 | 同左 | 同版本，三个段大小相同 | Net Gems 1991 `gnu/elvis-1.4.tar.Z` |
| file | Ian Darwin file.c 1.14 | 同左 | 代码相同 | Net Gems 1991 `usenet/comp.sources.unix/volume13/v13i027`–`v13i028` |
| init、getty、login 等 | 原版 root 盘没有，开机由 `/etc/rc` 直接进 sh | poeigl 1.2 | 0.12 时期的版本，MCC 0.12+ 也用它 | oldlinux `Linux-0.12/sources/sbin/poeigl-1.2.tar.Z` |
| 内核 | 0.12 | 同左，只改配置 | 同版本 | 历史仓库 tag `0.12` |
| `/etc/termcap`、`/etc/rc` | root 盘上的数据文件 | 原样照用 | 相同 | 硬盘系统上的 `/etc/termcap`（装自 0.12 root 盘）；rc 由 mkrt.sh 按原版写出 |

Net Gems 1991 的完整光盘可以在 [discmaster](http://discmaster.textfiles.com/) 找到（"Net Gems: The Best of 1991"，文件日期 1991-12-18）。compress 4.3d 的线索来自 [ncompress 的历史页面](https://vapier.github.io/ncompress/)。

构建期间用到、这一轮还没有从源码重编的：`tr`（`Linux-0.12/binaries/usr.bin/tr.Z`）、bison 1.14（`Linux-0.12/binaries/compilers/bison.tar.Z`），以及自己写的 `/bin/echo`（0.12 的 echo 只是 bash 内建命令，make 直接执行命令时找不到）。它们只在编译时用，不进内存根盘。

#### 逐个说明

- **libc**：`lib-0.12.tar.Z` 就是 Linus 的 0.12 libc 源码（文件日期 1991-08 到 1992-01），跟官方 `libc-0.12.a` 对得上（见“验证结果”）。
  - 多打了一处 fread 修复。不打的话，textutils 的 sort 读到文件尾会死循环；官方 libc-0.12.a 也有这个 bug。
  - 这个修复当年就有：同目录的 `lib.patch.Z`，是 Kai Uwe Rommel 1991-10-03 发在 comp.os.minix 上的补丁，1992-01-16 被转到 linux-activists。它的第一处改动 lib-0.12 里已经有了，只缺第二处 `if (red == 0) SETFLAG(fp, _IOEOF);`。
- **头文件**：用 0.12 内核的 `include/`。内核里没有的 `limits.h`、`grp.h` 取自 `include-0.11.tar.Z`（硬盘系统的 `/usr/include` 就是从它装的），并按 0.12 修正：`NGROUPS_MAX` 改成内核的 32，`setgroups` 的原型跟 unistd.h 一致。`memory.h` 是个桩，textutils 定义了 `STDC_HEADERS` 时会引用它。
- **fileutils 3.1 和 textutils 1.1**：0.12 原版 root 盘上的 ls、cp、cat 等其实是 fileutils 2.x。
  - 证据：没有 version.o；touch 链接的是 posixtime.o（3.1 里叫 posixtm.o）；cat、cut、head、tail、paste、cmp 也还在包里，而它们 1991 年 7 月就拆到 textutils 了。
  - 原版是 gcc 1.x 加 libc-0.12 编的：二进制里有 `gcc_compiled.` 标记，du 里的库函数跟 lib-0.12 逐字节一致。
  - 2.x 的源码哪里都没找到（discmaster、ftp.gnu.org/old-gnu、Net Gems、Atari 的 GNU 移植集都查过）。所以改用 0.12 发布时的最新版 fileutils 3.1，拆出去的文本工具用 textutils 1.1。3.1 编出来的 text、data 段按页取整后跟原版一样大。textutils 1.0 也没找到。
- **tar**：0.12 root 盘上没有 tar。0.11 盘上的是 GNU tar 1.10，默认从 stdin 读、往 stdout 写，用了 USG、getdate 和 rtape_lib。tsx-11 上的 tar-1.10.tar.Z 是残缺的，Net Gems 上的是完整的。编出来 149151 字节，原版 149127 字节。原版 tar 能读这里做的归档。
- **compress**：0.11 root 盘上的 compress 是 `compress,v 4.3 88/12/26 don`。
  - 这张盘是 2004 年拼起来的，compress、mount、mkfs 等文件的日期都是 2004 年。0.11 和 0.12 的原始二进制集里都没有 compress，0.12 的 root 盘上也没有 compress、tar、mount、mkfs、fdisk。
  - 88/12/26 那一版的源码没找到。4.3d 是 Don Gloistein 这条线的最后一版，当年没在 Usenet 发过，只在 FTP 和 CompuServe 上流传。它跟 88/12/26 的用法和提示完全一样，只有 `-V` 的版本输出不同（1989 年 10 月改过），也早于 0.12。
  - 其他候选：Net Gems `usenet/compress.tar` 是 4.0；4.3BSD 自带的是另一条线（4.0 加 Berkeley 修改，版本 5.9）；Nulib 里只嵌了 4.3 的核心代码，不是完整程序。
- **fdisk**：system-0.12 里的 `fdisk.c` 只能列出分区表，不能分区。0.91（Owen LeBlanc，1992-04）晚于 0.12，但它是能找到的最早能分区的 fdisk，硬盘安装用的 install.flp 也一直用它的二进制。它的 `ioctl.patch` 要内核加 `HDIO_REQ`，这里只补头文件，不改内核。
- **mkfs、mknod、mkswap、fsck、mount、umount**：都是随 0.12 发布的 Linux 专用源码。0.11 root 盘上的 mount、umount、mkfs、mknod，跟用这些源码编出来的程序代码逐条指令一致，不同的只是链接进来的 libc。mkfs 和 mknod 改用旧的 gccbin libc 链接后，整个文件只差 2 个字节。
- **sync**：0.11、0.12 的 root 盘都没有 sync。安装完重启前要用它把缓冲写回磁盘，所以自己写了一个只调用 `sync()` 的程序。
- **update**：没有源码。0.01 到 0.12 的 `/bin/update` 是同一个文件（md5 `7a59d491…`）。程序很简单：忽略 SIGTERM、SIGINT，关掉 0–19 号文件描述符，切到 `/`，然后每 30 秒 `sync()` 一次。按反汇编写回 C 后，用 gcc 1.40 -O 编出来的 0x88 字节代码，除了 11 个 call 的偏移，跟原版逐字节相同。Minix 1.5 的 update.c 是同样的思路，但不是同一份代码。
- **shellutils 1.5**：0.12 root 盘的 basename 写着 `GNU shellutils version 1.5`。Net Gems 上的 1.5（ChangeLog 到 1991-12-12）就是这一版。sleep 和 date 不在 root 盘上，编 bash 和 elvis 时要用，同一个包里就有。
- **grep 1.5**：root 盘的 grep 写着 `GNU e?grep, version 1.5`，源码就在 oldlinux `bin-src`。
- **sed 1.08**：root 盘的 sed 写着 `GNU sed version 1.08`。重编出来的大小跟它一样，都是 75573 字节。
- **stty 0.1**：Foard 写的 Linux 专用程序，随 0.12 发布。`stty.tar.Z` 里也带着原版二进制，解出来保留为 `stty.orig`。
- **uniq**：root 盘的 uniq 是 4.3BSD-Reno 的 `uniq.c 5.2 (Berkeley) 6/1/90`，源码在 oldlinux `bin-src`。原版链接的是 0.11 时代 gccbin libc 里的 BSD 式 getopt；lib-0.12 换成了 GNU getopt，会把选项串开头的 `-` 当成 RETURN_IN_ORDER，所以配上 4.3BSD-Reno 的 getopt.c（4.12，1990-06-01，取自 unix-history-repo 的 `BSD-4_3_Reno` 分支）。
- **gawk 2.11**：0.12 root 盘没有 awk。`Linux-0.12/binaries/usr.bin/gawk` 是当年单独发布的 2.11。很多脚本和测试程序要用 awk，所以加进来；它不进内存根盘。
  - 源码只在 comp.sources.unix 第 22 卷（16 个 shar 分卷）里找到，Patch1（v22i107）只是打包说明。mkrt.sh 用 python 解析分卷，不执行 shar。
  - Linux 移植补丁是 oldlinux `Linux-0.11/ports/gawk-diffs`（1991-12-11），整理成 `gawk-2.11-linux.diff`。它的 Makefile 部分对不上原版，按它的意思手工重做：注掉 Sun 的 MISSING，加一段 Linux 的 MISSING，`-O` 不带 `-g`。
  - 编出来的 text 段跟 `binaries/usr.bin/gawk` 一样大。
  - `support/texinfo.tex.02` 比预期少 15 个字节，是传输中丢了控制字符，Patch1 里有说明，不影响编译。
- **bash**：
  - 现在流传的 0.12 root 盘上的 `/bin/sh`，跟 `bin-src/bash-1.12.tar.Z` 里 1992-03-01 的 bash 1.12 移植是同一个文件，所以这张盘是 1992 年 3 月以后更新过的，1992 年 1 月原版的 sh 已经找不到了。0.11 root 盘上的是 bash 1.05。
  - 能找到的源码：1.05、1.11（oldlinux `bin/old`）；1.08（从 Atari 移植包还原）；1.10（Net Gems，ChangeLog 到 1991-10-03）；1.12 原版（Yggdrasil 0.98.3，文件日期到 1992-01-26，晚于 0.12）。
  - 0.12 发布于 1992 年 1 月，1.11 那时才出来没几天，所以选当时更可能的 1.10，配上 bash-1.12.lx 的 Linux 改动：
    - `general.c` 保留 1.10 原样，因为 lib-0.12 没有 `getdtablesize()`；
    - cpp-Makefile 不用 `-traditional`，用 `-O` 和 `-s`；Linux 的 `TERMCAP_LIB` 留空，lib-0.12 自带 tgetent 等函数；
    - `newversion.c` 要比较浮点数，gnulib 里没有 `__cmpsf2`，所以先用 `gcc -m80387` 编好 `newversion.aux`；
    - 0.12 没有 awk，Makefile 里的 `SQUASH_BLANKS` 改用它注释里给的 `cat -s`；
    - `builtins/psize.sh` 用 `sleep` 量管道大小，0.12 没有 sleep，借用第 2 阶段编出的那个。
  - 编出来 250880 字节，跟流传的 1.12 版文件大小相同（a.out 按页对齐）。
- **elvis 1.4**：0.12 root 盘的 `/bin/vi` 与 `Linux-0.12/binaries/usr.bin/vi.Z` 是同一个文件，字符串是 `ELVIS 1.4`，编译日期 1992-01-15。用 `Makefile.mix` 里的 System-V 设置重编，三个段的大小完全一样，不同的只有编译日期和 libc 的错误信息表。linux-activists 1992-01-16 的 "VI for Linux" 讨论里说，elvis 不用补丁就能编过。
- **file**：oldlinux `Linux-0.12/sources/usr.bin/file.tar.Z` 名字放在 sources 下，其实只有二进制和 magic，没有源码。
  - 二进制里的版本串（file.c 1.14、apprentice.c 1.8、fsmagic.c 1.8、softmagic.c 1.7）与 comp.sources.unix v13i027–028 一致。oldlinux 的 file-1.25 其实是 file Release 3.5，晚得多，没用。
  - 重编出来的 a.out 头和代码都跟原版相同，只有数据地址错开 4 个字节，来自 libc。改动有三处：
    - `fsmagic.c` 一个被跳过的 `#ifndef` 块里有 `` `major' ``，gcc 1.40 的 cpp 会因为单引号报错；
    - Makefile 的链接写死了 `cc`，改为 `$(CC)`；strtok、strchr 在 libc 里已有，按 Makefile 的说明从本地源文件列表里去掉；
    - 原帖 `magdir/xenix` 第一行丢了换行，补上。
  - 0.12 原包的 magic 多了几条：两条 bash 脚本、一条 bison 生成的 C 源码、`#/etc/magic` 文件头，应该是当年做 Linux 移植的人加的。这里的 magic 只由源码 `magdir/` 拼成；那几条以后加到硬盘系统上。
- **poeigl**：Peter Orbaek（丹麦 Aarhus 大学）为 Linux 移植整理的 init/getty/login 套件，名字取自 "poe" 加 init、getty、login 的首字母。
  - 内容：simpleinit（他自己写的，读 `/etc/inittab`，比较像 System V 的 init）、agetty（W. Z. Venema 发在 comp.sources.misc 上的 getty）、login（BSD login，先由 Michael Glad 移植到 HP-UX）、UFC-crypt（Michael Glad 写的 crypt(3)），以及 who、last、write/wall、hostname、encrypt、users、mesg。
  - 早期版本（据 linux-activists 的发布帖和包里的 README）：1.0 发布于 1992-02-15（digest52，`poeigl.tar.Z`）；1.1 于 02-19/20（digest59）；1.2 于 02-28/29（digest76）。1.0 和 1.1 都没留下来。1.2 在 oldlinux 的 `Linux-0.12/sources/sbin` 和 `bin-src` 里都有，两份相同。
  - 后来的版本 oldlinux `bin-src` 里也有，按包内最新文件日期：1.6（1992-08）、1.7（1992-10）、1.9a（1993-01）、1.11（1993-02）、1.16b（1993-04）、1.20（1993-07）、1.21（1993-10）、1.25（1994-02）、1.27（1994-05）、1.29（1994-08）、1.32（1995-02）、1.35（1995-08）、1.39（1995-10）。
  - Owen Le Blanc 1992-03-02 发了一份 1.2 的补丁（digest82，oldlinux `bin-src/poe-IGL.patch`），第二天（3 月 3 日）他说 MCC 0.12+ 打了 poe-igl，用的应该就是打了这份补丁的 1.2。
  - 选 1.2 的理由：它是现存最早的版本，也是 0.12 时期（0.95 之前）的版本，MCC 0.12+ 也是基于它。
  - Le Blanc 的补丁没有整个打上：它把 getlogin、putenv、setenv、utmp 例程和头文件移进了 MCC 自己的 libc 和 `/usr/include`，而且邮件里的副本 tab 被换成了空格，没法直接 patch。这里只借用了其中一处：0.12 的头文件里没有 `MAXPATHLEN`，他定义成 `_POSIX_PATH_MAX`（255），这里在编译参数里加 `-DMAXPATHLEN=255`。原包其余部分不改。
  - 包里的 `main012.diff` 是给原版 0.12 内核 `init/main.c` 的补丁，让内核开机先执行 `/bin/init`，失败了再按原来的方式跑 `/etc/rc`。boot 盘不需要登录，所以内核没打这个补丁；以后硬盘系统要用 init 和 login 时再打。
  - 当时还有别的选择，oldlinux `Linux-0.12/sources/sbin` 里有 qpl-init 和 mylogin3。poeigl 1.0 里也带过一个改过的 qpl-init，1.1 就去掉了。
- **内核**：历史仓库 tag `0.12` 的原版源码，只改了 Makefile 的 `RAMDISK`、`ROOT_DEV`、`SWAP_DEV` 三行，以及键盘布局（原版默认芬兰布局，改成 `KBD_US`）。

### 生成软盘

```
./mkrt.sh -p 1 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -w /path/to/walnut-creek-mar92 -o rt1.flp
./mkrt.sh -p 2 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt2.flp
./mkrt.sh -p 3 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt3.flp
```

`-w` 指向光盘目录树，只要底下有 `MSDOS/COMPRESS/COMP430S.ZIP` 就行。单个文件可以直接从 archive.org 下载，不用下整张 ISO：`https://archive.org/download/CDROM_March92/CDROM_March92.cdr/MSDOS%2FCOMPRESS%2FCOMP430S.ZIP`。

三张盘分别用了约 1238K、1023K、1095K（每张可用 1421K）。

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

### 第 2 阶段：常用工具、elvis、file、poeigl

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
sh /mnt/rt.sh poeigl --apply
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
  - 这两个文件的差别是接近 1e307/1e308 的几个浮点常量，原因还没查清。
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
  - 修复来源见上面“逐个说明”的 libc。
- **fdisk 0.91 的提示总要等输入以后才显示**：libc-0.12 在读 stdin 之前不会刷新 stdout。`read_char` 里改成 `fputs(mesg, stdout), fflush(stdout);`，跟 [0.95](../../0.95/) 的修法相同。
  - 它的另一个 bug（拿扇区数跟 65535 比，误报 "Linux cannot currently use N sectors"）不影响使用，没有修。
- **fdisk 0.91 需要 `HDIO_REQ` 和 `struct hd_geometry`**：按它自带的 `ioctl.patch` 补进一份本地 `linux/hdreg.h`。0.12 内核没有这个 ioctl，所以 fdisk 会提示 "unable to get disk geometry"，属于正常现象。
- **`-D_POSIX_SOURCE`**：原版 `ls -s` 按 512 字节一块计数，说明当年编译时定义了 `_POSIX_SOURCE`。不定义的话，fileutils 会缺 `NINDIR`，textutils 会缺 `BSIZE`。
- **生成的 Makefile 要去掉 `-g`**：0.12 没有 `libg.a`。
- **textutils 的 `lib/regex.c` 不能加 `-O`**：gcc 1.40 会报 "insn not recognizable" 后退出。
- **tar 1.10 的编译参数**：
  - 需要 `-DUSG -DSIGNAL_VOID -DHAVE_SIZE_T -DMAXNAMLEN=255 -DHAVE_STRSTR -Dvalloc=tar_valloc`、`YACC='bison -y'`；
  - 默认归档设成 `-`，跟原版一样从 stdin 读、往 stdout 写；
  - `testpad` 要在当前目录运行，所以 PATH 里要有 `.`。
- **minix v1 的文件名最长 14 个字符，超出的部分会被悄悄截掉**。所以软盘上的文件名都缩短了，比如 `fu-3.1.tar.Z`、`sys-0.12.tar.Z`。
- **0.12 没有 `/dev/zero`**。
- **shellutils 1.5 的 logname 和 test 编不过**：logname 要 `getlogin()`，lib-0.12 没有；test.c 跟 unistd.h 冲突。内存根盘只需要 basename 和 sleep，所以用 `make -k`。
- **grep 1.5 的 dfa.h 有两处 `typedef int size_t;`**，跟 `<string.h>` 里的 unsigned 定义冲突。用 `-traditional` 会让 string.h 编不过，所以直接删掉这两行。
- **uniq 要 BSD 的 getopt**：它的选项串是 `-cdu123456789`，lib-0.12 的 GNU getopt 会把开头的 `-` 当成 RETURN_IN_ORDER。改为跟 4.3BSD-Reno 的 getopt.c 一起编，另加 `-Dindex=strchr -Drindex=strrchr`。
- **bash 1.10 和 1.12 的算术展开里都不认 `$变量`**：`$((i*2))` 可以，`$(($i*2))`、`$(( $1 * 2 ))` 会报语法错误。0.12 原版的 sh 也一样。
- **0.12 内存盘的大小**：内存盘大小由 Makefile 的 `RAMDISK`（单位 KB）决定。启动时 `rd_load()` 从根设备的第 256 块读 minix 镜像，要求根设备是软盘（主设备号 2），读完后把根设备改成 0x0101。1.44M 盘去掉前 256 块，最多放 1184 块。
  - 扣掉 minix 的超级块、位图和 inode 表，再扣掉每个超过 7K 的文件的间接块，最初的程序清单超出了约 35 块。
  - 安装盘不需要 egrep、gawk、sed，去掉以后剩约 30 块空余。
- **grep 1.5 没有 `-q`**，也没有 `-E`（egrep 是同一份 grep.c 加 `-DEGREP` 单独编出来的）。rt.sh 里的检查改用 `grep -c`。
- **strip 提示 "cannot read string table size"**：bash 和 fdisk 链接时已经带了 `-s`，没有符号表。strip 只是提示一下，退出码仍是 0，不影响结果。
- **`ROOT_DEV=FLOPPY`** 让 tools/build 往 Image 里写 0，bootsect 再按软盘每道的扇区数自己选根设备（1.44M 盘是 0x21c）。
- **qemu 的软盘控制器跟 0.12 配合不了**：原版 boot + root 盘也会卡在读软盘上，所以验证都在 86Box 上做。

### 结论

如果在 1992 年初、0.12 的时候自己做一张能装硬盘的 boot 盘，大概也是这里这个流程：从 FTP 站和 Usenet 收集源码，在 0.12 上用 gcc 1.40 编出来，缺的小程序自己写。Linus 当时多半也是这样：

- **随 0.12 发布源码的只有 Linux 专用的部分**：tsx-11 1992-01-17 的目录里只有 system-0.12、mount、umount、stty、df、libc。GNU 工具都是用 FSF 发布的源码原样编的，没有单独的补丁。
- **小程序是自己写的**：update 从 0.01 到 0.12 一直是同一个二进制，从来没发过源码；root 盘上连 sync 都没有。
- **0.12 已经能编译自己**：这里所有程序都是在 0.12 上用 gcc 1.40 编出来的，不需要 Minix。
- **要改的地方大多是为了适配 libc，算不上移植**：size_t 冲突、缺 `getdtablesize()`、GNU getopt、fread 不设 EOF、gnulib 没有 `__cmpsf2`。

和当年不同的有两点：

1. **当时用的版本更随手**：原版 root 盘的 ls、cp 是 fileutils 2.x，说明用的是手边现成的版本，不一定是最新发布的。这里用 3.1，是因为 2.x 已经找不到了。
2. **当时 Linus 自己不做安装盘**：0.12 内核已经支持内存盘，但 Linus 只发 boot 盘和一张很简单的 root 盘。带安装工具的套件来自别人做的发行版，比如 MCC Interim；它基于 0.12 的那一版现在找不到了，也许还藏在哪张光盘里。所以 [../](../) 最初的安装流程只能从 install.flp 上临时释放 fdisk、mkfs、tar 等工具。有了这里的 boot 盘，这些工具启动后就在内存根盘里，不用再释放。

### 下一步

- 安装流程：安装脚本，以及装到硬盘上的系统软件包软盘。
- 硬盘系统上的 magic 补上 0.12 原包多出的那几条（bash、bison、`#/etc/magic`）。

---

## English

Goal: a boot floppy that expands a RAM root holding every tool the installation needs. **Every program on it must have locatable source and build with gcc 1.40 on the installed 0.12 system.** This directory records tracking down each source and rebuilding it on 0.12.

The work is split into 3 phases, one minix floppy each, plus a blank floppy that becomes the boot floppy. Everything is built and verified in 86Box on the 0.12 hard disk system installed by [../](../).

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

### Sources and version research

**What counts as "the original"**:
- the 0.12 root floppy in circulation, oldlinux `Linux-0.12/images/rootimage-0.12.Z`;
- the binaries released separately at the time, under `Linux-0.12/binaries/`;
- for programs the 0.12 root lacks, the 0.11 root `images/rootimage-0.11-20040305`. That image was put together in 2004, so it is only a hint.

**How versions were identified**: by the version strings, RCS idents and a.out segment sizes in the binaries, compared with what the candidate source builds to on 0.12. The tsx-11 listing of 1992-01-17 shows that only the Linux-specific sources were published with 0.12 (system-0.12, mount, umount, stty, df, libc). The GNU tools were stock builds, so finding the stock source of the same version is enough.

**How sources were chosen**:
1. the same version when its source exists;
2. otherwise the nearest version that already existed when 0.12 came out (January 1992);
3. with no source at all, a reconstruction from the disassembly.

#### Summary

| Program | Original 0.12 | Used here | Match | Source |
|---|---|---|---|---|
| libc | libc-0.12.a | lib-0.12 + fread fix | same version | oldlinux `libs/libc/libc-0.1x/lib-0.12.tar.Z`, `lib.patch.Z` |
| headers | 0.12 kernel include | the same, plus 3 files | same version | history tag `0.12`; oldlinux `libs/libc/libc-0.1x/include-0.11.tar.Z` |
| ls, cp, mv, rm, ... | fileutils 2.x | fileutils 3.1 | original source lost; latest release at 0.12 time | Net Gems 1991 `gnu/fileutils-3.1.tar.Z` |
| cat, head, cut, ... | bundled with fileutils 2.x | textutils 1.1 | as above | Net Gems 1991 `gnu/textutils-1.1.tar.Z` (md5 `a72b8ba633be07b6c778cb242facee62`) |
| tar | none on 0.12; GNU tar 1.10 on the 0.11 root | GNU tar 1.10 | same version | Net Gems 1991 `gnu/tar-1.10.tar.Z` |
| compress | none on 0.12; 4.3 (88/12/26) on the 0.11 root | 4.3d (90/01/18) | same line, nearest version with source | Walnut Creek Source Code CD-ROM (March 1992, [archive.org CDROM_March92](https://archive.org/details/CDROM_March92)) `MSDOS/COMPRESS/COMP430S.ZIP` |
| fdisk | no fdisk that can partition | 0.91 (1992-04) | later than 0.12; the earliest that partitions | oldlinux `bin-src/fdisk-0.91.tar.Z` |
| mkfs, mknod, mkswap, fsck | system-0.12 | the same | same version | oldlinux `bin-src/system-0.12.tar.Z` |
| mount, umount | 0.12 | the same | same version | oldlinux `bin-src/mount.c.Z`, `umount.c.Z` |
| sync | none | written here | — | `sync.c` generated by mkrt.sh |
| update | binary only | reconstructed from the disassembly | code byte-identical | `update.c` here |
| basename, sleep, date | shellutils 1.5 | the same | same version | Net Gems 1991 `gnu/shellutils-1.5.tar.Z` |
| grep, egrep | GNU grep 1.5 | the same | same version | oldlinux `bin-src/grep-1.5.tar.Z` |
| sed | GNU sed 1.08 | the same | same version, same size | Net Gems 1991 `gnu/sed-1.08.tar.Z` |
| stty | 0.1 (Foard) | the same | same version | oldlinux `bin-src/stty.tar.Z` |
| uniq | 4.3BSD-Reno uniq.c 5.2 | the same | same version | oldlinux `bin-src/uniq.src.tar.Z`, with `getopt.c` from here |
| gawk | not on the root; `binaries/usr.bin/gawk` is 2.11 | 2.11 + Linux port | same version, same text size | Net Gems 1991 `usenet/comp.sources.unix/volume22/v22i087`–`v22i102`; oldlinux `Linux-0.11/ports/gawk-diffs` |
| sh | the January 1992 original is lost | bash 1.10 + the Linux changes of bash-1.12.lx | best guess | Net Gems 1991 `gnu/bash-1.10.tar.Z`; `bash-1.10-linux.diff` here |
| vi | elvis 1.4 | the same | same version, same three segment sizes | Net Gems 1991 `gnu/elvis-1.4.tar.Z` |
| file | Ian Darwin file.c 1.14 | the same | same code | Net Gems 1991 `usenet/comp.sources.unix/volume13/v13i027`–`v13i028` |
| init, getty, login, ... | none on the stock root; it runs `/etc/rc` and then sh | poeigl 1.2 | the 0.12-era release, also used by MCC 0.12+ | oldlinux `Linux-0.12/sources/sbin/poeigl-1.2.tar.Z` |
| kernel | 0.12 | the same, configuration only | same version | history tag `0.12` |
| `/etc/termcap`, `/etc/rc` | data files on the root | used as they are | same | `/etc/termcap` of the HD system (installed from the 0.12 root); rc written by mkrt.sh after the original |

The full Net Gems 1991 CD is on [discmaster](http://discmaster.textfiles.com/) ("Net Gems: The Best of 1991", files dated 1991-12-18). The compress 4.3d lead came from the [ncompress history page](https://vapier.github.io/ncompress/).

Some build helpers have not been rebuilt from source yet. They are only used while building and are not on the RAM root:
- `tr` (`Linux-0.12/binaries/usr.bin/tr.Z`)
- bison 1.14 (`Linux-0.12/binaries/compilers/bison.tar.Z`)
- a home-made `/bin/echo`: 0.12's echo is only a bash builtin, and make runs simple commands without a shell.

#### Program by program

- **libc**: `lib-0.12.tar.Z` is Linus's 0.12 libc source (files dated 1991-08 to 1992-01) and matches the official `libc-0.12.a` (see Results).
  - One fread fix is added. Without it textutils sort loops forever at end of file; the official libc-0.12.a has the same bug.
  - The fix is from the time: `lib.patch.Z` in the same directory, posted by Kai Uwe Rommel to comp.os.minix on 1991-10-03 and reposted to linux-activists on 1992-01-16. lib-0.12 already has its first hunk; only `if (red == 0) SETFLAG(fp, _IOEOF);` is missing.
- **Headers**: the 0.12 kernel's `include/`. `limits.h` and `grp.h`, which the kernel lacks, come from `include-0.11.tar.Z` (what the HD system's `/usr/include` was installed from), brought in line with 0.12: `NGROUPS_MAX` is the kernel's 32, and the `setgroups` prototype matches unistd.h. `memory.h` is a stub that textutils includes when `STDC_HEADERS` is set.
- **fileutils 3.1 and textutils 1.1**: the stock 0.12 root's ls, cp, cat and so on are fileutils 2.x.
  - Evidence: no version.o; touch links posixtime.o (posixtm.o in 3.1); cat, cut, head, tail, paste and cmp are still in the package, though they moved to textutils in July 1991.
  - The originals were built with gcc 1.x and libc-0.12: they carry the `gcc_compiled.` marker, and the library functions in du are byte-identical to lib-0.12.
  - No 2.x source was found anywhere (discmaster, ftp.gnu.org/old-gnu, Net Gems, the Atari GNU ports). fileutils 3.1, the latest release when 0.12 came out, is used instead, with textutils 1.1 for the text tools that moved out. The 3.1 build has the same page-rounded text and data sizes as the original. textutils 1.0 was not found either.
- **tar**: the 0.12 root has no tar. The one on the 0.11 root is GNU tar 1.10, defaulting to stdin/stdout and built with USG, getdate and rtape_lib. The tar-1.10.tar.Z on tsx-11 is truncated; the Net Gems one is complete. The build is 149151 bytes against the original's 149127, and the original tar reads its archives.
- **compress**: the compress on the 0.11 root is `compress,v 4.3 88/12/26 don`.
  - That image was put together in 2004; its compress, mount, mkfs and some others are dated 2004. Neither the original 0.11 nor the 0.12 binary sets have a compress, and the 0.12 root has no compress, tar, mount, mkfs or fdisk at all.
  - No source of 88/12/26 was found. 4.3d is the last of Don Gloistein's line. It was never posted to Usenet, only spread through FTP and CompuServe. Its usage and messages match 88/12/26; only the `-V` output differs (changed in October 1989). It also predates 0.12.
  - Other candidates: Net Gems `usenet/compress.tar` is 4.0; 4.3BSD's compress is a separate line (4.0 plus Berkeley changes, version 5.9); Nulib embeds only the 4.3 core, not the program.
- **fdisk**: the `fdisk.c` in system-0.12 only lists the partition table. 0.91 (Owen LeBlanc, 1992-04) is later than 0.12, but it is the earliest fdisk found that can partition, and the HD install floppy install.flp already uses its binary. Its `ioctl.patch` adds `HDIO_REQ` to the kernel; only the header part is taken here, the kernel is not changed.
- **mkfs, mknod, mkswap, fsck, mount, umount**: the Linux-specific sources released with 0.12. The 0.11 root's mount, umount, mkfs and mknod have instruction-identical code to builds from these sources; only the linked libc differs. Linking mkfs and mknod against the old gccbin libc leaves a 2-byte difference.
- **sync**: neither the 0.11 nor the 0.12 root has one. The installer needs it to flush the buffers before rebooting, so a program that just calls `sync()` is written here.
- **update**: no source. `/bin/update` is the same file from 0.01 through 0.12 (md5 `7a59d491…`). It ignores SIGTERM and SIGINT, closes fds 0–19, changes to `/` and calls `sync()` every 30 seconds. Rewritten in C from the disassembly and built with gcc 1.40 -O, its 0x88 code bytes match the original except for 11 call offsets. Minix 1.5's update.c works the same way but is different code.
- **shellutils 1.5**: the 0.12 root's basename says `GNU shellutils version 1.5`, and the Net Gems 1.5 (ChangeLog up to 1991-12-12) is that release. sleep and date are not on the root; the bash and elvis builds need them, and they are in the same package.
- **grep 1.5**: the root's grep says `GNU e?grep, version 1.5`; its source is in oldlinux `bin-src`.
- **sed 1.08**: the root's sed says `GNU sed version 1.08`. The rebuild has the same size, 75573 bytes.
- **stty 0.1**: Foard's Linux-specific program, released with 0.12. `stty.tar.Z` also holds the original binary, kept as `stty.orig`.
- **uniq**: the root's uniq is 4.3BSD-Reno `uniq.c 5.2 (Berkeley) 6/1/90`; its source is in oldlinux `bin-src`. The original was linked with the BSD-style getopt of the 0.11-era gccbin libc. lib-0.12 has GNU getopt, which takes the leading `-` of the option string as RETURN_IN_ORDER, so it is built with the 4.3BSD-Reno getopt.c (4.12, 1990-06-01, from the `BSD-4_3_Reno` branch of unix-history-repo).
- **gawk 2.11**: the 0.12 root has no awk. `Linux-0.12/binaries/usr.bin/gawk` is the 2.11 released separately at the time. Many scripts and tests want awk, so it is added; it is not on the RAM root.
  - The only source found is comp.sources.unix volume 22 (16 shar parts); Patch1 (v22i107) is only packing notes. mkrt.sh parses the parts with python instead of running the shar.
  - The Linux port is oldlinux `Linux-0.11/ports/gawk-diffs` (1991-12-11), kept here as `gawk-2.11-linux.diff`. Its Makefile hunks do not fit the posted Makefile, so they were redone by hand to the same effect: Sun MISSING commented out, a Linux MISSING block, `-O` without `-g`.
  - The text segment is the same size as `binaries/usr.bin/gawk`.
  - `support/texinfo.tex.02` is 15 bytes short: control characters lost in transit, as Patch1 notes. The build does not need it.
- **bash**:
  - The `/bin/sh` on the 0.12 root in circulation is the same file as the 1992-03-01 bash 1.12 port in `bin-src/bash-1.12.tar.Z`, so that image was updated after March 1992 and the January 1992 original is lost. The 0.11 root has bash 1.05.
  - Sources found: 1.05 and 1.11 (oldlinux `bin/old`); 1.08 (restored from the Atari port); 1.10 (Net Gems, ChangeLog up to 1991-10-03); pristine 1.12 (Yggdrasil 0.98.3, files up to 1992-01-26, after 0.12).
  - 0.12 came out in January 1992, only days after 1.11, so the more likely 1.10 is used, with the Linux changes of bash-1.12.lx:
    - `general.c` stays as in 1.10, since lib-0.12 has no `getdtablesize()`;
    - cpp-Makefile builds without `-traditional`, with `-O` and `-s`; Linux's `TERMCAP_LIB` is empty, because lib-0.12 has tgetent and friends;
    - `newversion.c` compares floats and gnulib lacks `__cmpsf2`, so `newversion.aux` is built first with `gcc -m80387`;
    - 0.12 has no awk, so `SQUASH_BLANKS` is the `cat -s` the Makefile itself suggests;
    - `builtins/psize.sh` measures the pipe size with `sleep`, which 0.12 lacks; the phase 2 one is used.
  - The build is 250880 bytes, the same file size as the 1.12 in circulation (a.out is page-aligned).
- **elvis 1.4**: the 0.12 root's `/bin/vi` is the same file as `Linux-0.12/binaries/usr.bin/vi.Z`, with the string `ELVIS 1.4` and a compile date of 1992-01-15. Rebuilt with the System-V settings of `Makefile.mix`, it has the same three segment sizes; only the compile date and libc's error-message table differ. The "VI for Linux" thread on linux-activists (1992-01-16) says elvis built without patches.
- **file**: oldlinux `Linux-0.12/sources/usr.bin/file.tar.Z` sits under sources but holds only the binary and magic.
  - The binary's version strings (file.c 1.14, apprentice.c 1.8, fsmagic.c 1.8, softmagic.c 1.7) match comp.sources.unix v13i027–028. oldlinux's file-1.25 is in fact file Release 3.5, much later, and is not used.
  - The rebuild has the same a.out header and code; only the data addresses shift by 4 bytes, from libc. Three changes:
    - a skipped `#ifndef` block in `fsmagic.c` contains `` `major' ``, and gcc 1.40's cpp fails on the apostrophe;
    - the Makefile links with a hard-coded `cc`, now `$(CC)`; strtok and strchr are in libc, so they are dropped from the local sources, as the Makefile says;
    - the posting lost the newline after the first line of `magdir/xenix`.
  - 0.12's magic has a few extra entries: two for bash scripts, one for bison output, and a `#/etc/magic` header, probably added by whoever ported it. The magic here is built from `magdir/` only; those entries will be added on the HD system later.
- **poeigl**: Peter Orbaek's (Aarhus University, Denmark) init/getty/login suite for Linux; the name is "poe" plus the initials of init, getty and login.
  - Contents: simpleinit (his own, a System V-like init reading `/etc/inittab`), agetty (W. Z. Venema's getty from comp.sources.misc), login (BSD login, ported to HP-UX first by Michael Glad), UFC-crypt (Michael Glad's crypt(3)), plus who, last, write/wall, hostname, encrypt, users and mesg.
  - Early releases, from the linux-activists announcements and the README in the package: 1.0 on 1992-02-15 (digest52, `poeigl.tar.Z`), 1.1 on 02-19/20 (digest59), 1.2 on 02-28/29 (digest76). 1.0 and 1.1 are lost. 1.2 is in both `Linux-0.12/sources/sbin` and `bin-src` of oldlinux, and the two copies are identical.
  - Later releases are also in oldlinux `bin-src`; by the newest file in each: 1.6 (1992-08), 1.7 (1992-10), 1.9a (1993-01), 1.11 (1993-02), 1.16b (1993-04), 1.20 (1993-07), 1.21 (1993-10), 1.25 (1994-02), 1.27 (1994-05), 1.29 (1994-08), 1.32 (1995-02), 1.35 (1995-08), 1.39 (1995-10).
  - Owen Le Blanc posted patches to 1.2 on 1992-03-02 (digest82, oldlinux `bin-src/poe-IGL.patch`); the next day (3 March) he said MCC 0.12+ includes poe-igl, most likely this patched 1.2.
  - Why 1.2: it is the earliest surviving release, it belongs to the 0.12 period (before 0.95), and MCC 0.12+ was built on it.
  - Le Blanc's patch is not applied as a whole: it moves getlogin, putenv, setenv, the utmp routines and the headers into MCC's own libc and `/usr/include`, and the mailed copy has its tabs turned into spaces, so it does not apply. Only one piece is borrowed: the 0.12 headers have no `MAXPATHLEN`, which he defines as `_POSIX_PATH_MAX` (255), so the build passes `-DMAXPATHLEN=255`. The rest of the package is unchanged.
  - The package's `main012.diff` patches `init/main.c` of the original 0.12 kernel to run `/bin/init` first and fall back to `/etc/rc`. The boot floppy needs no logins, so its kernel does not get this patch; the HD system will need it once it uses init and login.
  - Other choices at the time: qpl-init and mylogin3 are in oldlinux `Linux-0.12/sources/sbin`. poeigl 1.0 carried a hacked qpl-init too, dropped in 1.1.
- **Kernel**: the stock source of history tag `0.12`. Only three Makefile lines (`RAMDISK`, `ROOT_DEV`, `SWAP_DEV`) and the keyboard layout (Finnish by default, now `KBD_US`) are changed.

### Building the floppies

```
./mkrt.sh -p 1 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -w /path/to/walnut-creek-mar92 -o rt1.flp
./mkrt.sh -p 2 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt2.flp
./mkrt.sh -p 3 -s /path/to/oldlinux-files -k /path/to/history -g /path/to/netgems91 -o rt3.flp
```

`-w` is any tree with `MSDOS/COMPRESS/COMP430S.ZIP` below it. A single file can be fetched from archive.org without the whole ISO: `https://archive.org/download/CDROM_March92/CDROM_March92.cdr/MSDOS%2FCOMPRESS%2FCOMP430S.ZIP`.

The three floppies use about 1238K, 1023K and 1095K (1421K usable each).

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

### Phase 2: everyday tools, elvis, file, poeigl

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
sh /mnt/rt.sh poeigl --apply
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
  - The difference is in a few float constants near 1e307/1e308. The cause is still open.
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
  - Where the fix comes from: see libc under "Program by program" above.
- **fdisk 0.91 printed its prompts only after the answer**: libc-0.12 does not flush stdout before reading stdin. `read_char` now does `fputs(mesg, stdout), fflush(stdout);`, the same fix as in [0.95](../../0.95/).
  - Its other bug, comparing the sector count with 65535 and warning "Linux cannot currently use N sectors", is harmless and left alone.
- **fdisk 0.91 needs `HDIO_REQ` and `struct hd_geometry`**: these come from its own `ioctl.patch`, in a local `linux/hdreg.h`. The 0.12 kernel lacks that ioctl, so fdisk reports "unable to get disk geometry"; this is expected.
- **`-D_POSIX_SOURCE`**: the original `ls -s` counts 512-byte blocks, which means `_POSIX_SOURCE` was defined. Without it fileutils misses `NINDIR` and textutils misses `BSIZE`.
- **The generated Makefiles must drop `-g`**: 0.12 has no `libg.a`.
- **textutils `lib/regex.c` must be built without `-O`**: gcc 1.40 dies with "insn not recognizable".
- **tar 1.10 build settings**:
  - needs `-DUSG -DSIGNAL_VOID -DHAVE_SIZE_T -DMAXNAMLEN=255 -DHAVE_STRSTR -Dvalloc=tar_valloc` and `YACC='bison -y'`;
  - the default archive is `-` (stdin/stdout), like the original;
  - `testpad` runs from the build directory, so `.` must be in PATH.
- **minix v1 names longer than 14 characters are silently truncated**, hence the short floppy names such as `fu-3.1.tar.Z` and `sys-0.12.tar.Z`.
- **0.12 has no `/dev/zero`**.
- **shellutils 1.5 logname and test do not build**: logname needs `getlogin()`, missing from lib-0.12, and test.c clashes with unistd.h. The RAM root only needs basename and sleep, so `make -k` is used.
- **grep 1.5's dfa.h has two `typedef int size_t;`**, clashing with the unsigned one in `<string.h>`. `-traditional` breaks string.h, so the two lines are removed.
- **uniq needs a BSD getopt**: with its option string `-cdu123456789`, lib-0.12's GNU getopt takes the leading `-` as RETURN_IN_ORDER. It is built with the 4.3BSD-Reno getopt.c and `-Dindex=strchr -Drindex=strrchr`.
- **Arithmetic expansion in bash 1.10 and 1.12 does not take `$var`**: `$((i*2))` works, `$(($i*2))` and `$(( $1 * 2 ))` are syntax errors. The stock 0.12 sh behaves the same.
- **0.12 RAM disk size**: it is set by `RAMDISK` (in KB) in the Makefile. At boot `rd_load()` reads a minix image from block 256 of the root device, which must be a floppy (major 2), and then sets the root device to 0x0101. A 1.44M floppy minus the first 256 blocks leaves at most 1184 blocks.
  - After the minix super block, bitmaps, inode table and the indirect block of every file over 7K, the first program list was about 35 blocks too big.
  - The installer needs no egrep, gawk or sed; without them about 30 blocks are free.
- **grep 1.5 has no `-q`** and no `-E` (egrep is the same grep.c built with `-DEGREP`). rt.sh checks with `grep -c` instead.
- **strip says "cannot read string table size"** for bash and fdisk: they were linked with `-s` and have no symbols. strip still exits 0, so nothing is wrong.
- **`ROOT_DEV=FLOPPY`** makes tools/build write 0 into the Image, and bootsect then picks the floppy root from the sectors per track (0x21c for 1.44M).
- **qemu's floppy controller does not work with 0.12**: even the stock boot and root floppies hang reading the floppy, so all checks were done in 86Box.

### Conclusion

Anyone making a boot floppy that installs to a hard disk in early 1992, at the time of 0.12, would most likely have done what is done here: gather sources from FTP sites and Usenet, build them on 0.12 with gcc 1.40, and write the small missing programs. Linus was most likely in the same position:

- **Only the Linux-specific sources were published with 0.12**: the tsx-11 listing of 1992-01-17 has only system-0.12, mount, umount, stty, df and libc. The GNU tools were stock FSF sources built as they were, with no separate patches.
- **Small programs were written by hand**: update is the same binary from 0.01 through 0.12 and its source was never published; the root has no sync at all.
- **0.12 could already build itself**: every program here was built on 0.12 with gcc 1.40, with no Minix involved.
- **Most changes are libc fit, not porting**: the size_t clash, the missing `getdtablesize()`, GNU getopt, fread not setting EOF, and gnulib lacking `__cmpsf2`.

Two things differ from back then:

1. **The versions used then were whatever was at hand**: the stock root's ls and cp are fileutils 2.x, not necessarily the latest release. 3.1 is used here because 2.x is lost.
2. **Linus did not make install floppies**: the 0.12 kernel already supports a RAM disk, but Linus shipped only a boot floppy and a very small root floppy. Install tools came with distributions made by others, such as MCC Interim; its 0.12-based release cannot be found today, though it may still be on some CD. That is why the original install flow in [../](../) had to unpack fdisk, mkfs, tar and so on from install.flp. With the boot floppy made here, those tools are already in the RAM root after boot.

### Next

- The installation itself: an install script and the system package floppies for the hard disk.
- Add the extra entries of the 0.12 magic (bash, bison, `#/etc/magic`) on the hard disk system.
