//! Motor principal de geração de palpites com processamento paralelo

use crate::combinatorics::{split_work_6, unrank_6, TOTAL_COMBINATIONS_6};
use crate::models::{Combination6, Combination7, DrawHistory, RankedGuess, RankedGuess7};
use crate::score::{diversify_top_50, diversify_top_50_7, Scorer, TopN};
use anyhow::Result;
use rand::prelude::SliceRandom;
use rayon::prelude::*;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

/// Configuração do motor
#[derive(Debug, Clone)]
pub struct EngineConfig {
    pub guess_size: usize,       // 6 ou 7
    pub top_n: usize,            // quantos resultados (padrão 50)
    pub max_intersection: usize, // diversificação: max números em comum
    pub calibrate_sample: usize, // tamanho da amostra para calibração
    pub num_threads: usize,      // threads (0 = auto)
}

impl Default for EngineConfig {
    fn default() -> Self {
        Self {
            guess_size: 6,
            top_n: 50,
            max_intersection: 3, // máximo 3 números em comum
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
    /// Cria novo motor
    pub fn new(config: EngineConfig, scorer: Scorer) -> Self {
        Self { config, scorer }
    }

    /// Gera Top N palpites de 6 números
    pub fn generate_top_6(
        &mut self,
        history: &DrawHistory,
        progress: &dyn crate::progress::ProgressReporter,
    ) -> Result<Vec<RankedGuess>> {
        if history.is_empty() {
            anyhow::bail!("Histórico vazio");
        }

        // Calibra o scorer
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

        // Processamento paralelo
        let thread_results: Vec<Vec<(f64, Combination6)>> = ranges
            .par_iter()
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

        // Finaliza contador
        progress.set_total(total);
        progress.set_current(counter.load(Ordering::Relaxed));
        progress.finish();

        // Mescla resultados de todas as threads
        let mut all_results = Vec::new();
        for thread_result in thread_results {
            all_results.extend(thread_result);
        }

        // Ordena globalmente
        all_results.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap());

        // Aplica diversificação
        let diversified = diversify_top_50(&mut all_results, config.max_intersection);

        // Converte para RankedGuess
        let mut ranked = Vec::with_capacity(diversified.len());
        for (pos, (score, comb)) in diversified.into_iter().enumerate() {
            let profile = Self::get_profile_string(&comb);
            ranked.push(RankedGuess::new(pos + 1, comb, score, profile));
        }

        Ok(ranked)
    }

    /// Gera Top N palpites de 7 números
    pub fn generate_top_7(
        &mut self,
        history: &DrawHistory,
        progress: &dyn crate::progress::ProgressReporter,
    ) -> Result<Vec<RankedGuess7>> {
        if history.is_empty() {
            anyhow::bail!("Histórico vazio");
        }

        // Para 7 números, o espaço é muito maior (386M).
        // Usamos uma abordagem híbrida: amostragem + busca local + melhores sub-combinações

        progress.set_message("Calibrando modelo...");
        self.scorer.calibrate(history, self.config.calibrate_sample);
        progress.set_message("Buscando melhores combinações de 7...");

        let num_threads = if self.config.num_threads == 0 {
            rayon::current_num_threads()
        } else {
            self.config.num_threads
        };

        // Estratégia:
        // 1. Pega as melhores combinações de 6
        // 2. Para cada uma, tenta adicionar um 7º número
        // 3. Avalia e mantém as melhores

        let top_6 = self.generate_top_6(history, progress)?;
        let mut candidates = Vec::new();

        // Para cada top combinação de 6, tenta adicionar cada um dos 54 números restantes
        for guess in &top_6 {
            let nums6 = guess.combination.numbers();
            let mut used = [false; 60];
            for &n in &nums6 {
                used[(n - 1) as usize] = true;
            }

            for n in 1..=60 {
                if !used[(n - 1) as usize] {
                    let mut nums7 = [0u8; 7];
                    let mut idx = 0;
                    // Insere mantendo ordem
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
                    if !inserted {
                        nums7[6] = n;
                    }

                    let comb7 = Combination7::from_numbers(&nums7);
                    candidates.push(comb7);
                }
            }
        }

        // Também adiciona algumas combinações aleatórias para diversidade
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

        // Avalia em paralelo
        let chunk_size = (total_candidates + num_threads - 1) / num_threads;
        let results: Vec<Vec<(f64, Combination7)>> = candidates
            .par_chunks(chunk_size)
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

        // Mescla
        let mut all_results = Vec::new();
        for thread_result in results {
            all_results.extend(thread_result);
        }
        all_results.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap());

        // Diversificação
        let diversified = diversify_top_50_7(&mut all_results, config.max_intersection);

        // Converte para RankedGuess7
        let mut ranked = Vec::with_capacity(diversified.len());
        for (pos, (score, comb)) in diversified.into_iter().enumerate() {
            let profile = Self::get_profile_string_7(&comb);
            ranked.push(RankedGuess7::new(pos + 1, comb, score, profile));
        }

        Ok(ranked)
    }

    /// Obtém string do perfil de dezenas para combinação de 6
    fn get_profile_string(comb: &Combination6) -> String {
        let nums = comb.numbers();
        let mut decades = [0u8; 6];
        for &n in &nums {
            decades[((n - 1) / 10) as usize] += 1;
        }
        decades
            .iter()
            .map(|d| d.to_string())
            .collect::<Vec<_>>()
            .join("-")
    }

    /// Obtém string do perfil de dezenas para combinação de 7
    fn get_profile_string_7(comb: &Combination7) -> String {
        let mut decades = [0u8; 6];
        for &n in &comb.numbers {
            decades[((n - 1) / 10) as usize] += 1;
        }
        decades
            .iter()
            .map(|d| d.to_string())
            .collect::<Vec<_>>()
            .join("-")
    }
}

/// Gera palpites de forma não-interativa (para CLI direta)
pub fn generate_cli(
    history: &DrawHistory,
    guess_size: usize,
    top_n: usize,
    weights: crate::ScoreWeights,
    progress: &dyn crate::progress::ProgressReporter,
) -> Result<Vec<RankedGuess>> {
    let config = EngineConfig {
        guess_size,
        top_n,
        max_intersection: 3,
        calibrate_sample: 100_000,
        num_threads: 0,
    };
    let scorer = Scorer::new(weights);
    let mut engine = Engine::new(config, scorer.clone());

    if guess_size == 6 {
        engine.generate_top_6(history, progress)
    } else {
        // Para 7, converte RankedGuess7 para RankedGuess (apenas para compatibilidade CLI)
        let results7 = engine.generate_top_7(history, progress)?;
        let mut results = Vec::with_capacity(results7.len());
        for r7 in results7 {
            // Converte a combinação de 7 para a melhor sub-combinação de 6
            let best_sub = r7
                .combination
                .sub_combinations
                .iter()
                .max_by(|a, b| {
                    let sa = engine.scorer.score_6(a, history);
                    let sb = engine.scorer.score_6(b, history);
                    sa.partial_cmp(&sb).unwrap()
                })
                .copied()
                .unwrap_or(Combination6(0));
            results.push(RankedGuess::new(
                r7.position,
                best_sub,
                r7.score,
                r7.profile,
            ));
        }
        Ok(results)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ScoreWeights;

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
