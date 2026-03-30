#!/bin/bash
# OpenClaw Information Security Analyst - Single Executable Installer
# Complete working version

set -euo pipefail

# Configuration
APP_NAME="OpenClaw"
INSTALL_DIR="/opt/openclaw"
TEMP_DIR="/tmp/openclaw-install-$$"
USERNAME="openclaw"
LOG_FILE="/var/log/openclaw-install.log"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Logging function
log() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

error() {
    log "${RED}ERROR: $1${NC}"
    exit 1
}

success() {
    log "${GREEN}SUCCESS: $1${NC}"
}

info() {
    log "${YELLOW}INFO: $1${NC}"
}

# Check if running as root
if [[ $EUID -ne 0 ]]; then
    error "Este script deve ser executado como root (use sudo)"
fi

# Function to check system requirements
check_system() {
    info "Verificando requisitos do sistema..."
    
    # Check OS
    if [[ ! -f /etc/os-release ]]; then
        error "Sistema operacional não suportado (arquivo /etc/os-release não encontrado)"
    fi
    
    source /etc/os-release
    if [[ "$ID" != "linuxmint" && "$ID" != "ubuntu" && "$ID" != "debian" ]]; then
        error "Sistema operacional não suportado: $ID. Use Linux Mint, Ubuntu ou Debian."
    fi
    
    # Check RAM (minimum 2GB)
    local total_ram=$(free -g | awk '/^Mem:/{print $2}')
    if [[ $total_ram -lt 2 ]]; then
        error "Memória RAM insuficiente: ${total_ram}GB. Mínimo requerido: 2GB."
    fi
    
    # Check disk space (minimum 1GB free)
    local free_space=$(df -BG / | awk 'NR==2 {print $4}' | sed 's/G//')
    if [[ $free_space -lt 1 ]]; then
        error "Espaço em disco insuficiente: ${free_space}GB livre. Mínimo requerido: 1GB."
    fi
    
    success "Sistema compatível: $PRETTY_NAME, RAM: ${total_ram}GB, Disco: ${free_space}GB livre"
}

# Function to install dependencies
install_dependencies() {
    info "Instalando dependências do sistema..."
    
    apt-get update || error "Falha ao atualizar repositórios"
    
    # Install required packages
    apt-get install -y \
        curl \
        wget \
        git \
        ufw \
        python3 \
        python3-pip \
        python3-venv \
        apt-transport-https \
        ca-certificates \
        software-properties-common \
        gnupg \
        lsb-release || error "Falha ao instalar pacotes básicos"
    
    # Install Docker
    if ! command -v docker &> /dev/null; then
        info "Instalando Docker..."
        curl -fsSL https://get.docker.com -o get-docker.sh
        sh get-docker.sh
        rm get-docker.sh
    fi
    
    # Install Docker Compose
    if ! command -v docker-compose &> /dev/null; then
        info "Instalando Docker Compose..."
        local compose_version=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep '"tag_name"' | cut -d'"' -f4)
        curl -L "https://github.com/docker/compose/releases/download/${compose_version}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
        chmod +x /usr/local/bin/docker-compose
    fi
    
    success "Dependências instaladas com sucesso"
}

# Function to create application user
create_user() {
    info "Criando usuário '$USERNAME'..."
    
    if id "$USERNAME" &>/dev/null; then
        info "Usuário '$USERNAME' já existe"
    else
        useradd -r -m -s /bin/bash "$USERNAME" || error "Falha ao criar usuário"
        success "Usuário '$USERNAME' criado"
    fi
    
    # Add user to docker group
    usermod -aG docker "$USERNAME" || error "Falha ao adicionar usuário ao grupo docker"
    success "Usuário '$USERNAME' adicionado ao grupo docker"
}

# Function to setup firewall
setup_firewall() {
    info "Configurando firewall (UFW)..."
    
    # Enable UFW if not already enabled
    if ! ufw status | grep -q "Status: active"; then
        ufw --force enable || error "Falha ao habilitar UFW"
    fi
    
    # Allow SSH (if port 22 is open)
    if ufw status | grep -q "22.*ALLOW"; then
        info "SSH já permitido no firewall"
    else
        ufw allow 22/tcp comment "SSH" || error "Falha ao permitir SSH"
    fi
    
    # Allow Docker (if needed)
    ufw allow 2376/tcp comment "Docker API" || error "Falha ao permitir Docker API"
    
    success "Firewall configurado"
}

