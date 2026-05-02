#!/usr/bin/env bash
# Status consolidado do ttyd-mobile.

set -euo pipefail

URL_FILE="${TTYD_MOBILE_URL_FILE:-/var/lib/ttyd-mobile/url.txt}"

green() { printf '\033[1;32m%s\033[0m' "$*"; }
red()   { printf '\033[1;31m%s\033[0m' "$*"; }
yel()   { printf '\033[1;33m%s\033[0m' "$*"; }

svc_state() {
  local name="$1"
  local state
  state="$(systemctl is-active "$name" 2>/dev/null || true)"
  case "$state" in
    active)        printf '%s' "$(green active)" ;;
    inactive|failed) printf '%s' "$(red "$state")" ;;
    *)             printf '%s' "$(yel "$state")" ;;
  esac
}

echo "=== ttyd-mobile status ==="
printf 'ttyd.service:             %s\n'             "$(svc_state ttyd.service)"
printf 'cloudflared-quick.service: %s\n'           "$(svc_state cloudflared-quick.service)"
echo
echo '--- URL atual ---'
if [[ -s "$URL_FILE" ]]; then
  cat "$URL_FILE"
else
  yel "URL nao disponivel ainda."
  echo
fi
echo
echo '--- Porta local 7681 ---'
ss -ltnp 2>/dev/null | awk 'NR==1 || /:7681/'
echo
echo '--- Ultimas 5 linhas do log do tunnel ---'
tail -n 5 /var/log/cloudflared-quick.log 2>/dev/null || echo '(log vazio)'
