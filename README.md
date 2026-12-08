# GOROS

**Generator Of Randomness, Open Source**

*Playing with randomness, promising nothing.*

```
  ██████ ██    ██ ███████ ██████  ██████  
 ██      ██    ██ ██      ██   ██ ██   ██ 
 ██      ██    ██ █████   ██████  ██████  
 ██      ██    ██ ██      ██   ██ ██   ██ 
  ██████  ██████  ███████ ██   ██ ██   ██ 
```

**Generator Of Randomness, Open Source  v0.1.1**  
*Playing with randomness, promising nothing.*

**Aviso: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.**

---

## Por que "Generator Of Randomness"?

O nome é uma brincadeira honesta: o GOROS **brinca com a aleatoriedade**, mede padrões históricos e calcula "índices de aderência ao histórico" — mas **nunca promete acertos**. Todo sorteio da Mega-Sena é independente e equiprovável; nenhuma análise estatística muda isso. O projeto existe para diversão, aprendizado de combinatória/estatística e demonstração de que *padrões no passado não preveem o futuro*.

---

## 📦 Instalação e Atualização no Android (Termux)

### 📱 Instalação Inicial (Comando Único)
Para instalar e executar diretamente no seu Android via Termux:

```bash
pkg update && pkg install -y rust build-essential git && git clone https://github.com/HonoravelMacho/goros && cd goros && cargo install --path . && goros
```

### 🔄 Como Atualizar (Termux)
Para atualizar para a versão mais recente diretamente no Termux:

```bash
cd goros && git pull origin main && cargo install --path . && goros
```

> **Nota sobre Performance no Android (Termux):** Ao gerar o **Top 50 de 6 números** (Opção 3 do menu), o GOROS enumera e avalia **50.063.860 combinações** C(60,6). Em processadores móveis (ARM), isso pode levar de alguns minutos até pouco mais de 10 minutos dependendo do seu aparelho. A barra de progresso indicará o andamento. Se inserir poucos sorteios (ex: 10), a calibração funciona perfeitamente, mas a enumeração completa das 50 milhões de combinações ainda processa todo o espaço amostral da Mega-Sena.

---

### 🐧 Linux (x86_64 / ARM64)

**Binário genérico (Musl):**
```bash
tar xzf goros-v0.1.0-x86_64-unknown-linux-musl.tar.gz
./goros
```

**Debian / Ubuntu / Mint (.deb):**
```bash
sudo dpkg -i goros-v0.1.0-x86_64-linux-gnu.deb
goros
```

**Fedora / openSUSE / RHEL (.rpm):**
```bash
sudo rpm -i goros-v0.1.0-x86_64-linux-gnu.rpm
goros
```

---

### 🪟 Windows (x86_64)
1. Baixe o arquivo `goros-v0.1.0-x86_64-pc-windows-msvc.zip` na aba **Releases** do repositório.
2. Extraia o executável `goros.exe`.
3. Abra o Prompt de Comando ou PowerShell na pasta e execute:
   ```cmd
   goros.exe
   ```

---