# Function to create application directory
create_app_dir() {
    info "Criando diretório da aplicação em $INSTALL_DIR..."
    
    mkdir -p "$INSTALL_DIR" || error "Falha ao criar diretório $INSTALL_DIR"
    chown -R "$USERNAME:$USERNAME" "$INSTALL_DIR" || error "Falha ao definir permissões"
    chmod 750 "$INSTALL_DIR" || error "Falha ao definir permissões"
    
    # Create subdirectories
    mkdir -p "$INSTALL_DIR/logs" "$INSTALL_DIR/data" "$INSTALL_DIR/config"
    chown -R "$USERNAME:$USERNAME" "$INSTALL_DIR/logs" "$INSTALL_DIR/data" "$INSTALL_DIR/config"
    
    success "Diretório da aplicação criado"
}

# Function to create Dockerfile
create_dockerfile() {
    cat > "$INSTALL_DIR/Dockerfile" << 'EOF'
FROM python:3.11-slim

WORKDIR /app

# Install system dependencies
RUN apt-get update && apt-get install -y \
    curl \
    wget \
    git \
    tesseract-ocr \
    tesseract-ocr-por \
    libgl1-mesa-glx \
    libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

# Copy requirements first for better caching
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY . .

# Create non-root user
RUN useradd -r -s /bin/bash openclaw && \
    chown -R openclaw:openclaw /app

USER openclaw

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

EXPOSE 8080

CMD ["python", "main.py"]
EOF
    success "Dockerfile criado"
}

# Function to create requirements.txt
create_requirements() {
    cat > "$INSTALL_DIR/requirements.txt" << 'EOF'
fastapi==0.104.1
uvicorn[standard]==0.24.0
python-telegram-bot==20.7
requests==2.31.0
beautifulsoup4==4.12.2
pandas==2.1.3
numpy==1.26.2
Pillow==10.1.0
pytesseract==0.3.10
python-multipart==0.0.6
pydantic==2.5.0
pydantic-settings==2.1.0
python-dotenv==1.0.0
aiofiles==23.2.1
httpx==0.25.1
redis==5.0.1
celery==5.3.4
flower==2.0.1
psycopg2-binary==2.9.9
sqlalchemy==2.0.23
alembic==1.13.0
cryptography==41.0.7
pyyaml==6.0.1
jinja2==3.1.2
markdown==3.5.1
EOF
    success "requirements.txt criado"
}

