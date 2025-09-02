# CatchyOS VMware Setup

This repository contains a fully automated setup script for **VMware Workstation** on **CatchyOS / Arch-based systems**. It handles:

- Installing VMware Workstation and patched host modules
- Automatic module rebuild on kernel updates
- Networking setup (NAT / host-only)
- USB arbitrator service
- Helper scripts and aliases for easy maintenance

---

## Installation

Run the one-liner to install everything:

```bash
curl -fsSL https://raw.githubusercontent.com/<your-username>/catchyos-vmware/main/vmware-tools-setup.sh | bash
