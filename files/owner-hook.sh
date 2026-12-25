#!/bin/sh
# Owner-level debloat + auto-launch hook (runs as owner via systemd --user).
# Example for UN40N5200 / T-KTSNAKUC-1350.7. Review before using.
# Reversible: delete ~/.config/systemd/user/owner-hook.service + wants symlinks.
LOG=/home/owner/owner-hook.log
mv -f "$LOG" "$LOG.prev" 2>/dev/null
exec >> "$LOG" 2>&1
echo "=== dsh_hook start $(date) uid=$(id -u) ==="

# Create boot-time kill-switch/cond files immediately (root ELT checks /tmp/eltlaunch.cond).
: > /tmp/eltlaunch.cond 2>/dev/null
rm -f /run/user/5001/.cs_keygrab_launch 2>/dev/null

JSON='{"AppsAdBlankUrl":"https://tvp-ads-log.samsungads.com/aa/event.gif","AppsAdStatus":"off","AppsAdURL":"https://tvx.adgrx.com/impressions/tile","EPGAdBlankUrl":"https://tvp-ads-log.samsungads.com/aa/event.gif","EPGAdStatus":"off","EPGAdURL":"https://tvx.adgrx.com/impressions/tile","EdenAdStatus":"off","LastPowerOnTime":"1797970190","Syncplus":"0","TileAdBlankUrl":"https://tvp-ads-log.samsungads.com/aa/event.gif","TileAdMaxReqCnt":"500","TileAdStatus":"off","TileAdURL":"https://tvx.adgrx.com/impressions/tile","UBAdBlankUrl":"https://tvp-ads-log.samsungads.com/aa/event.gif","UBAdStatus":"off","UBAdURL":"https://tvx.adgrx.com/impressions/tile","count":"1","date":"20240117","realTimeAd":"off","rsp":{"enableAd":"off"}}'

UNITS="acr.service adagentd.service media-analytics-service.service kpi-logging.service logger.service org.tizen.tv.sp-kpi.service org.tizen.pisa-service.service content-grab-service.service org.tizen.acr-service-app.service swu-auto-upgrade.service swu-core-tv.service swu-service.service swu-verifier-tv.service background-update.service background-update-standby.service"
CGROOT=/sys/fs/cgroup/systemd/system.slice

auto_launch_fmtv() {
  # Boot straight into Free My TV once the UI session is ready.
  sleep 22
  n=1
  while [ "$n" -le 24 ]; do
    if /usr/bin/app_launcher -s FreeMyTVio.FreeMyTV >> "$LOG" 2>&1; then
      echo "fmtv launch attempt ok n=$n $(date)" >> "$LOG"
      return 0
    fi
    echo "fmtv launch attempt $n failed $(date)" >> "$LOG"
    n=$((n + 1))
    sleep 4
  done
  echo "fmtv launch gave up $(date)" >> "$LOG"
}

apply_settings() {
  /usr/bin/vconftool set -f -t int db/menu/smart_hub/homedatacontrol/defaultdisclaimeragree 0 >/dev/null 2>&1
  /usr/bin/vconftool set -f -t int db/menu/support/emergencylogtransmitter/tlc/working 0 >/dev/null 2>&1
  /usr/bin/vconftool set -f -t string db/issue_report_agent/send_issue_files '' >/dev/null 2>&1
  /usr/bin/vconftool set -f -t string db/adagent/config_status "$JSON" >/dev/null 2>&1
  /usr/bin/vconftool set -f -t int db/media_analytics/log_on 0 >/dev/null 2>&1
  /usr/bin/vconftool set -f -t int db/factory/send_kpi_log 0 >/dev/null 2>&1
  /usr/bin/vconftool set -f -t int memory/sp_kpi/send_hsm_log 0 >/dev/null 2>&1
  : > /tmp/eltlaunch.cond 2>/dev/null
  rm -f /run/user/5001/.cs_keygrab_launch 2>/dev/null
}

kill_targets() {
  for u in $UNITS; do
    f="$CGROOT/$u/cgroup.procs"
    [ -r "$f" ] || continue
    while read pid rest; do
      [ -n "$pid" ] || continue
      kill -9 "$pid" 2>/dev/null
    done < "$f"
  done
  : > /tmp/eltlaunch.cond 2>/dev/null
  rm -f /run/user/5001/.cs_keygrab_launch 2>/dev/null
}

# Phase 1: rapid kill loop to exhaust systemd start limits for auto-restart units.
n=1
while [ "$n" -le 12 ]; do
  kill_targets
  sleep 1
  n=$((n + 1))
done
apply_settings
echo "phase1 done $(date) pid=$$"

# Launch Free My TV in the background so the kill loop keeps running.
auto_launch_fmtv &

# Phase 2: steady loop.
n=0
while true; do
  kill_targets
  if [ $((n % 15)) -eq 0 ]; then
    apply_settings
  fi
  date > /tmp/dsh_hook_alive 2>/dev/null
  sleep 1
  n=$((n + 1))
done
