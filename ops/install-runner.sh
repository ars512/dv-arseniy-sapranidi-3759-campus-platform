#!/usr/bin/env bash
# Install the GitHub Actions self-hosted runner on the k3s server VM (run it ON the server).
# The runner builds and pushes images and deploys with the VM's instance role, so GitHub
# holds no cloud keys. Because the repository is public, CD workflows never run on
# pull_request events (see .github/workflows/cd.yml).
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: RUNNER_TOKEN=<registration token> REPO_URL=https://github.com/<owner>/<repo> $0
  Token: gh api -X POST repos/<owner>/<repo>/actions/runners/registration-token --jq .token
EOF
  exit 2
}

[ $# -eq 0 ] || usage
: "${RUNNER_TOKEN:?RUNNER_TOKEN is required}"
: "${REPO_URL:?REPO_URL is required}"

sudo apt-get install -y docker.io jq
sudo usermod -aG docker "$USER"

mkdir -p "$HOME/actions-runner"
cd "$HOME/actions-runner"
version="$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | jq -r .tag_name | sed 's/^v//')"
curl -fsSL -o runner.tgz "https://github.com/actions/runner/releases/download/v${version}/actions-runner-linux-x64-${version}.tar.gz"
tar xzf runner.tgz
rm -f runner.tgz

./config.sh --unattended --replace --url "$REPO_URL" --token "$RUNNER_TOKEN" \
  --name dv-arseniy-sapranidi-3759-runner --labels k8s --work _work

# Environment of every job: cluster access and the AWS CLI (snap) with the instance role.
cat >.env <<EOF
KUBECONFIG=/etc/rancher/k3s/k3s.yaml
AWS_DEFAULT_REGION=us-east-1
PATH=/usr/local/bin:/usr/bin:/bin:/snap/bin
EOF

sudo ./svc.sh install "$USER"
sudo ./svc.sh start
echo "runner installed and started"
