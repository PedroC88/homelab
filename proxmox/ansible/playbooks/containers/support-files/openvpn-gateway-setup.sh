#!/bin/bash

# Enable IP forwarding
sysctl net.ipv4.ip_forward=1

# Wait for tun0 interface
timeout=30
while [ $timeout -gt 0 ] && ! ip addr show tun0 >/dev/null 2>&1; do
    echo "Waiting for tun0 interface... ($timeout seconds remaining)"
    sleep 1
    ((timeout--))
done

if ! ip addr show tun0 >/dev/null 2>&1; then
    echo "Error: tun0 interface not available"
    exit 1
fi

# Get tun0 IP
tunSnet=$(ip addr | grep -oP "inet \K[0-9\.]*.*tun\d" | grep -oP "^\K[^ ]*")
tunIP=$(echo $tunSnet | grep -oP "^\K[^ /]*")

if [[ -z $tunIP ]]; then
    echo "Error: Could not determine tun0 IP address."
    exit 1
fi

echo "Setting up VPN gateway with tun0 IP: $tunIP"

# Apply your iptables rules
iptables -F
iptables -t nat -F
iptables -A INPUT -i tun0 -j ACCEPT
iptables -A OUTPUT -o tun0 -j ACCEPT
iptables -A INPUT -i eth0 -j ACCEPT
iptables -A OUTPUT -o eth0 -j ACCEPT
iptables -A FORWARD -i eth0 -o tun0 -j ACCEPT
iptables -A FORWARD -i tun0 -o eth0 -m state --state RELATED,ESTABLISHED -j ACCEPT
iptables -t nat -A POSTROUTING -s 192.168.4.0/24 ! -d 192.168.4.0/24 -o tun0 -j SNAT --to-source $tunIP

# Apply routing rules
ip route del default 2>/dev/null || true
ip route del 192.168.4.0/24 2>/dev/null || true
ip route add default via 10.98.0.1 dev tun0
ip route add 192.168.4.0/24 dev eth0 scope link

echo "VPN gateway configuration applied successfully"