# Build script for GOROS - Windows PowerShell
# Compila e instala o binário

Write-Host "🔨 Building GOROS..." -ForegroundColor Cyan
Write-Host "====================" -ForegroundColor Cyan

# Verifica se Rust está instalado
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    Write-Host "❌ Rust não encontrado. Instale em https://rustup.rs/" -ForegroundColor Red
    exit 1
}

# Compila em modo release
Write-Host "📦 Compilando release..." -ForegroundColor Yellow
cargo build --release

# Verifica se binário foi criado
$binary = "target\release\goros.exe"
if (-not (Test-Path $binary)) {
    Write-Host "❌ Binário não encontrado em $binary" -ForegroundColor Red
    exit 1
}

Write-Host "✅ Binário criado: $binary" -ForegroundColor Green

# Testa se roda
Write-Host "🧪 Testando binário..." -ForegroundColor Yellow
& $binary --version

# Instala localmente (opcional)
if ($args[0] -eq "--install") {
    Write-Host "📥 Instalando via cargo install..." -ForegroundColor Yellow
    cargo install --path . --force
    Write-Host "✅ Instalado! Use 'goros' em qualquer terminal." -ForegroundColor Green
}

Write-Host ""
Write-Host "🎉 Build concluído com sucesso!" -ForegroundColor Cyan
Write-Host "   Binário: $binary" -ForegroundColor White
Write-Host "   Execute: .\$binary" -ForegroundColor White