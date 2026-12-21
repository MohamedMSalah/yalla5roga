#!/bin/sh
# Sample inside a cgroup-v2 container. One long-lived sampler avoids exec per tick.
set -eu
i=0
while [ "$i" -lt "${1:-60}" ]; do
  rss=0
  rssFile=0
  for status in /proc/[0-9]*/status; do
    [ -r "$status" ] || continue
    case "$status" in /proc/$$/status) continue;; esac
    while read -r key value rest; do
      case "$key" in
        VmRSS:) rss=$((rss+value));;
        RssFile:) rssFile=$((rssFile+value));;
      esac
    done < "$status" || :
  done
  cd /sys/fs/cgroup
  read -r usage < memory.current
  while read -r key value; do
    case "$key" in
      inactive_file) idle=$value;;
      file) file=$value;;
      anon) anon=$value;;
    esac
  done < memory.stat
  while read -r key value; do
    case "$key" in usage_usec) cpu=$value;; throttled_usec) throttled=$value;; esac
  done < cpu.stat
  read -r uptime rest < /proc/uptime
  echo "$uptime $cpu $throttled $((rss*1024)) $((rssFile*1024)) $usage $((usage-idle)) $file $anon"
  i=$((i+1))
  sleep 2
done