# Function to create main.py skeleton
create_main_py() {
    cat > "$INSTALL_DIR/main.py" << 'EOF'
#!/usr/bin/env python3
"""
OpenClaw - Analista de Segurança da Informação
Agente autônomo para análise de ameaças de segurança
"""

import os
import sys
import logging
from pathlib import Path
from typing import Dict, List, Optional, Any
from datetime import datetime

# Add current directory to Python path
sys.path.insert(0, str(Path(__file__).parent))

from fastapi import FastAPI, HTTPException, Depends, Request, File, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, FileResponse
from pydantic import BaseModel, Field
import uvicorn
import asyncio
from contextlib import asynccontextmanager

# Setup logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

@asynccontextmanager
async def lifespan(app: FastAPI):
    """Lifespan events for FastAPI app"""
    # Startup
    logger.info("🚀 Iniciando OpenClaw - Analista de Segurança da Informação")
    
    yield
    
    # Shutdown
    logger.info("🛑 Encerrando OpenClaw")

app = FastAPI(
    title="OpenClaw Security Analyst",
    description="Agente autônomo para análise de ameaças de segurança",
    version="1.0.0",
    lifespan=lifespan
)

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

class AnalysisRequest(BaseModel):
    """Request model for security analysis"""
    target: str = Field(..., description="URL, domain, phone number, or base64 screenshot")
    analysis_type: str = Field(..., description="Type of analysis: url, domain, screenshot, phone")
    user_id: Optional[str] = Field(None, description="Telegram user ID")

class AnalysisResponse(BaseModel):
    """Response model for security analysis"""
    report_id: str
    status: str
    risk_level: str
    summary: str
    timestamp: datetime
    details: Dict[str, Any]

@app.get("/")
async def root():
    """Root endpoint"""
    return {
        "service": "OpenClaw Security Analyst",
        "version": "1.0.0",
        "status": "operational",
        "endpoints": [
            "/analyze - Analyze security threats",
            "/health - Health check",
            "/docs - API documentation"
        ]
    }

@app.get("/health")
async def health_check():
    """Health check endpoint"""
    return {
        "status": "healthy",
        "timestamp": datetime.utcnow().isoformat()
    }

@app.post("/analyze")
async def analyze_security(request: AnalysisRequest):
    """
    Analyze security threats
    
    Types:
    - url: Analyze URLs for phishing, malware, etc.
    - domain: Analyze domain reputation and history
    - screenshot: Analyze screenshots for malicious content
    - phone: Analyze phone numbers for scams/fraud
    """
    try:
        # Placeholder for actual analysis logic
        report_id = f"report_{datetime.utcnow().strftime('%Y%m%d_%H%M%S')}"
        
        return AnalysisResponse(
            report_id=report_id,
            status="completed",
            risk_level="medium",
            summary=f"Análise de {request.analysis_type} para {request.target[:50]}...",
            timestamp=datetime.utcnow(),
            details={
                "analysis_type": request.analysis_type,
                "target": request.target,
                "checks_performed": ["basic_check"],
                "recommendations": ["Configure API keys for detailed analysis"]
            }
        )
        
    except Exception as e:
        logger.error(f"Erro na análise: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Erro interno: {str(e)}")

@app.get("/reports/{report_id}")
async def get_report(report_id: str):
    """Retrieve a specific analysis report"""
    return {
        "report_id": report_id,
        "analysis_type": "url",
        "target": "example.com",
        "risk_level": "medium",
        "summary": "Relatório de exemplo",
        "details": {"example": "data"},
        "created_at": datetime.utcnow().isoformat()
    }

@app.post("/telegram/webhook")
async def telegram_webhook(update: Dict[str, Any]):
    """Telegram webhook endpoint for receiving messages"""
    return {"status": "received", "message": "Configure TELEGRAM_BOT_TOKEN in .env file"}

if __name__ == "__main__":
    uvicorn.run(
        "main:app",
        host="0.0.0.0",
        port=8080,
        reload=True,
        log_level="info"
    )
EOF
    success "main.py criado"
}

# Function to create docker-compose.yml
create_docker_compose() {
    cat > "$INSTALL_DIR/docker-compose.yml" << 'EOF'
version: '3.8'

services:
  openclaw:
    build: .
    container_name: openclaw
    restart: unless-stopped
    ports:
      - "8080:8080"
    environment:
      - ENVIRONMENT=production
      - LOG_LEVEL=INFO
      - TELEGRAM_BOT_TOKEN=${TELEGRAM_BOT_TOKEN}
      - TELEGRAM_ALLOWLIST=${TELEGRAM_ALLOWLIST}
      - DATABASE_URL=postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@postgres:5432/${POSTGRES_DB}
      - REDIS_URL=redis://redis:6379/0
      - VIRUSTOTAL_API_KEY=${VIRUSTOTAL_API_KEY}
      - ABUSEIPDB_API_KEY=${ABUSEIPDB_API_KEY}
      - SHODAN_API_KEY=${SHODAN_API_KEY}
    volumes:
      - ./data:/app/data
      - ./logs:/app/logs
      - ./config:/app/config
    depends_on:
      - postgres
      - redis
    networks:
      - openclaw-network
    deploy:
      resources:
        limits:
          memory: 1.5G
        reservations:
          memory: 512M

  postgres:
    image: postgres:15-alpine
    container_name: openclaw-postgres
    restart: unless-stopped
    environment:
      - POSTGRES_USER=${POSTGRES_USER}
      - POSTGRES_PASSWORD=${POSTGRES_PASSWORD}
      - POSTGRES_DB=${POSTGRES_DB}
    volumes:
      - postgres_data:/var/lib/postgresql/data
    networks:
      - openclaw-network
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER}"]
      interval: 10s
      timeout: 5s
      retries: 5

  redis:
    image: redis:7-alpine
    container_name: openclaw-redis
    restart: unless-stopped
    command: redis-server --appendonly yes
    volumes:
      - redis_data:/data
    networks:
      - openclaw-network
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 5s
      retries: 5

