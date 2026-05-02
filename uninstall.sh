#!/usr/bin/env bash
# =============================================================
#   uninstall.sh — remove o ttyd-mobile (servicos, arquivos, jail).
#   NAO desinstala ttyd/tmux/cloudflared do sistema (apt) — para
#   nao quebrar outros usos. Para remover esses pacotes:
#     sudo apt-get purge ttyd cloudflared
# =============================================================
set -euo pipefail

INSTALL_DIR="/opt/ttyd-mobile"
STATE_DIR="/var/lib/ttyd-mobile"
LOG_FILE="/var/log/cloudflared-quick.log"
CRED_DIR="/etc/ttyd-mobile"

say()  { printf '\033[1;36m[*]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[+]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; }

[[ $EUID -eq 0 ]] || { err "rode com sudo"; exit 1; }

read -rp "Confirma remocao do ttyd-mobile? [y/N] " ans
[[ "$ans" =~ ^[yY]$ ]] || { say "Cancelado."; exit 0; }

say "Parando e desabilitando servicos..."
systemctl disable --now cloudflared-quick.service 2>/dev/null || true
systemctl disable --now ttyd.service              2>/dev/null || true

say "Removendo units systemd..."
rm -f /etc/systemd/system/cloudflared-quick.service
rm -f /etc/systemd/system/ttyd.service
systemctl daemon-reload

say "Removendo fail2ban jail..."
rm -f /etc/fail2ban/jail.d/ttyd.local
rm -f /etc/fail2ban/filter.d/ttyd.conf
systemctl restart fail2ban 2>/dev/null || true

say "Removendo arquivos do projeto..."
rm -rf "$INSTALL_DIR"
rm -rf "$STATE_DIR"
rm -rf "$CRED_DIR"
rm -f  "$LOG_FILE"

say "Removendo repo APT da Cloudflare (apenas o sources.list)..."
rm -f /etc/apt/sources.list.d/cloudflared.list

ok "ttyd-mobile removido."
warn "Os pacotes 'ttyd', 'tmux' e 'cloudflared' continuam instalados."
warn "Para remove-los:  sudo apt-get purge ttyd cloudflared"
warn "(nao removemos o tmux por padrao porque outras coisas podem usar)"
warn "O .tmux.conf no home do usuario nao foi tocado — backups ficam ao lado dele."
