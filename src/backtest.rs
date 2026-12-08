//! Backtest: treina até concurso N, testa em N+1, compara com baseline aleatório

use crate::combinatorics::{unrank_6, TOTAL_COMBINATIONS_6};
use crate::engine::{Engine, EngineConfig};
use crate::models::{BacktestResult, Draw, DrawHistory};
use crate::score::Scorer;
use crate::ScoreWeights;
use anyhow::Result;
use rand::Rng;
use rand::SeedableRng;
use rand_chacha::ChaCha8Rng;

/// Configuração do backtest
#[derive(Debug, Clone)]
pub struct BacktestConfig {
    pub train_size: usize,           // quantos concursos usar para treino
    pub test_size: usize,            // quantos concursos testar (padrão 1)
    pub top_n: usize,                // top N palpites gerados
    pub random_baseline_size: usize, // quantos palpites aleatórios para baseline
    pub seed: Option<u64>,           // semente para reprodutibilidade
}

impl Default for BacktestConfig {
    fn default() -> Self {
        Self {
            train_size: 0, // 0 = usa todos menos o último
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
    progress: &dyn crate::progress::ProgressReporter,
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

    // Divide histórico
    let train_draws = &history.draws[..train_size];
    let test_draws = &history.draws[test_start..test_end];

    let train_history = DrawHistory {
        draws: train_draws.to_vec(),
    };

    progress.set_message("Treinando modelo...");

    // Cria engine e gera palpites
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

    // Avalia acertos do modelo
    let mut model_hits = vec![0usize; 3]; // quadra, quina, sena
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

    // Baseline aleatório
    progress.set_message("Gerando baseline aleatório...");
    let random_hits = run_random_baseline(test_draws, config.random_baseline_size, config.seed)?;

    // Testes estatísticos
    let (chi2_pvalue, binomial_pvalue, conclusion) =
        statistical_tests(&model_hits, &random_hits, config.top_n, test_draws.len())?;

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

/// Executa baseline aleatório
fn run_random_baseline(
    test_draws: &[Draw],
    baseline_size: usize,
    seed: Option<u64>,
) -> Result<Vec<usize>> {
    let mut rng = match seed {
        Some(s) => ChaCha8Rng::seed_from_u64(s),
        None => ChaCha8Rng::from_entropy(),
    };

    let mut hits = vec![0usize; 3]; // quadra, quina, sena

    // Gera palpites aleatórios e testa
    for _ in 0..baseline_size {
        let rank = rng.gen_range(0..TOTAL_COMBINATIONS_6);
        let comb = unrank_6(rank);

        for test_draw in test_draws {
            let test_comb = test_draw.as_combination();
            let matches = comb.intersection(&test_comb);
            match matches {
                4 => {
                    hits[0] += 1;
                }
                5 => {
                    hits[1] += 1;
                }
                6 => {
                    hits[2] += 1;
                }
                _ => {}
            }
        }
    }

    Ok(hits)
}

/// Testes estatísticos comparando modelo vs baseline
fn statistical_tests(
    model_hits: &[usize],
    random_hits: &[usize],
    top_n: usize,
    test_draws: usize,
) -> Result<(f64, f64, String)> {
    // Total de tentativas do modelo = top_n * test_draws
    let model_attempts = top_n * test_draws;
    // Total de tentativas do baseline = baseline_size * test_draws
    let baseline_attempts = random_hits.iter().sum::<usize>() * test_draws; // aproximação

    // Probabilidades teóricas
    let p_quadra = 15.0 * 1431.0 / 50_063_860.0; // ~0.000429
    let p_quina = 6.0 * 54.0 / 50_063_860.0; // ~0.00000647
    let p_sena = 1.0 / 50_063_860.0; // ~2e-8

    // Qui-quadrado: compara distribuição observada vs esperada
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

    // P-valor do qui-quadrado (gl = 5: 3 categorias * 2 grupos - 1)
    let chi2_pvalue = chi2_pvalue(chi2, 5.0);

    // Teste binomial: modelo acerta mais quadras que o esperado?
    let model_quadras = model_hits[0] as f64;
    let _expected_quadras = model_attempts as f64 * p_quadra;
    let binomial_pvalue = binomial_test(model_quadras, model_attempts as f64, p_quadra);

    // Conclusão
    let conclusion = if chi2_pvalue < 0.05 && binomial_pvalue < 0.05 {
        "⚠️ O modelo mostrou diferença estatisticamente significativa vs acaso (p < 0.05). Mas lembre-se: correlação ≠ causalidade; pode ser flutuação aleatória."
    } else if chi2_pvalue < 0.1 || binomial_pvalue < 0.1 {
        "🤔 Diferença marginal vs acaso. Não há evidência forte de que o modelo supere a aleatoriedade."
    } else {
        "✅ Como esperado: o modelo NÃO supera o acaso. O GOROS é um laboratório, não um oráculo."
    }.to_string();

    Ok((chi2_pvalue, binomial_pvalue, conclusion))
}

/// P-valor do qui-quadrado
pub fn chi2_pvalue(chi2: f64, df: f64) -> f64 {
    if df <= 0.0 || chi2 <= 0.0 {
        return 1.0;
    }
    // Aproximação Wilson-Hilferty
    let x = chi2 / df;
    let h = 1.0 - 2.0 / (9.0 * df);
    let z = (x.powf(1.0 / 3.0) - h) / (2.0 / (9.0 * df)).sqrt();
    1.0 - normal_cdf(z)
}

/// Teste binomial unicaudal: P(X >= k) onde X ~ Binomial(n, p)
pub fn binomial_test(k: f64, n: f64, p: f64) -> f64 {
    if n <= 0.0 || p <= 0.0 || p >= 1.0 {
        return 1.0;
    }
    // Aproximação normal para binomial
    let mean = n * p;
    let std = (n * p * (1.0 - p)).sqrt();
    if std <= 0.0 {
        return 1.0;
    }

    // Correção de continuidade
    let z = (k - 0.5 - mean) / std;
    1.0 - normal_cdf(z)
}

/// CDF normal padrão
pub fn normal_cdf(x: f64) -> f64 {
    let t = 1.0 / (1.0 + 0.2316419 * x.abs());
    let d = 0.3989423 * (-x * x / 2.0).exp();
    let prob =
        d * t * (0.3193815 + t * (-0.3565638 + t * (1.781478 + t * (-1.821256 + t * 1.330274))));
    if x > 0.0 {
        1.0 - prob
    } else {
        prob
    }
}

/// Backtest deslizante (walk-forward): treina em janela, testa no próximo
pub fn walk_forward_backtest(
    history: &DrawHistory,
    window_size: usize,
    step: usize,
    weights: ScoreWeights,
    progress: &dyn crate::progress::ProgressReporter,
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

        if test_draws.is_empty() {
            break;
        }

        let train_history = DrawHistory {
            draws: train_draws.to_vec(),
        };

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
    use crate::models::{Draw, DrawHistory};

    #[test]
    fn test_normal_cdf() {
        assert!((normal_cdf(0.0) - 0.5).abs() < 0.01);
        assert!(normal_cdf(1.96) > 0.97);
        assert!(normal_cdf(-1.96) < 0.03);
    }

    #[test]
    fn test_binomial_test() {
        // Teste simples: 10 acertos em 1000 tentativas com p=0.01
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
                Draw::new([1, 2, 3, 4, 5, 6]),
                Draw::new([7, 8, 9, 10, 11, 12]),
            ],
        };
        let hits = run_random_baseline(&history.draws, 100, Some(42)).unwrap();
        assert_eq!(hits.len(), 3);
    }
}