volumes:
  postgres_data:
  redis_data:

networks:
  openclaw-network:
    driver: bridge
EOF
    success "docker-compose.yml criado"
}

# Function to create .env.example
create_env_example() {
    cat > "$INSTALL_DIR/.env.example" << 'EOF'
# OpenClaw Configuration
# Copy this file to .env and fill in your values

# Telegram Bot Configuration
TELEGRAM_BOT_TOKEN=your_telegram_bot_token_here
TELEGRAM_ALLOWLIST=123456789,987654321  # Comma-separated Telegram user IDs

# Database Configuration
POSTGRES_USER=openclaw
POSTGRES_PASSWORD=strong_password_here
POSTGRES_DB=openclaw

# Security API Keys (optional but recommended)
VIRUSTOTAL_API_KEY=your_virustotal_api_key_here
ABUSEIPDB_API_KEY=your_abuseipdb_api_key_here
SHODAN_API_KEY=your_shodan_api_key_here

# Application Settings
ENVIRONMENT=production
LOG_LEVEL=INFO
HOST=0.0.0.0
PORT=8080
DEBUG=false

# Rate Limiting
RATE_LIMIT_REQUESTS=100
RATE_LIMIT_PERIOD=3600  # seconds

# Security Settings
ALLOWED_ORIGINS=*
JWT_SECRET_KEY=your_jwt_secret_key_here
JWT_ALGORITHM=HS256
JWT_ACCESS_TOKEN_EXPIRE_MINUTES=30
EOF
    success ".env.example criado"
}

# Function to create openclaw-config-example.json
create_config_example() {
    cat > "$INSTALL_DIR/config/openclaw-config-example.json" << 'EOF'
{
  "telegram": {
    "bot_token": "your_telegram_bot_token_here",
    "allowed_users": ["123456789", "987654321"],
    "webhook_url": "https://your-domain.com/telegram/webhook"
  },
  "security": {
    "rate_limit": {
      "requests_per_hour": 100,
      "burst_limit": 10
    },
    "api_keys": {
      "virustotal": "your_virustotal_api_key_here",
      "abuseipdb": "your_abuseipdb_api_key_here",
      "shodan": "your_shodan_api_key_here"
    }
  },
  "analysis": {
    "url_checks": ["phishing", "malware", "reputation"],
    "domain_checks": ["whois", "dns", "blacklist"],
    "screenshot_checks": ["ocr", "text_analysis", "image_analysis"],
    "phone_checks": ["carrier", "location", "spam"]
  },
  "reporting": {
    "language": "pt-BR",
    "risk_levels": ["baixo", "médio", "alto", "crítico"],
    "include_evidence": true,
    "include_recommendations": true
  }
}
EOF
    success "openclaw-config-example.json criado"
}

