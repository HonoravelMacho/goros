#!/bin/bash
# Script de publicação inicial para GOROS
# Inicializa git, cria repositório no GitHub, faz primeiro commit e tag v0.1.0

set -e

GITHUB_USER="HonoravelMacho"
GITHUB_REPO="goros"
REPO_URL="https://github.com/$GITHUB_USER/$GITHUB_REPO"
AUTHOR="Tiago Rabelo da Silva"

echo "🚀 Publicação inicial do GOROS"
echo "==============================="
echo "Usuário: $GITHUB_USER"
echo "Repositório: $GITHUB_REPO"
echo "Autor: $AUTHOR"
echo ""

# Verifica se gh CLI está instalado
if ! command -v gh &> /dev/null; then
    echo "❌ GitHub CLI (gh) não encontrado."
    echo "   Instale: https://cli.github.com/"
    echo "   Ou faça login manual: gh auth login"
    exit 1
fi

# Verifica autenticação
if ! gh auth status &> /dev/null; then
    echo "🔐 Não autenticado no GitHub. Fazendo login..."
    gh auth login
fi

# Inicializa git se necessário
if [ ! -d ".git" ]; then
    echo "📁 Inicializando repositório git..."
    git init
    git branch -M main
fi

# Configura autor
git config user.name "$AUTHOR"
git config user.email "tiago@exemplo.com"

# Verifica se repositório remoto existe
if ! git remote get-url origin &> /dev/null; then
    echo "🔗 Adicionando remote origin..."
    git remote add origin "$REPO_URL"
fi

# Cria .gitignore se não existir
if [ ! -f ".gitignore" ]; then
    cat > .gitignore << 'EOF'
/target
**/*.rs.bk
Cargo.lock
*.swp
*.tmp
.DS_Store
*.log
EOF
fi

# Adiciona todos os arquivos
echo "📦 Adicionando arquivos..."
git add .

# Commit inicial
echo "💾 Fazendo commit inicial..."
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
- Binário único, sem dependências de sistema" || true

# Push para GitHub
echo "⬆️  Enviando para GitHub..."
git push -u origin main

# Cria tag v0.1.0
echo "🏷️  Criando tag v0.1.0..."
git tag -a v0.1.0 -m "GOROS v0.1.0 - Initial release

Generator Of Randomness, Open Source
Playing with randomness, promising nothing."

# Push da tag
echo "⬆️  Enviando tag..."
git push origin v0.1.0

echo ""
echo "✅ Publicação concluída!"
echo "   Repositório: $REPO_URL"
echo "   Tag: v0.1.0"
echo ""
echo "📦 Para criar uma release, o workflow release.yml será disparado automaticamente."
echo "   Ou execute manualmente: gh workflow run release.yml"