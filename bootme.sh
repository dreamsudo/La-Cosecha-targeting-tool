#!/bin/bash
###############################################################################
# laCosecha.sh - Local Linux Data Harvester (Enhanced)
# Author: PsypherLabs
# Description:
#   - Gathers system and user-level data from the local host
#   - Robust error handling (won't crash on Permission Denied)
#   - JSON & TXT output
#   - Dependency fallbacks (works on minimal systems)
###############################################################################

# Only exit on unset variables, NOT on command errors (recon commands often fail)
set -u

# --- Configuration ---
BASE_DIR="CosechaBox"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
OUT_TXT="${BASE_DIR}/laCosecha_${TIMESTAMP}.txt"
OUT_JSON="${BASE_DIR}/laCosecha_${TIMESTAMP}.json"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

mkdir -p "$BASE_DIR"
> "$OUT_TXT"
> "$OUT_JSON"

# --- Banner ---
show_banner() {
cat << "EOF"

               *               
              ***              
             *****             
            *******            
           *********           
          ***********          
         *****Psypher*****     
          *****Labs *****      
           ***********         
            *******            
             *****             
              ***              
               *               

      laCosecha by PsypherLabs
  Recon Tool for Red & Blue Team Research
EOF
}

log() { echo -e "${GREEN}[*] $1${NC}"; }
warn() { echo -e "${YELLOW}[!] $1${NC}"; }
error() { echo -e "${RED}[-] $1${NC}"; }

# --- JSON Helper ---
# Tries Python for robust escaping, falls back to sed for minimal systems
escape_json() {
    local input="$1"
    if command -v python3 &>/dev/null; then
        echo "$input" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'
    else
        # Fallback: Basic escaping for quotes and backslashes, wrap in quotes
        local escaped
        escaped=$(echo "$input" | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/\\t/g')
        # Replace newlines with \n literal
        escaped=${escaped//$'\n'/\\n}
        echo "\"$escaped\""
    fi
}

# --- Main Writer Function ---
write_section() {
    local title="$1"
    local cmd="$2"
    local fallback="$3"

    echo -e "\n====================[ ${title} ]====================" >> "$OUT_TXT"
    log "Collecting: ${title}..."

    local content=""
    
    # Run command, capture stdout, silence stderr (mostly permission denied)
    if ! content=$(eval "$cmd" 2>/dev/null); then
        content="$fallback"
    fi

    # If command succeeded but returned empty
    if [[ -z "$content" ]]; then
        content="[No output or empty result]"
    fi

    echo "$content" >> "$OUT_TXT"

    # JSON Append
    local json_val
    json_val=$(escape_json "$content")
    echo "\"${title// /_}\": $json_val," >> "$OUT_JSON.tmp"
}

# --- Start ---
clear
show_banner
log "Output Directory: $BASE_DIR"
log "Reports: $OUT_TXT & $OUT_JSON"

# Initialize JSON
echo "{" > "$OUT_JSON.tmp"

###############################################################################
# 1. System Context & Container Check
###############################################################################
write_section "SYSTEM_CONTEXT" \
'echo "User: $(whoami)"; echo "ID: $(id)"; echo "Hostname: $(hostname)"; echo "Uptime: $(uptime -p)"; echo "Kernel: $(uname -a)";' \
"Error collecting context."

write_section "OS_RELEASE" \
'cat /etc/*release' \
"Could not read release info."

write_section "CONTAINER_CHECK" \
'grep -E "docker|lxc|kubepods" /proc/1/cgroup /proc/self/cgroup 2>/dev/null && echo "Inside Container" || echo "Likely Bare Metal/VM"' \
"Check failed."

###############################################################################
# 2. Environment & Path
###############################################################################
write_section "ENV_VARIABLES" \
'env' \
"No env vars."

write_section "PATH_WRITABLE_CHECK" \
'for d in $(echo $PATH | tr ":" " "); do [ -w "$d" ] && echo "WRITABLE: $d"; done' \
"No writable PATH directories found."

###############################################################################
# 3. Users & Persistence
###############################################################################
write_section "CURRENT_USER_SUDO" \
'sudo -n -l 2>&1' \
"Could not check sudo (password required or not allowed)."

write_section "PASSWD_USERS" \
'grep -E "sh$" /etc/passwd | cut -d: -f1,3,4,6,7' \
"Could not read /etc/passwd."

write_section "CRON_JOBS" \
'ls -la /etc/cron* 2>/dev/null; cat /etc/crontab 2>/dev/null' \
"No system cron files readable."

write_section "USER_CRONTABS" \
'ls -la /var/spool/cron/crontabs 2>/dev/null || ls -la /var/spool/cron 2>/dev/null' \
"Cannot list user crontabs (Permission Denied)."

###############################################################################
# 4. Network & Services (With Fallbacks)
###############################################################################
# Try ss, fallback to netstat
NET_CMD="ss -tulnp"
if ! command -v ss &>/dev/null; then NET_CMD="netstat -antup"; fi
write_section "LISTENING_PORTS" "$NET_CMD" "No network tools available."

# Try ip, fallback to ifconfig
IP_CMD="ip a"
if ! command -v ip &>/dev/null; then IP_CMD="ifconfig"; fi
write_section "NETWORK_INTERFACES" "$IP_CMD" "No interface tools available."

write_section "ARP_CACHE" \
'ip n || arp -a' \
"No ARP data."

write_section "DNS_HOSTS" \
'cat /etc/hosts /etc/resolv.conf' \
"Files unreadable."

###############################################################################
# 5. Processes
###############################################################################
write_section "PROCESS_LIST" \
'ps -ef --forest || ps aux' \
"Could not list processes."

###############################################################################
# 6. File System & Secrets (Optimized)
###############################################################################
# Exclude /proc, /sys, /run, /dev, /snap to make find faster and quieter
EXCLUDES="-path /proc -prune -o -path /sys -prune -o -path /run -prune -o -path /dev -prune -o -path /snap -prune -o"

write_section "SUID_SGID_BINARIES" \
"find / $EXCLUDES -type f \( -perm -4000 -o -perm -2000 \) -exec ls -ld {} \; 2>/dev/null" \
"Search failed."

write_section "WORLD_WRITABLE_DIRS" \
"find / $EXCLUDES -type d -perm -0002 -exec ls -ld {} \; 2>/dev/null | grep -v /tmp | grep -v /var/tmp" \
"Search failed."

write_section "SSH_KEYS_AND_CONFIGS" \
"find /home /root /etc/ssh $EXCLUDES -type f \( -name 'id_rsa*' -o -name 'authorized_keys' -o -name 'sshd_config' \) -exec ls -la {} \; 2>/dev/null" \
"No SSH keys found."

write_section "WEB_CONFIGS" \
"find /var/www /etc/nginx /etc/apache2 /opt $EXCLUDES -type f \( -name '*.php' -o -name '*.conf' -o -name 'wp-config.php' -o -name '.env' \) -print 2>/dev/null | head -n 50" \
"No web configs found."

###############################################################################
# Finish JSON
###############################################################################
# Remove trailing comma and close JSON
sed '$ s/,$//' "$OUT_JSON.tmp" > "$OUT_JSON.tmp2"
echo "}" >> "$OUT_JSON.tmp2"
mv "$OUT_JSON.tmp2" "$OUT_JSON"
rm -f "$OUT_JSON.tmp"

###############################################################################
# End
###############################################################################
echo ""
log "Harvest Complete."
echo -e "TXT Report:  ${YELLOW}${OUT_TXT}${NC}"
echo -e "JSON Report: ${YELLOW}${OUT_JSON}${NC}"
echo ""
