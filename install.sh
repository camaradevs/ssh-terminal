#!/usr/bin/env bash
# =============================================================
#   install.sh
#   Instalador completo: ttyd + tmux + cloudflared (Quick Tunnel)
#   + index.html customizado + servicos systemd.
#
#   Uso:
#     sudo bash install.sh                # instala tudo, gera senha
#     sudo bash install.sh --password ABC # usa senha especifica
#     sudo bash install.sh --user joao    # instala para outro usuario
#     sudo bash install.sh --skip-deps    # nao roda apt-get
#     sudo bash install.sh --no-fail2ban  # nao instala/configura fail2ban
#     sudo bash install.sh --uninstall    # remove tudo (ver uninstall.sh)
# =============================================================
set -euo pipefail

# ----------------------------------------------------------------
#   Argumentos / defaults
# ----------------------------------------------------------------
INSTALL_DIR="/opt/ttyd-mobile"
STATE_DIR="/var/lib/ttyd-mobile"
LOG_FILE="/var/log/cloudflared-quick.log"
CRED_DIR="/etc/ttyd-mobile"
CRED_FILE="$CRED_DIR/credentials"
TARGET_USER="${SUDO_USER:-${USER:-}}"
PASSWORD=""
SKIP_DEPS=0
SKIP_FAIL2BAN=0
DO_UNINSTALL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --password) PASSWORD="$2"; shift 2 ;;
    --user)     TARGET_USER="$2"; shift 2 ;;
    --skip-deps)    SKIP_DEPS=1; shift ;;
    --no-fail2ban)  SKIP_FAIL2BAN=1; shift ;;
    --uninstall)    DO_UNINSTALL=1; shift ;;
    -h|--help)
      sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "[!] argumento desconhecido: $1" >&2; exit 2 ;;
  esac
done

# ----------------------------------------------------------------
#   Helpers
# ----------------------------------------------------------------
say()  { printf '\033[1;36m[*]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[+]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; }

require_root() {
  if [[ $EUID -ne 0 ]]; then
    err "Este script precisa rodar como root (use sudo)."
    exit 1
  fi
}

require_user() {
  if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
    err "Defina o usuario alvo com --user NOME (ou rode com sudo a partir do usuario)."
    exit 1
  fi
  if ! id "$TARGET_USER" >/dev/null 2>&1; then
    err "Usuario '$TARGET_USER' nao existe."
    exit 1
  fi
}

home_of() { getent passwd "$1" | cut -d: -f6; }

# ----------------------------------------------------------------
#   Uninstall (delegado para uninstall.sh)
# ----------------------------------------------------------------
if [[ $DO_UNINSTALL -eq 1 ]]; then
  require_root
  exec bash "$(dirname "$0")/uninstall.sh"
fi

require_root
require_user
TARGET_HOME="$(home_of "$TARGET_USER")"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

say "Usuario alvo:    $TARGET_USER"
say "Home alvo:       $TARGET_HOME"
say "Repo de origem:  $SCRIPT_DIR"
say "Install dir:     $INSTALL_DIR"

# ----------------------------------------------------------------
#   Sanidade: estamos no Pop!_OS / Ubuntu noble?
# ----------------------------------------------------------------
if [[ -r /etc/os-release ]]; then
  . /etc/os-release
  case "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}" in
    noble) ;;
    *) warn "Codename nao 'noble' (detectado: ${UBUNTU_CODENAME:-${VERSION_CODENAME:-?}}). O cloudflared APT pode falhar; o resto deve funcionar." ;;
  esac
fi

# ----------------------------------------------------------------
#   1. Dependencias APT
# ----------------------------------------------------------------
if [[ $SKIP_DEPS -eq 0 ]]; then
  say "Atualizando pacotes APT..."
  apt-get update -y

  say "Instalando dependencias base..."
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ttyd tmux curl wget ca-certificates lsb-release gnupg \
    qrencode imagemagick

  if [[ $SKIP_FAIL2BAN -eq 0 ]]; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends fail2ban
  fi
else
  say "--skip-deps: pulando apt-get."
fi

# ----------------------------------------------------------------
#   2. cloudflared (repositorio APT da Cloudflare)
# ----------------------------------------------------------------
if ! command -v cloudflared >/dev/null 2>&1; then
  say "Instalando cloudflared via repositorio APT da Cloudflare..."
  install -d -m 0755 /usr/share/keyrings
  curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg \
    -o /usr/share/keyrings/cloudflare-main.gpg

  CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-noble}}"
  cat > /etc/apt/sources.list.d/cloudflared.list <<EOF
