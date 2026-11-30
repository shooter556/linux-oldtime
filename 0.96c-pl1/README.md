# Linux 0.96c.pl1 — kernel built with gcc 2.0 on 0.95, then gcc 2.2.2d (work in progress)

[中文](#中文) | [English](#english)

---

## 中文

目标是 0.96c.pl1（1992-07-11）：LILO 4 的 README 写着 "You have to run the 0.96c-pl1 kernel or any newer release"。这一版也已经够新，能跑 gcc 2.2.2 的 libc（要 0.96a.pl4 起的新 `stat()`）。步骤：

1. 在装好的 0.95 硬盘系统（见 [../0.95](../0.95/)）上用 gcc 2.0 编 0.96c.pl1 内核，用 ShoeLace 启动，0.95 的程序照常用。
2. 在 0.96c.pl1 上装 MCC Interim 0.97 发行版（1992-08）里的 gcc 2.2.2d，替换掉 gcc 2.0。
3. 用 gcc 2.2.2d 再编一次内核；之后从源码自举 gcc-2.2.2 和 libc 2.2.2，再做 boot/root 盘和 LILO。

**状态：**只在主机上用 [l01run](../tools/) 验证过：`mkk096c.sh` 做出软盘；在 0.12 硬盘目录（gcc 2.0）上跑 `unpack`、`build` 编出 Image（248324 字节；最后 `tools/build` 用的 `/dev/hda2` 是占位文件），`image` 替换 `/Image`；MCC 的 tar 包能用 root 盘上的旧 tar 原样解开；`gcc` 只跑过 dry-run。还没在 86Box 里试过。

### 文件

| 文件 | 说明 |
|---|---|
| `mkk096c.sh` | 主机端：生成 `k096c.flp` |
| `kinst.sh.in` | `k096c.flp` 开头的 guest 脚本模板（bash 1.12） |

主机需要：bash、git、python3、gzip、tar、`compress`（ncompress 包）。

### k096c.flp

raw 盘：开头 8 块是 guest 脚本，后面两个 compress 过的 v7 tar 包：

- `kernel`（约 369 块）：history 仓库的 `0.96c-patch1`，放在 `usr/src/linux`，文件时间统一成 0.96c.pl1 的发布时间 1992-07-11 20:16:04（git 导出的时间是 2007 年，guest 时钟会被当成"过去"）。改动：
  - `Makefile`：`ROOT_DEV = /dev/hdb1` → `/dev/hda2`；`KEYBOARD` 改成 `-DKBD_US -DKBDFLAGS=0`；`HOSTCC` 去掉 `-static`（0.12 上编的 gcc 2.0 是 i386-gas-sysv）
  - `kernel/math/sqrt.c`、`kernel/blk_drv/scsi/seagate.c`：gcc 2.0 编不过的内联汇编，见"遇到的坑"
- `libs`（约 138 块）：`lib/libc.so.2.2`（MCC boot 盘第 290 块起的 Minix 根文件系统里）和 `lib/libm.so.2.2`（MCC util 盘 `tar.Z.files/hard.tar.Z`，387 版本）。MCC 的 gcc、as、ld 和 gcc 默认链接出来的程序都要 `/lib/libc.so.2` → `libc.so.2.2`

gcc 2.2.2d 本身不再打包：MCC 的 `comp-1`、`comp-2`（`distributions/MCC/mcc-0.97-p2-12.full/packages.1440/`）就是 1.44M 的 Minix 盘，前面有一个 FAT 引导扇区，直接放进 B 驱 mount。

```
./mkk096c.sh -s /path/to/history -l /path/to/oldlinux-files -o k096c.flp
```

### 在 0.95 硬盘系统上

B 驱放 `k096c.flp`：

```
dd if=/dev/PS1 of=/tmp/k bs=1024 count=8
sh /tmp/k unpack --apply      # 解到 /usr/src/linux（已存在就停）
sh /tmp/k build --apply       # cd /usr/src/linux; make Image
sh /tmp/k image --apply       # /Image 先存成 /Image-0.95，再 cat 新 Image > /Image
```

每一步都可以先 `--dry-run`。重启后 ShoeLace 照旧载入 `/Image`，Image 里的根设备已经是 `/dev/hda2`（0x0302），不用再改偏移 508。回 0.95：`cat /Image-0.95 > /Image`。

在 0.96c.pl1 上，B 驱再放回 `k096c.flp`：

```
dd if=/dev/PS1 of=/tmp/k bs=1024 count=8
sh /tmp/k gcc --apply
```

它会检查 `uname -r` 以 `0.96` 开头；装 `/lib` 两个共享库并建 `libc.so.2`、`libm.so.2` 链接；删掉 gcc 2.0（`/usr/local/bin` 的 gcc 和 as、ld 等链接、`/usr/local/lib/gcc*`、crt0.o、libc.a）以及 `/usr/include`（MCC `install_comp1` 也这样做），`make` 保留；然后提示换 comp-1（bison、binut、inc）、comp-2（lib0、lib1、lhard、extfs），用 `compress -d | tar xvf -` 解开；最后编一个 hello 测试。MCC 自己的 `install_comp*` 用 `tar xvzfp`，root 盘上的旧 tar 不支持 `z`，所以不直接用。

### 遇到的坑

- gcc 2.0 的 i386 配置没有 `"b"`（ebx）约束字母，clobber 列表也只认 `bx`、`si` 这样的短名，`ebx`、`esi` 报 `unknown register name`。`sqrt.c` 的 `sqr64` 用 `"b"`、`"c"` 传两个指针，又把 bx、cx 列成 clobber，报 `inconsistent operand constraints in an 'asm'`：改成 `"S"`、`"c"`，clobber 只留 `"ax","dx"`（汇编只读这两个指针）。`seagate.c` 两处 clobber 改成 `"bx", "cx", "di", "si"`。其余源码 gcc 2.0 都能编。
- 不能直接 `make`：默认目标 `all` 先做 `Version`（`makever.sh` 要 `expr`，还要 `date +%D`），0.95 硬盘上没有这两个程序，所以 `build` 只做 `make Image`。仓库里的 `include/linux/config_rel.h` 是旧的 `"0.96b-63"`，所以新内核的 `uname -r` 会显示 `0.96b-63`，`uname -v` 显示 `07/04/92`（和 0.95 一样，不改内核源码）。
- ShoeLace 载入有空洞的内核文件会出错（Linus 1992-08-22 在 comp.os.linux 回 "problem compiling 0.97pl1.5 with gcc2.2.2d"），所以 `image` 用 `cat` 写 `/Image`，不用 `cp`。
- 0.96 起 `mount()` 多了文件系统类型参数，但 0.96c.pl1 的 `sys_mount` 在类型指针为 0 时按 `"minix"` 处理，0.95 root 盘上的 mount 以读写方式挂载时第三个参数正好是 0，所以还能用；只读挂载会出错。
- MCC 的 tar 包里目录权限是 `r-x`（`usr/include/asm`、`linux` 甚至是 `r--`），root 解包不受影响。

---

## English

The target is 0.96c.pl1 (1992-07-11): LILO 4's README says "You have to run the 0.96c-pl1 kernel or any newer release". It is also new enough for the gcc 2.2.2 libc (which needs the new `stat()` of 0.96a.pl4 and later). Steps:

1. On the installed 0.95 hard disk system (see [../0.95](../0.95/)), build the 0.96c.pl1 kernel with gcc 2.0 and boot it with ShoeLace; the 0.95 programs keep working.
2. On 0.96c.pl1, install gcc 2.2.2d from the MCC Interim 0.97 distribution (1992-08), replacing gcc 2.0.
3. Rebuild the kernel with gcc 2.2.2d; later bootstrap gcc-2.2.2 and libc 2.2.2 from source, then boot/root diskettes and LILO.

**Status:** verified on the host with [l01run](../tools/) only: `mkk096c.sh` builds the floppy; on the 0.12 hard disk tree (gcc 2.0) `unpack` and `build` produce an Image (248324 bytes; the final `tools/build` stats a placeholder `/dev/hda2`) and `image` replaces `/Image`; the root diskette's old tar unpacks MCC's archives unchanged; `gcc` only ran as a dry run. Not yet tried in 86Box.

### Files

| File | Purpose |
|---|---|
| `mkk096c.sh` | host: builds `k096c.flp` |
| `kinst.sh.in` | template of the guest script at the start of `k096c.flp` (bash 1.12) |

The host needs bash, git, python3, gzip, tar and `compress` (ncompress package).

### k096c.flp

A raw floppy: the guest script in the first 8 blocks, then two compressed v7 tars:

- `kernel` (about 369 blocks): `0.96c-patch1` from the history repo as `usr/src/linux`, all files dated at the 0.96c.pl1 release, 1992-07-11 20:16:04 (git exports them as 2007, which a 1992 guest clock would see as the future). Changes:
  - `Makefile`: `ROOT_DEV = /dev/hdb1` → `/dev/hda2`; `KEYBOARD` set to `-DKBD_US -DKBDFLAGS=0`; `HOSTCC` without `-static` (the gcc 2.0 built on 0.12 is i386-gas-sysv)
  - `kernel/math/sqrt.c`, `kernel/blk_drv/scsi/seagate.c`: inline asm that gcc 2.0 rejects, see Pitfalls
- `libs` (about 138 blocks): `lib/libc.so.2.2` (from the Minix root fs at block 290 of the MCC boot image) and `lib/libm.so.2.2` (MCC util disk, `tar.Z.files/hard.tar.Z`, the 387 version). MCC's gcc, as, ld and whatever gcc links by default need `/lib/libc.so.2` → `libc.so.2.2`

gcc 2.2.2d itself is not repacked: MCC's `comp-1` and `comp-2` (`distributions/MCC/mcc-0.97-p2-12.full/packages.1440/`) are 1.44M Minix floppies behind a FAT boot sector; put them in drive B and mount them.

```
./mkk096c.sh -s /path/to/history -l /path/to/oldlinux-files -o k096c.flp
```

### On the 0.95 hard disk system

`k096c.flp` in drive B:

```
dd if=/dev/PS1 of=/tmp/k bs=1024 count=8
sh /tmp/k unpack --apply      # into /usr/src/linux (stops if it exists)
sh /tmp/k build --apply       # cd /usr/src/linux; make Image
sh /tmp/k image --apply       # keep /Image as /Image-0.95, then cat the new Image > /Image
```

Each step can be tried with `--dry-run` first. After a reboot ShoeLace loads `/Image` as before; the Image already names `/dev/hda2` (0x0302) as root, so offset 508 needs no patching. Back to 0.95: `cat /Image-0.95 > /Image`.

On 0.96c.pl1, with `k096c.flp` back in drive B:

```
dd if=/dev/PS1 of=/tmp/k bs=1024 count=8
sh /tmp/k gcc --apply
```

It checks that `uname -r` starts with `0.96`; installs the two shared images in `/lib` with `libc.so.2` and `libm.so.2` links; removes gcc 2.0 (gcc and the as, ld etc. links in `/usr/local/bin`, `/usr/local/lib/gcc*`, crt0.o, libc.a) and `/usr/include` (as MCC's `install_comp1` does), keeping `make`; then asks for comp-1 (bison, binut, inc) and comp-2 (lib0, lib1, lhard, extfs) and unpacks them with `compress -d | tar xvf -`; finally it builds and runs a hello test. MCC's own `install_comp*` use `tar xvzfp`; the root diskette's old tar has no `z`, so they are not used.

### Pitfalls

- gcc 2.0's i386 config has no `"b"` (ebx) constraint letter, and a clobber list takes only the short names such as `bx`, `si` (`ebx`, `esi` give `unknown register name`). `sqr64` in `sqrt.c` passes two pointers in `"b"` and `"c"` and also lists bx and cx as clobbered: `inconsistent operand constraints in an 'asm'`. It now uses `"S"` and `"c"` with only `"ax","dx"` clobbered (the asm only reads the two pointers). The two clobber lists in `seagate.c` become `"bx", "cx", "di", "si"`. Everything else compiles with gcc 2.0 as is.
- A plain `make` does not work: the default target `all` runs `Version` first (`makever.sh` needs `expr`, plus `date +%D`), and the 0.95 hard disk has neither, so `build` runs `make Image` only. The repo's `include/linux/config_rel.h` still says `"0.96b-63"`, so the new kernel's `uname -r` prints `0.96b-63` and `uname -v` `07/04/92` (as with 0.95, the kernel source is not changed for this).
- ShoeLace fails on a kernel file with holes (Linus on comp.os.linux, 1992-08-22, "problem compiling 0.97pl1.5 with gcc2.2.2d"), so `image` writes `/Image` with `cat`, not `cp`.
- From 0.96 on `mount()` takes a filesystem type, but 0.96c.pl1's `sys_mount` treats a null type as `"minix"`; the 0.95 root diskette's mount passes 0 as the third argument for a read-write mount, so it keeps working; a read-only mount fails.
- MCC's tars hold directories with mode `r-x` (`usr/include/asm` and `linux` even `r--`); root unpacks them regardless.
