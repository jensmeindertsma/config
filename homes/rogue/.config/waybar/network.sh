
#!/usr/bin/env bash

IPV4_TEST="1.1.1.1"
IPV6_TEST="2606:4700:4700::1111"

# If Wi-Fi is blocked by rfkill, report disabled
if rfkill list 2>/dev/null | awk '
    /Wireless LAN/ {wifi=1; next}
    /^[0-9]+:/ {wifi=0}
    wifi && /Soft blocked: yes|Hard blocked: yes/ {blocked=1}
    END {exit !blocked}
'; then
    echo '{"text":"disabled","alt":"disabled"}'
    exit 0
fi

# Test IPv4 and IPv6 connectivity
ping -4 -c 1 -W 2 "$IPV4_TEST" >/dev/null 2>&1
CONNECTIVITY_IPV4=$?

ping -6 -c 1 -W 2 "$IPV6_TEST" >/dev/null 2>&1
CONNECTIVITY_IPV6=$?

# Get the actual interfaces used by each route
ROUTE_IPV4=$(ip -4 route get "$IPV4_TEST" 2>/dev/null |
    awk '{for (i=1; i<=NF; i++) if ($i=="dev") {print $(i+1); exit}}')

ROUTE_IPV6=$(ip -6 route get "$IPV6_TEST" 2>/dev/null |
    awk '{for (i=1; i<=NF; i++) if ($i=="dev") {print $(i+1); exit}}')

# Both fail: disconnected
if (( CONNECTIVITY_IPV4 != 0 && CONNECTIVITY_IPV6 != 0 )); then
    echo '{"text":"disconnected","alt":"down"}'
    exit 0
fi

# Check every existing Proton interface
for IFACE_PATH in /sys/class/net/proton-*; do
    [[ -e "$IFACE_PATH" ]] || continue

    IFACE=${IFACE_PATH##*/}

    # Check that the interface is administratively UP
    if ! ip link show dev "$IFACE" 2>/dev/null | grep -q '<[^>]*UP'; then
        continue
    fi

    # Both routes must use this same Proton interface
    if [[ "$ROUTE_IPV4" == "$IFACE" && "$ROUTE_IPV6" == "$IFACE" ]]; then
        echo "{\"text\":\"$IFACE\",\"alt\":\"safe\"}"
        exit 0
    fi
done

# No Proton interface passed: report the actual interface being used
if [[ "$ROUTE_IPV4" != proton-* && -n "$ROUTE_IPV4" ]]; then
    ACTUAL_IFACE="$ROUTE_IPV4"
else
    ACTUAL_IFACE="$ROUTE_IPV6"
fi

# Preserve original fallback behaviour
if [[ -z "$ACTUAL_IFACE" ]]; then
    ACTUAL_IFACE="unknown"
fi

echo "{\"text\":\"$ACTUAL_IFACE\",\"alt\":\"danger\"}"

