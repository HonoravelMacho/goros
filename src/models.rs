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
    pub draw_number: Option<u32>, // número do concurso
    pub date: Option<String>,      // data do sorteio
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
                None => total as u32, // nunca saiu
            };
        }
        delays
    }

    /// Co-ocorrência de pares (quantas vezes cada par apareceu junto)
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
    // C(60,6) = 50.063.860
    // Quadra: C(6,4)*C(54,2) / C(60,6) = 15*1431 / 50063860
    // Quina: C(6,5)*C(54,1) / C(60,6) = 6*54 / 50063860
    // Sena: C(6,6)*C(54,0) / C(60,6) = 1 / 50063860
    let total = 50_063_860.0;
    let prob_quadra = (15.0 * 1431.0) / total;  // ~0.000429
    let prob_quina = (6.0 * 54.0) / total;      // ~0.00000647
    let prob_sena = 1.0 / total;                // ~0.00000001997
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
        // Para 7 números, as probabilidades mudam
        // C(60,7) = 386.206.920
        // Quadra: C(7,4)*C(53,3) / C(60,7)
        // Quina: C(7,5)*C(53,2) / C(60,7)
        // Sena: C(7,6)*C(53,1) / C(60,7)
        let total = 386_206_920.0;
        let prob_quadra = (35.0 * 23426.0) / total;  // C(7,4)=35, C(53,3)=23426
        let prob_quina = (21.0 * 1378.0) / total;    // C(7,5)=21, C(53,2)=1378
        let prob_sena = (7.0 * 53.0) / total;        // C(7,6)=7, C(53,1)=53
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
    pub model_hits: Vec<usize>,     // acertos do modelo (quadra, quina, sena)
    pub random_hits: Vec<usize>,    // acertos do baseline aleatório
    pub chi2_pvalue: f64,
    pub binomial_pvalue: f64,
    pub conclusion: String,
}

/// Estatísticas de uma feature
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FeatureStats {
    pub name: String,
    pub theoretical_dist: Vec<(String, f64)>, // (categoria, probabilidade)
    pub empirical_dist: Vec<(String, f64)>,   // (categoria, frequência observada)
    pub chi2_statistic: f64,
    pub chi2_pvalue: f64,
    pub degrees_of_freedom: usize,
}