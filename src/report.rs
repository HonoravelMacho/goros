//! Geração de relatórios e saída formatada

use crate::features::FeatureSet;
use crate::models::{BacktestResult, DrawHistory, RankedGuess, RankedGuess7};
use anyhow::Result;
use colored::Colorize;
use prettytable::{format, Cell, Row, Table};

/// Imprime tabela do Top 50 para combinação de 6
pub fn print_top_50(guesses: &[RankedGuess], no_color: bool, elapsed: std::time::Duration) {
    let mut table = Table::new();
    table.set_format(*format::consts::FORMAT_BOX_CHARS);

    // Cabeçalho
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
                1..=3 => "Fy",  // amarelo para top 3
                4..=10 => "Fg", // verde para top 10
                _ => "Fw",      // branco para o resto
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

    let _ = table.printstd();

    println!();
    if no_color {
        println!("Tempo total: {:.2}s", elapsed.as_secs_f64());
        println!("Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.");
    } else {
        println!(
            "{}",
            format!("Tempo total: {:.2}s", elapsed.as_secs_f64()).bright_green()
        );
        println!(
            "{}",
            "Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo."
                .yellow()
                .bold()
        );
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
                1..=3 => "Fy",
                4..=10 => "Fg",
                _ => "Fw",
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

    let _ = table.printstd();

    println!();
    if no_color {
        println!("Tempo total: {:.2}s", elapsed.as_secs_f64());
        println!("Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo.");
    } else {
        println!(
            "{}",
            format!("Tempo total: {:.2}s", elapsed.as_secs_f64()).bright_green()
        );
        println!(
            "{}",
            "Lembre-se: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo."
                .yellow()
                .bold()
        );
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
        println!(
            "\n{}",
            "=== RELATÓRIO ESTATÍSTICO DO HISTÓRICO ==="
                .bright_cyan()
                .bold()
        );
        println!(
            "{} {}",
            "Total de sorteios:".bold(),
            history.len().to_string().bright_green()
        );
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
            let p_color = if stat.chi2_pvalue < 0.01 {
                "Fr"
            } else if stat.chi2_pvalue < 0.05 {
                "Fy"
            } else {
                "Fg"
            };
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

    let _ = table.printstd();

    println!();
    if no_color {
        println!("Nota: p-valores baixos indicam desvio da distribuição teórica.");
        println!("Em sorteios verdadeiramente aleatórios, a maioria deve ser 'Não significativo'.");
        println!("O GOROS mede aderência ao histórico, NÃO probabilidade de acerto futuro.");
    } else {
        println!(
            "{}",
            "Nota: p-valores baixos indicam desvio da distribuição teórica.".italic()
        );
        println!(
            "{}",
            "Em sorteios verdadeiramente aleatórios, a maioria deve ser 'Não significativo'."
                .italic()
        );
        println!(
            "{}",
            "O GOROS mede aderência ao histórico, NÃO probabilidade de acerto futuro."
                .yellow()
                .bold()
        );
    }
}

/// Imprime resultado do backtest
pub fn print_backtest_result(result: &BacktestResult, no_color: bool) {
    if no_color {
        println!("\n=== RESULTADO DO BACKTEST ===");
        println!("Treino: {} concursos", result.train_size);
        println!("Teste:  {} concursos", result.test_size);
        println!();
        println!("Acertos do modelo (Top {}):", result.model_hits.len() * 50); // aproximação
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
        println!(
            "{} {}",
            "Treino:".bold(),
            result.train_size.to_string().bright_green()
        );
        println!(
            "{} {}",
            "Teste:".bold(),
            result.test_size.to_string().bright_green()
        );
        println!();
        println!("{}", "Acertos do modelo (Top 50):".bold());
        println!(
            "  {}: {}",
            "Quadra".bright_yellow(),
            result.model_hits[0].to_string().bright_yellow()
        );
        println!(
            "  {}: {}",
            "Quina".bright_green(),
            result.model_hits[1].to_string().bright_green()
        );
        println!(
            "  {}: {}",
            "Sena".bright_red(),
            result.model_hits[2].to_string().bright_red()
        );
        println!();
        println!("{}", "Acertos do baseline aleatório:".bold());
        println!("  {}: {}", "Quadra".bright_yellow(), result.random_hits[0]);
        println!("  {}: {}", "Quina".bright_green(), result.random_hits[1]);
        println!("  {}: {}", "Sena".bright_red(), result.random_hits[2]);
        println!();
        let chi2_str = format!("{:.6}", result.chi2_pvalue);
        let chi2_colored = if result.chi2_pvalue < 0.05 {
            chi2_str.red()
        } else {
            chi2_str.green()
        };
        let bin_str = format!("{:.6}", result.binomial_pvalue);
        let bin_colored = if result.binomial_pvalue < 0.05 {
            bin_str.red()
        } else {
            bin_str.green()
        };
        println!("{}: {}", "p-valor (Qui-quadrado)".bold(), chi2_colored);
        println!("{}: {}", "p-valor (Binomial)".bold(), bin_colored);
        println!();
        println!("{}", result.conclusion);
    }
}

/// Salva resultados em arquivo (TXT ou CSV)
pub fn save_results(
    guesses: &[RankedGuess],
    path: &str,
    history: &DrawHistory,
    weights: &crate::ScoreWeights,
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
    weights: &crate::ScoreWeights,
) -> Result<()> {
    use std::fs::File;
    use std::io::Write;

    let mut file = File::create(path)?;

    writeln!(file, "GOROS - Generator Of Randomness, Open Source")?;
    writeln!(file, "Playing with randomness, promising nothing.")?;
    writeln!(file, "================================================")?;
    writeln!(file, "")?;
    writeln!(file, "Histórico: {} sorteios", history.len())?;
    writeln!(
        file,
        "Pesos: Dist={:.1} Soma={:.1} NumTeoria={:.1} Hist={:.1} Div={:.1}",
        weights.distribution,
        weights.sum_shape,
        weights.number_theory,
        weights.historical,
        weights.diversification
    )?;
    writeln!(file, "")?;
    writeln!(
        file,
        "{:>3} {:>17} {:>8} {:>12} {:>10} {:>10} {:>10}",
        "#", "Palpite", "Score", "Perfil", "P(Quadra)", "P(Quina)", "P(Sena)"
    )?;

    for guess in guesses {
        writeln!(
            file,
            "{:>3} {:>17} {:>8.4} {:>12} {:>10.6}% {:>10.6}% {:>10.8}%",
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
    writeln!(
        file,
        "Aviso: todo sorteio é aleatório; o GOROS é um laboratório, não um oráculo."
    )?;

    Ok(())
}

fn save_results_csv(guesses: &[RankedGuess], path: &std::path::Path) -> Result<()> {
    let mut wtr = csv::Writer::from_path(path)?;

    wtr.write_record(&[
        "Posicao", "Numeros", "Score", "Perfil", "P_Quadra", "P_Quina", "P_Sena",
    ])?;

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
        println!(
            "\n{}",
            format!("Scores brutos para {}:", comb).bright_cyan()
        );
        for (name, score) in names.iter().zip(scores.iter()) {
            println!(
                "  {:<25} {:>10.6}",
                name.bright_white(),
                score.to_string().bright_yellow()
            );
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::{Draw, DrawHistory, RankedGuess};
    use crate::ScoreWeights;

    #[test]
    fn test_save_results_txt() {
        let mut history = DrawHistory::new();
        history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));

        let guesses = vec![RankedGuess::new(
            1,
            crate::models::Combination6::from_numbers(&[1, 2, 3, 4, 5, 6]),
            1.0,
            "1-1-1-1-1-1".to_string(),
        )];

        let weights = ScoreWeights::default();
        let tmp = tempfile::NamedTempFile::new().unwrap();
        save_results(&guesses, tmp.path().to_str().unwrap(), &history, &weights).unwrap();
    }
}
