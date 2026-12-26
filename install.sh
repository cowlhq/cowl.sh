#!/bin/sh
# Installs cowl on this machine, or updates it where it is installed:
#
#   curl -fsSL https://raw.githubusercontent.com/cowlhq/cowl.sh/main/install.sh | sudo sh
#
# It takes the newest release, or what COWL_VERSION names.
#
# The only question it may ask is whether to install Docker. The rest is set
# up in the web app, which the script points you to at the end.
set -eu

dir=/opt/cowl
name=cowlhq/cowl-server

say() { printf 'cowl: %s\n' "$*"; }
fail() { printf 'cowl: %s\n' "$*" >&2; exit 1; }

# Questions go to the terminal: this script itself comes in on stdin.
ask() {
	{ [ -r /dev/tty ] && [ -w /dev/tty ]; } || return 1
	printf '%s [Y/n] ' "$1" >/dev/tty
	read -r answer </dev/tty || return 1
	case "$answer" in "" | y | Y | yes | j | J | ja) return 0 ;; *) return 1 ;; esac
}

# The newest release among the tags of the server's image, which has others too.
newest() {
	token=$(curl -fsSL "https://ghcr.io/token?scope=repository:$name:pull" | sed -n 's/.*"token":"\([^"]*\)".*/\1/p')
	page="/v2/$name/tags/list?n=1000"
	while [ -n "$page" ]; do
		answer=$(curl -fsSL -D - -H "Authorization: Bearer $token" "https://ghcr.io$page") || return 1
		printf '%s\n' "$answer" | tr ',' '\n' | sed -n 's/.*"\([0-9]*\.[0-9]*\.[0-9]*\)".*/\1/p'
		page=$(printf '%s\n' "$answer" | sed -n 's/^[Ll]ink: *<\([^>]*\)>.*rel="\{0,1\}next.*/\1/p')
	done | sort -V | tail -n 1
}

[ "$(id -u)" -eq 0 ] || fail "run it as root: curl -fsSL … | sudo sh"
[ "$(uname -s)" = Linux ] || fail "cowl runs on Linux"
command -v systemctl >/dev/null || fail "the agent needs systemd"

if ! command -v docker >/dev/null 2>&1; then
	ask "Docker is not installed. Install it now, with Docker's own script from get.docker.com?" ||
		fail "cowl needs Docker; install it, then run this again"
	curl -fsSL https://get.docker.com | sh
fi
docker compose version >/dev/null 2>&1 || fail "cowl needs Docker's compose plugin"

# The addresses this machine reaches the internet from; the web app checks
# a domain against them.
v4=$(ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p' || true)
v6=$(ip -6 route get 2606:4700:4700::1111 2>/dev/null | sed -n 's/.* src \([0-9a-f:]*\).*/\1/p' || true)
ips=$(echo "$v4 $v6" | xargs | tr ' ' ',')

version=${COWL_VERSION:-}
if [ -z "$version" ] && [ -f "$dir/.env" ] && ! grep -q '^COWL_VERSION=' "$dir/.env"; then
	version=main # what it follows; a release may be older than its database
fi
[ -n "$version" ] || version=$(newest)
[ -n "$version" ] || fail "cannot find the newest version at ghcr.io; try again, or name one with COWL_VERSION"
image=ghcr.io/$name:$version

if [ -f "$dir/compose.yml" ]; then say "updating cowl in $dir to $version"; else say "installing cowl $version in $dir"; fi
docker pull -q "$image" >/dev/null
docker run --rm --user 0 -e COWL_PUBLIC_IPS="$ips" -v "$dir:$dir" "$image" scaffold "$dir"
cd "$dir"
# Or the next start by hand would go back to the version of before.
sed -i "s/^COWL_VERSION=.*/COWL_VERSION=$version/" .env
COWL_VERSION=$version docker compose pull -q
COWL_VERSION=$version docker compose up -d --wait --remove-orphans

i=0
until curl -fsS http://127.0.0.1:8080/api/health >/dev/null 2>&1; do
	i=$((i + 1))
	[ "$i" -lt 60 ] || fail "the server did not start; see: docker compose -f $dir/compose.yml logs server"
	sleep 1
done

# The machine cowl runs on is the first one it manages.
if [ ! -f /etc/cowl/agent.json ]; then
	say "joining this machine"
	token=$(docker compose exec -T server cowl-server join-token --raw)
	curl -fsSL http://127.0.0.1:8080/api/install.sh | sh -s -- --token "$token" --server http://127.0.0.1:8080
fi

code=$(docker compose exec -T server cowl-server setup-code 2>/dev/null || true)
if [ -n "$code" ]; then
	address=${v4:-"[$v6]"}
	say ""
	say "cowl runs. Open  http://$address  and create your account"
	say "with the setup code  $code"
else
	say "cowl is up to date."
fi
