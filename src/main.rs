//! GOROS - Generator Of Randomness, Open Source
//! Playing with randomness, promising nothing.
//!
//! Ponto de entrada principal

use goros::{Cli, AppConfig, print_banner, VERSION, HONESTY_WARNING};
use goros::menu::run_menu;
use goros::engine::generate_cli;
use goros::input::load_from_csv;
use goros::progress::create_progress;
use goros::report::{print_top_50, save_results};
use anyhow::Result;
use clap::Parser;
use std::process;

fn main() {
    // Inicializa cores no Windows
    #[cfg(windows)]
    {
        let _ = ansi_term::enable_ansi_support();
    }
    
    let cli = Cli::parse();
    
    // Mostra versão se solicitado
    if cli.version.is_some() {
        println!("GOROS {} (Generator Of Randomness, Open Source)", VERSION);
        process::exit(0);
    }
    
    // Configuração a partir do CLI
    let config = match AppConfig::from_cli(&cli) {
        Ok(c) => c,
        Err(e) => {
            eprintln!("Erro: {}", e);
            eprintln!("Use 'goros --help' para ajuda.");
            process::exit(2);
        }
    };
    
    // Se não há arquivo, abre menu interativo
    if cli.file.is_none() {
        print_banner(config.no_color, VERSION);
        
        let state = goros::menu::MenuState::new(config);
        if let Err(e) = run_menu(state) {
            eprintln!("Erro: {}", e);
            process::exit(1);
        }
        return;
    }
    
    // Modo não-interativo: carrega arquivo e gera
    run_cli_mode(config).unwrap_or_else(|e| {
        eprintln!("Erro: {}", e);
        process::exit(1);
    });
}

/// Executa modo CLI não-interativo
fn run_cli_mode(config: AppConfig) -> Result<()> {
    let input_file = config.input_file.as_ref().unwrap();
    
    println!("Carregando sorteios de {}...", input_file);
    let history = load_from_csv(input_file)?;
    println!("✅ {} sorteios carregados", history.len());
    
    if history.is_empty() {
        anyhow::bail!("Histórico vazio");
    }
    
    // Avisa se histórico muito pequeno
    if history.len() < 30 {
        println!("⚠️  Aviso: apenas {} sorteios (recomendado 30+ para análise confiável)", history.len());
    }
    
    let progress = create_progress(
        if config.guess_size == 6 { 
            goros::combinatorics::TOTAL_COMBINATIONS_6 
        } else { 
            100_000 // estimativa para 7 números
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
        // Para 7, precisamos converter - por simplicidade usa print_top_50
        print_top_50(&results, config.no_color, elapsed);
    }
    
    // Salva se solicitado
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