### 🍏 macOS e Outras Plataformas (via Cargo / Código-fonte)
Certifique-se de ter o Rust instalado ([rustup.rs](https://rustup.rs/)):
```bash
git clone https://github.com/HonoravelMacho/goros
cd goros
cargo install --path .
goros
```

---

## 🎮 Uso

### Menu interativo (padrão)
```bash
goros
```
Abre o menu numerado com todas as opções.

### Linha de comando (para scripts)
```bash
# Gera Top 50 de 6 números a partir de CSV
goros --arquivo sorteios.csv --tamanho 6 --top 50 --saida palpites.txt

# Gera Top 50 de 7 números
goros --arquivo sorteios.csv --tamanho 7 --top 50

# Fixar semente para reprodutibilidade
goros --arquivo sorteios.csv --semente 42

# Desativar cores
goros --sem-cor --arquivo sorteios.csv
```

### Formato do CSV
Um concurso por linha, 6 números separados por vírgula, espaço ou ponto e vírgula:
```csv
01, 05, 12, 23, 45, 59
03 07 14 28 39 52
10;15;20;25;30;35
```

### Opções completas
```
GOROS - Generator Of Randomness, Open Source
Playing with randomness, promising nothing.

Laboratório offline de estatística e combinatória para sequências da Mega-Sena.
Gera um Top 50 de palpites de 6 ou 7 números por aderência ao histórico e
mede, com backtest, se isso supera o acaso (spoiler: não supera).

USO:
    goros [OPÇÕES]

OPÇÕES:
    -h, --help              Mostra esta ajuda
    -V, --version           Mostra a versão
        --sem-cor           Desativa cores
        --semente <N>       Fixa a semente aleatória
        --arquivo <CSV>     Carrega sorteios e roda sem menu
        --tamanho <6|7>     Quantidade de números do palpite
        --top <N>           Quantidade de resultados (padrão 50)
        --saida <ARQUIVO>   Salva o resultado em arquivo

Sem argumentos, abre o menu interativo.
Licença MIT. Todo sorteio é aleatório; nenhum método muda isso.
```

---

## 🧪 Funcionalidades

| Feature | Descrição |
|---------|-----------|
| **Enumeração completa (6 números)** | Testa todas as 50.063.860 combinações C(60,6) |
| **Busca heurística (7 números)** | Baseada nas melhores sub-combinações de 6 + diversidade |
| **17 Features combinatórias** | Dezenas, paridade, soma, primos, Fibonacci, Markov, etc. |
| **Distribuições teóricas exatas** | Cada feature tem probabilidade calculada por contagem |
| **Backtest estatístico** | Compara modelo vs baseline aleatório (qui-quadrado, binomial) |
| **Diversificação do Top 50** | Limite de interseção máxima (distância de Hamming) |
| **Barra de progresso real** | Contador atômico, ETA por média móvel, 1 linha só |
| **Multiplataforma** | Linux, Windows, Termux (aarch64), binário único |

---

## 📊 Features implementadas

### Distribuição
- Perfil de dezenas (faixas 01-09, 10-19, ..., 50-60)
- Pares/Ímpares
- Baixos/Altos (1-30 vs 31-60)
- Terminações repetidas

### Soma e forma
- Soma total (distribuição ~Normal)
- Amplitude (máx - mín)
- Gaps e entropia
- Consecutivos
- Progressões aritméticas
- Simetria n ↔ 61-n

### Teoria dos números
- Primos (17 em 1-60)
- Múltiplos de 3, 5, 7
- Números de Fibonacci (9 em 1-60)
- Quadrados perfeitos (7 em 1-60)
- Raiz digital da soma

### Histórico
- Frequência e atraso por número
- Janelas móveis
- Repetidos do concurso anterior (hipergeométrica)
- Co-ocorrência de pares e trincas
- Cadeia de Markov entre concursos

---

## 🔬 Honestidade Matemática

O GOROS **não prevê** resultados futuros. Ele calcula um **"índice de aderência ao histórico"** — o quão semelhante uma combinação é aos padrões observados no passado.

O backtest roda o modelo contra um **baseline aleatório** e imprime **p-valores**:
- **p > 0.05**: Modelo não supera o acaso (resultado esperado)
- **p < 0.05**: Diferença estatisticamente significativa (pode ser flutuação aleatória)

> **Spoiler**: Em sorteios verdadeiramente aleatórios, o modelo **não supera o acaso** consistentemente. O GOROS é um laboratório, não um oráculo.

---

## 🏗️ Arquitetura

```
src/
├── main.rs          # Entry point, CLI
├── lib.rs           # Core types, config, banner
├── models.rs        # Draw, Combination6/7, History, RankedGuess
├── combinatorics.rs # Rank/unrank, binomial, work splitting
├── features.rs      # 17 Features + chi-square tests
├── score.rs         # Scorer, z-score normalization, TopN heap
├── engine.rs        # Parallel generation (rayon)
├── backtest.rs      # Walk-forward, statistical tests
├── progress.rs      # Single-line progress bar
├── report.rs        # Tables, CSV/TXT export
├── input.rs         # CSV loading, manual entry
└── menu.rs          # Interactive menu
```

**Tecnologias**: Rust 2021, `rayon` (paralelismo), `clap` (CLI), `indicatif` (progress), `serde` (serialização), `prettytable-rs` (tabelas).

---

## 🚀 Lançando nova versão

```bash
# Atualize versão em Cargo.toml
# Commit e tag:
git tag vX.Y.Z
git push --tags

# O workflow release.yml fará o build multiplataforma
# e criará a Release no GitHub automaticamente.
```

---

## 📄 Licença

MIT License - veja [LICENSE](LICENSE)

```
Copyright (c) 2024 Tiago Rabelo da Silva

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
```

---

**GOROS** — *Generator Of Randomness, Open Source*  
*Playing with randomness, promising nothing.*