deb [arch=amd64 signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared $CODENAME main
EOF
  apt-get update -y
  apt-get install -y cloudflared
fi
ok "cloudflared $(cloudflared --version 2>/dev/null | head -1)"
ok "ttyd $(ttyd -v 2>&1 | head -1)"
ok "tmux $(tmux -V)"

# ----------------------------------------------------------------
#   3. Diretorios e arquivos
# ----------------------------------------------------------------
say "Criando diretorios em $INSTALL_DIR ..."
install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" \
  "$INSTALL_DIR" "$INSTALL_DIR/www" "$INSTALL_DIR/bin" "$INSTALL_DIR/logs"
install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" "$STATE_DIR"

say "Copiando index.html e quick-tunnel.sh..."
install -m 0644 -o "$TARGET_USER" -g "$TARGET_USER" \
  "$SCRIPT_DIR/www/index.html" "$INSTALL_DIR/www/index.html"
install -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" \
  "$SCRIPT_DIR/bin/quick-tunnel.sh" "$INSTALL_DIR/bin/quick-tunnel.sh"

# Helpers opcionais (se existirem)
for h in show-url.sh status.sh; do
  if [[ -f "$SCRIPT_DIR/bin/$h" ]]; then
    install -m 0755 -o "$TARGET_USER" -g "$TARGET_USER" \
      "$SCRIPT_DIR/bin/$h" "$INSTALL_DIR/bin/$h"
  fi
done

# ----------------------------------------------------------------
#   4. tmux.conf no home do usuario (com backup)
# ----------------------------------------------------------------
TMUX_TARGET="$TARGET_HOME/.tmux.conf"
if [[ -e "$TMUX_TARGET" ]] && ! grep -q 'ttyd-mobile' "$TMUX_TARGET" 2>/dev/null; then
  BAK="$TMUX_TARGET.bak.$(date +%s)"
  warn "$TMUX_TARGET existe — copiando para $BAK"
  cp -a "$TMUX_TARGET" "$BAK"
fi
say "Instalando $TMUX_TARGET (perfil mobile, prefix C-a)..."
{
  printf '# Gerado por ttyd-mobile install.sh — perfil mobile\n'
  cat "$SCRIPT_DIR/config/tmux.conf"
} > "$TMUX_TARGET"
chown "$TARGET_USER:$TARGET_USER" "$TMUX_TARGET"
chmod 0644 "$TMUX_TARGET"

# ----------------------------------------------------------------
#   5. Senha + arquivo de credenciais
# ----------------------------------------------------------------
if [[ -z "$PASSWORD" ]]; then
  if [[ -f "$CRED_FILE" ]]; then
    say "Senha ja existente em $CRED_FILE — mantida."
    PASSWORD=""
  else
    say "Gerando senha forte (24 chars base64)..."
    PASSWORD="$(openssl rand -base64 24 | tr -d '/+= \n' | cut -c1-24)"
  fi
fi

install -d -m 0750 -o root -g "$TARGET_USER" "$CRED_DIR"

if [[ -n "$PASSWORD" ]]; then
  TTYD_USER="${TTYD_USER:-admin}"
  umask 077
  cat > "$CRED_FILE" <<EOF
# Carregado pelo ttyd.service como EnvironmentFile.
# NAO commitar este arquivo. Senha em texto plano para basic auth do ttyd.
TTYD_CREDS=$TTYD_USER:$PASSWORD
EOF
  chmod 0640 "$CRED_FILE"
  chown root:"$TARGET_USER" "$CRED_FILE"
  ok "Credencial gravada em $CRED_FILE (modo 0640)"
fi

# ----------------------------------------------------------------
#   6. Gera icones PWA (se imagemagick existe) — opcional, fallback ja inline no html
# ----------------------------------------------------------------
if command -v convert >/dev/null 2>&1; then
  say "Gerando icones PWA via imagemagick..."
  for size in 192 512; do
    convert -size ${size}x${size} xc:'#1e1e1e' \
      -fill '#0a84ff' -draw "roundrectangle $((size/8)),$((size/8)) $((size - size/8)),$((size - size/8)) $((size/8)),$((size/8))" \
      -fill white -gravity center -font DejaVu-Sans-Bold -pointsize $((size*4/9)) \
      -annotate +0+$((size/12)) '>_' \
      "$INSTALL_DIR/www/icon-${size}.png" 2>/dev/null \
      || warn "Falhou icon-${size}.png — fallback inline SVG sera usado pelo PWA"
  done
  chown -R "$TARGET_USER:$TARGET_USER" "$INSTALL_DIR/www"
fi

# ----------------------------------------------------------------
#   7. Renderiza units systemd a partir dos templates
# ----------------------------------------------------------------
TTYD_BIN="$(command -v ttyd || echo /usr/bin/ttyd)"
TMUX_BIN="$(command -v tmux || echo /usr/bin/tmux)"

render_unit() {
  local src="$1" dst="$2"
  sed \
    -e "s|__USER__|$TARGET_USER|g" \
    -e "s|__HOME__|$TARGET_HOME|g" \
    -e "s|__INSTALL_DIR__|$INSTALL_DIR|g" \
    -e "s|__TTYD_BIN__|$TTYD_BIN|g" \
    -e "s|__TMUX_BIN__|$TMUX_BIN|g" \
    "$src" > "$dst"
}

say "Instalando units systemd..."
render_unit "$SCRIPT_DIR/systemd/ttyd.service.template"           /etc/systemd/system/ttyd.service
render_unit "$SCRIPT_DIR/systemd/cloudflared-quick.service.template" /etc/systemd/system/cloudflared-quick.service

# Garante log file com permissoes adequadas
touch "$LOG_FILE"
chown "$TARGET_USER:$TARGET_USER" "$LOG_FILE"
chmod 0644 "$LOG_FILE"

systemctl daemon-reload

# ----------------------------------------------------------------
#   8. fail2ban (opcional)
# ----------------------------------------------------------------
if [[ $SKIP_FAIL2BAN -eq 0 ]] && command -v fail2ban-server >/dev/null 2>&1; then
  say "Configurando fail2ban (jail ttyd)..."
  cat > /etc/fail2ban/filter.d/ttyd.conf <<'EOF'
[Definition]
failregex = ^.* basic auth failed.*<HOST>.*$
            ^.* HTTP/1\.[01]" 401 .*<HOST>.*$
ignoreregex =
EOF
  cat > /etc/fail2ban/jail.d/ttyd.local <<'EOF'
[ttyd]
enabled  = true
port     = 7681
filter   = ttyd
logpath  = /var/log/syslog
maxretry = 5
findtime = 600
bantime  = 86400
EOF
  systemctl enable --now fail2ban >/dev/null 2>&1 || true
  systemctl restart fail2ban || warn "Falhou restart do fail2ban (provavelmente nao critico)"
fi

# ----------------------------------------------------------------
#   9. Habilita e inicia servicos
# ----------------------------------------------------------------
say "Habilitando ttyd.service e cloudflared-quick.service..."
systemctl enable --now ttyd.service
systemctl enable --now cloudflared-quick.service

# ----------------------------------------------------------------
#   10. Resultado
# ----------------------------------------------------------------
sleep 3
say "Status atual:"
systemctl --no-pager --lines=0 status ttyd.service             | sed 's/^/   /'
systemctl --no-pager --lines=0 status cloudflared-quick.service | sed 's/^/   /'

# Espera ate 30s pela URL aparecer no arquivo
URL_FILE="$STATE_DIR/url.txt"
say "Aguardando URL publica em $URL_FILE..."
for i in $(seq 1 30); do
  if [[ -s "$URL_FILE" ]]; then break; fi
  sleep 1
done

ok ""
ok "=========================================================="
ok "  INSTALACAO COMPLETA"
ok "=========================================================="
if [[ -n "$PASSWORD" ]]; then
  ok "  Usuario web:  ${TTYD_USER:-admin}"
  ok "  Senha web:    $PASSWORD"
  ok "  (tambem salva em $CRED_FILE)"
fi
if [[ -s "$URL_FILE" ]]; then
  URL="$(cat "$URL_FILE")"
  ok "  URL publica:  $URL"
  if command -v qrencode >/dev/null 2>&1; then
    ok "  QR code para abrir no iPhone:"
    qrencode -t ANSIUTF8 "$URL" | sed 's/^/   /'
  fi
else
  warn "  URL ainda nao disponivel. Acompanhe com:"
  warn "    sudo journalctl -u cloudflared-quick -f"
  warn "  Ou rode: $INSTALL_DIR/bin/show-url.sh"
fi
ok "=========================================================="
ok ""
ok "  Proximos passos:"
ok "    1. Abra a URL acima no Safari do iPhone"
ok "    2. Faca login com usuario/senha"
ok "    3. Botao Compartilhar -> Adicionar a Tela Inicial"
ok ""
ok "  Comandos uteis:"
ok "    sudo systemctl status ttyd cloudflared-quick"
ok "    sudo journalctl -u ttyd -f"
ok "    cat $URL_FILE"
ok "    $INSTALL_DIR/bin/show-url.sh   (se gerado)"
ok "    sudo bash $SCRIPT_DIR/uninstall.sh   (para remover tudo)"
