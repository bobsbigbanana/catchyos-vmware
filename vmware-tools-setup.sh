#!/bin/bash
set -e

echo "==> Installing prerequisites..."
sudo pacman -S --needed --noconfirm git base-devel linux-headers

echo "==> Installing VMware Workstation and patched modules..."
yay -S --noconfirm vmware-workstation vmware-host-modules

# -----------------------------
# Smart rebuild script
# -----------------------------
echo "==> Creating smart rebuild script..."
sudo tee /usr/local/bin/vmware-rebuild-smart.sh >/dev/null <<'EOF'
#!/bin/bash
LAST_KERNEL_FILE="/var/lib/vmware/last_rebuilt_kernel"
CURRENT_KERNEL=$(uname -r)
sudo mkdir -p /var/lib/vmware

if [ -f "$LAST_KERNEL_FILE" ] && [ "$(cat $LAST_KERNEL_FILE)" = "$CURRENT_KERNEL" ]; then
    echo "VMware modules already built for kernel $CURRENT_KERNEL"
    exit 0
fi

echo "Building VMware modules for kernel $CURRENT_KERNEL..."
yay -S --noconfirm vmware-host-modules
modprobe -a vmmon vmnet
echo "$CURRENT_KERNEL" | sudo tee "$LAST_KERNEL_FILE"
echo "VMware modules rebuilt and loaded."
EOF
sudo chmod +x /usr/local/bin/vmware-rebuild-smart.sh

# -----------------------------
# Systemd services
# -----------------------------
echo "==> Creating systemd services..."
sudo tee /etc/systemd/system/vmware-modules.service >/dev/null <<'EOF'
[Unit]
Description=Rebuild VMware modules if kernel has changed
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/vmware-rebuild-smart.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

sudo tee /etc/systemd/system/vmware-networks.service >/dev/null <<'EOF'
[Unit]
Description=VMware Networking
After=network.target vmware-modules.service

[Service]
Type=forking
ExecStart=/usr/bin/vmware-networks --start
ExecStop=/usr/bin/vmware-networks --stop
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now vmware-modules.service
sudo systemctl enable --now vmware-networks.service
sudo systemctl enable --now vmware-usbarbitrator.service

# -----------------------------
# Pacman hook for auto-rebuild
# -----------------------------
echo "==> Adding pacman hook for automatic rebuild after kernel updates..."
sudo mkdir -p /etc/pacman.d/hooks
sudo tee /etc/pacman.d/hooks/vmware-rebuild.hook >/dev/null <<'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = linux
Target = linux-lts
Target = linux-zen

[Action]
Description = Rebuild VMware modules after kernel upgrade
When = PostTransaction
Exec = /usr/local/bin/vmware-rebuild-smart.sh
EOF

# -----------------------------
# Helper scripts
# -----------------------------
echo "==> Creating helper scripts..."

# Reset network
sudo tee /usr/local/bin/vmware-reset-network.sh >/dev/null <<'EOF'
#!/bin/bash
echo "Stopping VMware networking..."
sudo systemctl stop vmware-networks.service

echo "Reloading VMware modules..."
sudo modprobe -r vmnet vmmon 2>/dev/null
sudo modprobe -a vmmon vmnet

echo "Starting VMware networking..."
sudo systemctl start vmware-networks.service

echo "VMware networking reset complete."
EOF
sudo chmod +x /usr/local/bin/vmware-reset-network.sh
sudo ln -sf /usr/local/bin/vmware-reset-network.sh /usr/local/bin/vmnet-reset

# Fix everything
sudo tee /usr/local/bin/vmware-fix.sh >/dev/null <<'EOF'
#!/bin/bash
echo "==> Rebuilding VMware modules..."
/usr/local/bin/vmware-rebuild-smart.sh

echo "==> Reloading kernel modules..."
sudo modprobe -r vmnet vmmon 2>/dev/null
sudo modprobe -a vmmon vmnet

echo "==> Resetting VMware networking..."
vmnet-reset

echo "VMware fix complete. Try starting VMware again."
EOF
sudo chmod +x /usr/local/bin/vmware-fix.sh

# Health check
sudo tee /usr/local/bin/vmware-check.sh >/dev/null <<'EOF'
#!/bin/bash
echo "🔍 VMware Health Check"

echo -e "\n==> Kernel version:"
uname -r

echo -e "\n==> Loaded VMware modules:"
lsmod | grep -E "vmmon|vmnet" || echo "No VMware modules loaded."

echo -e "\n==> VMware services:"
systemctl --no-pager --full status vmware-modules.service | grep Active:
systemctl --no-pager --full status vmware-networks.service | grep Active:
systemctl --no-pager --full status vmware-usbarbitrator.service | grep Active:

echo -e "\n==> VMware network interfaces:"
ip addr show | grep vmnet || echo "No vmnet interfaces found."

echo -e "\n==> Last rebuilt kernel version (if tracked):"
if [ -f /var/lib/vmware/last_rebuilt_kernel ]; then
    cat /var/lib/vmware/last_rebuilt_kernel
else
    echo "No record found."
fi
EOF
sudo chmod +x /usr/local/bin/vmware-check.sh

# -----------------------------
# Shell aliases
# -----------------------------
echo "==> Adding shell aliases..."
for shellfile in ~/.bashrc ~/.zshrc; do
    if [ -f "$shellfile" ]; then
        grep -qxF "alias update='yay -Syu --devel --timeupdate'" "$shellfile" || echo "alias update='yay -Syu --devel --timeupdate'" >> "$shellfile"
        grep -qxF "alias vmware-fix='/usr/local/bin/vmware-fix.sh'" "$shellfile" || echo "alias vmware-fix='/usr/local/bin/vmware-fix.sh'" >> "$shellfile"
        grep -qxF "alias vmware-check='/usr/local/bin/vmware-check.sh'" "$shellfile" || echo "alias vmware-check='/usr/local/bin/vmware-check.sh'" >> "$shellfile"
    fi
done

echo "==> Reload your shell (or run 'source ~/.bashrc' or 'source ~/.zshrc') to use aliases."
echo "VMware tools setup complete!"
echo "Available commands: update, vmnet-reset, vmware-fix, vmware-check"
