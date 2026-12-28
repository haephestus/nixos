#!/bin/sh
# One-shot system stats snapshot for the Quickshell bar.
# Output: newline-delimited key/value records parsed by Bar.qml.

read -r _label user nice system idle iowait irq softirq steal _rest < /proc/stat
printf 'cpu %s %s %s %s %s %s %s %s\n' \
  "$user" "$nice" "$system" "$idle" "$iowait" "$irq" "$softirq" "$steal"

awk '
  /^MemTotal:/     { total = $2 }
  /^MemAvailable:/ { avail = $2 }
  END {
    if (total > 0)
      printf "mem %d %d\n", total, avail
  }
' /proc/meminfo

dev=$(ip -4 route show default 2>/dev/null \
  | sed -n 's/.*[[:space:]]dev[[:space:]]\([^[:space:]]*\).*/\1/p' \
  | head -n 1)

if [ -z "$dev" ] || [ ! -d "/sys/class/net/$dev" ]; then
  printf 'net offline\n'
elif [ -d "/sys/class/net/$dev/wireless" ]; then
  printf 'net wifi\n'
else
  printf 'net eth\n'
fi
