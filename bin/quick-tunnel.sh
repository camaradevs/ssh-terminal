#!/usr/bin/env bash
# =============================================================
#   quick-tunnel.sh
#   Roda cloudflared em modo Quick Tunnel, captura a URL publica
#   e grava em /var/lib/ttyd-mobile/url.txt.
#
#   Limites do Quick Tunnel:
#     - URL muda a cada execucao
#     - 200 requests concorrentes
#     - Sem SLA (Cloudflare pode derrubar)
# =============================================================
set -euo pipefail

LOG="${TTYD_MOBILE_LOG:-/var/log/cloudflared-quick.log}"
URL_FILE="${TTYD_MOBILE_URL_FILE:-/var/lib/ttyd-mobile/url.txt}"
TARGET="${TTYD_MOBILE_TARGET:-http://127.0.0.1:7681}"
CLOUDFLARED_BIN="${CLOUDFLARED_BIN:-/usr/bin/cloudflared}"

mkdir -p "$(dirname "$URL_FILE")"

# Limpa URL anterior — quick tunnels sempre geram nova URL
: > "$URL_FILE"

echo "[quick-tunnel] iniciando $(date -Iseconds), target=$TARGET" \
  | tee -a "$LOG"

# cloudflared escreve em stderr; redirecionamos stderr -> stdout para
# capturar tudo no pipe. Usamos exec para reaproveitar o PID 1 do servico.
# A regex extrai a primeira URL do tipo https://*.trycloudflare.com.
exec "$CLOUDFLARED_BIN" \
        --no-autoupdate \
        tunnel \
        --url "$TARGET" 2>&1 \
  | tee -a "$LOG" \
  | while IFS= read -r line; do
        # Repassa para stdout (sera capturado pelo journald via StandardOutput)
        printf '%s\n' "$line"

        if [[ "$line" =~ (https://[a-zA-Z0-9.-]+\.trycloudflare\.com) ]]; then
            URL="${BASH_REMATCH[1]}"
            printf '%s\n' "$URL" > "$URL_FILE"
            logger -t cloudflared-quick "URL publica pronta: $URL"

            # Notificacao desktop (opcional, so quando ha sessao grafica)
            if command -v notify-send >/dev/null 2>&1 && [[ -n "${DISPLAY:-}" ]]; then
                notify-send "Terminal Web" "URL pronta:
$URL" || true
            fi
        fi
    done
