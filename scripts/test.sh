#!/usr/bin/env bash
# =============================================================
#   test.sh — verifica pos-instalacao
#   Roda apos install.sh para validar que tudo funciona.
# =============================================================
set -uo pipefail   # -e desligado para conseguir contar fails

PASS=0
FAIL=0
WARN=0

green() { printf '\033[1;32m%s\033[0m\n' "$*"; }
red()   { printf '\033[1;31m%s\033[0m\n' "$*"; }
yel()   { printf '\033[1;33m%s\033[0m\n' "$*"; }

check() {
  local label="$1" cmd="$2"
  if eval "$cmd" >/dev/null 2>&1; then
    green "  [PASS] $label"
    PASS=$((PASS+1))
  else
    red   "  [FAIL] $label   <- $cmd"
    FAIL=$((FAIL+1))
  fi
}

warnif() {
  local label="$1" cmd="$2"
  if eval "$cmd" >/dev/null 2>&1; then
    green "  [PASS] $label"
    PASS=$((PASS+1))
  else
    yel   "  [WARN] $label"
    WARN=$((WARN+1))
  fi
}

echo "=== Verificando pacotes ==="
check "ttyd instalado"        "command -v ttyd"
check "tmux instalado"        "command -v tmux"
check "cloudflared instalado" "command -v cloudflared"
warnif "qrencode instalado (opcional)" "command -v qrencode"

echo "=== Verificando arquivos ==="
check "/opt/ttyd-mobile/www/index.html existe"          "[ -s /opt/ttyd-mobile/www/index.html ]"
check "/opt/ttyd-mobile/bin/quick-tunnel.sh executavel" "[ -x /opt/ttyd-mobile/bin/quick-tunnel.sh ]"
check "/etc/ttyd-mobile/credentials existe"             "[ -s /etc/ttyd-mobile/credentials ]"
check "/etc/systemd/system/ttyd.service existe"         "[ -f /etc/systemd/system/ttyd.service ]"
check "/etc/systemd/system/cloudflared-quick.service existe" "[ -f /etc/systemd/system/cloudflared-quick.service ]"

echo "=== Verificando servicos ==="
check "ttyd.service ativo"               "systemctl is-active --quiet ttyd.service"
check "cloudflared-quick.service ativo"  "systemctl is-active --quiet cloudflared-quick.service"

echo "=== Verificando porta 7681 ==="
check "porta 7681 escutando em 127.0.0.1" "ss -ltn 2>/dev/null | grep -q '127.0.0.1:7681'"

echo "=== Verificando ttyd HTTP local ==="
if [[ -s /etc/ttyd-mobile/credentials ]]; then
  CREDS="$(grep -E '^TTYD_CREDS=' /etc/ttyd-mobile/credentials | cut -d= -f2-)"
  check "ttyd retorna 200 com auth" "curl -fsS -o /dev/null -u '$CREDS' http://127.0.0.1:7681/"
  check "ttyd retorna 401 sem auth" "test \$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:7681/) = 401"
fi

echo "=== Verificando URL publica ==="
URL_FILE="/var/lib/ttyd-mobile/url.txt"
warnif "URL publica em $URL_FILE" "[ -s '$URL_FILE' ]"
if [[ -s "$URL_FILE" ]]; then
  URL="$(cat "$URL_FILE")"
  echo "         URL: $URL"
  warnif "URL acessivel via Internet (HTTP 401 esperado)" \
    "test \$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 '$URL') = 401"
fi

echo
echo "=== Resumo ==="
green "  PASS:  $PASS"
[[ $WARN -gt 0 ]] && yel "  WARN:  $WARN"
[[ $FAIL -gt 0 ]] && red "  FAIL:  $FAIL"
[[ $FAIL -eq 0 ]] && exit 0 || exit 1
