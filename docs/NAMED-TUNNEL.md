# Migração para Named Tunnel (URL fixa + Cloudflare Access)

O Quick Tunnel é prático para testar mas:

- A URL muda a cada restart do `cloudflared`.
- Não tem Cloudflare Access (OAuth).
- Sem SLA.

Migrar para Named Tunnel resolve os 3. Você precisa de:

- Um domínio (gratuito como `seunome.duckdns.org` **não funciona** porque a
  Cloudflare exige nameservers Cloudflare). Use um `.com`/`.dev`/`.xyz` barato
  (US$ 5–10/ano), ou um `.tk`/`.ml`/`.eu.org` gratuito.
- Conta Cloudflare gratuita.
- Domínio com nameservers apontando para a Cloudflare (Free plan basta).

## Passo a passo

### 1. Adicionar o domínio na Cloudflare

1. dash.cloudflare.com → Add Site → Free plan.
2. Siga o assistente para apontar nameservers no seu registrar.
3. Aguarde "Active" no painel (até 24h).

### 2. Login do cloudflared

```bash
cloudflared tunnel login
```

Abre o browser. Selecione o domínio. Salva certificado em `~/.cloudflared/cert.pem`.

### 3. Criar o tunnel

```bash
cloudflared tunnel create meu-terminal
# saida: tunnel UUID e arquivo de credenciais em ~/.cloudflared/<UUID>.json
```

### 4. Rotear DNS

```bash
cloudflared tunnel route dns meu-terminal terminal.seudominio.com
# cria um CNAME em DNS apontando para o tunnel
```

### 5. Config file

Crie `~/.cloudflared/config.yml`:

```yaml
tunnel: <UUID-DO-PASSO-3>
credentials-file: /home/SEU_USER/.cloudflared/<UUID>.json

ingress:
  - hostname: terminal.seudominio.com
    service: http://127.0.0.1:7681
    originRequest:
      noTLSVerify: true
  - service: http_status:404
```

### 6. Instalar como serviço (substituindo o cloudflared-quick do nosso projeto)

```bash
# Pare o quick tunnel deste projeto
sudo systemctl disable --now cloudflared-quick.service

# Copia o config.yml para /etc/cloudflared/ (necessário para rodar como root via systemd)
sudo cp ~/.cloudflared/config.yml ~/.cloudflared/<UUID>.json /etc/cloudflared/

# Instala como service nativo do cloudflared
sudo cloudflared service install
sudo systemctl enable --now cloudflared
```

A URL agora é fixa: `https://terminal.seudominio.com`. **Atualize o ícone na home
do iPhone** — agora ele nunca mais precisa mudar.

### 7. Cloudflare Access (OAuth na frente do ttyd)

Esta é a defesa real. Substitui o basic auth do ttyd por login Google/GitHub/email
mágico antes de qualquer pacote chegar no seu host.

1. dash.cloudflare.com → Zero Trust → Access → Applications → Add → Self-hosted.
2. Application domain: `terminal.seudominio.com`.
3. Identity providers: Google (mais simples), GitHub, ou One-time PIN (email).
4. Policy: "Include emails: seu-email@gmail.com".

Pronto. Agora abrir `terminal.seudominio.com` no iPhone:

- Cloudflare intercepta, pede login Google.
- Após auth, redirect para o ttyd com cookie de sessão.
- ttyd ainda pode ter basic auth por trás (defesa em profundidade) ou pode-se
  remover já que Access cobre.

### 8. (Opcional) Remover basic auth do ttyd

Se Access está ativo, basic auth é redundante. Edite `/etc/systemd/system/ttyd.service`:

```ini
ExecStart=/usr/bin/ttyd \
  --writable \
  --port 7681 \
  --interface 127.0.0.1 \
  --max-clients 5 \
  --index /opt/ttyd-mobile/www/index.html \
  /usr/bin/tmux new -A -s main
```

(removeu `--credential ${TTYD_CREDS}`). Reload:

```bash
sudo systemctl daemon-reload
sudo systemctl restart ttyd
```

Agora a única auth é o login OAuth da Cloudflare.

## Vantagens vs Quick Tunnel

| | Quick Tunnel | Named + Access |
|---|---|---|
| URL fixa | ❌ | ✅ |
| OAuth/MFA | ❌ | ✅ (Google, GitHub, MS, ...) |
| SLA | ❌ | ✅ (99.99% Free plan) |
| Custo | $0 | $0 (até 50 usuários no Free) + domínio |
| Setup | 5 min | 30–60 min |
| Recomendado para | Teste / uso pessoal eventual | Uso diário / produção pessoal |

## Mantendo o nosso `index.html` customizado

Nada muda — `ttyd` continua servindo o mesmo `/opt/ttyd-mobile/www/index.html` com
toda a toolbar. A diferença é só **quem chega no ttyd**: com Access, só requests
autenticadas. O resto é idêntico.
