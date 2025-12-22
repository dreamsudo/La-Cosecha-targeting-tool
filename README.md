# laCosecha.sh

Local Linux data harvester that collects system, user, network, process, and file-system findings from the current host. Produces both TXT and JSON reports and is designed to keep running even when commands fail or return "Permission Denied".

## What it collects

- System context: user/id/hostname/uptime/kernel, OS release, container hints
- Environment: env vars, writable PATH directories
- Users and persistence: sudo -l (non-interactive), passwd users with shells, cron info
- Network: listening ports, interfaces, ARP, DNS/hosts
- Processes: process list (tree if available)
- File system: SUID/SGID binaries, world-writable dirs, SSH key/config locations, web-related configs (limited to first 50 paths)

## Output

Creates a folder named:
- CosechaBox/

Writes two timestamped files:
- laCosecha_YYYYMMDD_HHMMSS.txt
- laCosecha_YYYYMMDD_HHMMSS.json

## Requirements

- bash
- Common utilities if available: find, ps, sed, grep
- Optional (script will fall back when possible): python3, ss/netstat, ip/ifconfig, arp

## Usage

Make executable:
chmod +x laCosecha.sh

Run:
./laCosecha.sh

Optional (recommended for deeper results):
sudo ./laCosecha.sh

## Notes

- Some sections may be empty on hardened systems or without elevated privileges.
- The file-system searches can take time on large disks; the script excludes /proc, /sys, /run, /dev, and /snap to reduce noise.
- Reports may contain sensitive data (user info, paths, configs). Handle output carefully.
