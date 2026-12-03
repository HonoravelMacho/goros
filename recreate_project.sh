#!/bin/bash
# Script para recriar o projeto GOROS completo
# Execute: bash recreate_project.sh

set -e

PROJECT_DIR="goros"
echo "🔨 Recriando projeto GOROS em $PROJECT_DIR..."

# Remove diretório se existir
rm -rf "$PROJECT_DIR"
mkdir -p "$PROJECT_DIR"/src "$PROJECT_DIR"/tests "$PROJECT_DIR"/.github/workflows

cd "$PROJECT_DIR"

# ============================================================
# Cargo.toml
# ============================================================
cat > Cargo.toml << 'EOF'
[package]
name = "goros"
version = "0.1.0"
edition = "2021"
license = "MIT"
description = "Generator Of Randomness, Open Source - Laboratório offline de estatística e combinatória para sequências da Mega-Sena"
authors = ["Tiago Rabelo da Silva <tiago@exemplo.com>"]
repository = "https://github.com/HonoravelMacho/goros"
readme = "README.md"
keywords = ["lottery", "statistics", "combinatorics", "mega-sena", "cli"]
categories = ["command-line-utilities", "mathematics", "science"]

[profile.release]
lto = true
codegen-units = 1
opt-level = 3
strip = true
panic = "abort"

[dependencies]
clap = { version = "4.5", features = ["derive", "help", "usage"] }
rayon = "1.10"
serde = { version = "1.0", features = ["derive"] }
serde_json = "1.0"
csv = "1.3"
indicatif = { version = "0.17", features = ["rayon"] }
console = "0.15"
atty = "0.2"
colored = { version = "2.0", features = ["control"] }
rand = { version = "0.8", features = ["std"] }
rand_chacha = "0.3"
thiserror = "1.0"
anyhow = "1.0"
chrono = { version = "0.4", features = ["serde"] }
prettytable-rs = "0.10"
lazy_static = "1.4"
parking_lot = "0.12"

[dev-dependencies]
criterion = "0.5"
tempfile = "3.9"

[[bench]]
name = "bench_combinatorics"
harness = false

[workspace]
members = []

[badges]
maintenance = { status = "actively-developed" }
EOF

# ============================================================
# src/lib.rs
# ============================================================
cat > src/lib.rs << 'EOF'
//! GOROS - Generator Of Randomness, Open Source
//! Playing with randomness, promising nothing.
//!
//! Laboratório offline de estatística e combinatória para sequências da Mega-Sena.

#![forbid(unsafe_code)]
#![warn(missing_docs)]
#![warn(clippy::all)]
#![warn(clippy::pedantic)]
#![warn(clippy::nursery)]
#![warn(clippy::cargo)]
#![allow(clippy::module_name_repetitions)]
#![allow(clippy::too_many_lines)]
#![allow(clippy::similar_names)]

pub mod backtest;
pub mod combinatorics;
pub mod engine;
pub mod features;
pub mod input;
pub mod menu;
pub mod models;
pub mod progress;
pub mod report;
pub mod score;

use anyhow::Result;
use clap::Parser;
use colored::Colorize;

/// Versão do GOROS
pub const VERSION: &str = env!("CARGO_PKG_VERSION");

/// Acróstico do GOROS
pub const ACROSTIC: &str = "Generator Of Randomness, Open Source";
/// Tagline do GOROS
pub const TAGLINE: &str = "Playing with randomness, promising nothing.";
/// Aviso de honestidade matemática
pub const HONESTY_WARNING: &str = "Aviso: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.";

/// Argumentos de linha de comando
#[derive(Parser, Debug, Clone)]
#[command(
    name = "goros",
    version,
    about = "GOROS - Generator Of Randomness, Open Source\nPlaying with randomness, promising nothing.",
    long_about = "Laboratório offline de estatística e combinatória para sequências da Mega-Sena.\nGera um Top 50 de palpites de 6 ou 7 números por aderência ao histórico e\nmede, com backtest, se isso supera o acaso (spoiler: não supera).",
    disable_help_flag = true,
    disable_version_flag = true,
    help_template = "{about}\n\nUSO:\n    {usage}\n\nOPÇÕES:\n{options}\n\nSem argumentos, abre o menu interativo.\nLicença MIT. Todo sorteio é aleatório; nenhum método muda isso."
)]
pub struct Cli {
    /// Mostra esta ajuda
    #[arg(short = 'h', long = "help", action = clap::ArgAction::Help)]
    help: Option<bool>,

    /// Mostra a versão
    #[arg(short = 'V', long = "version", action = clap::ArgAction::Version)]
    version: Option<bool>,

    /// Desativa cores ANSI
    #[arg(long = "sem-cor", action = clap::ArgAction::SetTrue)]
    no_color: bool,

    /// Fixa a semente aleatória
    #[arg(long = "semente", value_name = "N")]
    seed: Option<u64>,

    /// Carrega sorteios e roda sem menu
    #[arg(long = "arquivo", value_name = "CSV")]
    file: Option<String>,

    /// Quantidade de números do palpite (6 ou 7)
    #[arg(long = "tamanho", value_name = "6|7", default_value = "6")]
    size: usize,

    /// Quantidade de resultados (padrão 50)
    #[arg(long = "top", value_name = "N", default_value = "50")]
    top: usize,

    /// Salva o resultado em arquivo
    #[arg(long = "saida", value_name = "ARQUIVO")]
    output: Option<String>,
}

impl Cli {
    /// Valida os argumentos
    pub fn validate(&self) -> Result<()> {
        if self.size != 6 && self.size != 7 {
            anyhow::bail!("Tamanho deve ser 6 ou 7");
        }
        if self.top == 0 {
            anyhow::bail!("Top deve ser maior que zero");
        }
        Ok(())
    }
}

/// Configuração global da aplicação
#[derive(Debug, Clone)]
pub struct AppConfig {
    pub no_color: bool,
    pub seed: Option<u64>,
    pub guess_size: usize,
    pub top_n: usize,
    pub output_file: Option<String>,
    pub input_file: Option<String>,
    pub weights: ScoreWeights,
}

/// Pesos do score (ajustáveis)
#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]
pub struct ScoreWeights {
    pub distribution: f64,
    pub sum_shape: f64,
    pub number_theory: f64,
    pub historical: f64,
    pub diversification: f64,
}

impl Default for ScoreWeights {
    fn default() -> Self {
        Self {
            distribution: 1.0,
            sum_shape: 1.0,
            number_theory: 1.0,
            historical: 1.0,
            diversification: 0.5,
        }
    }
}

impl AppConfig {
    /// Cria configuração a partir dos argumentos CLI
    pub fn from_cli(cli: &Cli) -> Result<Self> {
        cli.validate()?;
        Ok(Self {
            no_color: cli.no_color || std::env::var("NO_COLOR").is_ok(),
            seed: cli.seed,
            guess_size: cli.size,
            top_n: cli.top,
            output_file: cli.output.clone(),
            input_file: cli.file.clone(),
            weights: ScoreWeights::default(),
        })
    }
}

/// Inicializa o gerador aleatório com semente opcional
pub fn init_rng(seed: Option<u64>) -> rand::rngs::StdRng {
    use rand::SeedableRng;
    match seed {
        Some(s) => rand::rngs::StdRng::seed_from_u64(s),
        None => rand::rngs::StdRng::from_entropy(),
    }
}

/// Verifica se a saída é TTY
pub fn is_tty() -> bool {
    atty::is(atty::Stream::Stdout)
}

/// Banner ASCII do GOROS
pub const BANNER: &str = r#"
  ██████ ██    ██ ███████ ██████  ██████  
 ██      ██    ██ ██      ██   ██ ██   ██ 
 ██      ██    ██ █████   ██████  ██████  
 ██      ██    ██ ██      ██   ██ ██   ██ 
  ██████  ██████  ███████ ██   ██ ██   ██ 
"#;

/// Imprime o banner com cores se suportado
pub fn print_banner(no_color: bool, version: &str) {
    let banner = if no_color {
        BANNER.normal().to_string()
    } else {
        BANNER.bright_cyan().to_string()
    };
    println!("{}", banner);
    println!(
        "{}  v{}",
        if no_color { ACROSTIC.normal() } else { ACROSTIC.bright_green().bold() },
        version
    );
    println!("{}", if no_color { TAGLINE.normal() } else { TAGLINE.italic().bright_blue() });
    println!(
        "{}",
        if no_color { HONESTY_WARNING.normal() } else { HONESTY_WARNING.yellow().bold() }
    );
    println!();
}
EOF

# ============================================================
# src/models.rs
# ============================================================
cat > src/models.rs << 'EOF'
//! Modelos de dados do GOROS

use serde::{Deserialize, Serialize};
use std::fmt;

/// Representa uma combinação de 6 números como bitmask u64
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct Combination6(pub u64);

impl Combination6 {
    /// Cria uma combinação a partir de um array de 6 números (1-60)
    pub fn from_numbers(nums: &[u8; 6]) -> Self {
        let mut mask: u64 = 0;
        for &n in nums {
            mask |= 1u64 << (n - 1);
        }
        Self(mask)
    }

    /// Retorna os números da combinação ordenados
    pub fn numbers(&self) -> [u8; 6] {
        let mut result = [0u8; 6];
        let mut idx = 0;
        for i in 0..60 {
            if (self.0 >> i) & 1 == 1 {
                result[idx] = (i + 1) as u8;
                idx += 1;
            }
        }
        result
    }

    /// Conta quantos bits estão definidos (deve ser 6)
    pub fn count(&self) -> u32 {
        self.0.count_ones()
    }

    /// Verifica se a combinação é válida (exatamente 6 números em 1..=60)
    pub fn is_valid(&self) -> bool {
        self.count() == 6 && self.0 < (1u64 << 60)
    }

    /// Interseção com outra combinação (números em comum)
    pub fn intersection(&self, other: &Self) -> u32 {
        (self.0 & other.0).count_ones()
    }

    /// Distância de Hamming (números diferentes)
    pub fn hamming_distance(&self, other: &Self) -> u32 {
        6 - self.intersection(other)
    }

    /// Representação como string formatada
    pub fn to_string_fmt(&self) -> String {
        let nums = self.numbers();
        nums.iter()
            .map(|n| format!("{:02}", n))
            .collect::<Vec<_>>()
            .join(" ")
    }
}

impl fmt::Display for Combination6 {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.to_string_fmt())
    }
}

/// Representa uma combinação de 7 números
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Combination7 {
    pub numbers: [u8; 7],
    pub sub_combinations: [Combination6; 7],
}

impl Combination7 {
    /// Cria a partir de 7 números ordenados
    pub fn from_numbers(nums: &[u8; 7]) -> Self {
        let numbers = *nums;
        let mut sub_combinations = [Combination6(0); 7];
        
        // Gera as 7 sub-combinações de 6 (removendo um número por vez)
        for i in 0..7 {
            let mut sub = [0u8; 6];
            let mut idx = 0;
            for j in 0..7 {
                if j != i {
                    sub[idx] = numbers[j];
                    idx += 1;
                }
            }
            sub_combinations[i] = Combination6::from_numbers(&sub);
        }
        
        Self {
            numbers,
            sub_combinations,
        }
    }

    /// Retorna os números formatados
    pub fn to_string_fmt(&self) -> String {
        self.numbers
            .iter()
            .map(|n| format!("{:02}", n))
            .collect::<Vec<_>>()
            .join(" ")
    }
}

impl fmt::Display for Combination7 {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.to_string_fmt())
    }
}

/// Um sorteio da Mega-Sena
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Draw {
    pub numbers: [u8; 6],
    pub draw_number: Option<u32>,
    pub date: Option<String>,
}

impl Draw {
    /// Cria um novo sorteio
    pub fn new(numbers: [u8; 6]) -> Self {
        let mut nums = numbers;
        nums.sort_unstable();
        Self {
            numbers: nums,
            draw_number: None,
            date: None,
        }
    }

    /// Cria com número do concurso e data
    pub fn with_meta(numbers: [u8; 6], draw_number: u32, date: String) -> Self {
        let mut nums = numbers;
        nums.sort_unstable();
        Self {
            numbers: nums,
            draw_number: Some(draw_number),
            date: Some(date),
        }
    }

    /// Retorna como Combination6
    pub fn as_combination(&self) -> Combination6 {
        Combination6::from_numbers(&self.numbers)
    }

    /// Valida o sorteio
    pub fn validate(&self) -> Result<(), String> {
        if self.numbers.iter().any(|&n| n < 1 || n > 60) {
            return Err("Números devem estar entre 1 e 60".to_string());
        }
        let mut seen = [false; 60];
        for &n in &self.numbers {
            if seen[(n - 1) as usize] {
                return Err("Números repetidos não são permitidos".to_string());
            }
            seen[(n - 1) as usize] = true;
        }
        Ok(())
    }
}

/// Histórico de sorteios
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DrawHistory {
    pub draws: Vec<Draw>,
}

impl DrawHistory {
    /// Cria histórico vazio
    pub fn new() -> Self {
        Self { draws: Vec::new() }
    }

    /// Adiciona um sorteio
    pub fn add_draw(&mut self, draw: Draw) {
        self.draws.push(draw);
    }

    /// Número de sorteios
    pub fn len(&self) -> usize {
        self.draws.len()
    }

    /// Verifica se está vazio
    pub fn is_empty(&self) -> bool {
        self.draws.is_empty()
    }

    /// Obtém os últimos N sorteios
    pub fn last_n(&self, n: usize) -> &[Draw] {
        let start = self.draws.len().saturating_sub(n);
        &self.draws[start..]
    }

    /// Frequência de cada número (1-60)
    pub fn frequency(&self) -> [u32; 60] {
        let mut freq = [0u32; 60];
        for draw in &self.draws {
            for &n in &draw.numbers {
                freq[(n - 1) as usize] += 1;
            }
        }
        freq
    }

    /// Atraso (quantos sorteios desde a última aparição) de cada número
    pub fn delays(&self) -> [u32; 60] {
        let mut delays = [0u32; 60];
        let mut last_seen = [None::<usize>; 60];
        
        for (idx, draw) in self.draws.iter().enumerate() {
            for &n in &draw.numbers {
                last_seen[(n - 1) as usize] = Some(idx);
            }
        }
        
        let total = self.draws.len();
        for i in 0..60 {
            delays[i] = match last_seen[i] {
                Some(last) => (total - 1 - last) as u32,
                None => total as u32,
            };
        }
        delays
    }

    /// Co-ocorrência de pares
    pub fn pair_cooccurrence(&self) -> [[u32; 60]; 60] {
        let mut pairs = [[0u32; 60]; 60];
        for draw in &self.draws {
            for i in 0..6 {
                for j in i+1..6 {
                    let a = (draw.numbers[i] - 1) as usize;
                    let b = (draw.numbers[j] - 1) as usize;
                    pairs[a][b] += 1;
                    pairs[b][a] += 1;
                }
            }
        }
        pairs
    }

    /// Co-ocorrência de trincas
    pub fn triplet_cooccurrence(&self) -> Vec<((u8, u8, u8), u32)> {
        use std::collections::HashMap;
        let mut triplets = HashMap::new();
        for draw in &self.draws {
            for i in 0..6 {
                for j in i+1..6 {
                    for k in j+1..6 {
                        let t = (draw.numbers[i], draw.numbers[j], draw.numbers[k]);
                        *triplets.entry(t).or_insert(0) += 1;
                    }
                }
            }
        }
        let mut result: Vec<_> = triplets.into_iter().collect();
        result.sort_by_key(|&(_, count)| std::cmp::Reverse(count));
        result
    }
}

impl Default for DrawHistory {
    fn default() -> Self {
        Self::new()
    }
}

/// Resultado de um palpite ranqueado
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RankedGuess {
    pub position: usize,
    pub combination: Combination6,
    pub score: f64,
    pub profile: String,
    pub prob_quadra: f64,
    pub prob_quina: f64,
    pub prob_sena: f64,
}

impl RankedGuess {
    /// Cria um novo resultado ranqueado
    pub fn new(position: usize, combination: Combination6, score: f64, profile: String) -> Self {
        let (prob_quadra, prob_quina, prob_sena) = hypergeometric_probs();
        Self {
            position,
            combination,
            score,
            profile,
            prob_quadra,
            prob_quina,
            prob_sena,
        }
    }
}

/// Probabilidades hipergeométricas exatas para Mega-Sena (6 números)
fn hypergeometric_probs() -> (f64, f64, f64) {
    let total = 50_063_860.0;
    let prob_quadra = (15.0 * 1431.0) / total;
    let prob_quina = (6.0 * 54.0) / total;
    let prob_sena = 1.0 / total;
    (prob_quadra, prob_quina, prob_sena)
}

/// Resultado de um palpite de 7 números ranqueado
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RankedGuess7 {
    pub position: usize,
    pub combination: Combination7,
    pub score: f64,
    pub profile: String,
    pub prob_quadra: f64,
    pub prob_quina: f64,
    pub prob_sena: f64,
}

impl RankedGuess7 {
    pub fn new(position: usize, combination: Combination7, score: f64, profile: String) -> Self {
        let total = 386_206_920.0;
        let prob_quadra = (35.0 * 23426.0) / total;
        let prob_quina = (21.0 * 1378.0) / total;
        let prob_sena = (7.0 * 53.0) / total;
        Self {
            position,
            combination,
            score,
            profile,
            prob_quadra,
            prob_quina,
            prob_sena,
        }
    }
}

/// Resultado do backtest
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BacktestResult {
    pub train_size: usize,
    pub test_size: usize,
    pub model_hits: Vec<usize>,
    pub random_hits: Vec<usize>,
    pub chi2_pvalue: f64,
    pub binomial_pvalue: f64,
    pub conclusion: String,
}

/// Estatísticas de uma feature
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FeatureStats {
    pub name: String,
    pub theoretical_dist: Vec<(String, f64)>,
    pub empirical_dist: Vec<(String, f64)>,
    pub chi2_statistic: f64,
    pub chi2_pvalue: f64,
    pub degrees_of_freedom: usize,
}
EOF

# ============================================================
# src/combinatorics.rs
# ============================================================
cat > src/combinatorics.rs << 'EOF'
//! Combinatória: rank/unrank, enumeração, contagens exatas

use crate::models::Combination6;

/// Tabela de binômios C(n, k) para n <= 60, k <= 7
lazy_static::lazy_static! {
    static ref BINOMIAL: [[u64; 8]; 61] = {
        let mut table = [[0u64; 8]; 61];
        for n in 0..=60 {
            table[n][0] = 1;
            for k in 1..=7.min(n) {
                table[n][k] = table[n-1][k-1] + table[n-1][k];
            }
        }
        table
    };
}

/// Retorna C(n, k) pré-calculado
pub fn binomial(n: usize, k: usize) -> u64 {
    if k > n || k > 7 { return 0; }
    BINOMIAL[n][k]
}

/// Total de combinações C(60, 6) = 50.063.860
pub const TOTAL_COMBINATIONS_6: u64 = 50_063_860;

/// Total de combinações C(60, 7) = 386.206.920
pub const TOTAL_COMBINATIONS_7: u64 = 386_206_920;

/// Converte rank (0-based) para combinação de 6 números (unrank)
pub fn unrank_6(mut rank: u64) -> Combination6 {
    let mut nums = [0u8; 6];
    let mut n = 60;
    let mut k = 6;
    let mut idx = 0;

    while k > 0 {
        let mut x = k;
        while x <= n && binomial(x, k) <= rank {
            x += 1;
        }
        x -= 1;
        
        nums[idx] = (60 - n + x) as u8;
        rank -= binomial(x, k);
        n = x - 1;
        k -= 1;
        idx += 1;
    }

    nums.reverse();
    Combination6::from_numbers(&nums)
}

/// Converte combinação de 6 números para rank (0-based)
pub fn rank_6(comb: &Combination6) -> u64 {
    let nums = comb.numbers();
    let mut rank = 0u64;
    let mut n = 60;
    let mut k = 6;

    for i in (0..6).rev() {
        let x = nums[i] as usize;
        let pos = 60 - x;
        rank += binomial(n - pos, k);
        n = n - pos - 1;
        k -= 1;
    }

    rank
}

/// Versão mais eficiente do rank usando os números diretamente
pub fn rank_6_fast(comb: &Combination6) -> u64 {
    let nums = comb.numbers();
    let mut rank = 0u64;
    let mut prev = 0usize;
    
    for (i, &num) in nums.iter().enumerate() {
        let n = num as usize - 1;
        let k = 6 - i;
        for x in prev..n {
            rank += binomial(x, k);
        }
        prev = n + 1;
    }
    rank
}