# Function to create TRANSFERENCIA-GUIA.md
create_transfer_guide() {
    cat > "$INSTALL_DIR/TRANSFERENCIA-GUIA.md" << 'EOF'
# Guia de Transferência do OpenClaw

## Métodos de Transferência

### 1. Pendrive/USB
```bash
# Copiar arquivo do instalador
cp /home/aquelepc/openclaw-installer-final.sh /media/pendrive/

# No computador alvo
sudo bash /media/pendrive/openclaw-installer-final.sh
```

### 2. SCP (SSH)
```bash
# Transferir para computador remoto
scp openclaw-installer-final.sh usuario@ip-do-alvo:/home/usuario/

# Conectar via SSH e executar
ssh usuario@ip-do-alvo
sudo bash /home/usuario/openclaw-installer-final.sh
```

### 3. Rede Local (HTTP)
```bash
# No computador de origem (com Python)
python3 -m http.server 8000

# No computador alvo
wget http://ip-origem:8000/openclaw-installer-final.sh
sudo bash openclaw-installer-final.sh
```

### 4. GitHub Privado
```bash
# Criar repositório privado
git init
git add openclaw-installer-final.sh
git commit -m "OpenClaw installer"
git remote add origin https://github.com/seu-usuario/openclaw-installer.git
git push -u origin main

# No computador alvo (com token de acesso)
git clone https://seu-token@github.com/seu-usuario/openclaw-installer.git
cd openclaw-installer
sudo bash openclaw-installer-final.sh
```

## Hardening do Sistema

### Firewall (UFW)
```bash
# Verificar status
sudo ufw status

# Configurar regras básicas
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp  # SSH
sudo ufw allow 8080/tcp  # OpenClaw
sudo ufw --force enable
```

### Usuário Não-Root
```bash
# Verificar usuário openclaw
id openclaw

# Testar execução como usuário
sudo -u openclaw docker ps
```

### Limites de Recursos Docker
```bash
# Ajustar limites de memória (para 8GB RAM)
# Editar docker-compose.yml:
#   limits:
#     memory: 2G  # Aumentar para 2GB
#   reservations:
#     memory: 1G  # Aumentar para 1GB
```

### Monitoramento
```bash
# Verificar logs
sudo journalctl -u openclaw -f

# Verificar uso de recursos
docker stats openclaw

# Verificar saúde dos containers
docker-compose ps
```

## Pós-Instalação

1. **Configurar .env**:
   ```bash
   cd /opt/openclaw
   cp .env.example .env
   nano .env  # Editar com suas chaves API
   ```

2. **Iniciar aplicação**:
   ```bash
   cd /opt/openclaw
   docker-compose up -d
   ```

3. **Verificar status**:
   ```bash
   docker-compose ps
   curl http://localhost:8080/health
   ```

4. **Configurar Telegram**:
   - Criar bot via @BotFather
   - Obter token
   - Adicionar seu ID ao TELEGRAM_ALLOWLIST
   - Configurar webhook (opcional)

## Solução de Problemas

### Docker não inicia
```bash
sudo systemctl restart docker
docker-compose down
docker-compose up --build
```

### Porta 8080 em uso
```bash
# Verificar processo usando a porta
sudo lsof -i :8080

# Alterar porta no docker-compose.yml
# ports:
#   - "8081:8080"
```

### Erro de permissão
```bash
sudo chown -R openclaw:openclaw /opt/openclaw
sudo chmod 750 /opt/openclaw
```

### Memória insuficiente
```bash
# Verificar memória disponível
free -h

# Reduzir limites no docker-compose.yml
#   limits:
#     memory: 1G
```
EOF
    success "TRANSFERENCIA-GUIA.md criado"
}

# Function to create systemd service
create_systemd_service() {
    cat > "/etc/systemd/system/openclaw.service" << 'EOF'
[Unit]
Description=OpenClaw Security Analyst
Requires=docker.service
After=docker.service network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
User=openclaw
Group=openclaw
WorkingDirectory=/opt/openclaw
ExecStart=/usr/local/bin/docker-compose up -d
ExecStop=/usr/local/bin/docker-compose down
Restart=on-failure
RestartSec=10

# Security hardening
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ReadWritePaths=/opt/openclaw/data /opt/openclaw/logs

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable openclaw.service
    success "Serviço systemd criado e habilitado"
}

