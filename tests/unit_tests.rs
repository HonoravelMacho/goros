//! Testes unitários abrangentes

use goros::{
    combinatorics::*,
    models::*,
    features::*,
    score::*,
    input::*,
    backtest::*,
    ScoreWeights,
};

#[test]
fn test_binomial_table() {
    assert_eq!(binomial(60, 6), 50_063_860);
    assert_eq!(binomial(60, 7), 386_206_920);
    assert_eq!(binomial(5, 3), 10);
    assert_eq!(binomial(10, 5), 252);
    assert_eq!(binomial(0, 0), 1);
    assert_eq!(binomial(5, 6), 0);
}

#[test]
fn test_rank_unrank_6_bijection() {
    // Testa primeiros ranks
    for rank in 0..1000 {
        let comb = unrank_6(rank);
        let r = rank_6_fast(&comb);
        assert_eq!(rank, r, "Falha bijecção rank {}", rank);
    }
    
    // Testa ranks intermediários
    for rank in [10000, 100000, 1000000, TOTAL_COMBINATIONS_6 / 2] {
        let comb = unrank_6(rank);
        let r = rank_6_fast(&comb);
        assert_eq!(rank, r, "Falha bijecção rank {}", rank);
    }
    
    // Último rank
    let comb = unrank_6(TOTAL_COMBINATIONS_6 - 1);
    assert_eq!(comb.numbers(), [55, 56, 57, 58, 59, 60]);
    assert_eq!(rank_6_fast(&comb), TOTAL_COMBINATIONS_6 - 1);
}

#[test]
fn test_rank_unrank_7_bijection() {
    for rank in 0..1000 {
        let nums = unrank_7(rank);
        let r = rank_7(&nums);
        assert_eq!(rank, r, "Falha bijecção 7 rank {}", rank);
    }
    
    let nums = unrank_7(TOTAL_COMBINATIONS_7 - 1);
    assert_eq!(nums, [54, 55, 56, 57, 58, 59, 60]);
    assert_eq!(rank_7(&nums), TOTAL_COMBINATIONS_7 - 1);
}

#[test]
fn test_combination6_validation() {
    let comb = Combination6::from_numbers(&[1, 2, 3, 4, 5, 6]);
    assert!(comb.is_valid());
    assert_eq!(comb.count(), 6);
    
    // Testa interseção
    let comb2 = Combination6::from_numbers(&[1, 2, 3, 10, 20, 30]);
    assert_eq!(comb.intersection(&comb2), 3);
    assert_eq!(comb.hamming_distance(&comb2), 3);
}

#[test]
fn test_combination7_subcombinations() {
    let nums = [1, 2, 3, 4, 5, 6, 7];
    let comb7 = Combination7::from_numbers(&nums);
    
    assert_eq!(comb7.sub_combinations.len(), 7);
    for sub in &comb7.sub_combinations {
        assert_eq!(sub.count(), 6);
        assert!(sub.is_valid());
    }
    
    // Verifica se cada sub-combinação tem 6 dos 7 números
    for (i, sub) in comb7.sub_combinations.iter().enumerate() {
        let sub_nums = sub.numbers();
        for &n in &sub_nums {
            assert!(nums.contains(&n));
        }
        assert!(!sub_nums.contains(&nums[i]));
    }
}

#[test]
fn test_draw_validation() {
    let draw = Draw::new([1, 2, 3, 4, 5, 6]);
    assert!(draw.validate().is_ok());
    
    // Número fora do range
    let draw = Draw::new([1, 2, 3, 4, 5, 61]);
    assert!(draw.validate().is_err());
    
    // Repetido
    let draw = Draw::new([1, 2, 3, 4, 5, 5]);
    assert!(draw.validate().is_err());
}

#[test]
fn test_draw_history_frequency() {
    let mut history = DrawHistory::new();
    history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
    history.add_draw(Draw::new([1, 2, 3, 7, 8, 9]));
    
    let freq = history.frequency();
    assert_eq!(freq[0], 2); // número 1
    assert_eq!(freq[1], 2); // número 2
    assert_eq!(freq[2], 2); // número 3
    assert_eq!(freq[3], 1); // número 4
    assert_eq!(freq[6], 1); // número 7
    assert_eq!(freq.iter().sum::<u32>(), 12); // 2 sorteios * 6 números
}

#[test]
fn test_draw_history_delays() {
    let mut history = DrawHistory::new();
    history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
    history.add_draw(Draw::new([7, 8, 9, 10, 11, 12]));
    
    let delays = history.delays();
    // Números 1-6 apareceram no penúltimo sorteio (atraso 1)
    for i in 0..6 {
        assert_eq!(delays[i], 1);
    }
    // Números 7-12 apareceram no último sorteio (atraso 0)
    for i in 6..12 {
        assert_eq!(delays[i], 0);
    }
    // Números 13-60 nunca apareceram (atraso 2)
    for i in 12..60 {
        assert_eq!(delays[i], 2);
    }
}

#[test]
fn test_pair_cooccurrence() {
    let mut history = DrawHistory::new();
    history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
    history.add_draw(Draw::new([1, 2, 7, 8, 9, 10]));
    
    let pairs = history.pair_cooccurrence();
    // Par (1,2) apareceu 2 vezes
    assert_eq!(pairs[0][1], 2);
    assert_eq!(pairs[1][0], 2);
    // Par (1,3) apareceu 1 vez
    assert_eq!(pairs[0][2], 1);
}

