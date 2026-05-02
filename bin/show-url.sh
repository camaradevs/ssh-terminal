#!/usr/bin/env bash
# Mostra a URL publica atual do quick-tunnel + opcionalmente um QR code.
#   show-url.sh         -> imprime a URL
#   show-url.sh --qr    -> imprime URL + QR code ANSI
#   show-url.sh --copy  -> copia para clipboard (xclip/wl-copy se disponivel)
#   show-url.sh --watch -> acompanha mudancas

set -euo pipefail

URL_FILE="${TTYD_MOBILE_URL_FILE:-/var/lib/ttyd-mobile/url.txt}"

show() {
  if [[ ! -s "$URL_FILE" ]]; then
    echo "URL ainda nao gerada. Verifique:"
    echo "  systemctl status cloudflared-quick"
    echo "  journalctl -u cloudflared-quick -n 50"
    return 1
  fi
  cat "$URL_FILE"
}

qr() {
  if ! command -v qrencode >/dev/null; then
    echo "qrencode nao instalado. sudo apt install qrencode" >&2
    return 1
  fi
  qrencode -t ANSIUTF8 < "$URL_FILE"
}

copy() {
  local url
  url="$(cat "$URL_FILE")"
  if   command -v wl-copy >/dev/null; then printf '%s' "$url" | wl-copy
  elif command -v xclip   >/dev/null; then printf '%s' "$url" | xclip -selection clipboard
  elif command -v xsel    >/dev/null; then printf '%s' "$url" | xsel  --clipboard --input
  else echo "Nenhum (wl-copy|xclip|xsel) disponivel." >&2; return 1
  fi
  echo "URL copiada para o clipboard."
}

case "${1:-}" in
  ""|--show)  show ;;
  --qr)       show && echo && qr ;;
  --copy)     show >/dev/null && copy ;;
  --watch)    show; tail -F "$URL_FILE" ;;
  *) echo "Uso: $0 [--show|--qr|--copy|--watch]" >&2; exit 2 ;;
esac