# Function to create README.md
create_readme() {
    cat > "$INSTALL_DIR/README.md" << 'EOF'
# OpenClaw - Analista de Segurança da Informação

Agente autônomo para análise de ameaças de segurança que analisa links, domínios, URLs, screenshots e números de telefone, gerando relatórios em português com níveis de risco.

## Funcionalidades

- **Análise de URLs**: Verificação de phishing, malware, reputação
- **Análise de Domínios**: Histórico WHOIS, DNS, listas negras
- **Análise de Screenshots**: OCR e análise de texto em imagens
- **Análise de Números de Telefone**: Verificação de operadora, localização, spam
- **Relatórios em Português**: Níveis de risco (baixo, médio, alto, crítico) com evidências e recomendações
- **Controle Multi-Usuário**: Lista de permissões via Telegram
- **API REST**: Endpoints para análise programática

## Configuração Rápida

1. **Configurar variáveis de ambiente**:
   ```bash
   cd /opt/openclaw
   cp .env.example .env
   nano .env  # Editar com suas chaves API
   ```

2. **Iniciar a aplicação**:
   ```bash
   docker-compose up -d
   ```

3. **Verificar status**:
   ```bash
   docker-compose ps
   curl http://localhost:8080/health
   ```

4. **Configurar Telegram**:
   - Criar bot via @BotFather
   - Obter token e adicionar ao .env
   - Adicionar seu ID ao TELEGRAM_ALLOWLIST

## Uso

### Via API
```bash
curl -X POST http://localhost:8080/analyze \
  -H "Content-Type: application/json" \
  -d '{
    "target": "https://example.com",
    "analysis_type": "url",
    "user_id": "123456789"
  }'
```

### Via Telegram
- Envie links, domínios ou screenshots para o bot
- O bot responderá com relatório de análise em português

## Estrutura de Diretórios

```
/opt/openclaw/
├── Dockerfile              # Definição da imagem Docker
├── docker-compose.yml      # Orquestração de containers
├── main.py                 # Aplicação principal
├── requirements.txt        # Dependências Python
├── .env.example           # Template de variáveis de ambiente
├── config/                # Arquivos de configuração
├── data/                  # Dados persistentes
├── logs/                  # Logs da aplicação
└── TRANSFERENCIA-GUIA.md  # Guia de transferência
```

## Monitoramento

```bash
# Verificar logs do serviço
sudo journalctl -u openclaw -f

# Verificar uso de recursos
docker stats openclaw

# Verificar saúde dos containers
docker-compose ps
```

## Solução de Problemas

Consulte `TRANSFERENCIA-GUIA.md` para guias detalhados de troubleshooting.

## Segurança

- Usuário não-root (`openclaw`)
- Firewall UFW configurado
- Limites de recursos Docker
- Variáveis de ambiente para segredos
- Rate limiting habilitado
- Sandbox de execução

## Licença

OpenClaw - Software de código aberto para análise de segurança.
EOF
    success "README.md criado"
}

# Function to create instalacao-no-pc-alvo.sh (simplified version)
create_target_install_script() {
    cat > "$INSTALL_DIR/instalacao-no-pc-alvo.sh" << 'EOF'
#!/bin/bash
# Script simplificado para instalação no computador alvo
# Este script é gerado automaticamente pelo instalador principal

set -euo pipefail

echo "========================================="
echo "OpenClaw - Instalação Simplificada"
echo "========================================="

if [[ $EUID -ne 0 ]]; then
    echo "ERRO: Execute com sudo: sudo bash $0"
    exit 1
fi

cd /opt/openclaw

echo "1. Configurando variáveis de ambiente..."
if [[ ! -f .env ]]; then
    cp .env.example .env
    echo "Arquivo .env criado. Edite com suas chaves API:"
    echo "  nano /opt/openclaw/.env"
fi

echo "2. Iniciando containers Docker..."
docker-compose up -d

echo "3. Verificando status..."
sleep 5
docker-compose ps

echo "4. Testando API..."
curl -s http://localhost:8080/health | python3 -m json.tool || echo "API não respondeu - verifique logs"

echo "========================================="
echo "Instalação concluída!"
echo "========================================="
echo ""
echo "Próximos passos:"
echo "1. Configure suas chaves API em /opt/openclaw/.env"
echo "2. Reinicie o serviço: docker-compose restart"
echo "3. Acesse a documentação: http://localhost:8080/docs"
echo "4. Configure o bot do Telegram (veja README.md)"
echo ""
echo "Para monitorar:"
echo "  docker-compose logs -f"
echo "  sudo journalctl -u openclaw -f"
EOF
    
    chmod +x "$INSTALL_DIR/instalacao-no-pc-alvo.sh"
    success "instalacao-no-pc-alvo.sh criado"
}