#[test]
fn test_feature_decade_profile() {
    let feature = DecadeProfileFeature;
    let comb = Combination6::from_numbers(&[1, 11, 21, 31, 41, 51]);
    let profile = feature.profile_string(&comb);
    assert_eq!(profile, "1-1-1-1-1-1");
    
    let history = DrawHistory::new();
    let score = feature.score(&comb, &history);
    assert_eq!(score, 0.0); // histórico vazio
}

#[test]
fn test_feature_parity() {
    let feature = ParityFeature;
    let comb = Combination6::from_numbers(&[2, 4, 6, 8, 10, 12]);
    let nums = comb.numbers();
    let evens = nums.iter().filter(|&&n| n % 2 == 0).count();
    assert_eq!(evens, 6);
    
    let history = DrawHistory::new();
    let score = feature.score(&comb, &history);
    assert_eq!(score, 0.0);
}

#[test]
fn test_feature_consecutive() {
    let feature = ConsecutiveFeature;
    let comb = Combination6::from_numbers(&[1, 2, 3, 10, 20, 30]);
    let nums = comb.numbers();
    let mut c = 0;
    for i in 0..5 {
        if nums[i+1] == nums[i] + 1 { c += 1; }
    }
    assert_eq!(c, 2);
}

#[test]
fn test_feature_primes() {
    assert!(is_prime(2));
    assert!(is_prime(17));
    assert!(is_prime(59));
    assert!(!is_prime(1));
    assert!(!is_prime(4));
    assert!(!is_prime(60));
}

#[test]
fn test_feature_fibonacci() {
    assert!(is_fibonacci(1));
    assert!(is_fibonacci(55));
    assert!(!is_fibonacci(4));
    assert!(!is_fibonacci(60));
}

#[test]
fn test_feature_squares() {
    assert!(is_square(1));
    assert!(is_square(49));
    assert!(!is_square(2));
    assert!(!is_square(50));
}

#[test]
fn test_digital_root() {
    assert_eq!(digital_root(183), 3); // 1+8+3=12, 1+2=3
    assert_eq!(digital_root(999), 9);
    assert_eq!(digital_root(10), 1);
    assert_eq!(digital_root(0), 0);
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

#[test]
fn test_scorer_creation() {
    let weights = ScoreWeights::default();
    let scorer = Scorer::new(weights);
    assert!(!scorer.calibrated);
}

#[test]
fn test_top_n_heap() {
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
        (10.0, Combination6::from_numbers(&[1,2,3,4,5,6])),
        (9.0, Combination6::from_numbers(&[1,2,3,4,5,7])),
        (8.0, Combination6::from_numbers(&[10,20,30,40,50,60])),
    ];
    let diversified = diversify_top_50(&mut ranked, 3);
    assert_eq!(diversified.len(), 2);
}

#[test]
fn test_parse_numbers_line() {
    let nums = parse_numbers_line("1, 2, 3, 4, 5, 6", 1).unwrap();
    assert_eq!(nums, [1, 2, 3, 4, 5, 6]);
    
    let nums = parse_numbers_line("01 05 12 23 45 59", 1).unwrap();
    assert_eq!(nums, [1, 5, 12, 23, 45, 59]);
    
    let nums = parse_numbers_line("1;2;3;4;5;6", 1).unwrap();
    assert_eq!(nums, [1, 2, 3, 4, 5, 6]);
}

#[test]
fn test_parse_errors() {
    assert!(parse_numbers_line("1, 2, 3", 1).is_err());
    assert!(parse_numbers_line("1, 2, 3, 4, 5, 61", 1).is_err());
    assert!(parse_numbers_line("1, 2, 3, 4, 5, 5", 1).is_err());
}

#[test]
fn test_chi_square_pvalue() {
    // Teste básico: chi2=0 deve dar p=1
    let p = chi2_pvalue(0.0, 1.0);
    assert!((p - 1.0).abs() < 0.01);
    
    // chi2 grande deve dar p pequeno
    let p = chi2_pvalue(100.0, 1.0);
    assert!(p < 0.01);
}

#[test]
fn test_normal_cdf() {
    assert!((normal_cdf(0.0) - 0.5).abs() < 0.01);
    assert!(normal_cdf(1.96) > 0.97);
    assert!(normal_cdf(-1.96) < 0.03);
}

#[test]
fn test_binomial_test() {
    let p = binomial_test(10.0, 1000.0, 0.01);
    assert!(p > 0.0 && p < 1.0);
}

#[test]
fn test_split_work() {
    let ranges = split_work_6(4);
    assert_eq!(ranges.len(), 4);
    let total: u64 = ranges.iter().map(|(s, e)| e - s).sum();
    assert_eq!(total, TOTAL_COMBINATIONS_6);
    
    let ranges7 = split_work_7(4);
    assert_eq!(ranges7.len(), 4);
    let total7: u64 = ranges7.iter().map(|(s, e)| e - s).sum();
    assert_eq!(total7, TOTAL_COMBINATIONS_7);
}

#[test]
fn test_score_weights_default() {
    let weights = ScoreWeights::default();
    assert_eq!(weights.distribution, 1.0);
    assert_eq!(weights.sum_shape, 1.0);
    assert_eq!(weights.number_theory, 1.0);
    assert_eq!(weights.historical, 1.0);
    assert_eq!(weights.diversification, 0.5);
}