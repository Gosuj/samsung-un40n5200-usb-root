#!/bin/sh
# DSH root boot hook. Sourced via: bash -c '. /opt/dsh/root_boot.sh'
# Runs as root from the USB exploit UMH at every cold boot, after the kernel
# UEP gate has been patched by the stage.
LOG=/opt/dsh/root_boot.log
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG" 2>/dev/null; }
log "root_boot start uid=$(id -u) pid=$$"

# ---- 1. Bind-mount rootfs overlays (rootfs is read-only) ----
mkdir -p /opt/dsh/overlay 2>/dev/null
if [ -f /opt/dsh/overlay/hosts ]; then
  if mount --bind /opt/dsh/overlay/hosts /etc/hosts 2>>"$LOG"; then
    log "mounted /etc/hosts overlay"
  else
    log "WARN hosts overlay mount failed"
  fi
fi
if [ -f /opt/dsh/overlay/libkUEPUser_patch.so ]; then
  for t in /lib/libkUEPUser.so /usr/lib/libkUEPUser.so; do
    [ -e "$t" ] || continue
    if mount --bind /opt/dsh/overlay/libkUEPUser_patch.so "$t" 2>>"$LOG"; then
      log "mounted UEP lib overlay $t"
    else
      log "WARN UEP lib overlay mount failed $t"
    fi
  done
fi
# Additional overlay files: /opt/dsh/overlay/targets maps src -> dst, e.g. "resolv.conf /etc/resolv.conf"
if [ -f /opt/dsh/overlay/targets ]; then
  while read -r src dst; do
    [ -n "$src" ] || continue
    case "$src" in \#*) continue;; esac
    [ -f "/opt/dsh/overlay/$src" ] || continue
    mount --bind "/opt/dsh/overlay/$src" "$dst" 2>>"$LOG" && log "mounted overlay $src -> $dst" || log "WARN overlay $src -> $dst failed"
  done < /opt/dsh/overlay/targets
fi

# ---- 2. Firmware-update proofing ----
mkdir -p /opt/backup 2>/dev/null
: > /opt/backup/OS_UPGRADE_FLAG 2>/dev/null
if [ -d /mnt/backup ]; then : > /mnt/backup/OS_UPGRADE_FLAG 2>/dev/null; fi
UPDATE_UNITS="swu-auto-upgrade.timer swu-auto-upgrade.service swu-core-tv.service swu-service.service swu-verifier-tv.timer swu-verifier-tv.service background-update.service background-update.path background-update-standby.service background-update-standby.path"
for u in $UPDATE_UNITS; do
  f="/sys/fs/cgroup/systemd/system.slice/$u/cgroup.procs"
  if [ -r "$f" ]; then
    while read -r pid rest; do [ -n "$pid" ] && kill -9 "$pid" 2>/dev/null; done < "$f"
  fi
done
if [ -x /usr/bin/systemctl ]; then
  /usr/bin/systemctl stop $UPDATE_UNITS >>"$LOG" 2>&1 &
  /usr/bin/systemctl --runtime mask $UPDATE_UNITS >>"$LOG" 2>&1 &
fi
log "update proofing applied"

# ---- 3. Optional SSH server (dropbear) ----
if [ -x /opt/dsh/bin/dropbear ]; then
  mkdir -p /opt/dsh/dropbear/home/.ssh 2>/dev/null
  chmod 700 /opt/dsh/dropbear/home /opt/dsh/dropbear/home/.ssh 2>/dev/null
  if [ -f /opt/dsh/overlay/authorized_keys ]; then
    cp /opt/dsh/overlay/authorized_keys /opt/dsh/dropbear/home/.ssh/authorized_keys 2>/dev/null
    chmod 600 /opt/dsh/dropbear/home/.ssh/authorized_keys 2>/dev/null
  fi
  if [ ! -f /opt/dsh/dropbear/dropbear_ed25519_host_key ] && [ -x /opt/dsh/bin/dropbearkey ]; then
    /opt/dsh/bin/dropbearkey -t ed25519 -f /opt/dsh/dropbear/dropbear_ed25519_host_key >>"$LOG" 2>&1
  fi
  if [ -f /opt/dsh/dropbear/dropbear_ed25519_host_key ]; then
    # Dropbear reads ~/.ssh/authorized_keys from root's passwd home (/root).
    if [ -d /root ]; then
      mount --bind /opt/dsh/dropbear/home /root >>"$LOG" 2>&1
    fi
    if ! kill -0 "$(cat /tmp/dropbear-root.pid 2>/dev/null)" 2>/dev/null; then
      HOME=/opt/dsh/dropbear/home /opt/dsh/bin/dropbear -p 2222 \
        -r /opt/dsh/dropbear/dropbear_ed25519_host_key \
        -P /tmp/dropbear-root.pid >>"$LOG" 2>&1 &
      sleep 1
      if kill -0 "$(cat /tmp/dropbear-root.pid 2>/dev/null)" 2>/dev/null; then
        log "started dropbear on 2222"
      else
        log "WARN dropbear failed to start"
      fi
    fi
  fi
fi

# ---- 4. Optional helper daemon / HTTP server ----
if [ -x /opt/dsh/bin/dsh-httpd ]; then
  if ! kill -0 "$(cat /tmp/dsh-httpd.pid 2>/dev/null)" 2>/dev/null; then
    /opt/dsh/bin/dsh-httpd >>"$LOG" 2>&1 &
    echo $! > /tmp/dsh-httpd.pid
    log "started dsh-httpd"
  fi
fi

log "root_boot done"
