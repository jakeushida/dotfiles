#!/usr/bin/env bash
set -euo pipefail

usage() { echo "usage: $0 <gpu-id> [disk-gb]" >&2; exit 1; }

[[ $# -ge 1 ]] || usage
ID=$1
SIZE=${2:-50}
KEY=~/.ssh/runpod_key

POD_JSON=$(runpodctl pod create \
  --image runpod/pytorch:1.0.3-cu1281-torch291-ubuntu2404 \
  --gpu-id "$ID" --container-disk-in-gb "$SIZE" --ports '22/tcp' --wait)
POD_ID=$(jq -r '.id' <<< "$POD_JSON")
IP=$(jq -r '.ssh.ip' <<< "$POD_JSON")
PORT=$(jq -r '.ssh.port' <<< "$POD_JSON")
echo "created pod $POD_ID at $IP:$PORT"

# overwrites the whole ssh config: only the runpod host lives there for now
cat > ~/.ssh/config <<EOF
# Read more about SSH config files: https://linux.die.net/man/5/ssh_config
Host runpod
    HostName $IP
    User root
    IdentityFile $KEY
    Port $PORT
    StrictHostKeyChecking accept-new
    UserKnownHostsFile /dev/null
EOF

ssh runpod 'bash -s' <<'EOF'
set -e
cd /root
git clone https://github.com/jakeushida/dotfiles
bash dotfiles/install.sh --zsh
bash dotfiles/deploy.sh
EOF

exec ssh runpod
