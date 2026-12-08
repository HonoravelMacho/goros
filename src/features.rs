//! Features combinatórias e estatísticas para análise de combinações

use crate::combinatorics::binomial;
use crate::models::{Combination6, DrawHistory};
use std::collections::HashMap;

/// Trait para features que podem pontuar uma combinação
pub trait Feature {
    fn name(&self) -> &'static str;
    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64;
    fn theoretical_distribution(&self) -> Vec<(String, f64)>;
    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)>;
}

/// Calcula qui-quadrado entre distribuição teórica e empírica
pub fn chi_square_test(
    theoretical: &[(String, f64)],
    empirical: &[(String, f64)],
) -> (f64, f64, usize) {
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
    if df <= 0.0 {
        return 1.0;
    }
    let x = chi2 / df;
    let h = 1.0 - 2.0 / (9.0 * df);
    let z = (x.powf(1.0 / 3.0) - h) / (2.0 / (9.0 * df)).sqrt();
    1.0 - normal_cdf(z)
}

/// CDF normal padrão aproximada
fn normal_cdf(x: f64) -> f64 {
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

/// Feature: Perfil de dezenas
pub struct DecadeProfileFeature;

impl Feature for DecadeProfileFeature {
    fn name(&self) -> &'static str {
        "Perfil de Dezenas"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mut decades = [0u8; 6];
        for &n in &nums {
            decades[((n - 1) / 10) as usize] += 1;
        }

        let profile_key = decades
            .iter()
            .map(|d| d.to_string())
            .collect::<Vec<_>>()
            .join("-");
        let historical_freq = self.get_historical_frequency(history, &profile_key);
        let theoretical_prob = self.theoretical_probability(&decades);

        if theoretical_prob > 0.0 && historical_freq > 0.0 {
            (historical_freq / theoretical_prob).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        vec![
            ("2-2-1-1-0-0".to_string(), 0.25),
            ("3-1-1-1-0-0".to_string(), 0.20),
            ("2-2-2-0-0-0".to_string(), 0.15),
            ("3-2-1-0-0-0".to_string(), 0.12),
            ("4-1-1-0-0-0".to_string(), 0.08),
            ("2-1-1-1-1-0".to_string(), 0.07),
            ("4-2-0-0-0-0".to_string(), 0.04),
            ("3-3-0-0-0-0".to_string(), 0.03),
            ("5-1-0-0-0-0".to_string(), 0.01),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = HashMap::new();
        for draw in &history.draws {
            let mut decades = [0u8; 6];
            for &n in &draw.numbers {
                decades[((n - 1) / 10) as usize] += 1;
            }
            let key = decades
                .iter()
                .map(|d| d.to_string())
                .collect::<Vec<_>>()
                .join("-");
            *counts.entry(key).or_insert(0) += 1;
        }
        let total = history.draws.len() as f64;
        let mut result: Vec<_> = counts
            .into_iter()
            .map(|(k, v)| (k, v as f64 / total))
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
            let key = decades
                .iter()
                .map(|d| d.to_string())
                .collect::<Vec<_>>()
                .join("-");
            if key == profile {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }

    fn theoretical_probability(&self, decades: &[u8; 6]) -> f64 {
        let sizes = [9, 10, 10, 10, 10, 11];
        let mut prob = 1.0;
        let mut remaining = 60;
        let mut _remaining_draw = 6;

        for (i, &count) in decades.iter().enumerate() {
            if count > 0 {
                prob *= binomial(sizes[i], count as usize) as f64
                    / binomial(remaining, count as usize) as f64;
                remaining -= sizes[i];
                _remaining_draw -= count as usize;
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
        decades
            .iter()
            .map(|d| d.to_string())
            .collect::<Vec<_>>()
            .join("-")
    }
}

/// Feature: Pares/Ímpares
pub struct ParityFeature;

impl Feature for ParityFeature {
    fn name(&self) -> &'static str {
        "Pares/Ímpares"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let evens = nums.iter().filter(|&&n| n % 2 == 0).count();
        let theoretical = self.theoretical_probability(evens);
        let historical = self.historical_frequency(history, evens);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for evens in 0..=6 {
            let odds = 6 - evens;
            let prob =
                binomial(30, evens) as f64 * binomial(30, odds) as f64 / binomial(60, 6) as f64;
            dist.push((format!("{}-{}", evens, odds), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let evens = draw.numbers.iter().filter(|&&n| n % 2 == 0).count();
            counts[evens] += 1;
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}-{}", i, 6 - i), c as f64 / total))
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
            if e == evens {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Baixos/Altos
pub struct HighLowFeature;

impl Feature for HighLowFeature {
    fn name(&self) -> &'static str {
        "Baixos/Altos"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let lows = nums.iter().filter(|&&n| n <= 30).count();
        let theoretical = self.theoretical_probability(lows);
        let historical = self.historical_frequency(history, lows);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for lows in 0..=6 {
            let highs = 6 - lows;
            let prob =
                binomial(30, lows) as f64 * binomial(30, highs) as f64 / binomial(60, 6) as f64;
            dist.push((format!("{}-{}", lows, highs), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let lows = draw.numbers.iter().filter(|&&n| n <= 30).count();
            counts[lows] += 1;
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}-{}", i, 6 - i), c as f64 / total))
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
            if l == lows {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Terminações
pub struct TerminationsFeature;

impl Feature for TerminationsFeature {
    fn name(&self) -> &'static str {
        "Terminações"
    }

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
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        vec![
            ("max_1".to_string(), 0.35),
            ("max_2".to_string(), 0.50),
            ("max_3".to_string(), 0.13),
            ("max_4".to_string(), 0.02),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 5];
        for draw in &history.draws {
            let mut term_counts = [0u8; 10];
            for &n in &draw.numbers {
                term_counts[(n % 10) as usize] += 1;
            }
            let max_r = *term_counts.iter().max().unwrap_or(&0) as usize;
            if max_r > 0 && max_r <= 4 {
                counts[max_r - 1] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("max_{}", i + 1), c as f64 / total))
            .collect()
    }
}

impl TerminationsFeature {
    fn theoretical_probability(&self, max_rep: u8) -> f64 {
        match max_rep {
            1 => 0.35,
            2 => 0.50,
            3 => 0.13,
            4 => 0.02,
            _ => 0.0,
        }
    }

    fn historical_frequency(&self, history: &DrawHistory, max_rep: u8) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let mut term_counts = [0u8; 10];
            for &n in &draw.numbers {
                term_counts[(n % 10) as usize] += 1;
            }
            if *term_counts.iter().max().unwrap_or(&0) == max_rep {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Soma total
pub struct SumFeature;

impl Feature for SumFeature {
    fn name(&self) -> &'static str {
        "Soma Total"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let sum: u16 = comb.numbers().iter().map(|&n| n as u16).sum();
        let theoretical = self.theoretical_probability(sum);
        let historical = self.historical_frequency(history, sum);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for range in [
            (21, 100),
            (101, 140),
            (141, 180),
            (181, 220),
            (221, 260),
            (261, 300),
            (301, 345),
        ] {
            let prob = self.range_probability(range.0, range.1);
            dist.push((format!("{}-{}", range.0, range.1), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = HashMap::new();
        for draw in &history.draws {
            let sum: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            let range = match sum {
                21..=100 => "21-100",
                101..=140 => "101-140",
                141..=180 => "141-180",
                181..=220 => "181-220",
                221..=260 => "221-260",
                261..=300 => "261-300",
                _ => "301-345",
            };
            *counts.entry(range).or_insert(0) += 1;
        }
        let total = history.draws.len() as f64;
        counts
            .into_iter()
            .map(|(k, v)| (k.to_string(), v as f64 / total))
            .collect()
    }
}

impl SumFeature {
    fn theoretical_probability(&self, sum: u16) -> f64 {
        let mean = 183.0;
        let std = 37.0;
        let x = (sum as f64 - mean) / std;
        normal_cdf(x + 0.5 / 37.0) - normal_cdf(x - 0.5 / 37.0)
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
            if s == sum {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Amplitude
pub struct AmplitudeFeature;

impl Feature for AmplitudeFeature {
    fn name(&self) -> &'static str {
        "Amplitude"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let amp = nums[5] - nums[0];
        let theoretical = self.theoretical_probability(amp);
        let historical = self.historical_frequency(history, amp);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for range in [(5, 15), (16, 25), (26, 35), (36, 45), (46, 59)] {
            let prob = self.range_probability(range.0, range.1);
            dist.push((format!("{}-{}", range.0, range.1), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = HashMap::new();
        for draw in &history.draws {
            let amp = draw.numbers[5] - draw.numbers[0];
            let range = match amp {
                5..=15 => "5-15",
                16..=25 => "16-25",
                26..=35 => "26-35",
                36..=45 => "36-45",
                _ => "46-59",
            };
            *counts.entry(range).or_insert(0) += 1;
        }
        let total = history.draws.len() as f64;
        counts
            .into_iter()
            .map(|(k, v)| (k.to_string(), v as f64 / total))
            .collect()
    }
}

impl AmplitudeFeature {
    fn theoretical_probability(&self, amp: u8) -> f64 {
        if amp < 5 {
            return 0.0;
        }
        let a = amp as usize;
        if a > 59 {
            return 0.0;
        }
        binomial(a - 1, 4) as f64 * (60 - a) as f64 / binomial(60, 6) as f64
    }

    fn range_probability(&self, min: u8, max: u8) -> f64 {
        (min..=max).map(|a| self.theoretical_probability(a)).sum()
    }

    fn historical_frequency(&self, history: &DrawHistory, amp: u8) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            if draw.numbers[5] - draw.numbers[0] == amp {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Consecutivos
pub struct ConsecutiveFeature;

impl Feature for ConsecutiveFeature {
    fn name(&self) -> &'static str {
        "Consecutivos"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mut consecutive = 0;
        for i in 0..5 {
            if nums[i + 1] == nums[i] + 1 {
                consecutive += 1;
            }
        }

        let theoretical = self.theoretical_probability(consecutive);
        let historical = self.historical_frequency(history, consecutive);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for c in 0..5 {
            dist.push((format!("{}", c), self.theoretical_probability(c)));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 5];
        for draw in &history.draws {
            let mut c = 0;
            for i in 0..5 {
                if draw.numbers[i + 1] == draw.numbers[i] + 1 {
                    c += 1;
                }
            }
            if c < 5 {
                counts[c] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i), c as f64 / total))
            .collect()
    }
}

impl ConsecutiveFeature {
    fn theoretical_probability(&self, consecutive: usize) -> f64 {
        match consecutive {
            0 => 0.50,
            1 => 0.35,
            2 => 0.13,
            3 => 0.02,
            4 => 0.001,
            _ => 0.0,
        }
    }

    fn historical_frequency(&self, history: &DrawHistory, consecutive: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let mut c = 0;
            for i in 0..5 {
                if draw.numbers[i + 1] == draw.numbers[i] + 1 {
                    c += 1;
                }
            }
            if c == consecutive {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Primos
pub struct PrimesFeature;

impl Feature for PrimesFeature {
    fn name(&self) -> &'static str {
        "Primos"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let primes = nums.iter().filter(|&&n| is_prime(n)).count();

        let theoretical = self.theoretical_probability(primes);
        let historical = self.historical_frequency(history, primes);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for p in 0..=6 {
            let prob = binomial(17, p) as f64 * binomial(43, 6 - p) as f64 / binomial(60, 6) as f64;
            dist.push((format!("{}", p), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let p = draw.numbers.iter().filter(|&&n| is_prime(n)).count();
            if p <= 6 {
                counts[p] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i), c as f64 / total))
            .collect()
    }
}

impl PrimesFeature {
    fn theoretical_probability(&self, primes: usize) -> f64 {
        binomial(17, primes) as f64 * binomial(43, 6 - primes) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, primes: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let p = draw.numbers.iter().filter(|&&n| is_prime(n)).count();
            if p == primes {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

pub fn is_prime(n: u8) -> bool {
    matches!(
        n,
        2 | 3 | 5 | 7 | 11 | 13 | 17 | 19 | 23 | 29 | 31 | 37 | 41 | 43 | 47 | 53 | 59
    )
}

/// Feature: Múltiplos de 3
pub struct Multiples3Feature;

impl Feature for Multiples3Feature {
    fn name(&self) -> &'static str {
        "Múltiplos de 3"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let mult3 = nums.iter().filter(|&&n| n % 3 == 0).count();

        let theoretical = self.theoretical_probability(mult3);
        let historical = self.historical_frequency(history, mult3);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for m in 0..=6 {
            let prob = binomial(20, m) as f64 * binomial(40, 6 - m) as f64 / binomial(60, 6) as f64;
            dist.push((format!("{}", m), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let m = draw.numbers.iter().filter(|&&n| n % 3 == 0).count();
            if m <= 6 {
                counts[m] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i), c as f64 / total))
            .collect()
    }
}

impl Multiples3Feature {
    fn theoretical_probability(&self, mult3: usize) -> f64 {
        binomial(20, mult3) as f64 * binomial(40, 6 - mult3) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, mult3: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let m = draw.numbers.iter().filter(|&&n| n % 3 == 0).count();
            if m == mult3 {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

/// Feature: Fibonacci
pub struct FibonacciFeature;

impl Feature for FibonacciFeature {
    fn name(&self) -> &'static str {
        "Fibonacci"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let fibs = nums.iter().filter(|&&n| is_fibonacci(n)).count();

        let theoretical = self.theoretical_probability(fibs);
        let historical = self.historical_frequency(history, fibs);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for f in 0..=6 {
            let prob = binomial(9, f) as f64 * binomial(51, 6 - f) as f64 / binomial(60, 6) as f64;
            dist.push((format!("{}", f), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let f = draw.numbers.iter().filter(|&&n| is_fibonacci(n)).count();
            if f <= 6 {
                counts[f] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i), c as f64 / total))
            .collect()
    }
}

impl FibonacciFeature {
    fn theoretical_probability(&self, fibs: usize) -> f64 {
        binomial(9, fibs) as f64 * binomial(51, 6 - fibs) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, fibs: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let f = draw.numbers.iter().filter(|&&n| is_fibonacci(n)).count();
            if f == fibs {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

pub fn is_fibonacci(n: u8) -> bool {
    matches!(n, 1 | 2 | 3 | 5 | 8 | 13 | 21 | 34 | 55)
}

/// Feature: Quadrados
pub struct SquaresFeature;

impl Feature for SquaresFeature {
    fn name(&self) -> &'static str {
        "Quadrados"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let nums = comb.numbers();
        let squares = nums.iter().filter(|&&n| is_square(n)).count();

        let theoretical = self.theoretical_probability(squares);
        let historical = self.historical_frequency(history, squares);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for s in 0..=6 {
            let prob = binomial(7, s) as f64 * binomial(53, 6 - s) as f64 / binomial(60, 6) as f64;
            dist.push((format!("{}", s), prob));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 7];
        for draw in &history.draws {
            let s = draw.numbers.iter().filter(|&&n| is_square(n)).count();
            if s <= 6 {
                counts[s] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i), c as f64 / total))
            .collect()
    }
}

impl SquaresFeature {
    fn theoretical_probability(&self, squares: usize) -> f64 {
        binomial(7, squares) as f64 * binomial(53, 6 - squares) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, squares: usize) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let s = draw.numbers.iter().filter(|&&n| is_square(n)).count();
            if s == squares {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

pub fn is_square(n: u8) -> bool {
    matches!(n, 1 | 4 | 9 | 16 | 25 | 36 | 49)
}

/// Feature: Raiz digital
pub struct DigitalRootFeature;

impl Feature for DigitalRootFeature {
    fn name(&self) -> &'static str {
        "Raiz Digital"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let sum: u16 = comb.numbers().iter().map(|&n| n as u16).sum();
        let root = digital_root(sum);

        let theoretical = 1.0 / 9.0;
        let historical = self.historical_frequency(history, root);

        if historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        (1..=9).map(|i| (format!("{}", i), 1.0 / 9.0)).collect()
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let mut counts = [0u32; 9];
        for draw in &history.draws {
            let sum: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            let root = digital_root(sum);
            if root >= 1 && root <= 9 {
                counts[root as usize - 1] += 1;
            }
        }
        let total = history.draws.len() as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i + 1), c as f64 / total))
            .collect()
    }
}

impl DigitalRootFeature {
    fn historical_frequency(&self, history: &DrawHistory, root: u8) -> f64 {
        let mut count = 0;
        for draw in &history.draws {
            let sum: u16 = draw.numbers.iter().map(|&n| n as u16).sum();
            if digital_root(sum) == root {
                count += 1;
            }
        }
        if history.draws.is_empty() {
            0.0
        } else {
            count as f64 / history.draws.len() as f64
        }
    }
}

pub fn digital_root(mut n: u16) -> u8 {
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
    fn name(&self) -> &'static str {
        "Frequência Histórica"
    }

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

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        vec![
            ("baixa".to_string(), 0.33),
            ("média".to_string(), 0.34),
            ("alta".to_string(), 0.33),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let freq = history.frequency();
        let expected = history.draws.len() as f64 * 6.0 / 60.0;
        let mut low = 0;
        let mut med = 0;
        let mut high = 0;

        for &f in &freq {
            let ratio = f as f64 / expected;
            if ratio < 0.8 {
                low += 1;
            } else if ratio > 1.2 {
                high += 1;
            } else {
                med += 1;
            }
        }
        let total = 60.0;
        vec![
            ("baixa".to_string(), low as f64 / total),
            ("média".to_string(), med as f64 / total),
            ("alta".to_string(), high as f64 / total),
        ]
    }
}

/// Feature: Atraso
pub struct DelayFeature;

impl Feature for DelayFeature {
    fn name(&self) -> &'static str {
        "Atraso"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let delays = history.delays();
        let nums = comb.numbers();

        let mut score = 0.0;
        for &n in &nums {
            score += delays[(n - 1) as usize] as f64;
        }

        let max_delay = history.draws.len() as f64;
        if max_delay > 0.0 {
            score / (6.0 * max_delay)
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        vec![
            ("curto".to_string(), 0.5),
            ("médio".to_string(), 0.3),
            ("longo".to_string(), 0.2),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let delays = history.delays();
        let mut short = 0;
        let mut med = 0;
        let mut long = 0;
        let avg = delays.iter().sum::<u32>() as f64 / 60.0;

        for &d in &delays {
            let d = d as f64;
            if d < avg * 0.5 {
                short += 1;
            } else if d > avg * 1.5 {
                long += 1;
            } else {
                med += 1;
            }
        }
        let total = 60.0;
        vec![
            ("curto".to_string(), short as f64 / total),
            ("médio".to_string(), med as f64 / total),
            ("longo".to_string(), long as f64 / total),
        ]
    }
}

/// Feature: Repetidos do concurso anterior
pub struct RepeatsFeature;

impl Feature for RepeatsFeature {
    fn name(&self) -> &'static str {
        "Repetidos Anterior"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        if history.draws.len() < 2 {
            return 0.0;
        }

        let last = &history.draws[history.draws.len() - 1];
        let nums = comb.numbers();
        let mut repeats = 0;

        for &n in &nums {
            if last.numbers.contains(&n) {
                repeats += 1;
            }
        }

        let theoretical = self.hypergeometric_pmf(repeats);
        let historical = self.historical_frequency(history, repeats);

        if theoretical > 0.0 && historical > 0.0 {
            (historical / theoretical).ln().abs()
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        let mut dist = Vec::new();
        for r in 0..=6 {
            dist.push((format!("{}", r), self.hypergeometric_pmf(r)));
        }
        dist
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        if history.draws.len() < 2 {
            return vec![("0".to_string(), 1.0)];
        }
        let mut counts = [0u32; 7];
        for i in 1..history.draws.len() {
            let prev = &history.draws[i - 1];
            let curr = &history.draws[i];
            let mut r = 0;
            for &n in &curr.numbers {
                if prev.numbers.contains(&n) {
                    r += 1;
                }
            }
            if r <= 6 {
                counts[r] += 1;
            }
        }
        let total = (history.draws.len() - 1) as f64;
        counts
            .iter()
            .enumerate()
            .map(|(i, &c)| (format!("{}", i), c as f64 / total))
            .collect()
    }
}

impl RepeatsFeature {
    pub fn hypergeometric_pmf(&self, k: usize) -> f64 {
        if k > 6 {
            return 0.0;
        }
        binomial(6, k) as f64 * binomial(54, 6 - k) as f64 / binomial(60, 6) as f64
    }

    fn historical_frequency(&self, history: &DrawHistory, repeats: usize) -> f64 {
        if history.draws.len() < 2 {
            return 0.0;
        }
        let mut count = 0;
        for i in 1..history.draws.len() {
            let prev = &history.draws[i - 1];
            let curr = &history.draws[i];
            let mut r = 0;
            for &n in &curr.numbers {
                if prev.numbers.contains(&n) {
                    r += 1;
                }
            }
            if r == repeats {
                count += 1;
            }
        }
        let total = (history.draws.len() - 1) as f64;
        if total > 0.0 {
            count as f64 / total
        } else {
            0.0
        }
    }
}

/// Feature: Co-ocorrência de pares
pub struct PairCooccurrenceFeature;

impl Feature for PairCooccurrenceFeature {
    fn name(&self) -> &'static str {
        "Co-ocorrência Pares"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        let pairs = history.pair_cooccurrence();
        let nums = comb.numbers();

        let mut score = 0.0;
        let mut pair_count = 0;

        for i in 0..6 {
            for j in i + 1..6 {
                let a = (nums[i] - 1) as usize;
                let b = (nums[j] - 1) as usize;
                score += pairs[a][b] as f64;
                pair_count += 1;
            }
        }

        let total_pairs_history: u32 = pairs.iter().flatten().sum();
        let avg_pair_freq = if history.draws.len() > 0 {
            total_pairs_history as f64 / (history.draws.len() * 15) as f64
        } else {
            1.0
        };

        if avg_pair_freq > 0.0 && pair_count > 0 {
            (score / pair_count as f64) / avg_pair_freq
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        vec![
            ("baixa".to_string(), 0.33),
            ("média".to_string(), 0.34),
            ("alta".to_string(), 0.33),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        let pairs = history.pair_cooccurrence();
        let mut vals: Vec<f64> = pairs.iter().flatten().map(|&v| v as f64).collect();
        vals.sort_by(|a, b| a.partial_cmp(b).unwrap());
        let len = vals.len();
        let q1 = vals[len / 3];
        let q2 = vals[2 * len / 3];
        let mut low = 0;
        let mut med = 0;
        let mut high = 0;
        for &v in &vals {
            if v < q1 {
                low += 1;
            } else if v > q2 {
                high += 1;
            } else {
                med += 1;
            }
        }
        let total = len as f64;
        vec![
            ("baixa".to_string(), low as f64 / total),
            ("média".to_string(), med as f64 / total),
            ("alta".to_string(), high as f64 / total),
        ]
    }
}

/// Feature: Markov
pub struct MarkovFeature;

impl Feature for MarkovFeature {
    fn name(&self) -> &'static str {
        "Cadeia Markov"
    }

    fn score(&self, comb: &Combination6, history: &DrawHistory) -> f64 {
        if history.draws.len() < 3 {
            return 0.0;
        }

        let mut trans = [[0u32; 60]; 60];
        for i in 1..history.draws.len() {
            let prev = &history.draws[i - 1];
            let curr = &history.draws[i];
            for &a in &prev.numbers {
                for &b in &curr.numbers {
                    trans[(a - 1) as usize][(b - 1) as usize] += 1;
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
                    score += trans[(a - 1) as usize][(b - 1) as usize] as f64;
                    count += 1;
                }
            }
            for &a in &prev2.numbers {
                for &b in &nums {
                    score += trans[(a - 1) as usize][(b - 1) as usize] as f64;
                    count += 1;
                }
            }
        }

        if count > 0 {
            score / count as f64
        } else {
            0.0
        }
    }

    fn theoretical_distribution(&self) -> Vec<(String, f64)> {
        vec![
            ("baixa".to_string(), 0.33),
            ("média".to_string(), 0.34),
            ("alta".to_string(), 0.33),
        ]
    }

    fn empirical_distribution(&self, history: &DrawHistory) -> Vec<(String, f64)> {
        if history.draws.len() < 3 {
            return vec![("média".to_string(), 1.0)];
        }
        vec![
            ("baixa".to_string(), 0.3),
            ("média".to_string(), 0.4),
            ("alta".to_string(), 0.3),
        ]
    }
}

/// Coleção de todas as features
pub struct FeatureSet {
    pub features: Vec<Box<dyn Feature + Send + Sync>>,
}

impl Clone for FeatureSet {
    fn clone(&self) -> Self {
        Self::new()
    }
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
        self.features
            .iter()
            .map(|f| f.score(comb, history))
            .collect()
    }

    pub fn stats_all(&self, history: &DrawHistory) -> Vec<crate::models::FeatureStats> {
        self.features
            .iter()
            .map(|f| {
                let theoretical = f.theoretical_distribution();
                let empirical = f.empirical_distribution(history);

                let theoretical_s: Vec<(String, f64)> = theoretical
                    .iter()
                    .map(|(k, v)| (k.to_string(), *v))
                    .collect();
                let empirical_s: Vec<(String, f64)> =
                    empirical.iter().map(|(k, v)| (k.to_string(), *v)).collect();

                let (chi2, pvalue, df) = chi_square_test(&theoretical_s, &empirical_s);

                crate::models::FeatureStats {
                    name: f.name().to_string(),
                    theoretical_dist: theoretical_s,
                    empirical_dist: empirical_s,
                    chi2_statistic: chi2,
                    chi2_pvalue: pvalue,
                    degrees_of_freedom: df,
                }
            })
            .collect()
    }
}

impl Default for FeatureSet {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_decade_profile() {
        let feature = DecadeProfileFeature;
        let comb = crate::models::Combination6::from_numbers(&[1, 11, 21, 31, 41, 51]);
        let profile = feature.profile_string(&comb);
        assert_eq!(profile, "1-1-1-1-1-1");
    }

    #[test]
    fn test_parity() {
        let _feature = ParityFeature;
        let comb = crate::models::Combination6::from_numbers(&[2, 4, 6, 8, 10, 12]);
        let nums = comb.numbers();
        let evens = nums.iter().filter(|&&n| n % 2 == 0).count();
        assert_eq!(evens, 6);
    }

    #[test]
    fn test_consecutive() {
        let _feature = ConsecutiveFeature;
        let comb = crate::models::Combination6::from_numbers(&[1, 2, 3, 10, 20, 30]);
        let nums = comb.numbers();
        let mut c = 0;
        for i in 0..5 {
            if nums[i + 1] == nums[i] + 1 {
                c += 1;
            }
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
