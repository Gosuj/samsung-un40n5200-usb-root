# NOTICE — provenance and third-party credits

This repository is licensed **AGPL-3.0-only** (`LICENSE`). It is a clean,
source-only adaptation of community research; no Samsung firmware, Samsung
binaries, device certificates, signing keys or TV-specific secrets are included.

## Upstream / related projects

- **`kant-s-usb-root`** (AGPL-3.0-only) — the parent Kant/Kant-S USB root
  research tree from which the exFAT trigger builder (`tools/mk_trigger.py`),
  cave/blob layout, USB image assembler (`tools/build_usb_kant.py`) and proof
  partition builder (`tools/make_proof_volume.py`) originate. The tested target
  constants and the compact UEP-patching boot stage in this repository were
  adapted for `T-KTSNAKUC-1350.7`.
- **`samsung-tv-usb-root`** (AGPL-3.0-only, T-MSMDEUC) and
  **`samsung-tv-usb-root-kant-m2`** — earlier USB-root chains and methodology
  for related Kant kernels. Their gadgets/addresses do not apply to this
  target, but the overall exploit strategy and tooling patterns informed this
  port.
- **`free-samsung-tv`** (MIT for its original code; bundled third-party
  components carry their own licenses) — inspiration for the root-boot hook
  layout, update-proofing and Dropbear SSH integration. No Dropbear binaries
  are bundled here.
- **`samsung-tv-root`** (Unlicense) — archive-launcher root research and
  compatibility notes; not used on this Tizen 4.0 target because SDB root mode
  is blocked there.
- **`tizen6-native-app-uep-research`** (GPL-2.0) — UEP behavior research; no
  code copied into this repository.

If you redistribute this repository or a modified version, comply with
AGPL-3.0-only (provide complete corresponding source and license/notice) and
with the licenses of any additional components you add.

## Blocklist sources

The starter hosts file is a curated subset of public Smart-TV tracking/ads
blocklists:

- FTPrivacy smart-TV blocklist:
  <https://github.com/ftpmorph/ftprivacy/blob/master/blocklists/smart-tv-ads-tracking.txt>
- "Samsung Smart-TV Blocklist Adlist" gist:
  <https://gist.github.com/wassname/b594c63222f9e4c83ea23c818440901b>

Review the entries and the sources' terms before redistributing a large list.

## No warranty / no Samsung affiliation

This project is independent and is not affiliated with, endorsed by, or
supported by Samsung Electronics. It is provided "as is", without warranty of
any kind. Use only on TVs you own and at your own risk.
