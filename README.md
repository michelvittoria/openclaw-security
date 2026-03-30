# OpenClaw Security Analyst

Analista de Segurança da Informação automatizado para análise de ameaças, URLs suspeitas, domínios maliciosos, screenshots e números de telefone.

## 📋 Índice
1. [Instalação Rápida](#instalação-rápida)
2. [Configuração Completa](#configuração-completa)
3. [Guia do Administrador](#guia-do-administrador)
4. [Guia do Desenvolvedor](#guia-do-desenvolvedor)
5. [Solução de Problemas](#solução-de-problemas)
6. [API e Integrações](#api-e-integrações)

## 🚀 Instalação Rápida

### Método 1: Instalação Automática (Recomendado)
```bash
# Baixe e execute o instalador
wget https://raw.githubusercontent.com/michelvittoria/openclaw-security/main/openclaw-installer-final.sh
chmod +x openclaw-installer-final.sh
sudo ./openclaw-installer-final.sh
```

### Método 2: Clone do Repositório
```bash
git clone https://github.com/michelvittoria/openclaw-security.git
cd openclaw-security
sudo ./openclaw-installer-final.sh
```

### O que será instalado:
- ✅ Python 3.8+ e pip
- ✅ Docker e Docker Compose
- ✅ Dependências do sistema
- ✅ Bibliotecas Python necessárias
- ✅ Configuração do ambiente
- ✅ Serviço systemd para execução automática

## ⚙️ Configuração Completa

### 1. Configuração do Bot do Telegram
1. Crie um bot no Telegram com [@BotFather](https://t.me/botfather)
2. Obtenha o token do bot
3. Adicione seu ID do Telegram como usuário permitido

### 2. Configuração do Ambiente
```bash
cd /opt/openclaw-security
cp openclaw-installer/.env.example .env
nano .env
```

### 3. Arquivo .env (Configurações Essenciais)
```env
# Telegram Bot Configuration
TELEGRAM_BOT_TOKEN=SEU_TOKEN_AQUI
ALLOWED_USERS=123456789,987654321

# API Keys para Serviços de Segurança (Opcionais)
VIRUSTOTAL_API_KEY=SUA_CHAVE_VIRUSTOTAL_AQUI
GOOGLE_SAFE_BROWSING_API_KEY=SUA_CHAVE_GOOGLE_AQUI
ABUSEIPDB_API_KEY=SUA_CHAVE_ABUSEIPDB_AQUI
SHODAN_API_KEY=SUA_CHAVE_SHODAN_AQUI

# Configurações do Agente
LOG_LEVEL=info
MAX_ANALYSIS_TIME=30
SANDBOX_ENABLED=true
```

### 4. Configuração do JSON
```bash
cp openclaw-installer/openclaw-config-example.json openclaw-config.json
nano openclaw-config.json
```

### 5. Iniciar o Serviço
```bash
sudo systemctl start openclaw-security
sudo systemctl enable openclaw-security
sudo systemctl status openclaw-security
```

## 👨‍💼 Guia do Administrador

### Gerenciamento do Serviço
```bash
# Iniciar/Parar/Reiniciar
sudo systemctl start openclaw-security
sudo systemctl stop openclaw-security
sudo systemctl restart openclaw-security

# Verificar status
sudo systemctl status openclaw-security

# Ver logs
sudo journalctl -u openclaw-security -f
```

### Monitoramento
```bash
# Ver uso de recursos
top -p $(pgrep -f openclaw)

# Ver logs em tempo real
tail -f /var/log/openclaw/security.log

# Verificar conexões
netstat -tulpn | grep python
```

### Backup e Restauração
```bash
# Backup da configuração
tar -czf openclaw-backup-$(date +%Y%m%d).tar.gz \
  /opt/openclaw-security/.env \
  /opt/openclaw-security/openclaw-config.json \
  /opt/openclaw-security/data/

# Restaurar configuração
tar -xzf openclaw-backup-20250330.tar.gz -C /
```

### Atualização
```bash
# Parar serviço
sudo systemctl stop openclaw-security

# Fazer backup
tar -czf backup-pre-update.tar.gz /opt/openclaw-security/

# Atualizar do GitHub
cd /opt/openclaw-security
git pull origin main

# Reiniciar serviço
sudo systemctl start openclaw-security
```

## 👨‍💻 Guia do Desenvolvedor

### Estrutura do Projeto
```
openclaw-security/
├── openclaw-installer-final.sh    # Instalador principal
├── openclaw-installer/           # Configurações
│   ├── .env.example             # Exemplo de variáveis de ambiente
│   └── openclaw-config-example.json # Exemplo de configuração JSON
└── README.md                    # Este arquivo
```

### Arquitetura do Sistema
- **Agente Principal**: Script Python que processa análises
- **Integrações**: APIs de segurança (VirusTotal, AbuseIPDB, etc.)
- **Telegram Bot**: Interface de usuário via Telegram
- **Sistema de Logs**: Logs estruturados em JSON
- **Cache**: Cache de resultados para performance

### Desenvolvimento Local
```bash
# Clonar repositório
git clone https://github.com/michelvittoria/openclaw-security.git
cd openclaw-security

# Criar ambiente virtual
python3 -m venv venv
source venv/bin/activate

# Instalar dependências
pip install -r requirements.txt

# Testar localmente
python3 -m openclaw.agent
```

### Adicionar Novas Análises
1. Crie um novo módulo em `analyses/`
2. Implemente a função `analyze(data)`
3. Adicione ao registro de análises
4. Atualize a documentação

### Testes
```bash
# Testes unitários
python -m pytest tests/ -v

# Testes de integração
python -m pytest tests/integration/ -v

# Testes com cobertura
python -m pytest --cov=openclaw tests/
```

## 🔧 Solução de Problemas

### Problemas Comuns

#### 1. Bot do Telegram não responde
```bash
# Verificar token
grep TELEGRAM_BOT_TOKEN /opt/openclaw-security/.env

# Verificar IDs permitidos
grep ALLOWED_USERS /opt/openclaw-security/.env

# Testar conexão com API do Telegram
curl -s "https://api.telegram.org/bot<SEU_TOKEN>/getMe"
```

#### 2. Serviço não inicia
```bash
# Verificar logs do systemd
sudo journalctl -u openclaw-security -n 50

# Verificar permissões
ls -la /opt/openclaw-security/

# Testar manualmente
cd /opt/openclaw-security
python3 -m openclaw.agent
```

#### 3. APIs externas falham
```bash
# Testar conectividade
curl -s https://www.virustotal.com/api/v3/domains/google.com

# Verificar limites de API
grep -E "(API|KEY)" /opt/openclaw-security/.env

# Verificar logs de erro
tail -f /var/log/openclaw/error.log
```

#### 4. Alto uso de CPU/Memória
```bash
# Identificar processos
ps aux | grep openclaw

# Verificar análises ativas
curl -s localhost:8080/status

# Ajustar limites no .env
# MAX_CONCURRENT_ANALYSES=3
# MAX_ANALYSIS_TIME=30
```

### Logs e Diagnóstico
```bash
# Logs do sistema
sudo journalctl -u openclaw-security -f

# Logs da aplicação
tail -f /var/log/openclaw/security.log

# Logs de erro
tail -f /var/log/openclaw/error.log

# Métricas de performance
curl -s localhost:8080/metrics | jq .
```

## 🔌 API e Integrações

### Endpoints da API
```
GET  /health          # Health check
GET  /status         # Status do sistema
POST /analyze/url    # Analisar URL
POST /analyze/domain # Analisar domínio
POST /analyze/phone  # Analisar telefone
GET  /metrics        # Métricas do sistema
```

### Exemplo de Uso da API
```bash
# Health check
curl http://localhost:8080/health

# Analisar URL
curl -X POST http://localhost:8080/analyze/url \
  -H "Content-Type: application/json" \
  -d '{"url": "http://exemplo.com"}'

# Obter métricas
curl http://localhost:8080/metrics | jq .
```

### Integração com Sistemas Externos
```python
import requests

# Exemplo de integração Python
def analisar_url(url):
    response = requests.post(
        "http://localhost:8080/analyze/url",
        json={"url": url}
    )
    return response.json()

# Uso
resultado = analisar_url("http://exemplo.com")
print(resultado["risk_level"])
```

### Webhooks
Configure webhooks para notificações em:
- Slack
- Discord
- Email
- Sistemas de monitoramento

## 📞 Suporte

### Comunicação
- **Issues**: [GitHub Issues](https://github.com/michelvittoria/openclaw-security/issues)
- **Discussões**: [GitHub Discussions](https://github.com/michelvittoria/openclaw-security/discussions)

### Contribuição
1. Fork o repositório
2. Crie uma branch para sua feature
3. Commit suas mudanças
4. Push para a branch
5. Abra um Pull Request

### Código de Conduta
Este projeto segue o [Código de Conduta Contributor Covenant](https://www.contributor-covenant.org/).

## 📄 Licença

Este projeto está licenciado sob a licença MIT - veja o arquivo [LICENSE](LICENSE) para detalhes.

## 🙏 Agradecimentos

- Equipe de segurança da informação
- Comunidade open source
- Contribuidores e testadores

---

**⚠️ Aviso de Segurança**: Este é um projeto de segurança. Use com responsabilidade e apenas em sistemas que você tem permissão para testar. O desenvolvedor não se responsabiliza por uso indevido.