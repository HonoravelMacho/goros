//! Menu interativo do GOROS

use crate::backtest::{run_backtest, walk_forward_backtest, BacktestConfig};
use crate::engine::EngineConfig;
use crate::input::{load_from_csv, manual_input};
use crate::models::DrawHistory;
use crate::progress::create_progress;
use crate::report::{
    print_backtest_result, print_raw_scores, print_statistical_report, print_top_50,
    print_top_50_7, save_results,
};
use crate::score::Scorer;
use crate::HONESTY_WARNING;
use crate::{AppConfig, ScoreWeights};
use anyhow::Result;
use colored::Colorize;
use std::io::{self, Write};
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
    println!(
        "✅ {} sorteios carregados com sucesso!",
        state.history.len()
    );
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
            println!(
                "✅ {} sorteios carregados de {}!",
                state.history.len(),
                path
            );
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
        println!(
            "{}",
            "Nenhum sorteio carregado. Use opções 1 ou 2 primeiro.".red()
        );
        return Ok(());
    }

    println!("\n--- Gerando Top 50 de 6 números ---");
    println!("Isso pode levar alguns minutos (enumera 50 milhões de combinações)...");

    let progress = create_progress(
        crate::combinatorics::TOTAL_COMBINATIONS_6,
        state.config.no_color,
    );
    let start = Instant::now();

    let engine_config = EngineConfig {
        guess_size: 6,
        top_n: state.config.top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };

    let scorer = Scorer::new(state.weights.clone());
    let mut engine = crate::engine::Engine::new(engine_config, scorer);

    match engine.generate_top_6(&state.history, &progress) {
        Ok(results) => {
            let elapsed = start.elapsed();
            print_top_50(&results, state.config.no_color, elapsed);

            // Pergunta se quer salvar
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
        println!(
            "{}",
            "Nenhum sorteio carregado. Use opções 1 ou 2 primeiro.".red()
        );
        return Ok(());
    }

    println!("\n--- Gerando Top 50 de 7 números ---");
    println!("Estratégia: busca baseada nas melhores combinações de 6 + diversidade");
    println!("Isso pode levar alguns minutos...");

    let progress = create_progress(100_000, state.config.no_color); // estimativa
    let start = Instant::now();

    let engine_config = EngineConfig {
        guess_size: 7,
        top_n: state.config.top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };

    let scorer = Scorer::new(state.weights.clone());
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
                        // Converte para RankedGuess para salvar
                        let converted: Vec<crate::models::RankedGuess> = results
                            .iter()
                            .map(|r| {
                                crate::models::RankedGuess::new(
                                    r.position,
                                    r.combination.sub_combinations[0],
                                    r.score,
                                    r.profile.clone(),
                                )
                            })
                            .collect();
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
        println!(
            "{}",
            "Histórico insuficiente para backtest (mínimo 30 concursos recomendado).".red()
        );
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

    // Pergunta se quer walk-forward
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
        match walk_forward_backtest(
            &state.history,
            window,
            step,
            state.weights.clone(),
            &progress,
        ) {
            Ok(results) => {
                println!("\n=== Walk-Forward Results ===");
                for (i, r) in results.iter().enumerate() {
                    println!(
                        "Janela {}: treino={}, teste={}, p_chi2={:.4}, p_bin={:.4}",
                        i + 1,
                        r.train_size,
                        r.test_size,
                        r.chi2_pvalue,
                        r.binomial_pvalue
                    );
                }
                println!(
                    "\nConclusão geral: {}",
                    if results.iter().any(|r| r.chi2_pvalue < 0.05) {
                        "Algumas janelas mostraram significância (pode ser aleatório)"
                    } else {
                        "Nenhuma janela superou o acaso consistentemente"
                    }
                );
            }
            Err(e) => println!("{} {}", "Erro no walk-forward:".red(), e),
        }
    }

    Ok(())
}

/// Opção 6: Relatório estatístico
fn statistical_report(state: &MenuState) -> Result<()> {
    if state.history.is_empty() {
        println!(
            "{}",
            "Nenhum sorteio carregado. Use opções 1 ou 2 primeiro.".red()
        );
        return Ok(());
    }

    println!("\n--- Relatório Estatístico ---");
    print_statistical_report(&state.history, state.config.no_color);

    // Pergunta se quer ver scores brutos de uma combinação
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
    println!(
        "  1. Distribuição (dezenas, paridade, altos/baixos, terminações): {:.2}",
        state.weights.distribution
    );
    println!(
        "  2. Soma e forma (soma, amplitude, consecutivos): {:.2}",
        state.weights.sum_shape
    );
    println!(
        "  3. Teoria dos números (primos, múltiplos, fibonacci, quadrados): {:.2}",
        state.weights.number_theory
    );
    println!(
        "  4. Histórico (frequência, atraso, repetidos, co-ocorrência, Markov): {:.2}",
        state.weights.historical
    );
    println!(
        "  5. Diversificação (penaliza palpites similares): {:.2}",
        state.weights.diversification
    );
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
        if let Ok(v) = input.trim().parse::<f64>() {
            state.weights.distribution = v;
        }

        print!("Peso Soma/Forma [{}]: ", state.weights.sum_shape);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() {
            state.weights.sum_shape = v;
        }

        print!("Peso Teoria Números [{}]: ", state.weights.number_theory);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() {
            state.weights.number_theory = v;
        }

        print!("Peso Histórico [{}]: ", state.weights.historical);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() {
            state.weights.historical = v;
        }

        print!("Peso Diversificação [{}]: ", state.weights.diversification);
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        if let Ok(v) = input.trim().parse::<f64>() {
            state.weights.diversification = v;
        }

        println!("✅ Pesos atualizados!");
    }

    print!("\nAlterar semente aleatória? (s/N): ");
    io::stdout().flush()?;
    input.clear();
    io::stdin().read_line(&mut input)?;
    if input.trim().to_lowercase() == "s" {
        print!(
            "Semente (0 = aleatória) [{}]: ",
            state.config.seed.unwrap_or(0)
        );
        io::stdout().flush()?;
        input.clear();
        io::stdin().read_line(&mut input)?;
        let seed_str = input.trim();
        if seed_str == "0" || seed_str.is_empty() {
            state.config.seed = None;
        } else if let Ok(v) = seed_str.parse::<u64>() {
            state.config.seed = Some(v);
        }
        println!("✅ Semente atualizada!");
    }

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::AppConfig;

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
