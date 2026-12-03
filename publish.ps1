# Script de publicação inicial para GOROS - Windows PowerShell
# Inicializa git, cria repositório no GitHub, faz primeiro commit e tag v0.1.0

$GITHUB_USER = "HonoravelMacho"
$GITHUB_REPO = "goros"
$REPO_URL = "https://github.com/$GITHUB_USER/$GITHUB_REPO"
$AUTHOR = "Tiago Rabelo da Silva"

Write-Host "🚀 Publicação inicial do GOROS" -ForegroundColor Cyan
Write-Host "===============================" -ForegroundColor Cyan
Write-Host "Usuário: $GITHUB_USER" -ForegroundColor White
Write-Host "Repositório: $GITHUB_REPO" -ForegroundColor White
Write-Host "Autor: $AUTHOR" -ForegroundColor White
Write-Host ""

# Verifica se gh CLI está instalado
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Host "❌ GitHub CLI (gh) não encontrado." -ForegroundColor Red
    Write-Host "   Instale: https://cli.github.com/" -ForegroundColor Yellow
    Write-Host "   Ou faça login manual: gh auth login" -ForegroundColor Yellow
    exit 1
}

# Verifica autenticação
if (-not (gh auth status 2>$null)) {
    Write-Host "🔐 Não autenticado no GitHub. Fazendo login..." -ForegroundColor Yellow
    gh auth login
}

# Inicializa git se necessário
if (-not (Test-Path ".git")) {
    Write-Host "📁 Inicializando repositório git..." -ForegroundColor Yellow
    git init
    git branch -M main
}

# Configura autor
git config user.name "$AUTHOR"
git config user.email "tiago@exemplo.com"

# Verifica se repositório remoto existe
if (-not (git remote get-url origin 2>$null)) {
    Write-Host "🔗 Adicionando remote origin..." -ForegroundColor Yellow
    git remote add origin $REPO_URL
}

# Cria .gitignore se não existir
if (-not (Test-Path ".gitignore")) {
    @"
/target
**/*.rs.bk
Cargo.lock
*.swp
*.tmp
.DS_Store
*.log
"@ | Out-File -Encoding utf8 .gitignore
}

# Adiciona todos os arquivos
Write-Host "📦 Adicionando arquivos..." -ForegroundColor Yellow
git add .

# Commit inicial
Write-Host "💾 Fazendo commit inicial..." -ForegroundColor Yellow
git commit -m "feat: initial commit - GOROS v0.1.0

Generator Of Randomness, Open Source
Playing with randomness, promising nothing.

- CLI interativo para análise estatística da Mega-Sena
- Enumeração paralela de 50M combinações (6 números)
- Busca heurística para 386M combinações (7 números)
- 17 features combinatórias com distribuições teóricas exatas
- Backtest com baseline aleatório e testes estatísticos
- Barra de progresso horizontal em tempo real
- Suporte Linux, Windows, Termux (aarch64)
- Binário único, sem dependências de sistema" 2>$null || $true

# Push para GitHub
Write-Host "⬆️  Enviando para GitHub..." -ForegroundColor Yellow
git push -u origin main

# Cria tag v0.1.0
Write-Host "🏷️  Criando tag v0.1.0..." -ForegroundColor Yellow
git tag -a v0.1.0 -m "GOROS v0.1.0 - Initial release

Generator Of Randomness, Open Source
Playing with randomness, promising nothing."

# Push da tag
Write-Host "⬆️  Enviando tag..." -ForegroundColor Yellow
git push origin v0.1.0

Write-Host ""
Write-Host "✅ Publicação concluída!" -ForegroundColor Green
Write-Host "   Repositório: $REPO_URL" -ForegroundColor White
Write-Host "   Tag: v0.1.0" -ForegroundColor White
Write-Host ""
Write-Host "📦 Para criar uma release, o workflow release.yml será disparado automaticamente." -ForegroundColor Cyan
Write-Host "   Ou execute manualmente: gh workflow run release.yml" -ForegroundColor Cyan