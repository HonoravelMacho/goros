//! Combinatória: rank/unrank, enumeração, contagens exatas

use crate::models::Combination6;

// Tabela de binômios C(n, k) para n <= 60, k <= 8
lazy_static::lazy_static! {
    static ref BINOMIAL: [[u64; 9]; 61] = {
        let mut table = [[0u64; 9]; 61];
        for n in 0..=60 {
            table[n][0] = 1;
            for k in 1..=8.min(n) {
                table[n][k] = table[n-1][k-1] + table[n-1][k];
            }
        }
        table
    };
}

/// Retorna C(n, k) pré-calculado
pub fn binomial(n: usize, k: usize) -> u64 {
    if k > n || k > 8 {
        return 0;
    }
    BINOMIAL[n][k]
}

/// Total de combinações C(60, 6) = 50.063.860
pub const TOTAL_COMBINATIONS_6: u64 = 50_063_860;

/// Total de combinações C(60, 7) = 386.206.920
pub const TOTAL_COMBINATIONS_7: u64 = 386_206_920;

/// Converte rank (0-based) para combinação de 6 números (unrank)
pub fn unrank_6(mut rank: u64) -> Combination6 {
    let mut nums = [0u8; 6];
    let mut c = 59i32;
    for i in (0..6).rev() {
        let idx = i + 1;
        while c >= 0 && binomial(c as usize, idx) > rank {
            c -= 1;
        }
        rank -= binomial(c as usize, idx);
        nums[i] = (c + 1) as u8;
        c -= 1;
    }
    Combination6::from_numbers(&nums)
}

/// Converte combinação de 6 números para rank (0-based)
pub fn rank_6(comb: &Combination6) -> u64 {
    rank_6_fast(comb)
}

/// Versão mais eficiente do rank usando os números diretamente
pub fn rank_6_fast(comb: &Combination6) -> u64 {
    let nums = comb.numbers();
    let mut rank = 0u64;
    for (i, &num) in nums.iter().enumerate() {
        let c = num as usize - 1; // 0-based
        let idx = i + 1;
        rank += binomial(c, idx);
    }
    rank
}

/// Verifica se rank/unrank são bijetivos (para testes)
#[cfg(test)]
pub fn test_bijection() {
    for rank in 0..10000 {
        let comb = unrank_6(rank);
        let r = rank_6(&comb);
        assert_eq!(rank, r, "Falha na bijecção para rank {}", rank);
    }
    // Testa alguns ranks altos
    for rank in [
        TOTAL_COMBINATIONS_6 - 1,
        TOTAL_COMBINATIONS_6 - 2,
        TOTAL_COMBINATIONS_6 / 2,
    ] {
        let comb = unrank_6(rank);
        let r = rank_6(&comb);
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

/// Unrank para combinações de 7 (usado para 7 números)
pub fn unrank_7(mut rank: u64) -> [u8; 7] {
    let mut nums = [0u8; 7];
    let mut c = 59i32;
    for i in (0..7).rev() {
        let idx = i + 1;
        while c >= 0 && binomial(c as usize, idx) > rank {
            c -= 1;
        }
        rank -= binomial(c as usize, idx);
        nums[i] = (c + 1) as u8;
        c -= 1;
    }
    nums
}

/// Rank para combinações de 7
pub fn rank_7(nums: &[u8; 7]) -> u64 {
    let mut rank = 0u64;
    for (i, &num) in nums.iter().enumerate() {
        let c = num as usize - 1;
        let idx = i + 1;
        rank += binomial(c, idx);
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
        // Primeiro rank
        let c = unrank_6(0);
        assert_eq!(c.numbers(), [1, 2, 3, 4, 5, 6]);
        assert_eq!(rank_6(&c), 0);

        // Último rank
        let c = unrank_6(TOTAL_COMBINATIONS_6 - 1);
        assert_eq!(c.numbers(), [55, 56, 57, 58, 59, 60]);
        assert_eq!(rank_6(&c), TOTAL_COMBINATIONS_6 - 1);

        // Meio
        let c = unrank_6(TOTAL_COMBINATIONS_6 / 2);
        let r = rank_6(&c);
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
        // Cada sub deve ter 6 números
        for sub in &subs {
            assert_eq!(sub.count(), 6);
        }
    }
}
