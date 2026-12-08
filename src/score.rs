//! Sistema de scoring e normalização

use crate::features::FeatureSet;
use crate::models::Combination6;
use crate::models::{Combination7, DrawHistory};
use crate::ScoreWeights;

/// Calculador de scores
pub struct Scorer {
    features: FeatureSet,
    weights: ScoreWeights,
    mean_scores: Vec<f64>,
    std_scores: Vec<f64>,
    pub calibrated: bool,
}

impl Clone for Scorer {
    fn clone(&self) -> Self {
        Self {
            features: self.features.clone(),
            weights: self.weights.clone(),
            mean_scores: self.mean_scores.clone(),
            std_scores: self.std_scores.clone(),
            calibrated: self.calibrated,
        }
    }
}

impl Scorer {
    /// Cria novo scorer com pesos
    pub fn new(weights: ScoreWeights) -> Self {
        Self {
            features: FeatureSet::new(),
            weights,
            mean_scores: Vec::new(),
            std_scores: Vec::new(),
            calibrated: false,
        }
    }

    /// Calibra o scorer usando uma amostra do espaço de combinação
    pub fn calibrate(&mut self, history: &DrawHistory, sample_size: usize) {
        use rand::Rng;

        // Amostra aleatória de combinações para calibração
        let mut rng = rand::thread_rng();
        let mut samples = Vec::with_capacity(sample_size);

        for _ in 0..sample_size {
            let rank = rng.gen_range(0..crate::combinatorics::TOTAL_COMBINATIONS_6);
            samples.push(crate::combinatorics::unrank_6(rank));
        }

        // Calcula scores para todas as features
        let num_features = self.features.features.len();
        let mut all_scores = vec![Vec::with_capacity(sample_size); num_features];

        for comb in &samples {
            let scores = self.features.score_all(comb, history);
            for (i, score) in scores.into_iter().enumerate() {
                all_scores[i].push(score);
            }
        }

        // Calcula média e desvio padrão para cada feature
        self.mean_scores = Vec::with_capacity(num_features);
        self.std_scores = Vec::with_capacity(num_features);

        for scores in &all_scores {
            let mean = scores.iter().sum::<f64>() / scores.len() as f64;
            let variance =
                scores.iter().map(|s| (s - mean).powi(2)).sum::<f64>() / scores.len() as f64;
            let std = variance.sqrt().max(1e-10);
            self.mean_scores.push(mean);
            self.std_scores.push(std);
        }

        self.calibrated = true;
    }

    /// Calcula score bruto (não normalizado) de uma combinação de 6
    pub fn raw_score_6(&self, comb: &Combination6, history: &DrawHistory) -> Vec<f64> {
        self.features.score_all(comb, history)
    }

    /// Calcula score final normalizado (z-score ponderado) para combinação de 6
    pub fn score_6(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let raw_scores = self.raw_score_6(comb, history);

        if !self.calibrated || self.mean_scores.len() != raw_scores.len() {
            // Fallback: soma simples ponderada
            return self.weighted_sum(&raw_scores);
        }

        // Z-score ponderado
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

        if total_weight > 0.0 {
            weighted_z / total_weight
        } else {
            0.0
        }
    }

    /// Calcula score para combinação de 7 números
    /// Score = média ponderada dos scores das 7 sub-combinações + features próprias de 7
    pub fn score_7(&self, comb: &Combination7, history: &DrawHistory) -> f64 {
        // Scores das 7 sub-combinações de 6
        let sub_scores: Vec<f64> = comb
            .sub_combinations
            .iter()
            .map(|sub| self.score_6(sub, history))
            .collect();

        // Média ponderada (peso igual para cada sub-combinação)
        let mean_sub = sub_scores.iter().sum::<f64>() / 7.0;

        // Features próprias de 7 números (simplificado: usa bônus por diversificação)
        let diversification_bonus = self.diversification_bonus_7(comb);

        mean_sub + self.weights.diversification * diversification_bonus
    }

