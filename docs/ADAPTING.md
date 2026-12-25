# Adapting the exploit to another TV / firmware

This is a porting guide, not a generic root. The chain depends on the exact
kernel binary, its exported symbols/gadgets, the exFAT module's stack frame,
the `PreInit.ko` module layout and the UEP status variable. Expect roughly 1–2 days of
focused static/dynamic work for a closely related Kant-S firmware, more for a
different SoC/model.

Work on a TV you own, keep a known-good USB image, and keep the stock firmware
image/recovery path available.

## 0. Check whether you already match

From the TV (root shell if you have one, or a LAN info request
`http://<TV-IP>:8001/api/v2/` + boot logs/firmware dump):

```sh
cat /proc/version
cat /proc/cmdline
cat /etc/tizen-release 2>/dev/null
uname -a
cat /proc/modules | head -20
```

You can use this repo's constants unchanged only if **all** of these match the
tested target:

- platform/model family `18_KANTS_FHD` / UN40N5200 (or a model that genuinely
  ships the identical kernel build)
- kernel build line `#1 SMP PREEMPT Tue Jun 18 20:41:02 UTC 2024`
- firmware `T-KTSNAKUC-1350.7` / `T-KTSNAKUC-REL-202408012318`

If the kernel build string differs, continue below.

## 1. Extract the target binaries

You need (for your own local analysis only — do not redistribute Samsung
binaries):

- `kernel.bin` / `uImage` from the matching firmware package (unpacked with
  your own VDFS/extraction tools; base address on ARM is normally
  `0xc0008000`, verify from the boot log `Virtual kernel memory layout`)
- `usr/lib/modules/4.1.10/kernel/exfat_core.ko`
- `usr/lib/modules/4.1.10/kernel/exfat_fs.ko`
- `usr/lib/modules/4.1.10/kernel/soc/PreInit.ko` (for module-size/layout
  context)
- `lib/libkUEPUser.so` (for the user-space UEP lib patch)

Useful tools: `objdump`/`readelf` for ARM (`arm-none-linux-gnueabihf-*`),
`capstone`, Python. Boot logs help map module load addresses and MAU/RO text
regions.

## 2. Port the exFAT trigger

Disassemble `ffsReadDir` in your `exfat_core.ko` (search for the function
called by `FsReadDir`/exfat iterate path; on the tested target offset `0x258c`).
Derive:

1. The stack frame size and saved register block (`r4..r9, sl, fp, sp, pc`)
   relative to the `uniname` buffer. Tested layout: `uniname` saved slots at
   `+520..+556`.
2. The value of `ip` on the happy path; it becomes the source of the copied
   blob. Tested target: `ip = r9 + 0x310 = uniname + 1428`, so injection offset
   is `1428`.
3. The STREAM `name_len`/hash requirements for your code page/upcase tables.
   The ASCII pattern in `mk_trigger.py --pattern ascii` works on the tested
   target; confirm the hash match in disassembly or by a test boot.
4. The frag count math: `num_ext = ceil((inject_off + blob_len)/30) + 1`,
   `entries = num_ext - 1`. Check the “every 16-bit halfword non-zero” rule
   in the name-copy loop; adjust the blob if you hit a zero halfword.

Update any target-specific constants in `tools/mk_trigger.py` / the build
scripts only if the on-disk exFAT layout expectations differ; normally only
`INJECT_OFF`, `num_ext`, and the saved-register `--put` offsets in
`tools/make_boot_img.py` change.

## 3. Find gadgets and exported symbols in the kernel

If you have a symbol map/vmlinux, use `nm`/`objdump`; for a stripped raw
`kernel.bin`:

- Exported symbols can be recovered from the kernel's `__ksymtab` table:
  each entry pairs a value pointer/relative offset with a pointer to its name
  string. Find the ASCII symbol name in the image, search for a little-endian
  pointer to it; the adjacent word is the function address (on this ARMv7
  kernel). Example used here: `SfdUepVerifyFileSignature` string at
  `0xc055a790`, pointer at `0xc05456c4`, function at **`0xc01c1514`**.
- Or parse compressed kallsyms from the kernel if present.

Symbols needed (tested addresses in `tools/build_stage_boot.py` defaults):

| Role | Tested address | How to find |
|---|---|---|
| `call_usermodehelper` | `0xc0035b34` | exported symbol |
| `schedule_timeout_uninterruptible` | `0xc048c350` | exported symbol |
| `v7_coherent_kern_range` | `0xc001c368` | exported symbol |
| `SfdUepVerifyFileSignature` | `0xc01c1514` | ksymtab string → pointer; verify prologue and two exec wrapper callers |
| `ldm ip` pivot | `0xc049e2bc` | `ldm ip,{r2,r3,r4,r7,r8,r9,sl,sp,lr,pc}` gadget in code/literal pool |
| `copy_window` | `0xc00fbc9c` | `mov r2,r4; mov r1,ip; mov r0,r6; blx r3` near copy helpers |
| `memcpy` | `0xc01eb8e0` | exported symbol; must preserve fp and advance r1 |
| `save_r1` gadget | `0xc015654c` | `str r1,[r6]; sub sp,fp,#0x1c; ldm ...` epilogue |
| small flush gadget | `0xc0012690` | `add r1,r4,#28; mov r0,r4; bl coherent; ...` |
| `printk` (optional) | `0xc048755c` | exported symbol |

