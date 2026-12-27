#!/bin/sh
# Installs cowl's agent on this machine and connects it to a cowl. Without a
# token, on a machine that has already joined, it updates the agent to the
# version of its cowl.
#
#   curl -fsSL https://cowl.sh/agent.sh | sudo sh -s -- --server <cowl> --token <join token> [--name <name>] [--read-only]
#   curl -fsSL https://cowl.sh/agent.sh | sudo sh
#
# --read-only lets cowl only look at the machine: no actions, terminals or
# writes, and no updates of the agent from the server; run this script
# again to update it. `cowl agent read-only off` lifts it.
#
# Without Docker, it offers to install it first, with Docker's own script.
# The agent itself comes from the cowl it connects to, so the two fit.
set -eu

server=""
token=""
name=""
read_only=""

while [ $# -gt 0 ]; do
	case "$1" in
	--token) token="$2"; shift 2 ;;
	--name) name="$2"; shift 2 ;;
	--server) server="$2"; shift 2 ;;
	--read-only) read_only="--read-only"; shift ;;
	*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
done

fail() { echo "cowl: $*" >&2; exit 1; }

identity=/etc/cowl/agent.json
[ "$(id -u)" -eq 0 ] || fail "run as root, e.g. with: | sudo sh -s -- --server ... --token ..."
[ -n "$token" ] || [ -f "$identity" ] || fail "--server and --token are required on a machine that has not joined yet"
[ -n "$token" ] || server=$(sed -n 's/^ *"server": *"\([^"]*\)".*/\1/p' "$identity")
[ -n "$server" ] || fail "--server is required: the address of your cowl"
server=${server%/}
command -v systemctl >/dev/null || fail "systemd is required"

# Questions go to the terminal: this script itself comes in on stdin.
ask() {
	{ [ -r /dev/tty ] && [ -w /dev/tty ]; } || return 1
	printf '%s [Y/n] ' "$1" >/dev/tty
	read -r answer </dev/tty || return 1
	case "$answer" in "" | y | Y | yes | j | J | ja) return 0 ;; *) return 1 ;; esac
}

if ! command -v docker >/dev/null 2>&1; then
	ask "Docker is not installed. Install it now, with Docker's own script from get.docker.com?" ||
		fail "cowl needs Docker; install it, then run this again"
	curl -fsSL https://get.docker.com | sh
fi

case "$(uname -m)" in
x86_64 | amd64) arch=amd64 ;;
aarch64 | arm64) arch=arm64 ;;
*) fail "unsupported architecture: $(uname -m)" ;;
esac

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL "$server/api/dist/cowl-linux-$arch" -o "$tmp"
install -m 0755 "$tmp" /usr/local/bin/cowl

if [ -z "$token" ]; then
	[ -z "$read_only" ] || /usr/local/bin/cowl agent read-only on >/dev/null
	systemctl restart cowl-agent
	echo "cowl: agent updated to $(/usr/local/bin/cowl version)"
	exit 0
fi

if [ -n "$name" ]; then
	/usr/local/bin/cowl agent join --server "$server" --token "$token" --name "$name" $read_only
else
	/usr/local/bin/cowl agent join --server "$server" --token "$token" $read_only
fi

mkdir -p /etc/systemd/system
cat >/etc/systemd/system/cowl-agent.service <<'UNIT'
[Unit]
Description=cowl agent
After=network-online.target docker.service
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/cowl agent run
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable cowl-agent >/dev/null 2>&1
systemctl restart cowl-agent

echo "cowl: agent installed and connected to $server"