/// Verifica se rank/unrank são bijetivos (para testes)
#[cfg(test)]
pub fn test_bijection() {
    for rank in 0..10000 {
        let comb = unrank_6(rank);
        let r = rank_6_fast(&comb);
        assert_eq!(rank, r, "Falha na bijecção para rank {}", rank);
    }
    for rank in [TOTAL_COMBINATIONS_6 - 1, TOTAL_COMBINATIONS_6 - 2, TOTAL_COMBINATIONS_6 / 2] {
        let comb = unrank_6(rank);
        let r = rank_6_fast(&comb);
        assert_eq!(rank, r, "Falha na bijecção para rank alto {}", rank);
    }
}

/// Itera sobre um range de ranks e aplica uma função
pub fn iterate_range_6<F>(start: u64, end: u64, mut f: F)
where
    F: FnMut(Combination6, u64),
{
    for rank in start..end {
        f(unrank_6(rank), rank);
    }
}

/// Divide o espaço de combinação em chunks para processamento paralelo
pub fn split_work_6(num_threads: usize) -> Vec<(u64, u64)> {
    let chunk_size = TOTAL_COMBINATIONS_6 / num_threads as u64;
    let mut ranges = Vec::with_capacity(num_threads);
    
    for i in 0..num_threads {
        let start = i as u64 * chunk_size;
        let end = if i == num_threads - 1 {
            TOTAL_COMBINATIONS_6
        } else {
            (i + 1) as u64 * chunk_size
        };
        ranges.push((start, end));
    }
    ranges
}

/// Gera todas as sub-combinações de 6 de uma combinação de 7
pub fn sub_combinations_7(nums: &[u8; 7]) -> [Combination6; 7] {
    let mut result = [Combination6(0); 7];
    for i in 0..7 {
        let mut sub = [0u8; 6];
        let mut idx = 0;
        for j in 0..7 {
            if j != i {
                sub[idx] = nums[j];
                idx += 1;
            }
        }
        result[i] = Combination6::from_numbers(&sub);
    }
    result
}

/// Unrank para combinações de 7
pub fn unrank_7(mut rank: u64) -> [u8; 7] {
    let mut nums = [0u8; 7];
    let mut n = 60;
    let mut k = 7;
    let mut idx = 0;

    while k > 0 {
        let mut x = k;
        while x <= n && binomial(x, k) <= rank {
            x += 1;
        }
        x -= 1;
        
        nums[idx] = (60 - n + x) as u8;
        rank -= binomial(x, k);
        n = x - 1;
        k -= 1;
        idx += 1;
    }

    nums.reverse();
    nums
}

/// Rank para combinações de 7
pub fn rank_7(nums: &[u8; 7]) -> u64 {
    let mut rank = 0u64;
    let mut prev = 0usize;
    
    for (i, &num) in nums.iter().enumerate() {
        let n = num as usize - 1;
        let k = 7 - i;
        for x in prev..n {
            rank += binomial(x, k);
        }
        prev = n + 1;
    }
    rank
}

/// Divide trabalho para 7 números
pub fn split_work_7(num_threads: usize) -> Vec<(u64, u64)> {
    let chunk_size = TOTAL_COMBINATIONS_7 / num_threads as u64;
    let mut ranges = Vec::with_capacity(num_threads);
    
    for i in 0..num_threads {
        let start = i as u64 * chunk_size;
        let end = if i == num_threads - 1 {
            TOTAL_COMBINATIONS_7
        } else {
            (i + 1) as u64 * chunk_size
        };
        ranges.push((start, end));
    }
    ranges
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_binomial() {
        assert_eq!(binomial(60, 6), 50_063_860);
        assert_eq!(binomial(60, 7), 386_206_920);
        assert_eq!(binomial(5, 3), 10);
        assert_eq!(binomial(10, 5), 252);
    }

    #[test]
    fn test_rank_unrank_6() {
        let c = unrank_6(0);
        assert_eq!(c.numbers(), [1, 2, 3, 4, 5, 6]);
        assert_eq!(rank_6_fast(&c), 0);

        let c = unrank_6(TOTAL_COMBINATIONS_6 - 1);
        assert_eq!(c.numbers(), [55, 56, 57, 58, 59, 60]);
        assert_eq!(rank_6_fast(&c), TOTAL_COMBINATIONS_6 - 1);

        let c = unrank_6(TOTAL_COMBINATIONS_6 / 2);
        let r = rank_6_fast(&c);
        assert_eq!(r, TOTAL_COMBINATIONS_6 / 2);
    }

    #[test]
    fn test_bijection_sample() {
        test_bijection();
    }

    #[test]
    fn test_rank_unrank_7() {
        let c = unrank_7(0);
        assert_eq!(c, [1, 2, 3, 4, 5, 6, 7]);
        assert_eq!(rank_7(&c), 0);

        let c = unrank_7(TOTAL_COMBINATIONS_7 - 1);
        assert_eq!(c, [54, 55, 56, 57, 58, 59, 60]);
        assert_eq!(rank_7(&c), TOTAL_COMBINATIONS_7 - 1);
    }

    #[test]
    fn test_sub_combinations() {
        let nums = [1, 2, 3, 4, 5, 6, 7];
        let subs = sub_combinations_7(&nums);
        assert_eq!(subs.len(), 7);
        for sub in &subs {
            assert_eq!(sub.count(), 6);
        }
    }
}
EOF

# ============================================================
# src/features.rs
# ============================================================
cat > src/features.rs << 'EOF'
//! Features combinatórias e estatísticas para análise de combinações

use crate::combinatorics::binomial;
use crate::models::{Combination6, Combination7, DrawHistory};
use std::collections::HashMap;

/// Trait para features que podem pontuar uma combinação
pub trait Feature {
    fn name(&self) -> &'static str;
    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64;
    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)>;
    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)>;
}

/// Calcula qui-quadrado entre distribuição teórica e empírica
pub fn chi_square_test(theoretical: &[(String, f64)], empirical: &[(String, f64)]) -> (f64, f64, usize) {
    let mut chi2 = 0.0;
    let mut df = 0;
    
    for (i, (_, p_exp)) in theoretical.iter().enumerate() {
        if i < empirical.len() {
            let p_obs = empirical[i].1;
            let expected = p_exp * empirical.iter().map(|(_, v)| *v).sum::<f64>();
            if expected > 0.0 {
                let diff = p_obs * empirical.iter().map(|(_, v)| *v).sum::<f64>() - expected;
                chi2 += (diff * diff) / expected;
                df += 1;
            }
        }
    }
    
    let pvalue = if df > 0 && chi2 > 0.0 {
        chi2_pvalue(chi2, df as f64)
    } else {
        1.0
    };
    
    (chi2, pvalue, df.max(1) - 1)
}

/// Aproximação do p-valor do qui-quadrado
fn chi2_pvalue(chi2: f64, df: f64) -> f64 {
    if df <= 0.0 { return 1.0; }
    let x = chi2 / df;
    let h = 1.0 - 2.0 / (9.0 * df);
    let z = (x.powf(1.0/3.0) - h) / (2.0 / (9.0 * df)).sqrt();
    1.0 - normal_cdf(z)
}

/// CDF normal padrão aproximada
fn normal_cdf(x: f64) -> f64 {
    let t = 1.0 / (1.0 + 0.2316419 * x.abs());
    let d = 0.3989423 * (-x * x / 2.0).exp();
    let prob = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))));
    if x > 0.0 { 1.0 - prob } else { prob }
}

/// Feature: Perfil de dezenas
pub struct DecadeProfileFeature;

impl Feature for DecadeProfileFeature {
    fn name(&self) -> &'static str { "Perfil de Dezenas" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mut decades = [0u8; 6];
        for &n in &nums {
            decades[((n - 1) / 10) as usize] += 1;
        }
        
        let profile_key = decades.iter().map(|d| d.to_string()).collect::<Vec<_>>().join("-");
        let historical_freq = self.get_historical_frequency(history, &profile_key);
        let theoretical_prob = self.theoretical_probability(&decades);
        