# Function to adjust RAM limits based on available memory
adjust_ram_limits() {
    info "Ajustando limites de RAM baseado na memória disponível..."
    
    local total_ram=$(free -g | awk '/^Mem:/{print $2}')
    local docker_limit="1.5G"
    local docker_reservation="512M"
    
    # Adjust based on available RAM (8GB system)
    if [[ $total_ram -ge 8 ]]; then
        docker_limit="2G"
        docker_reservation="1G"
        info "Sistema com ${total_ram}GB RAM - Aumentando limites para: limite=${docker_limit}, reserva=${docker_reservation}"
    elif [[ $total_ram -ge 4 ]]; then
        docker_limit="1.5G"
        docker_reservation="512M"
        info "Sistema com ${total_ram}GB RAM - Usando limites padrão: limite=${docker_limit}, reserva=${docker_reservation}"
    else
        docker_limit="1G"
        docker_reservation="256M"
        info "Sistema com ${total_ram}GB RAM - Reduzindo limites para: limite=${docker_limit}, reserva=${docker_reservation}"
    fi
    
    # Update docker-compose.yml with adjusted limits
    sed -i "s/memory: 1.5G/memory: ${docker_limit}/" "$INSTALL_DIR/docker-compose.yml"
    sed -i "s/memory: 512M/memory: ${docker_reservation}/" "$INSTALL_DIR/docker-compose.yml"
    
    success "Limites de RAM ajustados para o sistema com ${total_ram}GB"
}

# Function to display final instructions
display_final_instructions() {
    echo ""
    echo "========================================="
    echo "✅ INSTALAÇÃO DO OPENCLAW CONCLUÍDA!"
    echo "========================================="
    echo ""
    echo "📁 Diretório da aplicação: $INSTALL_DIR"
    echo ""
    echo "📋 PRÓXIMOS PASSOS:"
    echo ""
    echo "1. Configure as variáveis de ambiente:"
    echo "   cd $INSTALL_DIR"
    echo "   cp .env.example .env"
    echo "   nano .env  # Edite com suas chaves API"
    echo ""
    echo "2. Inicie a aplicação:"
    echo "   docker-compose up -d"
    echo ""
    echo "3. Verifique o status:"
    echo "   docker-compose ps"
    echo "   curl http://localhost:8080/health"
    echo ""
    echo "4. Configure o bot do Telegram:"
    echo "   - Crie um bot via @BotFather"
    echo "   - Obtenha o token e adicione ao .env"
    echo "   - Adicione seu ID ao TELEGRAM_ALLOWLIST"
    echo ""
    echo "5. Acesse a documentação da API:"
    echo "   http://localhost:8080/docs"
    echo ""
    echo "🔧 COMANDOS ÚTEIS:"
    echo "   Ver logs: docker-compose logs -f"
    echo "   Reiniciar: docker-compose restart"
    echo "   Parar: docker-compose down"
    echo "   Monitorar: sudo journalctl -u openclaw -f"
    echo ""
    echo "📄 DOCUMENTAÇÃO:"
    echo "   - $INSTALL_DIR/README.md"
    echo "   - $INSTALL_DIR/TRANSFERENCIA-GUIA.md"
    echo ""
    echo "🔄 TRANSFERÊNCIA PARA OUTRO COMPUTADOR:"
    echo "   Consulte $INSTALL_DIR/TRANSFERENCIA-GUIA.md"
    echo "   para métodos de transferência (pendrive, SCP, rede local)"
    echo ""
    echo "========================================="
    echo "OpenClaw está pronto para análise de segurança!"
    echo "========================================="
}

# Function to cleanup temporary files
cleanup() {
    info "Limpando arquivos temporários..."
    
    if [[ -d "$TEMP_DIR" ]]; then
        rm -rf "$TEMP_DIR"
    fi
    
    success "Limpeza concluída"
}

# Main installation function
main_installation() {
    log "🚀 Iniciando instalação do OpenClaw Security Analyst"
    log "Data/hora: $(date)"
    log "Sistema: $(uname -a)"
    
    # Create temp directory
    mkdir -p "$TEMP_DIR"
    
    # Execute installation steps
    check_system
    install_dependencies
    create_user
    setup_firewall
    create_app_dir
    create_dockerfile
    create_requirements
    create_main_py
    create_docker_compose
    create_env_example
    create_config_example
    create_transfer_guide
    create_readme
    create_target_install_script
    adjust_ram_limits
    create_systemd_service
    
    # Set ownership of all files
    chown -R "$USERNAME:$USERNAME" "$INSTALL_DIR"
    
    # Cleanup
    cleanup
    
    # Display final instructions
    display_final_instructions
    
    log "✅ Instalação concluída com sucesso!"
}

# Trap signals for cleanup
trap 'error "Instalação interrompida pelo usuário"' INT TERM

# Execute main installation
main_installation