If the kernel has `CONFIG_STRICT_KERNEL_RWX`/MAU read-only text, do as this
port does: use writable+executable slack at the end of a deterministic
module mapping. Otherwise update `tools/build_cave_blob_mod.py` and
`tools/build_stage_boot.py` only if you need a different cave; the blob format
is otherwise reusable. Verify module load determinism across at least two
boots (boot logs).

Test the stage in stages:

1. Minimal stage with `printk` markers only (`KANT-STAGE-ENTER`, return codes)
   to prove you reach the cave without faults.
2. Add a `call_usermodehelper("/bin/bash", "-c", "echo ... > /tmp/...")` with
   a signed `/bin/bash` to prove the UMH call/args work.
3. Add the UEP patch; verify `v7_coherent_kern_range` is called on the patched
   range.
4. Add the reverse shell via `/dev/tcp/<PC>/<port>`.

If the TV reboots/freezes with no output, double-check: gadget addresses, the
`r1` save/stack setup, stage size vs `SAVE_IP`, zero halfwords, and whether
kernel text/module memory is actually writable/executable. Keep the stick
removed or a known-good image available to recover.

## 4. Find and disable UEP

On the tested target, the verifier `SfdUepVerifyFileSignature` (exported
function at `0xc01c1514`) reads a writable global flag in kernel `.data`:
`s_uepStatus` at `0xc05c5cdc` (initial value `1`). Writing `0` to that flag
from the stage disables kernel exec/mmap UEP checks. In testing, patching the
function's first bytes in kernel `.text` was **silently ineffective** on this
read-only-text (MAU/ntkMP) kernel, while writing the `.data` flag worked.

To locate the flag on your kernel: find the exported verifier via `__ksymtab`
or kallsyms, disassemble it, and look for the load of a global `int` that
gates the verification path (in this binary it is referenced as a literal
`0xc05c5cdc`, then `ldr; cmp #0; bne` to the full signature path). Verify the
address lies in writable `.data`, not `.text`/`.rodata`. Use
`--uep-status` in `build_stage_boot.py` (and verify the bytes assembled into
`stage.bin` with the provided disassembly).

For the user-space script check, copy `/lib/libkUEPUser.so` from your TV and
inspect it with `nm -D`:

```sh
arm-none-linux-gnueabihf-nm -D libkUEPUser.so | grep -E 'verifyFile'
```

The tested library exports `verifyFile` (`0x45f0`) and
`verifyFileWihtoutKey` (`0x4220`); bash's `uep_verify()` treats a **nonzero**
return as allowed. **This library is Thumb-2 code** even though a default
ARM disassembly may look wrong; patch both entry points to
`movs r0,#1; bx lr` (Thumb bytes `01 20 70 47`) using a 4-byte overwrite, not
an 8-byte ARM patch (an ARM patch causes SIGILL in processes that load the
library). Update the offsets/expected original bytes in
`tools/patch_uep_lib.py` for your library. Test on the TV by bind-mounting the
patched library over `/lib/libkUEPUser.so` and `/usr/lib/libkUEPUser.so`, then
only once UEP is known-good try `/bin/bash /opt/dsh/test.sh`. If the kernel
UEP patch is not active, an unsigned script in a deadlocked-/opt/media boot can
hang the shell in D-state (the UEP verifier walks USB media for
`VDUEPOFF.cer`).

## 5. Overlays, updates, and owner hook

- Rootfs `/` is read-only VDFS on this target; `mount --bind` works for files
  such as `/etc/hosts` and `/lib/libkUEPUser.so`. Put overlay files under
  `/opt/dsh/overlay/`, apply them in `/opt/dsh/root_boot.sh`, and remember
  they are RAM-only.
- Firmware-update proofing used here: create `/opt/backup/OS_UPGRADE_FLAG` and
  `/mnt/backup/OS_UPGRADE_FLAG` (where writable), kill and stop/runtime-mask
  `swu-auto-upgrade*`, `swu-core-tv`, `swu-service`, `swu-verifier-tv*`, and
  `background-update*` units, and sinkhole Samsung ad/telemetry/OTA hostnames
  in `/etc/hosts`. Check your model's unit names and condition paths first.
- The owner hook (`files/owner-hook.sh`) is an example for this exact model;
  unit names, vconf keys and the Free My TV app id (`FreeMyTVio.FreeMyTV`) differ on
  other firmware. Do not blindly copy kill lists to another model.
- The exFAT mutex held by the parked worker makes `/opt/media/USBDriveA1`
  permanently blocking; avoid `df` with no args, recursive `/opt` scans, and
  anything touching that mount in your root hooks.

## 6. What “same firmware” means for compatibility

All constants are properties of the kernel binary/modules. If another TV
reports the exact same `T-KTSNAKUC-1350.7` kernel build and platform
`18_KANTS_FHD`, the same addresses/offsets should apply. Any different build
string should be treated as a new port. Do not cross-flash firmware from
another region/model.
