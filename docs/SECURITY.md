# Considerações de Segurança

> Você está expondo um **shell interativo do seu Pop!_OS na Internet pública**.
> Esta seção não é opcional.

## Modelo de ameaça

| Camada | Defesa | Limitação |
|---|---|---|
| URL secreta | `*.trycloudflare.com` aleatória, ~30 chars | Cloudflare loga, ferramentas detectam padrões. **Não conte com isso.** |
| Auth | Basic Auth do ttyd (`-c admin:senha24`) | Só protege se senha for forte. Brute force é viável sem rate limit. |
| Rate limit | `fail2ban` jail (5 tentativas em 10min → ban 24h) | Ban por IP, atacante distribuído passa. |
| Bind local | `ttyd -i 127.0.0.1`, só `cloudflared` (loopback) acessa | Não impede ataques via tunnel. |
| Concorrência | `--max-clients 5` no ttyd | Limita DoS leve. |
| Privilégio | Roda como `$USER`, não root | Mas qualquer comando `sudo` digitado tem o mesmo poder. |

**Conclusão**: para uso **sério**, isto NÃO basta. Use Named Tunnel + Cloudflare
Access (autenticação OAuth Google/GitHub antes do ttyd). Veja
[NAMED-TUNNEL.md](NAMED-TUNNEL.md).

## Checklist de configuração mínima

```bash
# 1. Senha forte (>= 20 chars random)
sudo cat /etc/ttyd-mobile/credentials
# deve mostrar TTYD_CREDS=admin:Xa9p... (24 chars)

# Para regenerar:
sudo openssl rand -base64 24 | tr -d '/+= \n' | head -c 24
# colocar no arquivo manualmente, depois:
sudo systemctl restart ttyd

# 2. fail2ban ativo
sudo fail2ban-client status ttyd

# 3. ttyd escutando APENAS em loopback
sudo ss -ltnp | grep 7681
# esperado: 127.0.0.1:7681 (NUNCA 0.0.0.0:7681)

# 4. cloudflared rodando como usuário comum
ps -u root -o cmd | grep -E 'cloudflared|ttyd'
# nao deve aparecer
```

## O que NÃO fazer

- ❌ **Senha curta ou de dicionário** (`admin`, `1234`, `senha`, `2024`).
- ❌ **Rodar ttyd como root.** O install.sh força user comum.
- ❌ **Bind em `0.0.0.0`** (`-i 0.0.0.0`). Quebra a presunção de "só cloudflared
   acessa", expondo `7681` na sua LAN sem auth de tunnel.
- ❌ **Compartilhar a URL.** Mesmo com auth, o atacante já tem alvo definido.
- ❌ **Salvar a senha do ttyd no Keychain do iOS sem touch ID/face ID exigido.**
- ❌ **Deixar logado em iPhone perdido.** O PWA standalone fica com sessão ativa.

## Auditoria contínua

```bash
# Tentativas de auth falhada nas ultimas 24h:
sudo journalctl -u ttyd --since=yesterday | grep -iE 'auth|401'

# IPs banidos pelo fail2ban:
sudo fail2ban-client status ttyd

# Logs do tunnel:
sudo tail -100 /var/log/cloudflared-quick.log

# Sessoes tmux ativas (auditoria de "quem ta dentro"):
tmux ls
tmux list-clients     # mostra clientes conectados em cada sessao
```

## Hardening adicional (opcional)

### Firewall

Mesmo com bind em loopback, pode-se belt-and-suspender:

```bash
sudo ufw allow OpenSSH
sudo ufw deny 7681/tcp                # explicitamente nega exposição direta
sudo ufw enable
```

### Auditd para sessões web

```bash
sudo apt install -y auditd
sudo auditctl -w /opt/ttyd-mobile -p rwxa -k ttyd_mobile
```

### TOTP (2FA) extra

O ttyd não suporta 2FA nativo. Para adicionar 2FA, o caminho é colocar `oauth2-proxy`
ou `Cloudflare Access` na frente — esta última é a opção certificada e gratuita até
50 usuários no plano Free. **Esta é a recomendação principal para uso diário.**

### Restringir comandos via shell limitado

Se o objetivo é dar acesso restrito a comandos específicos (não shell pleno):

```ini
# em /etc/systemd/system/ttyd.service, troque:
ExecStart=... tmux new -A -s main
# por algo como:
ExecStart=... /usr/local/bin/menu-restrito.sh
```

Onde `menu-restrito.sh` é um script bash que oferece um menu de operações em vez de
shell aberto. É a forma mais simples de reduzir o blast radius.

### Logs persistentes via journald

```bash
sudo mkdir -p /var/log/journal
sudo systemctl restart systemd-journald
# logs do ttyd persistem entre reboots
sudo journalctl -u ttyd --since='2026-01-01'
```

## Em caso de comprometimento suspeito

```bash
# 1. Pare o tunel imediatamente (tira do ar)
sudo systemctl stop cloudflared-quick

# 2. Gere senha nova
sudo bash install.sh --skip-deps     # vai regerar credentials se nao existir
# ou edite /etc/ttyd-mobile/credentials e:
sudo systemctl restart ttyd

# 3. Audite ultimas conexoes
sudo journalctl -u ttyd -u cloudflared-quick --since='1 hour ago'

# 4. Verifique processos suspeitos do usuario
ps -u $USER aux | less
last $USER

# 5. Volte a expor
sudo systemctl start cloudflared-quick
```

## Quick Tunnel + privacidade

A Cloudflare loga uso de Quick Tunnels e pode encerrar tunnels que recebem abuse
reports. **Não use Quick Tunnel** para nada que envolva PII de terceiros, dados
regulados, ou que precise de garantia legal de privacidade. Use seu próprio Named
Tunnel com domínio próprio.
