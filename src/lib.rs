//! GOROS - Generator Of Randomness, Open Source
//! Playing with randomness, promising nothing.
//!
//! Laboratório offline de estatística e combinatória para sequências da Mega-Sena.

#![forbid(unsafe_code)]
#![allow(missing_docs)]
#![allow(clippy::all)]
#![allow(clippy::pedantic)]
#![allow(clippy::nursery)]
#![allow(clippy::cargo)]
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
pub const HONESTY_WARNING: &str =
    "Aviso: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.";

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
    pub help: Option<bool>,

    /// Mostra a versão
    #[arg(short = 'V', long = "version", action = clap::ArgAction::Version)]
    pub version: Option<bool>,

    /// Desativa cores ANSI
    #[arg(long = "sem-cor", action = clap::ArgAction::SetTrue)]
    pub no_color: bool,

    /// Fixa a semente aleatória
    #[arg(long = "semente", value_name = "N")]
    pub seed: Option<u64>,

    /// Carrega sorteios e roda sem menu
    #[arg(long = "arquivo", value_name = "CSV")]
    pub file: Option<String>,

    /// Quantidade de números do palpite (6 ou 7)
    #[arg(long = "tamanho", value_name = "6|7", default_value = "6")]
    pub size: usize,

    /// Quantidade de resultados (padrão 50)
    #[arg(long = "top", value_name = "N", default_value = "50")]
    pub top: usize,

    /// Salva o resultado em arquivo
    #[arg(long = "saida", value_name = "ARQUIVO")]
    pub output: Option<String>,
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
        if no_color {
            ACROSTIC.normal()
        } else {
            ACROSTIC.bright_green().bold()
        },
        version
    );
    println!(
        "{}",
        if no_color {
            TAGLINE.normal()
        } else {
            TAGLINE.italic().bright_blue()
        }
    );
    println!(
        "{}",
        if no_color {
            HONESTY_WARNING.normal()
        } else {
            HONESTY_WARNING.yellow().bold()
        }
    );
    println!();
}