    /// Bônus de diversificação para 7 números
    fn diversification_bonus_7(&self, comb: &Combination7) -> f64 {
        // Mede o quão "espalhados" estão os 7 números
        let nums = comb.numbers;
        let mut gaps = Vec::new();
        for i in 0..6 {
            gaps.push((nums[i + 1] - nums[i]) as f64);
        }
        let mean_gap = gaps.iter().sum::<f64>() / 6.0;
        let variance = gaps.iter().map(|g| (g - mean_gap).powi(2)).sum::<f64>() / 6.0;
        // Penaliza variância muito baixa (números muito juntos)
        1.0 / (1.0 + variance / 100.0)
    }

    /// Soma ponderada simples (fallback)
    fn weighted_sum(&self, raw_scores: &[f64]) -> f64 {
        let weights = self.weights_array();
        let mut sum = 0.0;
        let mut total_w = 0.0;
        for (raw, w) in raw_scores.iter().zip(weights.iter()) {
            sum += raw * w;
            total_w += w;
        }
        if total_w > 0.0 {
            sum / total_w
        } else {
            0.0
        }
    }

    /// Array de pesos na ordem das features
    fn weights_array(&self) -> [f64; 17] {
        [
            self.weights.distribution,  // DecadeProfile
            self.weights.distribution,  // Parity
            self.weights.distribution,  // HighLow
            self.weights.distribution,  // Terminations
            self.weights.sum_shape,     // Sum
            self.weights.sum_shape,     // Amplitude
            self.weights.sum_shape,     // Consecutive
            self.weights.number_theory, // Primes
            self.weights.number_theory, // Multiples3
            self.weights.number_theory, // Fibonacci
            self.weights.number_theory, // Squares
            self.weights.number_theory, // DigitalRoot
            self.weights.historical,    // Frequency
            self.weights.historical,    // Delay
            self.weights.historical,    // Repeats
            self.weights.historical,    // PairCooccurrence
            self.weights.historical,    // Markov
        ]
    }

    /// Atualiza pesos
    pub fn set_weights(&mut self, weights: ScoreWeights) {
        self.weights = weights;
        self.calibrated = false; // Requer recalibração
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
    fn eq(&self, other: &Self) -> bool {
        self.score.eq(&other.score)
    }
}

impl<T> Eq for HeapItem<T> {}

impl<T> PartialOrd for HeapItem<T> {
    fn partial_cmp(&self, other: &Self) -> Option<std::cmp::Ordering> {
        // Min-heap: inverte a ordem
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

    pub fn len(&self) -> usize {
        self.heap.len()
    }
}

/// Diversificação: filtra combinações muito similares
pub fn diversify_top_50(
    ranked: &mut Vec<(f64, Combination6)>,
    max_intersection: usize,
) -> Vec<(f64, Combination6)> {
    if ranked.is_empty() {
        return Vec::new();
    }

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
            if result.len() >= 50 {
                break;
            }
        }
    }

    result
}

/// Diversificação para 7 números
pub fn diversify_top_50_7(
    ranked: &mut Vec<(f64, Combination7)>,
    max_intersection: usize,
) -> Vec<(f64, Combination7)> {
    if ranked.is_empty() {
        return Vec::new();
    }

    let mut result = Vec::with_capacity(50);
    result.push(ranked[0].clone());

    for (score, comb) in ranked.iter().skip(1) {
        let mut too_similar = false;
        for (_, existing) in &result {
            let inter = comb
                .numbers
                .iter()
                .filter(|n| existing.numbers.contains(n))
                .count();
            if inter > (7 - max_intersection) {
                too_similar = true;
                break;
            }
        }
        if !too_similar {
            result.push((*score, comb.clone()));
            if result.len() >= 50 {
                break;
            }
        }
    }

    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ScoreWeights;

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
            (
                10.0,
                crate::models::Combination6::from_numbers(&[1, 2, 3, 4, 5, 6]),
            ),
            (
                9.0,
                crate::models::Combination6::from_numbers(&[1, 2, 3, 4, 5, 7]),
            ),
            (
                8.0,
                crate::models::Combination6::from_numbers(&[10, 20, 30, 40, 50, 60]),
            ),
        ];
        let diversified = diversify_top_50(&mut ranked, 3); // max 3 números em comum
        assert_eq!(diversified.len(), 2); // segunda é muito similar à primeira
    }

    #[test]
    fn test_weights_array() {
        let weights = ScoreWeights::default();
        let scorer = Scorer::new(weights);
        let arr = scorer.weights_array();
        assert_eq!(arr.len(), 17);
    }
}