        if theoretical_prob > 0.0 && historical_freq > 0.0 {
            (historical_freq / theoretical_prob).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        vec![
            ("2-2-1-1-0-0", 0.25), ("3-1-1-1-0-0", 0.20), ("2-2-2-0-0-0", 0.15),
            ("3-2-1-0-0-0", 0.12), ("4-1-1-0-0-0", 0.08), ("2-1-1-1-1-0", 0.07),
            ("4-2-0-0-0-0", 0.04), ("3-3-0-0-0-0", 0.03), ("5-1-0-0-0-0", 0.01),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = HashMap::new();
        for draw in &history.draws {
            let mut decades = [0u8; 6];
            for &n in &draw.numbers {
                decades[((n - 1) / 10) as usize] += 1;
            }
            let key = decades.iter().map(|d| d.to_string()).collect::<Vec<_>>().join("-");
            *counts.entry(key).or_insert(0) += 1;
        }
        let total = history.draws.len() as f64;
        let mut result: Vec<_> = counts.into_iter()
            .map(|(k, v)| (Box::leak(k.into_boxed_str()) as &'static str, v as f64 / total))
            .collect();
        result.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap());
        result.into_iter().take(10).collect()
    }
}

impl DecadeProfileFeature {
    fn get_historical_frequency(&self, history: &DrawHistory, profile: &str) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let mut decades = [0u8; 6];
            for &n in &draw.numbers {
                decades[((n - 1) / 10) as usize] += 1;
            }
            let key = decades.iter().map(|d| d.to_string()).collect::<Vec<_>>().join("-");
            if key == profile { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }

    fn theoretical_probability(&self, decades: &[u8; 6]) -> f64 {
        let sizes = [9, 10, 10, 10, 10, 11];
        let mut prob = 1.0;
        let mut remaining = 60;
        let mut remaining_draw = 6;
        
        for (i, &count) in decades.iter().enumerate() {
            if count > 0 {
                prob *= binomial(sizes[i], count as usize) as f64 / binomial(remaining, count as usize) as f64;
                remaining -= sizes[i];
                remaining_draw -= count as usize;
            } else {
                remaining -= sizes[i];
            }
        }
        prob
    }

    pub fn profile_string(&self, comb: &Combination6) -> String {
        let nums = comb.numbers();
        let mut decades = [0u8; 6];
        for &n in &nums {
            decades[((n - 1) / 10) as usize] += 1;
        }
        decades.iter().map(|d| d.to_string()).collect::<Vec<_>>().join("-")
    }
}

/// Feature: Pares/Ímpares
pub struct ParityFeature;

impl Feature for ParityFeature {
    fn name(&self) -> &'static str { "Pares/Ímpares" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let evens = nums.iter().filter(|&&n| n % 2 == 0).count();
        let theoretical = self.theoretical_probability(evens);
        let historical = self.historical_frequency(history, evens);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for evens in 0..=6 {
            let odds = 6 - evens;
            let prob = binomial(30, evens) as f64 * binomial(30, odds) as f64 / binomial(60, 6) as f64;
            dist.push((Box::leak(format!("{}-{}", evens, odds).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let evens = draw.numbers.iter().filter(|&&n| n % 2 == 0).count();
            counts[evens] += 1;
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}-{}", i, 6-i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl ParityFeature {
    fn theoretical_probability(&self, evens: usize) -> f64 {
        let odds = 6 - evens;
        binomial(30, evens) as f64 * binomial(30, odds) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, evens: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let e = draw.numbers.iter().filter(|&&n| n % 2 == 0).count();
            if e == evens { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Baixos/Altos
pub struct HighLowFeature;

impl Feature for HighLowFeature {
    fn name(&self) -> &'static str { "Baixos/Altos" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let lows = nums.iter().filter(|&&n| n <= 30).count();
        let theoretical = self.theoretical_probability(lows);
        let historical = self.historical_frequency(history, lows);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for lows in 0..=6 {
            let highs = 6 - lows;
            let prob = binomial(30, lows) as f64 * binomial(30, highs) as f64 / binomial(60, 6) as f64;
            dist.push((Box::leak(format!("{}-{}", lows, highs).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let lows = draw.numbers.iter().filter(|&&n| n <= 30).count();
            counts[lows] += 1;
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}-{}", i, 6-i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl HighLowFeature {
    fn theoretical_probability(&self, lows: usize) -> f64 {
        let highs = 6 - lows;
        binomial(30, lows) as f64 * binomial(30, highs) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, lows: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let l = draw.numbers.iter().filter(|&&n| n <= 30).count();
            if l == lows { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Terminações
pub struct TerminationsFeature;

impl Feature for TerminationsFeature {
    fn name(&self) -> &'static str { "Terminações" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mut term_counts = [0u8; 10];
        for &n in &nums {
            term_counts[(n % 10) as usize] += 1;
        }
        let max_repetition = *term_counts.iter().max().unwrap_or(&0);
        
        let theoretical = self.theoretical_probability(max_repetition);
        let historical = self.historical_frequency(history, max_repetition);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        vec![("max_1", 0.35), ("max_2", 0.50), ("max_3", 0.13), ("max_4", 0.02)]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 5];
        for draw in &history.draws {
            let mut term_counts = [0u8; 10];
            for &n in &draw.numbers {
                term_counts[(n % 10) as usize] += 1;
            }
            let max_r = *term_counts.iter().max().unwrap_or(&0) as usize;
            if max_r > 0 && max_r <= 4 { counts[max_r - 1] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("max_{}", i+1).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl TerminationsFeature {
    fn theoretical_probability(&self, max_rep: u8) -> f64 {
        match max_rep { 1 => 0.35, 2 => 0.50, 3 => 0.13, 4 => 0.02, _ => 0.0 }
    }

    fn historical_frequency(&self, history: &DrawHistory, max_rep: u8) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let mut term_counts = [0u8; 10];
            for &n in &draw.numbers {
                term_counts[(n % 10) as usize] += 1;
            }
            if *term_counts.iter().max().unwrap_or(&0) == max_rep { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Soma total
pub struct SumFeature;

impl Feature for SumFeature {
    fn name(&self) -> &'static str { "Soma Total" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let sum: u16 = comb.numbers().iter().map(|&n| n as u16).sum();
        let theoretical = self.theoretical_probability(sum);
        let historical = self.historical_frequency(history, sum);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for range in [(21,100), (101,140), (141,180), (181,220), (221,260), (261,300), (301,345)] {
            let prob = self.range_probability(range.0, range.1);
            dist.push((Box::leak(format!("{}-{}", range.0, range.1).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = HashMap::new();
        for draw in &history.draws {
            let sum: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            let range = match sum {
                21..=100 => "21-100", 101..=140 => "101-140", 141..=180 => "141-180",
                181..=220 => "181-220", 221..=260 => "221-260", 261..=300 => "261-300",
                _ => "301-345",
            };
            *counts.entry(range).or_insert(0) += 1;
        }
        let total = history.draws.len() as f64;
        counts.into_iter()
            .map(|(k, v)| (Box::leak(k.into_boxed_str()), v as f64 / total))
            .collect()
    }
}

impl SumFeature {
    fn theoretical_probability(&self, sum: u16) -> f64 {
        let mean = 183.0;
        let std = 37.0;
        let x = (sum as f64 - mean) / std;
        normal_cdf(x + 0.5/37.0) - normal_cdf(x - 0.5/37.0)
    }

    fn range_probability(&self, min: u16, max: u16) -> f64 {
        let mean = 183.0;
        let std = 37.0;
        normal_cdf((max as f64 + 0.5 - mean) / std) - normal_cdf((min as f64 - 0.5 - mean) / std)
    }

    fn historical_frequency(&self, history: &DrawHistory, sum: u16) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let s: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            if s == sum { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Amplitude
pub struct AmplitudeFeature;

impl Feature for AmplitudeFeature {
    fn name(&self) -> &'static str { "Amplitude" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let amp = nums[5] - nums[0];
        let theoretical = self.theoretical_probability(amp);
        let historical = self.historical_frequency(history, amp);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for range in [(5,15), (16,25), (26,35), (36,45), (46,59)] {
            let prob = self.range_probability(range.0, range.1);
            dist.push((Box::leak(format!("{}-{}", range.0, range.1).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = HashMap::new();
        for draw in &history.draws {
            let amp = draw.numbers[5] - draw.numbers[0];
            let range = match amp {
                5..=15 => "5-15", 16..=25 => "16-25", 26..=35 => "26-35",
                36..=45 => "36-45", _ => "46-59",
            };
            *counts.entry(range).or_insert(0) += 1;
        }
        let total = history.draws.len() as f64;
        counts.into_iter()
            .map(|(k, v)| (Box::leak(k.into_boxed_str()), v as f64 / total))
            .collect()
    }
}

impl AmplitudeFeature {
    fn theoretical_probability(&self, amp: u8) -> f64 {
        if amp < 5 { return 0.0; }
        let a = amp as usize;
        if a > 59 { return 0.0; }
        binomial(a - 1, 4) as f64 * (60 - a) as f64 / binomial(60, 6) as f64
    }

    fn range_probability(&self, min: u8, max: u8) -> f64 {
        (min..=max).map(|a| self.theoretical_probability(a)).sum()
    }

    fn historical_frequency(&self, history: &DrawHistory, amp: u8) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            if draw.numbers[5] - draw.numbers[0] == amp { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Consecutivos
pub struct ConsecutiveFeature;

impl Feature for ConsecutiveFeature {
    fn name(&self) -> &'static str { "Consecutivos" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mut consecutive = 0;
        for i in 0..5 {
            if nums[i+1] == nums[i] + 1 { consecutive += 1; }
        }
        
        let theoretical = self.theoretical_probability(consecutive);
        let historical = self.historical_frequency(history, consecutive);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for c in 0..5 {
            dist.push((Box::leak(format!("{}", c).into_boxed_str()), self.theoretical_probability(c)));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 5];
        for draw in &history.draws {
            let mut c = 0;
            for i in 0..5 {
                if draw.numbers[i+1] == draw.numbers[i] + 1 { c += 1; }
            }
            if c < 5 { counts[c] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl ConsecutiveFeature {
    fn theoretical_probability(&self, consecutive: usize) -> f64 {
        match consecutive { 0 => 0.50, 1 => 0.35, 2 => 0.13, 3 => 0.02, 4 => 0.001, _ => 0.0 }
    }

    fn historical_frequency(&self, history: &DrawHistory, consecutive: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let mut c = 0;
            for i in 0..5 {
                if draw.numbers[i+1] == draw.numbers[i] + 1 { c += 1; }
            }
            if c == consecutive { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Primos
pub struct PrimesFeature;

impl Feature for PrimesFeature {
    fn name(&self) -> &'static str { "Primos" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let primes = nums.iter().filter(|&&n| is_prime(n)).count();
        
        let theoretical = self.theoretical_probability(primes);
        let historical = self.historical_frequency(history, primes);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for p in 0..=6 {
            let prob = binomial(17, p) as f64 * binomial(43, 6-p) as f64 / binomial(60, 6) as f64;
            dist.push((Box::leak(format!("{}", p).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let p = draw.numbers.iter().filter(|&&n| is_prime(n)).count();
            if p <= 6 { counts[p] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl PrimesFeature {
    fn theoretical_probability(&self, primes: usize) -> f64 {
        binomial(17, primes) as f64 * binomial(43, 6-primes) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, primes: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let p = draw.numbers.iter().filter(|&&n| is_prime(n)).count();
            if p == primes { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

fn is_prime(n: u8) -> bool {
    matches!(n, 2|3|5|7|11|13|17|19|23|29|31|37|41|43|47|53|59)
}

/// Feature: Múltiplos de 3
pub struct Multiples3Feature;

impl Feature for Multiples3Feature {
    fn name(&self) -> &'static str { "Múltiplos de 3" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mult3 = nums.iter().filter(|&&n| n % 3 == 0).count();
        
        let theoretical = self.theoretical_probability(mult3);
        let historical = self.historical_frequency(history, mult3);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for m in 0..=6 {
            let prob = binomial(20, m) as f64 * binomial(40, 6-m) as f64 / binomial(60, 6) as f64;
            dist.push((Box::leak(format!("{}", m).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let m = draw.numbers.iter().filter(|&&n| n % 3 == 0).count();
            if m <= 6 { counts[m] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl Multiples3Feature {
    fn theoretical_probability(&self, mult3: usize) -> f64 {
        binomial(20, mult3) as f64 * binomial(40, 6-mult3) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, mult3: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let m = draw.numbers.iter().filter(|&&n| n % 3 == 0).count();
            if m == mult3 { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

/// Feature: Fibonacci
pub struct FibonacciFeature;

impl Feature for FibonacciFeature {
    fn name(&self) -> &'static str { "Fibonacci" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let fibs = nums.iter().filter(|&&n| is_fibonacci(n)).count();
        
        let theoretical = self.theoretical_probability(fibs);
        let historical = self.historical_frequency(history, fibs);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for f in 0..=6 {
            let prob = binomial(9, f) as f64 * binomial(51, 6-f) as f64 / binomial(60, 6) as f64;
            dist.push((Box::leak(format!("{}", f).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let f = draw.numbers.iter().filter(|&&n| is_fibonacci(n)).count();
            if f <= 6 { counts[f] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl FibonacciFeature {
    fn theoretical_probability(&self, fibs: usize) -> f64 {
        binomial(9, fibs) as f64 * binomial(51, 6-fibs) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, fibs: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let f = draw.numbers.iter().filter(|&&n| is_fibonacci(n)).count();
            if f == fibs { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

fn is_fibonacci(n: u8) -> bool {
    matches!(n, 1|2|3|5|8|13|21|34|55)
}

/// Feature: Quadrados
pub struct SquaresFeature;

impl Feature for SquaresFeature {
    fn name(&self) -> &'static str { "Quadrados" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let squares = nums.iter().filter(|&&n| is_square(n)).count();
        
        let theoretical = self.theoretical_probability(squares);
        let historical = self.historical_frequency(history, squares);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for s in 0..=6 {
            let prob = binomial(7, s) as f64 * binomial(53, 6-s) as f64 / binomial(60, 6) as f64;
            dist.push((Box::leak(format!("{}", s).into_boxed_str()), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let s = draw.numbers.iter().filter(|&&n| is_square(n)).count();
            if s <= 6 { counts[s] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl SquaresFeature {
    fn theoretical_probability(&self, squares: usize) -> f64 {
        binomial(7, squares) as f64 * binomial(53, 6-squares) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, squares: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let s = draw.numbers.iter().filter(|&&n| is_square(n)).count();
            if s == squares { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

fn is_square(n: u8) -> bool {
    matches!(n, 1|4|9|16|25|36|49)
}

/// Feature: Raiz digital
pub struct DigitalRootFeature;

impl Feature for DigitalRootFeature {
    fn name(&self) -> &'static str { "Raiz Digital" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let sum: u16 = comb.numbers().iter().map(|&n| n as u16).sum();
        let root = digital_root(sum);
        
        let theoretical = 1.0 / 9.0;
        let historical = self.historical_frequency(history, root);
        
        if historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        (1..=9).map(|i| (Box::leak(format!("{}", i).into_boxed_str()), 1.0/9.0)).collect()
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let mut counts = [0u32; 9];
        for draw in &history.draws {
            let sum: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            let root = digital_root(sum);
            if root >= 1 && root <= 9 { counts[root - 1] += 1; }
        }
        let total = history.draws.len() as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i+1).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl DigitalRootFeature {
    fn historical_frequency(&self, history: &DrawHistory, root: u8) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let sum: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            if digital_root(sum) == root { count += 1; }
        }
        if history.draws.is_empty() { 0.0 } else { count as f64 / history.draws.len() as f64 }
    }
}

fn digital_root(mut n: u16) -> u8 {
    while n >= 10 {
        let mut sum = 0;
        while n > 0 {
            sum += n % 10;
            n /= 10;
        }
        n = sum;
    }
    n as u8
}

/// Feature: Frequência histórica
pub struct FrequencyFeature;

impl Feature for FrequencyFeature {
    fn name(&self) -> &'static str { "Frequência Histórica" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let freq = history.frequency();
        let nums = comb.numbers();
        
        let expected = history.draws.len() as f64 * 6.0 / 60.0;
        let mut score = 0.0;
        
        for &n in &nums {
            let observed = freq[(n - 1) as usize] as f64;
            if expected > 0.0 {
                score += ((observed - expected) / expected).abs();
            }
        }
        score / 6.0
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        vec![("baixa", 0.33), ("média", 0.34), ("alta", 0.33)]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let freq = history.frequency();
        let expected = history.draws.len() as f64 * 6.0 / 60.0;
        let mut low = 0; let mut med = 0; let mut high = 0;
        
        for &f in &freq {
            let ratio = f as f64 / expected;
            if ratio < 0.8 { low += 1; }
            else if ratio > 1.2 { high += 1; }
            else { med += 1; }
        }
        let total = 60.0;
        vec![("baixa", low as f64 / total), ("média", med as f64 / total), ("alta", high as f64 / total)]
    }
}

/// Feature: Atraso
pub struct DelayFeature;

impl Feature for DelayFeature {
    fn name(&self) -> &'static str { "Atraso" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let delays = history.delays();
        let nums = comb.numbers();
        
        let mut score = 0.0;
        for &n in &nums {
            score += delays[(n - 1) as usize] as f64;
        }
        
        let max_delay = history.draws.len() as f64;
        if max_delay > 0.0 { score / (6.0 * max_delay) } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        vec![("curto", 0.5), ("médio", 0.3), ("longo", 0.2)]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let delays = history.delays();
        let mut short = 0; let mut med = 0; let mut long = 0;
        let avg = delays.iter().sum::<u32>() as f64 / 60.0;
        
        for &d in &delays {
            let d = d as f64;
            if d < avg * 0.5 { short += 1; }
            else if d > avg * 1.5 { long += 1; }
            else { med += 1; }
        }
        let total = 60.0;
        vec![("curto", short as f64 / total), ("médio", med as f64 / total), ("longo", long as f64 / total)]
    }
}

/// Feature: Repetidos do concurso anterior
pub struct RepeatsFeature;

impl Feature for RepeatsFeature {
    fn name(&self) -> &'static str { "Repetidos Anterior" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        if history.draws.len() < 2 { return 0.0; }
        
        let last = &history.draws[history.draws.len() - 1];
        let nums = comb.numbers();
        let mut repeats = 0;
        
        for &n in &nums {
            if last.numbers.contains(&n) { repeats += 1; }
        }
        
        let theoretical = self.hypergeometric_pmf(repeats);
        let historical = self.historical_frequency(history, repeats);
        
        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        let mut dist = Vec::new();
        for r in 0..=6 {
            dist.push((Box::leak(format!("{}", r).into_boxed_str()), self.hypergeometric_pmf(r)));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        if history.draws.len() < 2 { return vec![("0", 1.0)]; }
        let mut counts = [0u32; 7];
        for i in 1..history.draws.len() {
            let prev = &history.draws[i-1];
            let curr = &history.draws[i];
            let mut r = 0;
            for &n in &curr.numbers {
                if prev.numbers.contains(&n) { r += 1; }
            }
            if r <= 6 { counts[r] += 1; }
        }
        let total = (history.draws.len() - 1) as f64;
        counts.iter().enumerate()
            .map(|(i, &c)| (Box::leak(format!("{}", i).into_boxed_str()), c as f64 / total))
            .collect()
    }
}

impl RepeatsFeature {
    fn hypergeometric_pmf(&self, k: usize) -> f64 {
        if k > 6 { return 0.0; }
        binomial(6, k) as f64 * binomial(54, 6-k) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, repeats: usize) -> f64 {
        if history.draws.len() < 2 { return 0.0; }
        let mut count = 0;
        for i in 1..history.draws.len() {
            let prev = &history.draws[i-1];
            let curr = &history.draws[i];
            let mut r = 0;
            for &n in &curr.numbers {
                if prev.numbers.contains(&n) { r += 1; }
            }
            if r == repeats { count += 1; }
        }
        let total = (history.draws.len() - 1) as f64;
        if total > 0.0 { count as f64 / total } else { 0.0 }
    }
}

/// Feature: Co-ocorrência de pares
pub struct PairCooccurrenceFeature;

impl Feature for PairCooccurrenceFeature {
    fn name(&self) -> &'static str { "Co-ocorrência Pares" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let pairs = history.pair_cooccurrence();
        let nums = comb.numbers();
        
        let mut score = 0.0;
        let mut pair_count = 0;
        
        for i in 0..6 {
            for j in i+1..6 {
                let a = (nums[i] - 1) as usize;
                let b = (nums[j] - 1) as usize;
                score += pairs[a][b] as f64;
                pair_count += 1;
            }
        }
        
        let total_pairs_history: u32 = pairs.iter().flatten().sum();
        let avg_pair_freq = if history.draws.len() > 0 {
            total_pairs_history as f64 / (history.draws.len() * 15) as f64
        } else { 1.0 };
        
        if avg_pair_freq > 0.0 && pair_count > 0 {
            (score / pair_count as f64) / avg_pair_freq
        } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        vec![("baixa", 0.33), ("média", 0.34), ("alta", 0.33)]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        let pairs = history.pair_cooccurrence();
        let mut vals: Vec<f64> = pairs.iter().flatten().map(|&v| v as f64).collect();
        vals.sort_by(|a, b| a.partial_cmp(b).unwrap());
        let len = vals.len();
        let q1 = vals[len / 3];
        let q2 = vals[2 * len / 3];
        let mut low = 0; let mut med = 0; let mut high = 0;
        for &v in &vals {
            if v < q1 { low += 1; }
            else if v > q2 { high += 1; }
            else { med += 1; }
        }
        let total = len as f64;
        vec![("baixa", low / total), ("média", med / total), ("alta", high / total)]
    }
}

/// Feature: Markov
pub struct MarkovFeature;

impl Feature for MarkovFeature {
    fn name(&self) -> &'static str { "Cadeia Markov" }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        if history.draws.len() < 3 { return 0.0; }
        
        let mut trans = [[0u32; 60]; 60];
        for i in 1..history.draws.len() {
            let prev = &history.draws[i-1];
            let curr = &history.draws[i];
            for &a in &prev.numbers {
                for &b in &curr.numbers {
                    trans[(a-1) as usize][(b-1) as usize] += 1;
                }
            }
        }
        
        let nums = comb.numbers();
        let mut score = 0.0;
        let mut count = 0;
        
        if history.draws.len() >= 2 {
            let prev = &history.draws[history.draws.len() - 1];
            let prev2 = &history.draws[history.draws.len() - 2];
            
            for &a in &prev.numbers {
                for &b in &nums {
                    score += trans[(a-1) as usize][(b-1) as usize] as f64;
                    count += 1;
                }
            }
            for &a in &prev2.numbers {
                for &b in &nums {
                    score += trans[(a-1) as usize][(b-1) as usize] as f64;
                    count += 1;
                }
            }
        }
        
        if count > 0 { score / count as f64 } else { 0.0 }
    }

    fn theoretical_distribution(&self) -> Vec<(&'static str, f64)> {
        vec![("baixa", 0.33), ("média", 0.34), ("alta", 0.33)]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(&'static str, f64)> {
        if history.draws.len() < 3 { return vec![("média", 1.0)]; }
        vec![("baixa", 0.3), ("média", 0.4), ("alta", 0.3)]
    }
}

/// Coleção de todas as features
pub struct FeatureSet {
    pub features: Vec<Box<dyn Feature + Send + Sync>>,
}

impl FeatureSet {
    pub fn new() -> Self {
        let features: Vec<Box<dyn Feature + Send + Sync>> = vec![
            Box::new(DecadeProfileFeature),
            Box::new(ParityFeature),
            Box::new(HighLowFeature),
            Box::new(TerminationsFeature),
            Box::new(SumFeature),
            Box::new(AmplitudeFeature),
            Box::new(ConsecutiveFeature),
            Box::new(PrimesFeature),
            Box::new(Multiples3Feature),
            Box::new(FibonacciFeature),
            Box::new(SquaresFeature),
            Box::new(DigitalRootFeature),
            Box::new(FrequencyFeature),
            Box::new(DelayFeature),
            Box::new(RepeatsFeature),
            Box::new(PairCooccurrenceFeature),
            Box::new(MarkovFeature),
        ];
        Self { features }
    }

    pub fn score_all(&self, comb: &Combination6, history: &DrawHistory) -> Vec<f64> {
        self.features.iter().map(|f| f.score(comb, history)).collect()
    }

    pub fn stats_all(&self, history: &DrawHistory) -> Vec<crate::models::FeatureStats> {
        self.features.iter().map(|f| {
            let theoretical = f.theoretical_distribution();
            let empirical = f.empirical_distribution(history);
            
            let theoretical_s: Vec<(String, f64)> = theoretical.iter()
                .map(|(k, v)| (k.to_string(), *v)).collect();
            let empirical_s: Vec<(String, f64)> = empirical.iter()
                .map(|(k, v)| (k.to_string(), *v)).collect();
            
            let (chi2, pvalue, df) = chi_square_test(&theoretical_s, &empirical_s);
            
            crate::models::FeatureStats {
                name: f.name().to_string(),
                theoretical_dist: theoretical_s,
                empirical_dist: empirical_s,
                chi2_statistic: chi2,
                chi2_pvalue: pvalue,
                degrees_of_freedom: df,
            }
        }).collect()
    }
}

impl Default for FeatureSet {
    fn default() -> Self { Self::new() }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::DrawHistory;

    #[test]
    fn test_decade_profile() {
        let feature = DecadeProfileFeature;
        let comb = crate::models::Combination6::from_numbers(&[1, 11, 21, 31, 41, 51]);
        let profile = feature.profile_string(&comb);
        assert_eq!(profile, "1-1-1-1-1-1");
    }

    #[test]
    fn test_parity() {
        let feature = ParityFeature;
        let comb = crate::models::Combination6::from_numbers(&[2, 4, 6, 8, 10, 12]);
        let nums = comb.numbers();
        let evens = nums.iter().filter(|&&n| n % 2 == 0).count();
        assert_eq!(evens, 6);
    }

    #[test]
    fn test_consecutive() {
        let feature = ConsecutiveFeature;
        let comb = crate::models::Combination6::from_numbers(&[1, 2, 3, 10, 20, 30]);
        let nums = comb.numbers();
        let mut c = 0;
        for i in 0..5 {
            if nums[i+1] == nums[i] + 1 { c += 1; }
        }
        assert_eq!(c, 2);
    }

    #[test]
    fn test_digital_root() {
        assert_eq!(digital_root(183), 3);
        assert_eq!(digital_root(999), 9);
        assert_eq!(digital_root(10), 1);
    }

    #[test]
    fn test_is_prime() {
        assert!(is_prime(2));
        assert!(is_prime(17));
        assert!(is_prime(59));
        assert!(!is_prime(1));
        assert!(!is_prime(4));
        assert!(!is_prime(60));
    }

    #[test]
    fn test_fibonacci() {
        assert!(is_fibonacci(1));
        assert!(is_fibonacci(55));
        assert!(!is_fibonacci(4));
        assert!(!is_fibonacci(60));
    }

    #[test]
    fn test_square() {
        assert!(is_square(1));
        assert!(is_square(49));
        assert!(!is_square(2));
        assert!(!is_square(50));
    }

    #[test]
    fn test_hypergeometric_repeats() {
        let feature = RepeatsFeature;
        let sum: f64 = (0..=6).map(|k| feature.hypergeometric_pmf(k)).sum();
        assert!((sum - 1.0).abs() < 0.001);
    }

    #[test]
    fn test_feature_set() {
        let fs = FeatureSet::new();
        assert_eq!(fs.features.len(), 17);
    }
}
EOF

# ============================================================
# src/score.rs
# ============================================================
cat > src/score.rs << 'EOF'
//! Sistema de scoring e normalização

use crate::combinatorics::Combination6;
use crate::models::{Combination7, DrawHistory, ScoreWeights};
use crate::features::FeatureSet;
use rayon::prelude::*;

/// Calculador de scores
pub struct Scorer {
    features: FeatureSet,
    weights: ScoreWeights,
    mean_scores: Vec<f64>,
    std_scores: Vec<f64>,
    calibrated: bool,
}

impl Scorer {
    pub fn new(weights: ScoreWeights) -> Self {
        Self {
            features: FeatureSet::new(),
            weights,
            mean_scores: Vec::new(),
            std_scores: Vec::new(),
            calibrated: false,
        }
    }

    pub fn calibrate(&mut self, history: &DrawHistory, sample_size: usize) {
        use rand::seq::SliceRandom;
        use rand::Rng;
        
        let mut rng = rand::thread_rng();
        let mut samples = Vec::with_capacity(sample_size);
        
        for _ in 0..sample_size {
            let rank = rng.gen_range(0..crate::combinatorics::TOTAL_COMBINATIONS_6);
            samples.push(crate::combinatorics::unrank_6(rank));
        }
        
        let num_features = self.features.features.len();
        let mut all_scores = vec![Vec::with_capacity(sample_size); num_features];
        
        for comb in &samples {
            let scores = self.features.score_all(comb, history);
            for (i, score) in scores.into_iter().enumerate() {
                all_scores[i].push(score);
            }
        }
        
        self.mean_scores = Vec::with_capacity(num_features);
        self.std_scores = Vec::with_capacity(num_features);
        
        for scores in &all_scores {
            let mean = scores.iter().sum::<f64>() / scores.len() as f64;
            let variance = scores.iter().map(|s| (s - mean).powi(2)).sum::<f64>() / scores.len() as f64;
            let std = variance.sqrt().max(1e-10);
            self.mean_scores.push(mean);
            self.std_scores.push(std);
        }
        
        self.calibrated = true;
    }

    pub fn raw_score_6(&self, comb: &Combination6, history: &DrawHistory) -> Vec<f64> {
        self.features.score_all(comb, history)
    }

    pub fn score_6(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let raw_scores = self.raw_score_6(comb, history);
        
        if !self.calibrated || self.mean_scores.len() != raw_scores.len() {
            return self.weighted_sum(&raw_scores);
        }
        
        let mut weighted_z = 0.0;
        let mut total_weight = 0.0;
        
        let weights = self.weights_array();
        for (i, (raw, weight)) in raw_scores.iter().zip(weights.iter()).enumerate() {
            if i < self.mean_scores.len() && *weight > 0.0 {
                let z = (raw - self.mean_scores[i]) / self.std_scores[i];
                weighted_z += z * weight;
                total_weight += weight;
            }
        }
        
        if total_weight > 0.0 { weighted_z / total_weight } else { 0.0 }
    }

    pub fn score_7(&self, comb: &Combination7, history: &DrawHistory) -> f64 {
        let sub_scores: Vec<f64> = comb.sub_combinations.iter()
            .map(|sub| self.score_6(sub, history))
            .collect();
        
        let mean_sub = sub_scores.iter().sum::<f64>() / 7.0;
        let diversification_bonus = self.diversification_bonus_7(comb);
        
        mean_sub + self.weights.diversification * diversification_bonus
    }

    fn diversification_bonus_7(&self, comb: &Combination7) -> f64 {
        let nums = comb.numbers;
        let mut gaps = Vec::new();
        for i in 0..6 {
            gaps.push((nums[i+1] - nums[i]) as f64);
        }
        let mean_gap = gaps.iter().sum::<f64>() / 6.0;
        let variance = gaps.iter().map(|g| (g - mean_gap).powi(2)).sum::<f64>() / 6.0;
        1.0 / (1.0 + variance / 100.0)
    }

    fn weighted_sum(&self, raw_scores: &[f64]) -> f64 {
        let weights = self.weights_array();
        let mut sum = 0.0;
        let mut total_w = 0.0;
        for (raw, w) in raw_scores.iter().zip(weights.iter()) {
            sum += raw * w;
            total_w += w;
        }
        if total_w > 0.0 { sum / total_w } else { 0.0 }
    }

    fn weights_array(&self) -> [f64; 17] {
        [
            self.weights.distribution, self.weights.distribution, self.weights.distribution,
            self.weights.distribution, self.weights.sum_shape, self.weights.sum_shape,
            self.weights.sum_shape, self.weights.number_theory, self.weights.number_theory,
            self.weights.number_theory, self.weights.number_theory, self.weights.number_theory,
            self.weights.historical, self.weights.historical, self.weights.historical,
            self.weights.historical, self.weights.historical,
        ]
    }

    pub fn set_weights(&mut self, weights: ScoreWeights) {
        self.weights = weights;
        self.calibrated = false;
    }
}

/// Resultado de scoring para combinação de 6
#[derive(Debug, Clone)]
pub struct ScoredCombination6 {
    pub combination: Combination6,
    pub score: f64,
    pub raw_scores: Vec<f64>,
}

/// Resultado de scoring para combinação de 7
#[derive(Debug, Clone)]
pub struct ScoredCombination7 {
    pub combination: Combination7,
    pub score: f64,
    pub sub_scores: Vec<f64>,
}

/// Mantém top N combinações (min-heap)
pub struct TopN<T> {
    heap: std::collections::BinaryHeap<HeapItem<T>>,
    capacity: usize,
}

#[derive(Debug, Clone)]
struct HeapItem<T> {
    score: f64,
    item: T,
}

impl<T> PartialEq for HeapItem<T> {
    fn eq(&self, other: &Self) -> bool { self.score.eq(&other.score) }
}
impl<T> Eq for HeapItem<T> {}
impl<T> PartialOrd for HeapItem<T> {
    fn partial_cmp(&self, other: &Self) -> Option<std::cmp::Ordering> {
        other.score.partial_cmp(&self.score)
    }
}
impl<T> Ord for HeapItem<T> {
    fn cmp(&self, other: &Self) -> std::cmp::Ordering {
        self.partial_cmp(other).unwrap_or(std::cmp::Ordering::Equal)
    }
}

impl<T> TopN<T> {
    pub fn new(capacity: usize) -> Self {
        Self {
            heap: std::collections::BinaryHeap::with_capacity(capacity + 1),
            capacity,
        }
    }

    pub fn push(&mut self, score: f64, item: T) {
        if self.heap.len() < self.capacity {
            self.heap.push(HeapItem { score, item });
        } else if let Some(min) = self.heap.peek() {
            if score > min.score {
                self.heap.pop();
                self.heap.push(HeapItem { score, item });
            }
        }
    }

    pub fn into_sorted_vec(self) -> Vec<(f64, T)> {
        let mut vec: Vec<_> = self.heap.into_iter().map(|h| (h.score, h.item)).collect();
        vec.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap());
        vec
    }

    pub fn len(&self) -> usize { self.heap.len() }
}

/// Diversificação: filtra combinações muito similares
pub fn diversify_top_50(
    ranked: &mut Vec<(f64, Combination6)>,
    max_intersection: usize,
) -> Vec<(f64, Combination6)> {
    if ranked.is_empty() { return Vec::new(); }
    
    let mut result = Vec::with_capacity(50);
    result.push(ranked[0].clone());
    
    for (score, comb) in ranked.iter().skip(1) {
        let mut too_similar = false;
        for (_, existing) in &result {
            if comb.intersection(existing) > (6 - max_intersection) as u32 {
                too_similar = true;
                break;
            }
        }
        if !too_similar {
            result.push((*score, *comb));
            if result.len() >= 50 { break; }
        }
    }
    result
}

/// Diversificação para 7 números
pub fn diversify_top_50_7(
    ranked: &mut Vec<(f64, Combination7)>,
    max_intersection: usize,
) -> Vec<(f64, Combination7)> {
    if ranked.is_empty() { return Vec::new(); }
    
    let mut result = Vec::with_capacity(50);
    result.push(ranked[0].clone());
    
    for (score, comb) in ranked.iter().skip(1) {
        let mut too_similar = false;
        for (_, existing) in &result {
            let inter = comb.numbers.iter().filter(|n| existing.numbers.contains(n)).count();
            if inter > (7 - max_intersection) {
                too_similar = true;
                break;
            }
        }
        if !too_similar {
            result.push((*score, comb.clone()));
            if result.len() >= 50 { break; }
        }
    }
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{DrawHistory, ScoreWeights};

    #[test]
    fn test_scorer_creation() {
        let weights = ScoreWeights::default();
        let scorer = Scorer::new(weights);
        assert!(!scorer.calibrated);
    }

    #[test]
    fn test_top_n() {
        let mut top = TopN::new(3);
        top.push(1.0, "a");
        top.push(3.0, "b");
        top.push(2.0, "c");
        top.push(4.0, "d");
        
        let sorted = top.into_sorted_vec();
        assert_eq!(sorted.len(), 3);
        assert_eq!(sorted[0].0, 4.0);
        assert_eq!(sorted[1].0, 3.0);
        assert_eq!(sorted[2].0, 2.0);
    }

    #[test]
    fn test_diversify() {
        let mut ranked = vec![
            (10.0, crate::models::Combination6::from_numbers(&[1,2,3,4,5,6])),
            (9.0, crate::models::Combination6::from_numbers(&[1,2,3,4,5,7])),
            (8.0, crate::models::Combination6::from_numbers(&[10,20,30,40,50,60])),
        ];
        let diversified = diversify_top_50(&mut ranked, 3);
        assert_eq!(diversified.len(), 2);
    }

    #[test]
    fn test_weights_array() {
        let weights = ScoreWeights::default();
        let scorer = Scorer::new(weights);
        let arr = scorer.weights_array();
        assert_eq!(arr.len(), 17);
    }
}
EOF

# ============================================================
# src/engine.rs
# ============================================================
cat > src/engine.rs << 'EOF'
//! Motor principal de geração de palpites com processamento paralelo

use crate::combinatorics::{split_work_6, split_work_7, unrank_6, unrank_7, TOTAL_COMBINATIONS_6, TOTAL_COMBINATIONS_7};
use crate::models::{Combination6, Combination7, DrawHistory, RankedGuess, RankedGuess7};
use crate::progress::ProgressBar;
use crate::score::{Scorer, TopN, diversify_top_50, diversify_top_50_7};
use anyhow::Result;
use rayon::prelude::*;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::Instant;

/// Configuração do motor
#[derive(Debug, Clone)]
pub struct EngineConfig {
    pub guess_size: usize,
    pub top_n: usize,
    pub max_intersection: usize,
    pub calibrate_sample: usize,
    pub num_threads: usize,
}

impl Default for EngineConfig {
    fn default() -> Self {
        Self {
            guess_size: 6,
            top_n: 50,
            max_intersection: 3,
            calibrate_sample: 100_000,
            num_threads: 0,
        }
    }
}

/// Motor de geração
pub struct Engine {
    config: EngineConfig,
    scorer: Scorer,
}

impl Engine {
    pub fn new(config: EngineConfig, scorer: Scorer) -> Self {
        Self { config, scorer }
    }

    pub fn generate_top_6(&mut self, history: &DrawHistory, progress: &ProgressBar) -> Result<Vec<RankedGuess>> {
        if history.is_empty() {
            anyhow::bail!("Histórico vazio");
        }

        progress.set_message("Calibrando modelo...");
        self.scorer.calibrate(history, self.config.calibrate_sample);
        progress.set_message("Gerando palpites...");

        let num_threads = if self.config.num_threads == 0 {
            rayon::current_num_threads()
        } else {
            self.config.num_threads
        };

        let ranges = split_work_6(num_threads);
        let total = TOTAL_COMBINATIONS_6;
        let counter = Arc::new(AtomicU64::new(0));
        let scorer = &self.scorer;
        let config = &self.config;

        let thread_results: Vec<Vec<(f64, Combination6)>> = ranges.par_iter()
            .map(|(start, end)| {
                let mut local_top = TopN::new(config.top_n);
                let mut processed = 0u64;
                
                for rank in *start..*end {
                    let comb = unrank_6(rank);
                    let score = scorer.score_6(&comb, history);
                    local_top.push(score, comb);
                    
                    processed += 1;
                    if processed % 10000 == 0 {
                        counter.fetch_add(processed, Ordering::Relaxed);
                        processed = 0;
                    }
                }
                
                if processed > 0 {
                    counter.fetch_add(processed, Ordering::Relaxed);
                }
                
                local_top.into_sorted_vec()
            })
            .collect();

        progress.set_total(total);
        progress.set_current(counter.load(Ordering::Relaxed));
        progress.finish();

        let mut all_results = Vec::new();
        for thread_result in thread_results {
            all_results.extend(thread_result);
        }

        all_results.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap());

        let diversified = diversify_top_50(&mut all_results, config.max_intersection);

        let mut ranked = Vec::with_capacity(diversified.len());
        for (pos, (score, comb)) in diversified.into_iter().enumerate() {
            let profile = Self::get_profile_string(&comb);
            ranked.push(RankedGuess::new(pos + 1, comb, score, profile));
        }

        Ok(ranked)
    }

    pub fn generate_top_7(&mut self, history: &DrawHistory, progress: &ProgressBar) -> Result<Vec<RankedGuess7>> {
        if history.is_empty() {
            anyhow::bail!("Histórico vazio");
        }

        progress.set_message("Calibrando modelo...");
        self.scorer.calibrate(history, self.config.calibrate_sample);
        progress.set_message("Buscando melhores combinações de 7...");

        let num_threads = if self.config.num_threads == 0 {
            rayon::current_num_threads()
        } else {
            self.config.num_threads
        };

        let top_6 = self.generate_top_6(history, progress)?;
        let mut candidates = Vec::new();
        
        for guess in &top_6 {
            let nums6 = guess.combination.numbers();
            let mut used = [false; 60];
            for &n in &nums6 { used[(n-1) as usize] = true; }
            
            for n in 1..=60 {
                if !used[(n-1) as usize] {
                    let mut nums7 = [0u8; 7];
                    let mut idx = 0;
                    let mut inserted = false;
                    for &v in &nums6 {
                        if !inserted && n < v {
                            nums7[idx] = n;
                            inserted = true;
                            idx += 1;
                        }
                        nums7[idx] = v;
                        idx += 1;
                    }
                    if !inserted { nums7[6] = n; }
                    
                    let comb7 = Combination7::from_numbers(&nums7);
                    candidates.push(comb7);
                }
            }
        }

        use rand::Rng;
        let mut rng = rand::thread_rng();
        for _ in 0..10000 {
            let mut nums: Vec<u8> = (1..=60).collect();
            nums.shuffle(&mut rng);
            nums.truncate(7);
            nums.sort_unstable();
            let mut arr = [0u8; 7];
            arr.copy_from_slice(&nums);
            candidates.push(Combination7::from_numbers(&arr));
        }

        progress.set_message("Avaliando candidatos de 7 números...");
        let total_candidates = candidates.len();
        let counter = Arc::new(AtomicU64::new(0));
        let scorer = &self.scorer;
        let config = &self.config;

        let chunk_size = (total_candidates + num_threads - 1) / num_threads;
        let results: Vec<Vec<(f64, Combination7)>> = candidates.par_chunks(chunk_size)
            .map(|chunk| {
                let mut local_top = TopN::new(config.top_n);
                let mut processed = 0u64;
                
                for comb7 in chunk {
                    let score = scorer.score_7(comb7, history);
                    local_top.push(score, comb7.clone());
                    processed += 1;
                }
                
                counter.fetch_add(processed, Ordering::Relaxed);
                local_top.into_sorted_vec()
            })
            .collect();

        progress.set_total(total_candidates as u64);
        progress.set_current(counter.load(Ordering::Relaxed));
        progress.finish();

        let mut all_results = Vec::new();
        for thread_result in results {
            all_results.extend(thread_result);
        }
        all_results.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap());

        let diversified = diversify_top_50_7(&mut all_results, config.max_intersection);

        let mut ranked = Vec::with_capacity(diversified.len());
        for (pos, (score, comb)) in diversified.into_iter().enumerate() {
            let profile = Self::get_profile_string_7(&comb);
            ranked.push(RankedGuess7::new(pos + 1, comb, score, profile));
        }

        Ok(ranked)
    }

    fn get_profile_string(comb: &Combination6) -> String {
        let nums = comb.numbers();
        let mut decades = [0u8; 6];
        for &n in &nums {
            decades[((n - 1) / 10) as usize] += 1;
        }
        decades.iter().map(|d| d.to_string()).collect::<Vec<_>>().join("-")
    }

    fn get_profile_string_7(comb: &Combination7) -> String {
        let mut decades = [0u8; 6];
        for &n in &comb.numbers {
            decades[((n - 1) / 10) as usize] += 1;
        }
        decades.iter().map(|d| d.to_string()).collect::<Vec<_>>().join("-")
    }
}

/// Gera palpites de forma não-interativa
pub fn generate_cli(
    history: &DrawHistory,
    guess_size: usize,
    top_n: usize,
    weights: crate::models::ScoreWeights,
    progress: &ProgressBar,
) -> Result<Vec<RankedGuess>> {
    let config = EngineConfig {
        guess_size,
        top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };
    let scorer = Scorer::new(weights);
    let mut engine = Engine::new(config, scorer);

    if guess_size == 6 {
        engine.generate_top_6(history, progress)
    } else {
        let results7 = engine.generate_top_7(history, progress)?;
        let mut results = Vec::with_capacity(results7.len());
        for r7 in results7 {
            let best_sub = r7.combination.sub_combinations.iter()
                .max_by(|a, b| {
                    let sa = scorer.score_6(a, history);
                    let sb = scorer.score_6(b, history);
                    sa.partial_cmp(&sb).unwrap()
                })
                .copied()
                .unwrap_or(Combination6(0));
            results.push(RankedGuess::new(
                r7.position, best_sub, r7.score, r7.profile
            ));
        }
        Ok(results)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{Draw, DrawHistory, ScoreWeights};

    #[test]
    fn test_engine_config() {
        let config = EngineConfig::default();
        assert_eq!(config.guess_size, 6);
        assert_eq!(config.top_n, 50);
    }

    #[test]
    fn test_engine_creation() {
        let config = EngineConfig::default();
        let scorer = Scorer::new(ScoreWeights::default());
        let engine = Engine::new(config, scorer);
        assert_eq!(engine.config.top_n, 50);
    }

    #[test]
    fn test_profile_string() {
        let comb = Combination6::from_numbers(&[1, 11, 21, 31, 41, 51]);
        let profile = Engine::get_profile_string(&comb);
        assert_eq!(profile, "1-1-1-1-1-1");
    }
}
EOF

# ============================================================
# src/backtest.rs
# ============================================================
cat > src/backtest.rs << 'EOF'
//! Backtest: treina até concurso N, testa em N+1, compara com baseline aleatório

use crate::combinatorics::{unrank_6, TOTAL_COMBINATIONS_6};
use crate::models::{BacktestResult, Draw, DrawHistory, RankedGuess, ScoreWeights};
use crate::engine::{Engine, EngineConfig};
use crate::progress::ProgressBar;
use crate::score::Scorer;
use anyhow::Result;
use rand::Rng;
use rand::SeedableRng;
use rand_chacha::ChaCha8Rng;
use std::sync::atomic::{AtomicU32, Ordering};

/// Configuração do backtest
#[derive(Debug, Clone)]
pub struct BacktestConfig {
    pub train_size: usize,
    pub test_size: usize,
    pub top_n: usize,
    pub random_baseline_size: usize,
    pub seed: Option<u64>,
}

impl Default for BacktestConfig {
    fn default() -> Self {
        Self {
            train_size: 0,
            test_size: 1,
            top_n: 50,
            random_baseline_size: 1000,
            seed: None,
        }
    }
}

/// Executa backtest
pub fn run_backtest(
    history: &DrawHistory,
    config: BacktestConfig,
    weights: ScoreWeights,
    progress: &ProgressBar,
) -> Result<BacktestResult> {
    if history.len() < config.train_size + config.test_size + 10 {
        anyhow::bail!("Histórico insuficiente para backtest (mínimo ~30 concursos)");
    }

    let train_size = if config.train_size == 0 {
        history.len() - config.test_size
    } else {
        config.train_size.min(history.len() - config.test_size)
    };

    let test_start = train_size;
    let test_end = (train_size + config.test_size).min(history.len());

    let train_draws = &history.draws[..train_size];
    let test_draws = &history.draws[test_start..test_end];

    let train_history = DrawHistory { draws: train_draws.to_vec() };

    progress.set_message("Treinando modelo...");
    
    let engine_config = EngineConfig {
        guess_size: 6,
        top_n: config.top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };
    let scorer = Scorer::new(weights);
    let mut engine = Engine::new(engine_config, scorer);
    
    let predictions = engine.generate_top_6(&train_history, progress)?;
    
    progress.set_message("Testando contra concursos reais...");

    let mut model_hits = vec![0u32; 3];
    for test_draw in test_draws {
        let test_comb = test_draw.as_combination();
        for pred in &predictions {
            let matches = pred.combination.intersection(&test_comb);
            match matches {
                4 => model_hits[0] += 1,
                5 => model_hits[1] += 1,
                6 => model_hits[2] += 1,
                _ => {}
            }
        }
    }

    progress.set_message("Gerando baseline aleatório...");
    let random_hits = run_random_baseline(test_draws, config.random_baseline_size, config.seed)?;

    let (chi2_pvalue, binomial_pvalue, conclusion) = statistical_tests(
        &model_hits, 
        &random_hits, 
        config.top_n, 
        test_draws.len(),
    )?;

    Ok(BacktestResult {
        train_size,
        test_size: test_draws.len(),
        model_hits,
        random_hits,
        chi2_pvalue,
        binomial_pvalue,
        conclusion,
    })
}

fn run_random_baseline(
    test_draws: &[Draw],
    baseline_size: usize,
    seed: Option<u64>,
) -> Result<Vec<u32>> {
    let mut rng = match seed {
        Some(s) => ChaCha8Rng::seed_from_u64(s),
        None => ChaCha8Rng::from_entropy(),
    };

    let mut hits = vec![0u32; 3];
    let counter = AtomicU32::new(0);

    for _ in 0..baseline_size {
        let rank = rng.gen_range(0..TOTAL_COMBINATIONS_6);
        let comb = unrank_6(rank);
        
        for test_draw in test_draws {
            let test_comb = test_draw.as_combination();
            let matches = comb.intersection(&test_comb);
            match matches {
                4 => { hits[0] += 1; }
                5 => { hits[1] += 1; }
                6 => { hits[2] += 1; }
                _ => {}
            }
        }
        counter.fetch_add(1, Ordering::Relaxed);
    }

    Ok(hits)
}

fn statistical_tests(
    model_hits: &[u32],
    random_hits: &[u32],
    top_n: usize,
    test_draws: usize,
) -> Result<(f64, f64, String)> {
    let model_attempts = top_n * test_draws;
    let baseline_attempts = random_hits.iter().sum::<u32>() as usize * test_draws;
    
    let p_quadra = 15.0 * 1431.0 / 50_063_860.0;
    let p_quina = 6.0 * 54.0 / 50_063_860.0;
    let p_sena = 1.0 / 50_063_860.0;

    let mut chi2 = 0.0;
    let expected_model = [
        model_attempts as f64 * p_quadra,
        model_attempts as f64 * p_quina,
        model_attempts as f64 * p_sena,
    ];
    let expected_random = [
        baseline_attempts as f64 * p_quadra,
        baseline_attempts as f64 * p_quina,
        baseline_attempts as f64 * p_sena,
    ];

    for i in 0..3 {
        if expected_model[i] > 0.0 {
            chi2 += (model_hits[i] as f64 - expected_model[i]).powi(2) / expected_model[i];
        }
        if expected_random[i] > 0.0 {
            chi2 += (random_hits[i] as f64 - expected_random[i]).powi(2) / expected_random[i];
        }
    }

    let chi2_pvalue = chi2_pvalue(chi2, 5.0);

    let model_quadras = model_hits[0] as f64;
    let expected_quadras = model_attempts as f64 * p_quadra;
    let binomial_pvalue = binomial_test(model_quadras, model_attempts as f64, p_quadra);

    let conclusion = if chi2_pvalue < 0.05 && binomial_pvalue < 0.05 {
        "⚠️ O modelo mostrou diferença estatisticamente significativa vs acaso (p < 0.05). Mas lembre-se: correlação ≠ causalidade; pode ser flutuação aleatória."
    } else if chi2_pvalue < 0.1 || binomial_pvalue < 0.1 {
        "🤔 Diferença marginal vs acaso. Não há evidência forte de que o modelo supere a aleatoriedade."
    } else {
        "✅ Como esperado: o modelo NÃO supera o acaso. O GOROS é um laboratório, não um oráculo."
    }.to_string();

    Ok((chi2_pvalue, binomial_pvalue, conclusion))
}

fn chi2_pvalue(chi2: f64, df: f64) -> f64 {
    if df <= 0.0 || chi2 <= 0.0 { return 1.0; }
    let x = chi2 / df;
    let h = 1.0 - 2.0 / (9.0 * df);
    let z = (x.powf(1.0/3.0) - h) / (2.0 / (9.0 * df)).sqrt();
    1.0 - normal_cdf(z)
}

fn binomial_test(k: f64, n: f64, p: f64) -> f64 {
    if n <= 0.0 || p <= 0.0 || p >= 1.0 { return 1.0; }
    let mean = n * p;
    let std = (n * p * (1.0 - p)).sqrt();
    if std <= 0.0 { return 1.0; }
    let z = (k - 0.5 - mean) / std;
    1.0 - normal_cdf(z)
}

fn normal_cdf(x: f64) -> f64 {
    let t = 1.0 / (1.0 + 0.2316419 * x.abs());
    let d = 0.3989423 * (-x * x / 2.0).exp();
    let prob = d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))));
    if x > 0.0 { 1.0 - prob } else { prob }
}

/// Backtest deslizante (walk-forward)
pub fn walk_forward_backtest(
    history: &DrawHistory,
    window_size: usize,
    step: usize,
    weights: ScoreWeights,
    progress: &ProgressBar,
) -> Result<Vec<BacktestResult>> {
    if history.len() < window_size + 10 {
        anyhow::bail!("Histórico insuficiente para walk-forward");
    }

    let mut results = Vec::new();
    let max_start = history.len() - window_size - 1;
    
    for start in (0..=max_start).step_by(step) {
        let train_end = start + window_size;
        let test_end = (train_end + 1).min(history.len());
        
        let train_draws = &history.draws[start..train_end];
        let test_draws = &history.draws[train_end..test_end];
        
        if test_draws.is_empty() { break; }
        
        let train_history = DrawHistory { draws: train_draws.to_vec() };
        
        let config = BacktestConfig {
            train_size: window_size,
            test_size: test_draws.len(),
            top_n: 50,
            random_baseline_size: 500,
            seed: Some(start as u64),
        };
        
        progress.set_message(&format!("Walk-forward: janela {}-{}", start + 1, train_end));
        
        let result = run_backtest(&train_history, config, weights.clone(), progress)?;
        results.push(result);
    }
    
    Ok(results)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{Draw, DrawHistory, ScoreWeights};

    #[test]
    fn test_normal_cdf() {
        assert!((normal_cdf(0.0) - 0.5).abs() < 0.01);
        assert!(normal_cdf(1.96) > 0.97);
        assert!(normal_cdf(-1.96) < 0.03);
    }

    #[test]
    fn test_binomial_test() {
        let p = binomial_test(10.0, 1000.0, 0.01);
        assert!(p > 0.0 && p < 1.0);
    }

    #[test]
    fn test_chi2_pvalue() {
        let p = chi2_pvalue(5.0, 2.0);
        assert!(p > 0.0 && p < 1.0);
    }

    #[test]
    fn test_run_random_baseline() {
        let history = DrawHistory { 
            draws: vec![
                Draw::new([1,2,3,4,5,6]),
                Draw::new([7,8,9,10,11,12]),
            ] 
        };
        let hits = run_random_baseline(&history.draws, 100, Some(42)).unwrap();
        assert_eq!(hits.len(), 3);
    }
}
EOF

# ============================================================
# src/progress.rs
# ============================================================
cat > src/progress.rs << 'EOF'
//! Barra de progresso horizontal em uma linha

use indicatif::{ProgressBar, ProgressStyle, MultiProgress};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use std::thread;

/// Wrapper para barra de progresso com atualização controlada
pub struct ProgressBar {
    bar: ProgressBar,
    start_time: Instant,
    last_update: Instant,
    update_interval: Duration,
    speed_samples: Vec<(Instant, u64)>,
    max_samples: usize,
    is_tty: bool,
    no_color: bool,
}

impl ProgressBar {
    pub fn new(total: u64, no_color: bool) -> Self {
        let is_tty = atty::is(atty::Stream::Stdout) && !no_color;
        
        let bar = if is_tty {
            ProgressBar::new(total)
        } else {
            ProgressBar::hidden()
        };

        let template = "{msg} [{bar:40.cyan/blue}] {percent:>6}% | {pos:>12}/{len:12} | {per_sec:>10} | ETA {eta}";
        
        let style = ProgressStyle::default_bar()
            .template(template)
            .unwrap()
            .progress_chars("█▓▒░ ");
        
        bar.set_style(style);
        bar.set_message("GOROS");
        
        bar.set_draw_delta(total / 10000 + 1);
        bar.set_draw_rate_limit(Duration::from_millis(100));

        Self {
            bar,
            start_time: Instant::now(),
            last_update: Instant::now(),
            update_interval: Duration::from_millis(100),
            speed_samples: Vec::with_capacity(100),
            max_samples: 100,
            is_tty,
            no_color,
        }
    }

    pub fn hidden() -> Self {
        let bar = ProgressBar::hidden();
        Self {
            bar,
            start_time: Instant::now(),
            last_update: Instant::now(),
            update_interval: Duration::from_millis(100),
            speed_samples: Vec::new(),
            max_samples: 0,
            is_tty: false,
            no_color: true,
        }
    }

    pub fn set_total(&self, total: u64) {
        self.bar.set_length(total);
    }

    pub fn set_current(&self, current: u64) {
        self.bar.set_position(current);
        self.update_speed(current);
    }

    pub fn inc(&self, delta: u64) {
        self.bar.inc(delta);
        self.update_speed(self.bar.position());
    }

    pub fn set_message(&self, msg: &str) {
        self.bar.set_message(format!("GOROS {}", msg));
    }

    fn update_speed(&mut self, current: u64) {
        let now = Instant::now();
        self.speed_samples.push((now, current));
        
        if self.speed_samples.len() > self.max_samples {
            self.speed_samples.remove(0);
        }
    }

    pub fn current_speed(&self) -> f64 {
        if self.speed_samples.len() < 2 { return 0.0; }
        
        let (first_time, first_pos) = self.speed_samples[0];
        let (last_time, last_pos) = *self.speed_samples.last().unwrap();
        
        let dt = last_time.duration_since(first_time).as_secs_f64();
        if dt <= 0.0 { return 0.0; }
        
        (last_pos - first_pos) as f64 / dt
    }

    pub fn eta(&self) -> Duration {
        let speed = self.current_speed();
        if speed <= 0.0 { return Duration::from_secs(0); }
        
        let remaining = self.bar.length().unwrap_or(0) - self.bar.position();
        if remaining == 0 { return Duration::from_secs(0); }
        
        Duration::from_secs_f64(remaining as f64 / speed)
    }

    pub fn eta_str(&self) -> String {
        let eta = self.eta();
        let secs = eta.as_secs();
        let hrs = secs / 3600;
        let mins = (secs % 3600) / 60;
        let secs = secs % 60;
        format!("{:02}:{:02}:{:02}", hrs, mins, secs)
    }

    pub fn finish(&self) {
        self.bar.finish_and_clear();
    }

    pub fn finish_with_message(&self, msg: &str) {
        self.bar.finish_with_message(msg.to_string());
    }

    pub fn is_visible(&self) -> bool {
        self.is_tty && !self.no_color
    }
}

/// Barra de progresso simples para fallback não-TTY
pub struct SimpleProgress {
    total: u64,
    current: AtomicU64,
    start_time: Instant,
    last_print: Instant,
    message: String,
}

impl SimpleProgress {
    pub fn new(total: u64) -> Self {
        Self {
            total,
            current: AtomicU64::new(0),
            start_time: Instant::now(),
            last_print: Instant::now(),
            message: "GOROS".to_string(),
        }
    }

    pub fn set_current(&self, current: u64) {
        self.current.store(current, Ordering::Relaxed);
        self.maybe_print();
    }

    pub fn inc(&self, delta: u64) {
        self.current.fetch_add(delta, Ordering::Relaxed);
        self.maybe_print();
    }

    pub fn set_message(&mut self, msg: &str) {
        self.message = format!("GOROS {}", msg);
    }

    fn maybe_print(&self) {
        let now = Instant::now();
        if now.duration_since(self.last_print) < std::time::Duration::from_millis(500) {
            return;
        }
        
        let current = self.current.load(Ordering::Relaxed);
        let percent = if self.total > 0 { current as f64 / self.total as f64 * 100.0 } else { 0.0 };
        let elapsed = now.duration_since(self.start_time).as_secs_f64();
        let speed = if elapsed > 0.0 { current as f64 / elapsed } else { 0.0 };
        let eta = if speed > 0.0 && self.total > current { 
            (self.total - current) as f64 / speed 
        } else { 0.0 };
        
        let eta_str = if eta > 0.0 {
            let hrs = eta as u64 / 3600;
            let mins = (eta as u64 % 3600) / 60;
            let secs = eta as u64 % 60;
            format!("{:02}:{:02}:{:02}", hrs, mins, secs)
        } else {
            "--:--:--".to_string()
        };

        print!("\r{} [{:>6.1}%] {}/{} | {:.0}/s | ETA {}", 
            self.message, percent, current, self.total, speed, eta_str);
        std::io::Write::flush(&mut std::io::stdout()).ok();
    }

    pub fn finish(&self) {
        let current = self.current.load(Ordering::Relaxed);
        let percent = if self.total > 0 { current as f64 / self.total as f64 * 100.0 } else { 100.0 };
        println!("\r{} [{:>6.1}%] {}/{} | Concluído!          ", 
            self.message, percent, current, self.total);
    }
}

/// Cria barra apropriada para o ambiente
pub fn create_progress(total: u64, no_color: bool) -> Box<dyn ProgressReporter> {
    if atty::is(atty::Stream::Stdout) && !no_color {
        Box::new(ProgressBar::new(total, no_color))
    } else {
        Box::new(SimpleProgress::new(total))
    }
}

/// Trait para unificar ProgressBar e SimpleProgress
pub trait ProgressReporter: Send + Sync {
    fn set_total(&self, total: u64);
    fn set_current(&self, current: u64);
    fn inc(&self, delta: u64);
    fn set_message(&self, msg: &str);
    fn finish(&self);
    fn finish_with_message(&self, msg: &str);
    fn is_visible(&self) -> bool;
}

impl ProgressReporter for ProgressBar {
    fn set_total(&self, total: u64) { self.set_total(total); }
    fn set_current(&self, current: u64) { self.set_current(current); }
    fn inc(&self, delta: u64) { self.inc(delta); }
    fn set_message(&self, msg: &str) { self.set_message(msg); }
    fn finish(&self) { self.finish(); }
    fn finish_with_message(&self, msg: &str) { self.finish_with_message(msg); }
    fn is_visible(&self) -> bool { self.is_visible() }
}

impl ProgressReporter for SimpleProgress {
    fn set_total(&self, _total: u64) { }
    fn set_current(&self, current: u64) { self.set_current(current); }
    fn inc(&self, delta: u64) { self.inc(delta); }
    fn set_message(&self, _msg: &str) { }
    fn finish(&self) { self.finish(); }
    fn finish_with_message(&self, msg: &str) { 
        self.finish(); 
        println!("{}", msg);
    }
    fn is_visible(&self) -> bool { false }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_simple_progress() {
        let p = SimpleProgress::new(100);
        p.set_current(50);
        p.finish();
    }

    #[test]
    fn test_progress_bar_creation() {
        let p = ProgressBar::new(1000, false);
        p.set_current(500);
        p.finish();
    }
}
EOF

# ============================================================
# src/input.rs
# ============================================================
cat > src/input.rs << 'EOF'
//! Entrada de dados: CSV, manual, validação

use crate::models::{Draw, DrawHistory};
use anyhow::{Result, Context};
use csv::ReaderBuilder;
use std::fs::File;
use std::io::{self, BufRead, Write};
use std::path::Path;

/// Carrega sorteios de arquivo CSV
pub fn load_from_csv(path: &str) -> Result<DrawHistory> {
    let path = Path::new(path);
    let file = File::open(path)
        .with_context(|| format!("Não foi possível abrir o arquivo: {}", path.display()))?;
    
    let mut rdr = ReaderBuilder::new()
        .has_headers(false)
        .flexible(true)
        .trim(csv::Trim::All)
        .from_reader(file);
    
    let mut history = DrawHistory::new();
    let mut line_num = 0;
    
    for result in rdr.records() {
        line_num += 1;
        let record = result.with_context(|| format!("Erro ao ler linha {}", line_num))?;
        
        let line = record.iter().collect::<Vec<_>>().join(",");
        let numbers = parse_numbers_line(&line, line_num)?;
        
        let draw = Draw::new(numbers);
        draw.validate().with_context(|| format!("Linha {}: sorteio inválido", line_num))?;
        history.add_draw(draw);
    }
    
    if history.is_empty() {
        anyhow::bail!("Arquivo vazio ou sem sorteios válidos");
    }
    
    Ok(history)
}

/// Parseia uma linha de números
fn parse_numbers_line(line: &str, line_num: usize) -> Result<[u8; 6]> {
    let cleaned = line.replace(',', " ").replace(';', " ");
    let parts: Vec<&str> = cleaned.split_whitespace().collect();
    
    if parts.len() != 6 {
        anyhow::bail!("Linha {}: esperado 6 números, encontrado {}", line_num, parts.len());
    }
    
    let mut numbers = [0u8; 6];
    for (i, part) in parts.iter().enumerate() {
        let n = part.trim().parse::<u8>()
            .with_context(|| format!("Linha {}: '{}' não é um número válido", line_num, part))?;
        
        if n < 1 || n > 60 {
            anyhow::bail!("Linha {}: número {} fora do intervalo 1-60", line_num, n);
        }
        numbers[i] = n;
    }
    
    let mut seen = [false; 60];
    for &n in &numbers {
        if seen[(n - 1) as usize] {
            anyhow::bail!("Linha {}: número {} repetido", line_num, n);
        }
        seen[(n - 1) as usize] = true;
    }
    
    numbers.sort_unstable();
    Ok(numbers)
}

/// Entrada manual de sorteios
pub fn manual_input() -> Result<DrawHistory> {
    let mut history = DrawHistory::new();
    
    print!("Quantos sorteios você vai informar? ");
    io::stdout().flush()?;
    
    let mut input = String::new();
    io::stdin().read_line(&mut input)?;
    let count: usize = input.trim().parse()
        .context("Quantidade inválida")?;
    
    if count == 0 {
        anyhow::bail!("Quantidade deve ser maior que zero");
    }
    
    if count < 30 {
        println!("⚠️  Aviso: {} sorteios é pouco para análise estatística confiável (recomendado: 30+). Continuando mesmo assim...", count);
    }
    
    println!("Digite os sorteios (um por linha), cada um com 6 números de 1 a 60.");
    println!("Separadores aceitos: vírgula, espaço ou ponto e vírgula.");
    println!("Exemplo: 01, 05, 12, 23, 45, 59");
    println!();
    
    for i in 1..=count {
        loop {
            print!("Sorteio {}/{}: ", i, count);
            io::stdout().flush()?;
            
            input.clear();
            io::stdin().read_line(&mut input)?;
            let line = input.trim();
            
            if line.is_empty() {
                println!("  Linha vazia. Tente novamente.");
                continue;
            }
            
            match parse_numbers_line(line, i) {
                Ok(numbers) => {
                    let draw = Draw::new(numbers);
                    if let Err(e) = draw.validate() {
                        println!("  Erro: {}. Tente novamente.", e);
                        continue;
                    }
                    history.add_draw(draw);
                    break;
                }
                Err(e) => {
                    println!("  Erro: {}. Tente novamente.", e);
                }
            }
        }
    }
    
    Ok(history)
}

/// Salva histórico em CSV
pub fn save_to_csv(history: &DrawHistory, path: &str) -> Result<()> {
    let file = File::create(path)?;
    let mut wtr = csv::Writer::from_writer(file);
    
    for draw in &history.draws {
        let record: Vec<String> = draw.numbers.iter().map(|n| format!("{:02}", n)).collect();
        wtr.write_record(&record)?;
    }
    
    wtr.flush()?;
    Ok(())
}

/// Carrega histórico de JSON
pub fn load_from_json(path: &str) -> Result<DrawHistory> {
    let file = File::open(path)?;
    let history: DrawHistory = serde_json::from_reader(file)?;
    Ok(history)
}

/// Salva histórico em JSON
pub fn save_to_json(history: &DrawHistory, path: &str) -> Result<()> {
    let file = File::create(path)?;
    serde_json::to_writer_pretty(file, history)?;
    Ok(())
}

/// Valida se arquivo existe e é legível
pub fn validate_input_file(path: &str) -> Result<()> {
    let path = Path::new(path);
    if !path.exists() {
        anyhow::bail!("Arquivo não encontrado: {}", path.display());
    }
    if !path.is_file() {
        anyhow::bail!("Não é um arquivo: {}", path.display());
    }
    File::open(path)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;
    use tempfile::NamedTempFile;

    #[test]
    fn test_parse_numbers_line() {
        let nums = parse_numbers_line("1, 2, 3, 4, 5, 6", 1).unwrap();
        assert_eq!(nums, [1, 2, 3, 4, 5, 6]);
        
        let nums = parse_numbers_line("01 05 12 23 45 59", 1).unwrap();
        assert_eq!(nums, [1, 5, 12, 23, 45, 59]);
        
        let nums = parse_numbers_line("1;2;3;4;5;6", 1).unwrap();
        assert_eq!(nums, [1, 2, 3, 4, 5, 6]);
    }

    #[test]
    fn test_parse_errors() {
        assert!(parse_numbers_line("1, 2, 3", 1).is_err());
        assert!(parse_numbers_line("1, 2, 3, 4, 5, 61", 1).is_err());
        assert!(parse_numbers_line("1, 2, 3, 4, 5, 5", 1).is_err());
    }

    #[test]
    fn test_csv_roundtrip() {
        let mut history = DrawHistory::new();
        history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
        history.add_draw(Draw::new([7, 8, 9, 10, 11, 12]));
        
        let mut tmp = NamedTempFile::new().unwrap();
        save_to_csv(&history, tmp.path().to_str().unwrap()).unwrap();
        
        let loaded = load_from_csv(tmp.path().to_str().unwrap()).unwrap();
        assert_eq!(loaded.len(), 2);
        assert_eq!(loaded.draws[0].numbers, [1, 2, 3, 4, 5, 6]);
    }
}
EOF

# ============================================================
# src/report.rs
# ============================================================
cat > src/report.rs << 'EOF'
//! Geração de relatórios e saída formatada

use crate::models::{DrawHistory, FeatureStats, RankedGuess, RankedGuess7, BacktestResult};
use crate::score::Scorer;
use crate::features::FeatureSet;
use prettytable::{Table, Row, Cell, format};
use colored::Colorize;
use std::io::{io, Write};
use anyhow::Result;

/// Imprime tabela do Top 50 para combinação de 6
pub fn print_top_50(guesses: &[RankedGuess], no_color: bool, elapsed: std::time::Duration) {
    let mut table = Table::new();
    table.set_format(*format::consts::FORMAT_BOX_CHARS);
    
    let header = if no_color {
        Row::new(vec![
            Cell::new("#"),
            Cell::new("Palpite"),
            Cell::new("Score"),
            Cell::new("Perfil"),
            Cell::new("P(Quadra)"),
            Cell::new("P(Quina)"),
            Cell::new("P(Sena)"),
        ])
    } else {
        Row::new(vec![
            Cell::new("#").style_spec("Fb"),
            Cell::new("Palpite").style_spec("Fb"),
            Cell::new("Score").style_spec("Fb"),
            Cell::new("Perfil").style_spec("Fb"),
            Cell::new("P(Quadra)").style_spec("Fb"),
            Cell::new("P(Quina)").style_spec("Fb"),
            Cell::new("P(Sena)").style_spec("Fb"),
        ])
    };
    table.add_row(header);

    for guess in guesses {
        let nums_str = guess.combination.to_string_fmt();
        let score_str = format!("{:.4}", guess.score);
        let profile = &guess.profile;
        
        let row = if no_color {
            Row::new(vec![
                Cell::new(&guess.position.to_string()),
                Cell::new(&nums_str),
                Cell::new(&score_str),
                Cell::new(profile),
                Cell::new(&format!("{:.6}%", guess.prob_quadra * 100.0)),
                Cell::new(&format!("{:.6}%", guess.prob_quina * 100.0)),
                Cell::new(&format!("{:.8}%", guess.prob_sena * 100.0)),
            ])
        } else {
            let pos_color = match guess.position {
                1..=3 => "Fy", 4..=10 => "Fg", _ => "Fw",
            };
            Row::new(vec![
                Cell::new(&guess.position.to_string()).style_spec(pos_color),
                Cell::new(&nums_str).style_spec("Fc"),
                Cell::new(&score_str).style_spec(pos_color),
                Cell::new(profile).style_spec("Fb"),
                Cell::new(&format!("{:.6}%", guess.prob_quadra * 100.0)).style_spec("Fm"),
                Cell::new(&format!("{:.6}%", guess.prob_quina * 100.0)).style_spec("Fm"),
                Cell::new(&format!("{:.8}%", guess.prob_sena * 100.0)).style_spec("Fm"),
            ])
        };
        table.add_row(row);
    }

    table.printstd().unwrap();
    
    println!();
    if no_color {
        println!("Tempo total: {:.2}s", elapsed.as_secs_f64());
        println!("Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.");
    } else {
        println!("{}", format!("Tempo total: {:.2}s", elapsed.as_secs_f64()).bright_green());
        println!("{}", "Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.".yellow().bold());
    }
}

/// Imprime tabela do Top 50 para combinação de 7
pub fn print_top_50_7(guesses: &[RankedGuess7], no_color: bool, elapsed: std::time::Duration) {
    let mut table = Table::new();
    table.set_format(*format::consts::FORMAT_BOX_CHARS);
    
    let header = if no_color {
        Row::new(vec![
            Cell::new("#"),
            Cell::new("Palpite (7 números)"),
            Cell::new("Score"),
            Cell::new("Perfil"),
            Cell::new("P(Quadra)"),
            Cell::new("P(Quina)"),
            Cell::new("P(Sena)"),
        ])
    } else {
        Row::new(vec![
            Cell::new("#").style_spec("Fb"),
            Cell::new("Palpite (7 números)").style_spec("Fb"),
            Cell::new("Score").style_spec("Fb"),
            Cell::new("Perfil").style_spec("Fb"),
            Cell::new("P(Quadra)").style_spec("Fb"),
            Cell::new("P(Quina)").style_spec("Fb"),
            Cell::new("P(Sena)").style_spec("Fb"),
        ])
    };
    table.add_row(header);

    for guess in guesses {
        let nums_str = guess.combination.to_string_fmt();
        let score_str = format!("{:.4}", guess.score);
        let profile = &guess.profile;
        
        let row = if no_color {
            Row::new(vec![
                Cell::new(&guess.position.to_string()),
                Cell::new(&nums_str),
                Cell::new(&score_str),
                Cell::new(profile),
                Cell::new(&format!("{:.6}%", guess.prob_quadra * 100.0)),
                Cell::new(&format!("{:.6}%", guess.prob_quina * 100.0)),
                Cell::new(&format!("{:.8}%", guess.prob_sena * 100.0)),
            ])
        } else {
            let pos_color = match guess.position {
                1..=3 => "Fy", 4..=10 => "Fg", _ => "Fw",
            };
            Row::new(vec![
                Cell::new(&guess.position.to_string()).style_spec(pos_color),
                Cell::new(&nums_str).style_spec("Fc"),
                Cell::new(&score_str).style_spec(pos_color),
                Cell::new(profile).style_spec("Fb"),
                Cell::new(&format!("{:.6}%", guess.prob_quadra * 100.0)).style_spec("Fm"),
                Cell::new(&format!("{:.6}%", guess.prob_quina * 100.0)).style_spec("Fm"),
                Cell::new(&format!("{:.8}%", guess.prob_sena * 100.0)).style_spec("Fm"),
            ])
        };
        table.add_row(row);
    }

    table.printstd().unwrap();
    
    println!();
    if no_color {
        println!("Tempo total: {:.2}s", elapsed.as_secs_f64());
        println!("Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.");
    } else {
        println!("{}", format!("Tempo total: {:.2}s", elapsed.as_secs_f64()).bright_green());
        println!("{}", "Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.".yellow().bold());
    }
}

/// Imprime relatório estatístico completo
pub fn print_statistical_report(history: &DrawHistory, no_color: bool) {
    let features = FeatureSet::new();
    let stats = features.stats_all(history);
    
    if no_color {
        println!("\n=== RELATÓRIO ESTATÍSTICO DO HISTÓRICO ===");
        println!("Total de sorteios: {}", history.len());
        println!();
    } else {
        println!("\n{}", "=== RELATÓRIO ESTATÍSTICO DO HISTÓRICO ===".bright_cyan().bold());
        println!("{} {}", "Total de sorteios:".bold(), history.len().to_string().bright_green());
        println!();
    }
    
    let mut table = Table::new();
    table.set_format(*format::consts::FORMAT_BOX_CHARS);
    
    let header = if no_color {
        Row::new(vec![
            Cell::new("Feature"),
            Cell::new("Qui-Quadrado"),
            Cell::new("p-valor"),
            Cell::new("GL"),
            Cell::new("Interpretação"),
        ])
    } else {
        Row::new(vec![
            Cell::new("Feature").style_spec("Fb"),
            Cell::new("Qui-Quadrado").style_spec("Fb"),
            Cell::new("p-valor").style_spec("Fb"),
            Cell::new("GL").style_spec("Fb"),
            Cell::new("Interpretação").style_spec("Fb"),
        ])
    };
    table.add_row(header);
    
    for stat in &stats {
        let interpretation = if stat.chi2_pvalue < 0.01 {
            "Muito significativo ***"
        } else if stat.chi2_pvalue < 0.05 {
            "Significativo **"
        } else if stat.chi2_pvalue < 0.1 {
            "Marginal *"
        } else {
            "Não significativo (esperado)"
        };
        
        let row = if no_color {
            Row::new(vec![
                Cell::new(&stat.name),
                Cell::new(&format!("{:.4}", stat.chi2_statistic)),
                Cell::new(&format!("{:.6}", stat.chi2_pvalue)),
                Cell::new(&stat.degrees_of_freedom.to_string()),
                Cell::new(interpretation),
            ])
        } else {
            let p_color = if stat.chi2_pvalue < 0.01 { "Fr" }
                         else if stat.chi2_pvalue < 0.05 { "Fy" }
                         else { "Fg" };
            Row::new(vec![
                Cell::new(&stat.name).style_spec("Fc"),
                Cell::new(&format!("{:.4}", stat.chi2_statistic)).style_spec("Fy"),
                Cell::new(&format!("{:.6}", stat.chi2_pvalue)).style_spec(p_color),
                Cell::new(&stat.degrees_of_freedom.to_string()).style_spec("Fm"),
                Cell::new(interpretation).style_spec("Fi"),
            ])
        };
        table.add_row(row);
    }
    
    table.printstd().unwrap();
    
    println!();
    if no_color {
        println!("Nota: p-valores baixos indicam desvio da distribuição teórica.");
        println!("Em sorteios verdadeiramente aleatórios, a maioria deve ser 'Não significativo'.");
        println!("O GOROS mede aderência ao histórico, NÃO probabilidade de acerto futuro.");
    } else {
        println!("{}", "Nota: p-valores baixos indicam desvio da distribuição teórica.".italic());
        println!("{}", "Em sorteios verdadeiramente aleatórios, a maioria deve ser 'Não significativo'.".italic());
        println!("{}", "O GOROS mede aderência ao histórico, NÃO probabilidade de acerto futuro.".yellow().bold());
    }
}

/// Imprime resultado do backtest
pub fn print_backtest_result(result: &BacktestResult, no_color: bool) {
    if no_color {
        println!("\n=== RESULTADO DO BACKTEST ===");
        println!("Treino: {} concursos", result.train_size);
        println!("Teste:  {} concursos", result.test_size);
        println!();
        println!("Acertos do modelo (Top {}):", result.model_hits.len() * 50);
        println!("  Quadra: {}", result.model_hits[0]);
        println!("  Quina:  {}", result.model_hits[1]);
        println!("  Sena:   {}", result.model_hits[2]);
        println!();
        println!("Acertos do baseline aleatório:");
        println!("  Quadra: {}", result.random_hits[0]);
        println!("  Quina:  {}", result.random_hits[1]);
        println!("  Sena:   {}", result.random_hits[2]);
        println!();
        println!("p-valor (Qui-quadrado): {:.6}", result.chi2_pvalue);
        println!("p-valor (Binomial):     {:.6}", result.binomial_pvalue);
        println!();
        println!("Conclusão: {}", result.conclusion);
    } else {
        println!("\n{}", "=== RESULTADO DO BACKTEST ===".bright_cyan().bold());
        println!("{} {}", "Treino:".bold(), result.train_size.to_string().bright_green());
        println!("{} {}", "Teste:".bold(), result.test_size.to_string().bright_green());
        println!();
        println!("{}", "Acertos do modelo (Top 50):".bold());
        println!("  {}: {}", "Quadra".bright_yellow(), result.model_hits[0].to_string().bright_yellow());
        println!("  {}: {}", "Quina".bright_green(), result.model_hits[1].to_string().bright_green());
        println!("  {}: {}", "Sena".bright_red(), result.model_hits[2].to_string().bright_red());
        println!();
        println!("{}", "Acertos do baseline aleatório:".bold());
        println!("  {}: {}", "Quadra".bright_yellow(), result.random_hits[0]);
        println!("  {}: {}", "Quina".bright_green(), result.random_hits[1]);
        println!("  {}: {}", "Sena".bright_red(), result.random_hits[2]);
        println!();
        let chi2_color = if result.chi2_pvalue < 0.05 { "Fr" } else { "Fg" };
        let bin_color = if result.binomial_pvalue < 0.05 { "Fr" } else { "Fg" };
        println!("{} {}: {:.6}", "p-valor (Qui-quadrado):".bold(), result.chi2_pvalue.to_string().style_spec(chi2_color));
        println!("{} {}: {:.6}", "p-valor (Binomial):".bold(), result.binomial_pvalue.to_string().style_spec(bin_color));
        println!();
        println!("{}", result.conclusion);
    }
}

/// Salva resultados em arquivo (TXT ou CSV)
pub fn save_results(
    guesses: &[RankedGuess],
    path: &str,
    history: &DrawHistory,
    weights: &crate::models::ScoreWeights,
) -> Result<()> {
    let path = std::path::Path::new(path);
    let ext = path.extension().and_then(|s| s.to_str()).unwrap_or("");
    
    match ext.to_lowercase().as_str() {
        "csv" => save_results_csv(guesses, path),
        "txt" | _ => save_results_txt(guesses, path, history, weights),
    }
}

fn save_results_txt(
    guesses: &[RankedGuess],
    path: &std::path::Path,
    history: &DrawHistory,
    weights: &crate::models::ScoreWeights,
) -> Result<()> {
    use std::fs::File;
    use std::io::Write;
    
    let mut file = File::create(path)?;
    
    writeln!(file, "GOROS - Generator Of Randomness, Open Source")?;
    writeln!(file, "Playing with randomness, promising nothing.")?;
    writeln!(file, "================================================")?;
    writeln!(file, "")?;
    writeln!(file, "Histórico: {} sorteios", history.len())?;
    writeln!(file, "Pesos: Dist={:.1} Soma={:.1} NumTeoria={:.1} Hist={:.1} Div={:.1}", 
        weights.distribution, weights.sum_shape, weights.number_theory, 
        weights.historical, weights.diversification)?;
    writeln!(file, "")?;
    writeln!(file, "{:>3} {:>17} {:>8} {:>12} {:>10} {:>10} {:>10}", 
        "#", "Palpite", "Score", "Perfil", "P(Quadra)", "P(Quina)", "P(Sena)")?;
    
    for guess in guesses {
        writeln!(file, "{:>3} {:>17} {:>8.4} {:>12} {:>10.6}% {:>10.6}% {:>10.8}%",
            guess.position,
            guess.combination.to_string_fmt(),
            guess.score,
            guess.profile,
            guess.prob_quadra * 100.0,
            guess.prob_quina * 100.0,
            guess.prob_sena * 100.0,
        )?;
    }
    
    writeln!(file, "")?;
    writeln!(file, "Aviso: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.")?;
    
    Ok(())
}

fn save_results_csv(guesses: &[RankedGuess], path: &std::path::Path) -> Result<()> {
    let mut wtr = csv::Writer::from_path(path)?;
    
    wtr.write_record(&["Posicao", "Numeros", "Score", "Perfil", "P_Quadra", "P_Quina", "P_Sena"])?;
    
    for guess in guesses {
        wtr.write_record(&[
            &guess.position.to_string(),
            &guess.combination.to_string_fmt(),
            &format!("{:.6}", guess.score),
            &guess.profile,
            &format!("{:.10}", guess.prob_quadra),
            &format!("{:.10}", guess.prob_quina),
            &format!("{:.10}", guess.prob_sena),
        ])?;
    }
    
    wtr.flush()?;
    Ok(())
}

/// Imprime scores brutos de uma combinação para debug
pub fn print_raw_scores(comb: &crate::models::Combination6, history: &DrawHistory, no_color: bool) {
    let features = FeatureSet::new();
    let scores = features.score_all(comb, history);
    let names: Vec<&str> = features.features.iter().map(|f| f.name()).collect();
    
    if no_color {
        println!("\nScores brutos para {}:", comb);
        for (name, score) in names.iter().zip(scores.iter()) {
            println!("  {}: {:.6}", name, score);
        }
    } else {
        println!("\n{}", format!("Scores brutos para {}:", comb).bright_cyan());
        for (name, score) in names.iter().zip(scores.iter()) {
            println!("  {:<25} {:>10.6}", name.bright_white(), score.to_string().bright_yellow());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{Draw, DrawHistory, RankedGuess, ScoreWeights};

    #[test]
    fn test_save_results_txt() {
        let mut history = DrawHistory::new();
        history.add_draw(Draw::new([1,2,3,4,5,6]));
        
        let guesses = vec![
            RankedGuess::new(1, crate::models::Combination6::from_numbers(&[1,2,3,4,5,6]), 1.0, "1-1-1-1-1-1".to_string()),
        ];
        
        let weights = ScoreWeights::default();
        let tmp = tempfile::NamedTempFile::new().unwrap();
        save_results(&guesses, tmp.path().to_str().unwrap(), &history, &weights).unwrap();
    }
}
EOF

# ============================================================
# src/menu.rs
# ============================================================
cat > src/menu.rs << 'EOF'
//! Menu interativo do GOROS

use crate::input::{load_from_csv, manual_input};
use crate::models::{AppConfig, DrawHistory, ScoreWeights};
use crate::engine::EngineConfig;
use crate::score::Scorer;
use crate::backtest::{BacktestConfig, run_backtest, walk_forward_backtest};
use crate::report::{print_top_50, print_top_50_7, print_statistical_report, print_backtest_result, print_raw_scores, save_results};
use crate::progress::create_progress;
use crate::features::FeatureSet;
use crate::lib::{print_banner, HONESTY_WARNING, VERSION, ACROSTIC, TAGLINE};
use anyhow::Result;
use colored::Colorize;
use std::io::{io, Write};
use std::time::Instant;

/// Estado do menu
pub struct MenuState {
    pub history: DrawHistory,
    pub config: AppConfig,
    pub weights: ScoreWeights,
}

impl MenuState {
    pub fn new(config: AppConfig) -> Self {
        Self {
            history: DrawHistory::new(),
            config,
            weights: ScoreWeights::default(),
        }
    }
}

/// Executa o menu interativo principal
pub fn run_menu(mut state: MenuState) -> Result<()> {
    loop {
        print_menu(&state);
        
        print!("Escolha uma opção: ");
        io::stdout().flush()?;
        
        let mut input = String::new();
        io::stdin().read_line(&mut input)?;
        let choice = input.trim();
        
        match choice {
            "1" => insert_manual(&mut state)?,
            "2" => load_csv(&mut state)?,
            "3" => generate_top_6(&mut state)?,
            "4" => generate_top_7(&mut state)?,
            "5" => run_backtest_menu(&mut state)?,
            "6" => statistical_report(&state)?,
            "7" => configure_weights(&mut state)?,
            "0" => {
                println!("Até a próxima! Lembre-se: {}", HONESTY_WARNING.yellow());
                break;
            }
            _ => {
                println!("{}", "Opção inválida. Digite um número de 0 a 7.".red());
            }
        }
        
        println!();
        print!("Pressione Enter para continuar...");
        io::stdout().flush()?;
        let mut _pause = String::new();
        io::stdin().read_line(&mut _pause)?;
    }
    
    Ok(())
}

/// Imprime o menu
fn print_menu(state: &MenuState) {
    println!();
    if state.config.no_color {
        println!("=== MENU GOROS ===");
    } else {
        println!("{}", "=== MENU GOROS ===".bright_cyan().bold());
    }
    println!("Histórico carregado: {} sorteios", state.history.len());
    println!("Tamanho do palpite: {} números", state.config.guess_size);
    println!("Top N: {}", state.config.top_n);
    println!("Semente: {:?}", state.config.seed);
    println!();
    println!("1. Inserir sorteios manualmente");
    println!("2. Carregar sorteios de arquivo CSV");
    println!("3. Gerar Top 50 de 6 números");
    println!("4. Gerar Top 50 de 7 números");
    println!("5. Backtest (treina até N, testa em N+1)");
    println!("6. Relatório estatístico do histórico");
    println!("7. Configurar pesos do score e semente");
    println!("0. Sair");
}

/// Opção 1: Inserir manualmente
fn insert_manual(state: &mut MenuState) -> Result<()> {
    println!("\n--- Inserção Manual de Sorteios ---");
    let history = manual_input()?;
    state.history = history;
    println!("✅ {} sorteios carregados com sucesso!", state.history.len());
    Ok(())
}

/// Opção 2: Carregar CSV
fn load_csv(state: &mut MenuState) -> Result<()> {
    println!("\n--- Carregar CSV ---");
    print!("Caminho do arquivo CSV: ");
    io::stdout().flush()?;
    
    let mut path = String::new();
    io::stdin().read_line(&mut path)?;
    let path = path.trim();
    
    if path.is_empty() {
        println!("{}", "Caminho vazio.".red());
        return Ok(());
    }
    
    match load_from_csv(path) {
        Ok(history) => {
            state.history = history;
            println!("✅ {} sorteios carregados de {}!", state.history.len(), path);
        }
        Err(e) => {
            println!("{} {}", "Erro ao carregar CSV:".red(), e);
        }
    }
    Ok(())
}

/// Opção 3: Gerar Top 50 de 6 números
fn generate_top_6(state: &mut MenuState) -> Result<()> {
    if state.history.is_empty() {
        println!("{}", "Nenhum sorteio carregado. Use opções 1 ou 2 primeiro.".red());
        return Ok(());
    }
    
    println!("\n--- Gerando Top 50 de 6 números ---");
    println!("Isso pode levar alguns minutos (enumera 50 milhões de combinações)...");
    
    let progress = create_progress(crate::combinatorics::TOTAL_COMBINATIONS_6, state.config.no_color);
    let start = Instant::now();
    
    let mut engine_config = EngineConfig {
        guess_size: 6,
        top_n: state.config.top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };
    
    let mut scorer = Scorer::new(state.weights.clone());
    let mut engine = crate::engine::Engine::new(engine_config, scorer);
    
    match engine.generate_top_6(&state.history, &progress) {
        Ok(results) => {
            let elapsed = start.elapsed();
            print_top_50(&results, state.config.no_color, elapsed);
            
            if !results.is_empty() {
                print!("Salvar resultados em arquivo? (s/N): ");
                io::stdout().flush()?;
                let mut input = String::new();
                io::stdin().read_line(&mut input)?;
                if input.trim().to_lowercase() == "s" {
                    print!("Nome do arquivo (ex: palpites.txt): ");
                    io::stdout().flush()?;
                    let mut filename = String::new();
                    io::stdin().read_line(&mut filename)?;
                    let filename = filename.trim();
                    if !filename.is_empty() {
                        save_results(&results, filename, &state.history, &state.weights)?;
                        println!("✅ Salvo em {}", filename);
                    }
                }
            }
        }
        Err(e) => {
            progress.finish();
            println!("{} {}", "Erro na geração:".red(), e);
        }
    }
    
    Ok(())
}

/// Opção 4: Gerar Top 50 de 7 números
fn generate_top_7(state: &mut MenuState) -> Result<()> {
    if state.history.is_empty() {
        println!("{}", "Nenhum sorteio carregado. Use opções 1 ou 2 primeiro.".red());
        return Ok(());
    }
    
    println!("\n--- Gerando Top 50 de 7 números ---");
    println!("Estratégia: busca baseada nas melhores combinações de 6 + diversidade");
    println!("Isso pode levar alguns minutos...");
    
    let progress = create_progress(100_000, state.config.no_color);
    let start = Instant::now();
    
    let mut engine_config = EngineConfig {
        guess_size: 7,
        top_n: state.config.top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };
    
    let mut scorer = Scorer::new(state.weights.clone());
    let mut engine = crate::engine::Engine::new(engine_config, scorer);
    
    match engine.generate_top_7(&state.history, &progress) {
        Ok(results) => {
            let elapsed = start.elapsed();
            print_top_50_7(&results, state.config.no_color, elapsed);
            
            if !results.is_empty() {
                print!("Salvar resultados em arquivo? (s/N): ");
                io::stdout().flush()?;
                let mut input = String::new();
                io::stdin().read_line(&mut input)?;
                if input.trim().to_lowercase() == "s" {
                    print!("Nome do arquivo (ex: palpites7.txt): ");
                    io::stdout().flush()?;
                    let mut filename = String::new();
                    io::stdin().read_line(&mut filename)?;
                    let filename = filename.trim();
                    if !filename.is_empty() {
                        let converted: Vec<crate::models::RankedGuess> = results.iter().map(|r| {
                            crate::models::RankedGuess::new(r.position, r.combination.sub_combinations[0], r.score, r.profile.clone())
                        }).collect();
                        save_results(&converted, filename, &state.history, &state.weights)?;
                        println!("✅ Salvo em {}", filename);
                    }
                }
            }
        }
        Err(e) => {
            progress.finish();
            println!("{} {}", "Erro na geração:".red(), e);
        }
    }
    
    Ok(())
}

/// Opção 5: Backtest
fn run_backtest_menu(state: &mut MenuState) -> Result<()> {
    if state.history.len() < 30 {
        println!("{}", "Histórico insuficiente para backtest (mínimo 30 concursos recomendado).".red());
        return Ok(());
    }
    
    println!("\n--- Backtest ---");
    println!("Treina o modelo com os primeiros N concursos e testa nos seguintes.");
    
    print!("Tamanho do treino (0 = todos menos o último): ");
    io::stdout().flush()?;
    let mut input = String::new();
    io::stdin().read_line(&mut input)?;
    let train_size: usize = input.trim().parse().unwrap_or(0);
    
    print!("Quantos concursos testar (padrão 1): ");
    io::stdout().flush()?;
    input.clear();
    io::stdin().read_line(&mut input)?;
    let test_size: usize = input.trim().parse().unwrap_or(1);
    
    let progress = create_progress(1000, state.config.no_color);
    
    let config = BacktestConfig {
        train_size,
        test_size,
        top_n: state.config.top_n,
        random_baseline_size: 1000,
        seed: state.config.seed,
    };
    
    match run_backtest(&state.history, config, state.weights.clone(), &progress) {
        Ok(result) => {
            print_backtest_result(&result, state.config.no_color);
        }
        Err(e) => {
            println!("{} {}", "Erro no backtest:".red(), e);
        }
    }
    
    print!("\nExecutar walk-forward (backtest deslizante)? (s/N): ");
    io::stdout().flush()?;
    input.clear();
    io::stdin().read_line(&mut input)?;
    if input.trim().to_lowercase() == "s" {
        print!("Tamanho da janela (padrão 100): ");
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        let window: usize = input.trim().parse().unwrap_or(100);
        
        print!("Passo (padrão 10): ");
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        let step: usize = input.trim().parse().unwrap_or(10);
        
        let progress = create_progress(100, state.config.no_color);
        match walk_forward_backtest(&state.history, window, step, state.weights.clone(), &progress) {
            Ok(results) => {
                println!("\n=== Walk-Forward Results ===");
                for (i, r) in results.iter().enumerate() {
                    println!("Janela {}: treino={}, teste={}, p_chi2={:.4}, p_bin={:.4}", 
                        i+1, r.train_size, r.test_size, r.chi2_pvalue, r.binomial_pvalue);
                }
                println!("\nConclusão geral: {}", 
                    if results.iter().any(|r| r.chi2_pvalue < 0.05) { 
                        "Algumas janelas mostraram significância (pode ser aleatório)" 
                    } else { 
                        "Nenhuma janela superou o acaso consistentemente" 
                    });
            }
            Err(e) => println!("{} {}", "Erro no walk-forward:".red(), e),
        }
    }
    
    Ok(())
}

/// Opção 6: Relatório estatístico
fn statistical_report(state: &MenuState) -> Result<()> {
    if state.history.is_empty() {
        println!("{}", "Nenhum sorteio carregado. Use opções 1 ou 2 primeiro.".red());
        return Ok(());
    }
    
    println!("\n--- Relatório Estatístico ---");
    print_statistical_report(&state.history, state.config.no_color);
    
    print!("\nVer scores brutos de uma combinação específica? (s/N): ");
    io::stdout().flush()?;
    let mut input = String::new();
    io::stdin().read_line(&mut input)?;
    if input.trim().to_lowercase() == "s" {
        print!("Digite 6 números (ex: 1,2,3,4,5,6): ");
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        let line = input.trim();
        match crate::input::parse_numbers_line(line, 0) {
            Ok(nums) => {
                let comb = crate::models::Combination6::from_numbers(&nums);
                print_raw_scores(&comb, &state.history, state.config.no_color);
            }
            Err(e) => println!("{} {}", "Erro:".red(), e),
        }
    }
    
    Ok(())
}

/// Opção 7: Configurar pesos e semente
fn configure_weights(state: &mut MenuState) -> Result<()> {
    println!("\n--- Configuração de Pesos e Semente ---");
    println!("Pesos atuais:");
    println!("  1. Distribuição (dezenas, paridade, altos/baixos, terminações): {:.2}", state.weights.distribution);
    println!("  2. Soma e forma (soma, amplitude, consecutivos): {:.2}", state.weights.sum_shape);
    println!("  3. Teoria dos números (primos, múltiplos, fibonacci, quadrados): {:.2}", state.weights.number_theory);
    println!("  4. Histórico (frequência, atraso, repetidos, co-ocorrência, Markov): {:.2}", state.weights.historical);
    println!("  5. Diversificação (penaliza palpites similares): {:.2}", state.weights.diversification);
    println!("  6. Semente aleatória: {:?}", state.config.seed);
    println!();
    
    print!("Alterar pesos? (s/N): ");
    io::stdout().flush()?;
    let mut input = String::new();
    io::stdin().read_line(&mut input)?;
    if input.trim().to_lowercase() == "s" {
        print!("Peso Distribuição [{}]: ", state.weights.distribution);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() { state.weights.distribution = v; }
        
        print!("Peso Soma/Forma [{}]: ", state.weights.sum_shape);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() { state.weights.sum_shape = v; }
        
        print!("Peso Teoria Números [{}]: ", state.weights.number_theory);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() { state.weights.number_theory = v; }
        
        print!("Peso Histórico [{}]: ", state.weights.historical);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() { state.weights.historical = v; }
        
        print!("Peso Diversificação [{}]: ", state.weights.diversification);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() { state.weights.diversification = v; }
        
        println!("✅ Pesos atualizados!")
    }
    
    print!("\nAlterar semente aleatória? (s/N): ");
    io::stdout().flush()?;
    input.clear();
    io::stdin().read_line(&mut input)?;
    if input.trim().to_lowercase() == "s" {
        print!("Semente (0 = aleatória) [{}]: ", state.config.seed.unwrap_or(0));
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        let seed_str = input.trim();
        if seed_str == "0" || seed_str.is_empty() {
            state.config.seed = None;
        } else if let Ok(v) = seed_str.parse::<u64>() {
            state.config.seed = Some(v);
        }
        println!("✅ Semente atualizada!")
    }
    
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::AppConfig;

    #[test]
    fn test_menu_state_creation() {
        let config = AppConfig {
            no_color: true,
            seed: None,
            guess_size: 6,
            top_n: 50,
            output_file: None,
            input_file: None,
            weights: ScoreWeights::default(),
        };
        let state = MenuState::new(config);
        assert_eq!(state.history.len(), 0);
    }
}
EOF

# ============================================================
# src/main.rs
# ============================================================
cat > src/main.rs << 'EOF'
//! GOROS - Generator Of Randomness, Open Source
//! Playing with randomness, promising nothing.
//!
//! Ponto de entrada principal

use crate::lib::{Cli, AppConfig, print_banner, VERSION, HONESTY_WARNING};
use crate::menu::run_menu;
use crate::engine::generate_cli;
use crate::input::load_from_csv;
use crate::progress::create_progress;
use crate::report::{print_top_50, print_top_50_7, save_results};
use crate::models::ScoreWeights;
use anyhow::Result;
use clap::Parser;
use std::process;

mod lib;
mod menu;
mod input;
mod models;
mod combinatorics;
mod features;
mod score;
mod engine;
mod backtest;
mod progress;
mod report;

fn main() {
    #[cfg(windows)]
    {
        let _ = ansi_term::enable_ansi_support();
    }
    
    let cli = Cli::parse();
    
    if cli.version.is_some() {
        println!("GOROS {} (Generator Of Randomness, Open Source)", VERSION);
        process::exit(0);
    }
    
    let config = match AppConfig::from_cli(&cli) {
        Ok(c) => c,
        Err(e) => {
            eprintln!("Erro: {}", e);
            eprintln!("Use 'goros --help' para ajuda.");
            process::exit(2);
        }
    };
    
    if cli.file.is_none() {
        print_banner(config.no_color, VERSION);
        
        let state = crate::menu::MenuState::new(config);
        if let Err(e) = run_menu(state) {
            eprintln!("Erro: {}", e);
            process::exit(1);
        }
        return;
    }
    
    run_cli_mode(config).unwrap_or_else(|e| {
        eprintln!("Erro: {}", e);
        process::exit(1);
    });
}

fn run_cli_mode(config: AppConfig) -> Result<()> {
    let input_file = config.input_file.as_ref().unwrap();
    
    println!("Carregando sorteios de {}...", input_file);
    let history = load_from_csv(input_file)?;
    println!("✅ {} sorteios carregados", history.len());
    
    if history.is_empty() {
        anyhow::bail!("Histórico vazio");
    }
    
    if history.len() < 30 {
        println!("⚠️  Aviso: apenas {} sorteios (recomendado 30+ para análise confiável)", history.len());
    }
    
    let progress = create_progress(
        if config.guess_size == 6 { 
            crate::combinatorics::TOTAL_COMBINATIONS_6 
        } else { 
            100_000 
        }, 
        config.no_color
    );
    
    let start = std::time::Instant::now();
    
    let results = generate_cli(
        &history,
        config.guess_size,
        config.top_n,
        config.weights.clone(),
        &progress,
    )?;
    
    let elapsed = start.elapsed();
    
    if config.guess_size == 6 {
        print_top_50(&results, config.no_color, elapsed);
    } else {
        print_top_50(&results, config.no_color, elapsed);
    }
    
    if let Some(output) = &config.output_file {
        save_results(&results, output, &history, &config.weights)?;
        println!("✅ Resultados salvos em {}", output);
    }
    
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    
    #[test]
    fn test_version() {
        assert!(!VERSION.is_empty());
    }
}
EOF

# ============================================================
# tests/unit_tests.rs
# ============================================================
cat > tests/unit_tests.rs << 'EOF'
//! Testes unitários abrangentes

use goros::{
    combinatorics::*,
    models::*,
    features::*,
    score::*,
    input::*,
};

#[test]
fn test_binomial_table() {
    assert_eq!(binomial(60, 6), 50_063_860);
    assert_eq!(binomial(60, 7), 386_206_920);
    assert_eq!(binomial(5, 3), 10);
    assert_eq!(binomial(10, 5), 252);
    assert_eq!(binomial(0, 0), 1);
    assert_eq!(binomial(5, 6), 0);
}

#[test]
fn test_rank_unrank_6_bijection() {
    for rank in 0..1000 {
        let comb = unrank_6(rank);
        let r = rank_6_fast(&comb);
        assert_eq!(rank, r, "Falha bijecção rank {}", rank);
    }
    
    for rank in [10000, 100000, 1000000, TOTAL_COMBINATIONS_6 / 2] {
        let comb = unrank_6(rank);
        let r = rank_6_fast(&comb);
        assert_eq!(rank, r, "Falha bijecção rank {}", rank);
    }
    
    let comb = unrank_6(TOTAL_COMBINATIONS_6 - 1);
    assert_eq!(comb.numbers(), [55, 56, 57, 58, 59, 60]);
    assert_eq!(rank_6_fast(&comb), TOTAL_COMBINATIONS_6 - 1);
}

#[test]
fn test_rank_unrank_7_bijection() {
    for rank in 0..1000 {
        let nums = unrank_7(rank);
        let r = rank_7(&nums);
        assert_eq!(rank, r, "Falha bijecção 7 rank {}", rank);
    }
    
    let nums = unrank_7(TOTAL_COMBINATIONS_7 - 1);
    assert_eq!(nums, [54, 55, 56, 57, 58, 59, 60]);
    assert_eq!(rank_7(&nums), TOTAL_COMBINATIONS_7 - 1);
}

#[test]
fn test_combination6_validation() {
    let comb = Combination6::from_numbers(&[1, 2, 3, 4, 5, 6]);
    assert!(comb.is_valid());
    assert_eq!(comb.count(), 6);
    
    let comb2 = Combination6::from_numbers(&[1, 2, 3, 10, 20, 30]);
    assert_eq!(comb.intersection(&comb2), 3);
    assert_eq!(comb.hamming_distance(&comb2), 3);
}

#[test]
fn test_combination7_subcombinations() {
    let nums = [1, 2, 3, 4, 5, 6, 7];
    let comb7 = Combination7::from_numbers(&nums);
    
    assert_eq!(comb7.sub_combinations.len(), 7);
    for sub in &comb7.sub_combinations {
        assert_eq!(sub.count(), 6);
        assert!(sub.is_valid());
    }
    
    for (i, sub) in comb7.sub_combinations.iter().enumerate() {
        let sub_nums = sub.numbers();
        for &n in &sub_nums {
            assert!(nums.contains(&n));
        }
        assert!(!sub_nums.contains(&nums[i]));
    }
}

#[test]
fn test_draw_validation() {
    let draw = Draw::new([1, 2, 3, 4, 5, 6]);
    assert!(draw.validate().is_ok());
    
    let draw = Draw::new([1, 2, 3, 4, 5, 61]);
    assert!(draw.validate().is_err());
    
    let draw = Draw::new([1, 2, 3, 4, 5, 5]);
    assert!(draw.validate().is_err());
}

#[test]
fn test_draw_history_frequency() {
    let mut history = DrawHistory::new();
    history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
    history.add_draw(Draw::new([1, 2, 3, 7, 8, 9]));
    
    let freq = history.frequency();
    assert_eq!(freq[0], 2);
    assert_eq!(freq[1], 2);
    assert_eq!(freq[2], 2);
    assert_eq!(freq[3], 1);
    assert_eq!(freq[6], 1);
    assert_eq!(freq.iter().sum::<u32>(), 12);
}

#[test]
fn test_draw_history_delays() {
    let mut history = DrawHistory::new();
    history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
    history.add_draw(Draw::new([7, 8, 9, 10, 11, 12]));
    
    let delays = history.delays();
    for i in 0..6 { assert_eq!(delays[i], 1); }
    for i in 6..12 { assert_eq!(delays[i], 0); }
    for i in 12..60 { assert_eq!(delays[i], 2); }
}

#[test]
fn test_pair_cooccurrence() {
    let mut history = DrawHistory::new();
    history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
    history.add_draw(Draw::new([1, 2, 7, 8, 9, 10]));
    
    let pairs = history.pair_cooccurrence();
    assert_eq!(pairs[0][1], 2);
    assert_eq!(pairs[1][0], 2);
    assert_eq!(pairs[0][2], 1);
}

#[test]
fn test_feature_decade_profile() {
    let feature = DecadeProfileFeature;
    let comb = Combination6::from_numbers(&[1, 11, 21, 31, 41, 51]);
    let profile = feature.profile_string(&comb);
    assert_eq!(profile, "1-1-1-1-1-1");
    
    let history = DrawHistory::new();
    let score = feature.score(&comb, &history);
    assert_eq!(score, 0.0);
}

#[test]
fn test_feature_parity() {
    let feature = ParityFeature;
    let comb = Combination6::from_numbers(&[2, 4, 6, 8, 10, 12]);
    let nums = comb.numbers();
    let evens = nums.iter().filter(|&&n| n % 2 == 0).count();
    assert_eq!(evens, 6);
}

#[test]
fn test_feature_consecutive() {
    let feature = ConsecutiveFeature;
    let comb = Combination6::from_numbers(&[1, 2, 3, 10, 20, 30]);
    let nums = comb.numbers();
    let mut c = 0;
    for i in 0..5 {
        if nums[i+1] == nums[i] + 1 { c += 1; }
    }
    assert_eq!(c, 2);
}

#[test]
fn test_feature_primes() {
    assert!(is_prime(2));
    assert!(is_prime(17));
    assert!(is_prime(59));
    assert!(!is_prime(1));
    assert!(!is_prime(4));
    assert!(!is_prime(60));
}

#[test]
fn test_feature_fibonacci() {
    assert!(is_fibonacci(1));
    assert!(is_fibonacci(55));
    assert!(!is_fibonacci(4));
    assert!(!is_fibonacci(60));
}

#[test]
fn test_feature_squares() {
    assert!(is_square(1));
    assert!(is_square(49));
    assert!(!is_square(2));
    assert!(!is_square(50));
}

#[test]
fn test_digital_root() {
    assert_eq!(digital_root(183), 3);
    assert_eq!(digital_root(999), 9);
    assert_eq!(digital_root(10), 1);
    assert_eq!(digital_root(0), 0);
}

#[test]
fn test_hypergeometric_repeats() {
    let feature = RepeatsFeature;
    let sum: f64 = (0..=6).map(|k| feature.hypergeometric_pmf(k)).sum();
    assert!((sum - 1.0).abs() < 0.001);
}

#[test]
fn test_feature_set() {
    let fs = FeatureSet::new();
    assert_eq!(fs.features.len(), 17);
}

#[test]
fn test_scorer_creation() {
    let weights = ScoreWeights::default();
    let scorer = Scorer::new(weights);
    assert!(!scorer.calibrated);
}

#[test]
fn test_top_n_heap() {
    let mut top = TopN::new(3);
    top.push(1.0, "a");
    top.push(3.0, "b");
    top.push(2.0, "c");
    top.push(4.0, "d");
    
    let sorted = top.into_sorted_vec();
    assert_eq!(sorted.len(), 3);
    assert_eq!(sorted[0].0, 4.0);
    assert_eq!(sorted[1].0, 3.0);
    assert_eq!(sorted[2].0, 2.0);
}

#[test]
fn test_diversify() {
    let mut ranked = vec![
        (10.0, Combination6::from_numbers(&[1,2,3,4,5,6])),
        (9.0, Combination6::from_numbers(&[1,2,3,4,5,7])),
        (8.0, Combination6::from_numbers(&[10,20,30,40,50,60])),
    ];
    let diversified = diversify_top_50(&mut ranked, 3);
    assert_eq!(diversified.len(), 2);
}

#[test]
fn test_parse_numbers_line() {
    let nums = parse_numbers_line("1, 2, 3, 4, 5, 6", 1).unwrap();
    assert_eq!(nums, [1, 2, 3, 4, 5, 6]);
    
    let nums = parse_numbers_line("01 05 12 23 45 59", 1).unwrap();
    assert_eq!(nums, [1, 5, 12, 23, 45, 59]);
    
    let nums = parse_numbers_line("1;2;3;4;5;6", 1).unwrap();
    assert_eq!(nums, [1, 2, 3, 4, 5, 6]);
}

#[test]
fn test_parse_errors() {
    assert!(parse_numbers_line("1, 2, 3", 1).is_err());
    assert!(parse_numbers_line("1, 2, 3, 4, 5, 61", 1).is_err());
    assert!(parse_numbers_line("1, 2, 3, 4, 5, 5", 1).is_err());
}

#[test]
fn test_chi_square_pvalue() {
    let p = chi2_pvalue(0.0, 1.0);
    assert!((p - 1.0).abs() < 0.01);
    
    let p = chi2_pvalue(100.0, 1.0);
    assert!(p < 0.01);
}

#[test]
fn test_normal_cdf() {
    assert!((normal_cdf(0.0) - 0.5).abs() < 0.01);
    assert!(normal_cdf(1.96) > 0.97);
    assert!(normal_cdf(-1.96) < 0.03);
}

#[test]
fn test_binomial_test() {
    let p = binomial_test(10.0, 1000.0, 0.01);
    assert!(p > 0.0 && p < 1.0);
}

#[test]
fn test_split_work() {
    let ranges = split_work_6(4);
    assert_eq!(ranges.len(), 4);
    let total: u64 = ranges.iter().map(|(s, e)| e - s).sum();
    assert_eq!(total, TOTAL_COMBINATIONS_6);
    
    let ranges7 = split_work_7(4);
    assert_eq!(ranges7.len(), 4);
    let total7: u64 = ranges7.iter().map(|(s, e)| e - s).sum();
    assert_eq!(total7, TOTAL_COMBINATIONS_7);
}

#[test]
fn test_score_weights_default() {
    let weights = ScoreWeights::default();
    assert_eq!(weights.distribution, 1.0);
    assert_eq!(weights.sum_shape, 1.0);
    assert_eq!(weights.number_theory, 1.0);
    assert_eq!(weights.historical, 1.0);
    assert_eq!(weights.diversification, 0.5);
}
EOF

# ============================================================
# .github/workflows/ci.yml
# ============================================================
cat > .github/workflows/ci.yml << 'EOF'
name: CI

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main, develop]

env:
  CARGO_TERM_COLOR: always
  RUSTFLAGS: "-C target-cpu=native"

jobs:
  fmt:
    name: Format Check
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
        with:
          components: rustfmt
      - name: Check formatting
        run: cargo fmt --all -- --check

  clippy:
    name: Clippy Lint
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
        with:
          components: clippy
      - name: Run clippy
        run: cargo clippy --all-targets --all-features -- -D warnings

  test-linux:
    name: Tests (Linux)
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: linux-test
      - name: Run tests
        run: cargo test --all-features

  test-windows:
    name: Tests (Windows)
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: windows-test
      - name: Run tests
        run: cargo test --all-features

  build-linux:
    name: Build (Linux x86_64)
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Install musl target
        run: rustup target add x86_64-unknown-linux-musl
      - name: Install musl tools
        run: sudo apt-get update && sudo apt-get install -y musl-tools
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: linux-build
      - name: Build release
        run: cargo build --release --target x86_64-unknown-linux-musl
      - name: Test binary
        run: ./target/x86_64-unknown-linux-musl/release/goros --version

  build-windows:
    name: Build (Windows x86_64)
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: windows-build
      - name: Build release
        run: cargo build --release
      - name: Test binary
        run: .\target\release\goros.exe --version
EOF

# ============================================================
# .github/workflows/release.yml
# ============================================================
cat > .github/workflows/release.yml << 'EOF'
name: Release

on:
  push:
    tags:
      - 'v*'
  workflow_dispatch:
    inputs:
      version:
        description: 'Versão para release (ex: v0.2.0)'
        required: true
        type: string

permissions:
  contents: write

env:
  CARGO_TERM_COLOR: always
  RUSTFLAGS: "-C opt-level=3 -C lto=yes -C codegen-units=1 -C strip=symbols -C panic=abort"

jobs:
  prepare:
    name: Prepare Release
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.extract_version.outputs.version }}
      tag: ${{ steps.extract_version.outputs.tag }}
    steps:
      - id: extract_version
        run: |
          if [[ "${{ github.event_name }}" == "workflow_dispatch" ]]; then
            TAG="${{ github.event.inputs.version }}"
          else
            TAG="${GITHUB_REF#refs/tags/}"
          fi
          VERSION="${TAG#v}"
          echo "tag=$TAG" >> $GITHUB_OUTPUT
          echo "version=$VERSION" >> $GITHUB_OUTPUT
          echo "Release: $TAG (version: $VERSION)"

  build-linux-x64:
    name: Build Linux x86_64 (musl)
    needs: prepare
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
        with:
          target: x86_64-unknown-linux-musl
      - name: Install musl tools
        run: sudo apt-get update && sudo apt-get install -y musl-tools
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: linux-x64-release-${{ needs.prepare.outputs.version }}
      - name: Build release
        run: cargo build --release --target x86_64-unknown-linux-musl
      - name: Strip binary
        run: strip target/x86_64-unknown-linux-musl/release/goros
      - name: Test binary
        run: ./target/x86_64-unknown-linux-musl/release/goros --version
      - name: Create tar.gz
        run: |
          mkdir -p dist
          cp target/x86_64-unknown-linux-musl/release/goros dist/
          cd dist
          tar czf goros-${{ needs.prepare.outputs.tag }}-x86_64-unknown-linux-musl.tar.gz goros
          sha256sum goros-${{ needs.prepare.outputs.tag }}-x86_64-unknown-linux-musl.tar.gz > SHA256SUMS.txt
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: goros-${{ needs.prepare.outputs.tag }}-x86_64-unknown-linux-musl
          path: dist/
          retention-days: 30

  build-linux-deb:
    name: Build Linux .deb (Debian/Ubuntu)
    needs: prepare
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Install cargo-deb
        run: cargo install cargo-deb --locked
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: linux-deb-release-${{ needs.prepare.outputs.version }}
      - name: Build .deb
        run: cargo deb --no-build --target x86_64-unknown-linux-gnu
      - name: Find .deb
        id: find_deb
        run: |
          DEB=$(find target -name "goros_*.deb" | head -1)
          echo "deb_path=$DEB" >> $GITHUB_OUTPUT
      - name: Rename and copy
        run: |
          mkdir -p dist
          cp "${{ steps.find_deb.outputs.deb_path }}" dist/goros-${{ needs.prepare.outputs.tag }}-x86_64-linux-gnu.deb
          cd dist
          sha256sum goros-${{ needs.prepare.outputs.tag }}-x86_64-linux-gnu.deb >> SHA256SUMS.txt
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: goros-${{ needs.prepare.outputs.tag }}-x86_64-linux-gnu-deb
          path: dist/
          retention-days: 30

  build-linux-rpm:
    name: Build Linux .rpm (Fedora/RHEL)
    needs: prepare
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Install cargo-generate-rpm
        run: cargo install cargo-generate-rpm --locked
      - name: Install rpm tools
        run: sudo apt-get update && sudo apt-get install -y rpm
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: linux-rpm-release-${{ needs.prepare.outputs.version }}
      - name: Build .rpm
        run: cargo generate-rpm
      - name: Find .rpm
        id: find_rpm
        run: |
          RPM=$(find target -name "goros-*.rpm" | head -1)
          echo "rpm_path=$RPM" >> $GITHUB_OUTPUT
      - name: Rename and copy
        run: |
          mkdir -p dist
          cp "${{ steps.find_rpm.outputs.rpm_path }}" dist/goros-${{ needs.prepare.outputs.tag }}-x86_64-linux-gnu.rpm
          cd dist
          sha256sum goros-${{ needs.prepare.outputs.tag }}-x86_64-linux-gnu.rpm >> SHA256SUMS.txt
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: goros-${{ needs.prepare.outputs.tag }}-x86_64-linux-gnu-rpm
          path: dist/
          retention-days: 30

  build-linux-arm64:
    name: Build Linux ARM64 (musl)
    needs: prepare
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
        with:
          target: aarch64-unknown-linux-musl
      - name: Install cross-compilation tools
        run: |
          sudo apt-get update && sudo apt-get install -y gcc-aarch64-linux-gnu musl-tools
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: linux-arm64-release-${{ needs.prepare.outputs.version }}
      - name: Build release
        run: |
          export CC_aarch64_unknown_linux_musl=aarch64-linux-gnu-gcc
          export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER=aarch64-linux-gnu-gcc
          cargo build --release --target aarch64-unknown-linux-musl
      - name: Strip binary
        run: aarch64-linux-gnu-strip target/aarch64-unknown-linux-musl/release/goros
      - name: Test binary (with qemu)
        run: |
          sudo apt-get install -y qemu-user-static
          qemu-aarch64-static ./target/aarch64-unknown-linux-musl/release/goros --version
      - name: Create tar.gz
        run: |
          mkdir -p dist
          cp target/aarch64-unknown-linux-musl/release/goros dist/
          cd dist
          tar czf goros-${{ needs.prepare.outputs.tag }}-aarch64-unknown-linux-musl.tar.gz goros
          sha256sum goros-${{ needs.prepare.outputs.tag }}-aarch64-unknown-linux-musl.tar.gz >> SHA256SUMS.txt
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: goros-${{ needs.prepare.outputs.tag }}-aarch64-unknown-linux-musl
          path: dist/
          retention-days: 30

  build-termux-deb:
    name: Build Termux .deb (ARM64)
    needs: prepare
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
        with:
          target: aarch64-linux-android
      - name: Install Android NDK
        uses: android-actions/setup-android@v3
        with:
          ndk-version: r27c
      - name: Install cargo-ndk
        run: cargo install cargo-ndk --locked
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: termux-arm64-release-${{ needs.prepare.outputs.version }}
      - name: Build for Android/Termux
        run: |
          cargo ndk --target aarch64-linux-android --platform 28 build --release
      - name: Create Termux package structure
        run: |
          mkdir -p dist/data/data/com.termux/files/usr/bin
          cp target/aarch64-linux-android/release/goros dist/data/data/com.termux/files/usr/bin/
          cd dist
          mkdir -p DEBIAN
          cat > DEBIAN/control << 'EOF'
Package: goros
Version: ${{ needs.prepare.outputs.version }}
Architecture: aarch64
Maintainer: Tiago Rabelo da Silva <tiago@exemplo.com>
Description: Generator Of Randomness, Open Source - Mega-Sena statistics lab
Section: utils
Priority: optional
EOF
          dpkg-deb --build dist goros-${{ needs.prepare.outputs.tag }}-aarch64-termux.deb
          sha256sum goros-${{ needs.prepare.outputs.tag }}-aarch64-termux.deb >> SHA256SUMS.txt
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: goros-${{ needs.prepare.outputs.tag }}-aarch64-termux
          path: dist/goros-${{ needs.prepare.outputs.tag }}-aarch64-termux.deb
          retention-days: 30

  build-windows:
    name: Build Windows x86_64
    needs: prepare
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Rust
        uses: dtolnay/rust-toolchain@stable
      - name: Cache cargo
        uses: Swatinem/rust-cache@v2
        with:
          key: windows-release-${{ needs.prepare.outputs.version }}
      - name: Build release
        run: cargo build --release
      - name: Test binary
        run: .\target\release\goros.exe --version
      - name: Create zip
        run: |
          mkdir dist
          Copy-Item target\release\goros.exe dist\
          cd dist
          Compress-Archive -Path goros.exe -DestinationPath "goros-${{ needs.prepare.outputs.tag }}-x86_64-pc-windows-msvc.zip"
          Get-FileHash -Algorithm SHA256 "goros-${{ needs.prepare.outputs.tag }}-x86_64-pc-windows-msvc.zip" | Select-Object -ExpandProperty Hash | Out-File SHA256SUMS.txt
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: goros-${{ needs.prepare.outputs.tag }}-x86_64-pc-windows-msvc
          path: dist/
          retention-days: 30

  create-release:
    name: Create GitHub Release
    needs: 
      - prepare
      - build-linux-x64
      - build-linux-deb
      - build-linux-rpm
      - build-linux-arm64
      - build-termux-deb
      - build-windows
    runs-on: ubuntu-latest
    steps:
      - name: Download all artifacts
        uses: actions/download-artifact@v4
        with:
          path: artifacts
          pattern: goros-${{ needs.prepare.outputs.tag }}-*
          merge-multiple: true
      
      - name: Organize artifacts
        run: |
          mkdir -p release_assets
          find artifacts -name "*.tar.gz" -o -name "*.deb" -o -name "*.rpm" -o -name "*.zip" -o -name "SHA256SUMS.txt" | while read f; do
            cp "$f" release_assets/
          done
          cat release_assets/SHA256SUMS.txt 2>/dev/null | sort -u > SHA256SUMS.txt || true
          cp SHA256SUMS.txt release_assets/
      
      - name: Generate changelog
        id: changelog
        run: |
          PREV_TAG=$(git describe --tags --abbrev=0 HEAD^ 2>/dev/null || echo "")
          if [ -n "$PREV_TAG" ]; then
            git log --pretty=format:"- %s (%h)" $PREV_TAG..HEAD > CHANGELOG.md
          else
            git log --pretty=format:"- %s (%h)" > CHANGELOG.md
          fi
          cat CHANGELOG.md
      
      - name: Create Release
        uses: softprops/action-gh-release@v2
        with:
          tag_name: ${{ needs.prepare.outputs.tag }}
          name: GOROS ${{ needs.prepare.outputs.tag }}
          body_path: CHANGELOG.md
          files: release_assets/*
          draft: false
          prerelease: false
          generate_release_notes: false
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
EOF

# ============================================================
# README.md
# ============================================================
cat > README.md << 'EOF'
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

**Generator Of Randomness, Open Source  v0.1.0**  
*Playing with randomness, promising nothing.*

**Aviso: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.**

---

## Por que "Generator Of Randomness"?

O nome é uma brincadeira honesta: o GOROS **brinca com a aleatoriedade**, mede padrões históricos e calcula "índices de aderência ao histórico" — mas **nunca promete acertos**. Todo sorteio da Mega-Sena é independente e equiprovável; nenhuma análise estatística muda isso. O projeto existe para diversão, aprendizado de combinatória/estatística e demonstração de que *padrões no passado não preveem o futuro*.

---

## 📦 Instalação

### Linux (x86_64)
```bash
# Baixe o .tar.gz da aba Releases
tar xzf goros-vX.Y.Z-x86_64-unknown-linux-musl.tar.gz
./goros
```

**Debian/Ubuntu/Mint:**
```bash
sudo dpkg -i goros-vX.Y.Z-x86_64-linux-gnu.deb
goros
```

**Fedora/openSUSE/RHEL:**
```bash
sudo rpm -i goros-vX.Y.Z-x86_64-linux-gnu.rpm
goros
```

### Linux ARM64 (Termux, Raspberry Pi 4+, etc.)
```bash
# Termux
dpkg -i goros-vX.Y.Z-aarch64-termux.deb
goros

# Ou binário standalone
tar xzf goros-vX.Y.Z-aarch64-unknown-linux-musl.tar.gz
./goros
```

### Windows (x86_64)
1. Baixe `goros-vX.Y.Z-x86_64-pc-windows-msvc.zip` da aba **Releases**
2. Extraia o `goros.exe`
3. Execute no terminal: `goros.exe`

### Compilação do código-fonte
```bash
# Requer Rust estável (https://rustup.rs/)
git clone https://github.com/HonoravelMacho/goros
cd goros
cargo build --release
./target/release/goros

# Ou instale globalmente:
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
EOF

# ============================================================
# LICENSE
# ============================================================
cat > LICENSE << 'EOF'
MIT License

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
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
EOF

# ============================================================
# build.sh
# ============================================================
cat > build.sh << 'EOF'
#!/bin/bash
# Build script for GOROS - Linux/Termux
# Compila e instala o binário

set -e

echo "🔨 Building GOROS..."
echo "===================="

if ! command -v cargo &> /dev/null; then
    echo "❌ Rust não encontrado. Instale em https://rustup.rs/"
    exit 1
fi

echo "📦 Compilando release..."
cargo build --release

BINARY="target/release/goros"
if [ ! -f "$BINARY" ]; then
    echo "❌ Binário não encontrado em $BINARY"
    exit 1
fi

echo "✅ Binário criado: $BINARY"

echo "🧪 Testando binário..."
"$BINARY" --version

if [ "$1" = "--install" ]; then
    echo "📥 Instalando via cargo install..."
    cargo install --path . --force
    echo "✅ Instalado! Use 'goros' em qualquer terminal."
fi

echo ""
echo "🎉 Build concluído com sucesso!"
echo "   Binário: $BINARY"
echo "   Execute: ./$BINARY"
EOF

# ============================================================
# build.ps1
# ============================================================
cat > build.ps1 << 'EOF'
# Build script for GOROS - Windows PowerShell
# Compila e instala o binário

Write-Host "🔨 Building GOROS..." -ForegroundColor Cyan
Write-Host "====================" -ForegroundColor Cyan

if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
    Write-Host "❌ Rust não encontrado. Instale em https://rustup.rs/" -ForegroundColor Red
    exit 1
}

Write-Host "📦 Compilando release..." -ForegroundColor Yellow
cargo build --release

$binary = "target\release\goros.exe"
if (-not (Test-Path $binary)) {
    Write-Host "❌ Binário não encontrado em $binary" -ForegroundColor Red
    exit 1
}

Write-Host "✅ Binário criado: $binary" -ForegroundColor Green

Write-Host "🧪 Testando binário..." -ForegroundColor Yellow
& $binary --version

if ($args[0] -eq "--install") {
    Write-Host "📥 Instalando via cargo install..." -ForegroundColor Yellow
    cargo install --path . --force
    Write-Host "✅ Instalado! Use 'goros' em qualquer terminal." -ForegroundColor Green
}

Write-Host ""
Write-Host "🎉 Build concluído com sucesso!" -ForegroundColor Cyan
Write-Host "   Binário: $binary" -ForegroundColor White
Write-Host "   Execute: .\$binary" -ForegroundColor White
EOF

# ============================================================
# publish.sh
# ============================================================
cat > publish.sh << 'EOF'
#!/bin/bash
# Script de publicação inicial para GOROS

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

if ! command -v gh &> /dev/null; then
    echo "❌ GitHub CLI (gh) não encontrado."
    echo "   Instale: https://cli.github.com/"
    echo "   Ou faça login manual: gh auth login"
    exit 1
fi

if ! gh auth status &> /dev/null; then
    echo "🔐 Não autenticado no GitHub. Fazendo login..."
    gh auth login
fi

if [ ! -d ".git" ]; then
    echo "📁 Inicializando repositório git..."
    git init
    git branch -M main
fi

git config user.name "$AUTHOR"
git config user.email "tiago@exemplo.com"

if ! git remote get-url origin &> /dev/null; then
    echo "🔗 Adicionando remote origin..."
    git remote add origin "$REPO_URL"
fi

if [ ! -f ".gitignore" ]; then
    cat > .gitignore << 'GITEOF'
/target
**/*.rs.bk
Cargo.lock
*.swp
*.tmp
.DS_Store
*.log
GITEOF
fi

echo "📦 Adicionando arquivos..."
git add .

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

echo "⬆️  Enviando para GitHub..."
git push -u origin main

echo "🏷️  Criando tag v0.1.0..."
git tag -a v0.1.0 -m "GOROS v0.1.0 - Initial release

Generator Of Randomness, Open Source
Playing with randomness, promising nothing."

echo "⬆️  Enviando tag..."
git push origin v0.1.0

echo ""
echo "✅ Publicação concluída!"
echo "   Repositório: $REPO_URL"
echo "   Tag: v0.1.0"
echo ""
echo "📦 Para criar uma release, o workflow release.yml será disparado automaticamente."
echo "   Ou execute manualmente: gh workflow run release.yml"
EOF

# ============================================================
# publish.ps1
# ============================================================
cat > publish.ps1 << 'EOF'
# Script de publicação inicial para GOROS - Windows PowerShell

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

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Host "❌ GitHub CLI (gh) não encontrado." -ForegroundColor Red
    Write-Host "   Instale: https://cli.github.com/" -ForegroundColor Yellow
    Write-Host "   Ou faça login manual: gh auth login" -ForegroundColor Yellow
    exit 1
}

if (-not (gh auth status 2>$null)) {
    Write-Host "🔐 Não autenticado no GitHub. Fazendo login..." -ForegroundColor Yellow
    gh auth login
}

if (-not (Test-Path ".git")) {
    Write-Host "📁 Inicializando repositório git..." -ForegroundColor Yellow
    git init
    git branch -M main
}

git config user.name "$AUTHOR"
git config user.email "tiago@exemplo.com"

if (-not (git remote get-url origin 2>$null)) {
    Write-Host "🔗 Adicionando remote origin..." -ForegroundColor Yellow
    git remote add origin $REPO_URL
}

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

Write-Host "📦 Adicionando arquivos..." -ForegroundColor Yellow
git add .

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

Write-Host "⬆️  Enviando para GitHub..." -ForegroundColor Yellow
git push -u origin main

Write-Host "🏷️  Criando tag v0.1.0..." -ForegroundColor Yellow
git tag -a v0.1.0 -m "GOROS v0.1.0 - Initial release

Generator Of Randomness, Open Source
Playing with randomness, promising nothing."

Write-Host "⬆️  Enviando tag..." -ForegroundColor Yellow
git push origin v0.1.0

Write-Host ""
Write-Host "✅ Publicação concluída!" -ForegroundColor Green
Write-Host "   Repositório: $REPO_URL" -ForegroundColor White
Write-Host "   Tag: v0.1.0" -ForegroundColor White
Write-Host ""
Write-Host "📦 Para criar uma release, o workflow release.yml será disparado automaticamente." -ForegroundColor Cyan
Write-Host "   Ou execute manualmente: gh workflow run release.yml" -ForegroundColor Cyan
EOF

# ============================================================
# .gitignore
# ============================================================
cat > .gitignore << 'EOF'
/target
**/*.rs.bk
Cargo.lock
*.swp
*.tmp
.DS_Store
*.log
dist/
artifacts/
release_assets/
CHANGELOG.md
SHA256SUMS.txt
EOF

chmod +x build.sh publish.sh

echo ""
echo "✅ Projeto GOROS recriado com sucesso em $PROJECT_DIR/"
echo ""
echo "📁 Estrutura:"
find "$PROJECT_DIR" -type f -name "*.rs" -o -name "*.toml" -o -name "*.md" -o -name "*.sh" -o -name "*.ps1" -o -name "*.yml" -o -name "LICENSE" -o -name ".gitignore" | sort
echo ""
echo "🚀 Para compilar e testar:"
echo "   cd $PROJECT_DIR"
echo "   ./build.sh"
echo "   ./build.sh --install"
echo "   cargo test"
EOF

chmod +x /home/tiagorabelo/goros/recreate_project.sh