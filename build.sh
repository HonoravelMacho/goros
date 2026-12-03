#!/bin/bash
# Build script for GOROS - Linux/Termux
# Compila e instala o binário

set -e

echo "🔨 Building GOROS..."
echo "===================="

# Verifica se Rust está instalado
if ! command -v cargo &> /dev/null; then
    echo "❌ Rust não encontrado. Instale em https://rustup.rs/"
    exit 1
fi

# Compila em modo release
echo "📦 Compilando release..."
cargo build --release

# Verifica se binário foi criado
BINARY="target/release/goros"
if [ ! -f "$BINARY" ]; then
    echo "❌ Binário não encontrado em $BINARY"
    exit 1
fi

echo "✅ Binário criado: $BINARY"

# Testa se roda
echo "🧪 Testando binário..."
"$BINARY" --version

# Instala localmente (opcional)
if [ "$1" = "--install" ]; then
    echo "📥 Instalando via cargo install..."
    cargo install --path . --force
    echo "✅ Instalado! Use 'goros' em qualquer terminal."
fi

echo ""
echo "🎉 Build concluído com sucesso!"
echo "   Binário: $BINARY"
echo "   Execute: ./$BINARY"