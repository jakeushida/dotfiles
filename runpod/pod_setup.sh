#!/usr/bin/env bash
set -euo pipefail

usage() { echo "usage: $0 [-v network-volume-id] <gpu-id> [disk-gb]" >&2; exit 1; }

# -v: attach a network volume at /workspace (runpodctl nv list shows the ids); the pod is
# then created in the volume's data center. -v may come before or after the other arguments.
VOLUME=""
POS=()
while [[ $# -gt 0 ]]; do
  case $1 in
    -v) [[ $# -ge 2 ]] || usage; VOLUME=$2; shift 2 ;;
    -*) usage ;;
    *)  POS+=("$1"); shift ;;
  esac
done

[[ ${#POS[@]} -ge 1 && ${#POS[@]} -le 2 ]] || usage
ID=${POS[0]}
SIZE=${POS[1]:-50}
KEY=~/.ssh/runpod_key

VOLUME_ARGS=()
if [[ -n $VOLUME ]]; then
  DC=$(runpodctl nv get "$VOLUME" | jq -r '.dataCenterId')
  echo "attaching volume $VOLUME, data center $DC"
  VOLUME_ARGS=(--network-volume-id "$VOLUME" --data-center-ids "$DC")
fi

POD_JSON=$(runpodctl pod create \
  --image runpod/pytorch:1.0.3-cu1281-torch291-ubuntu2404 \
  --gpu-id "$ID" --container-disk-in-gb "$SIZE" --ports '22/tcp' \
  ${VOLUME_ARGS[@]+"${VOLUME_ARGS[@]}"} --wait)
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
