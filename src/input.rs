//! Entrada de dados: CSV, manual, validação

use crate::models::{Draw, DrawHistory};
use anyhow::{Result, Context};
use csv::ReaderBuilder;
use std::fs::File;
use std::io::{self, BufRead, Write};
use std::path::Path;

/// Carrega sorteios de arquivo CSV
pub fn load_from_csv(path: &str) -> Result<DrawHistory> {
    let path = Path::new(path);
    let file = File::open(path)
        .with_context(|| format!("Não foi possível abrir o arquivo: {}", path.display()))?;
    
    let mut rdr = ReaderBuilder::new()
        .has_headers(false)
        .flexible(true)
        .trim(csv::Trim::All)
        .from_reader(file);
    
    let mut history = DrawHistory::new();
    let mut line_num = 0;
    
    for result in rdr.records() {
        line_num += 1;
        let record = result.with_context(|| format!("Erro ao ler linha {}", line_num))?;
        
        // Tenta parsear a linha - suporta vírgula, espaço, ponto e vírgula
        let line = record.iter().collect::<Vec<_>>().join(",");
        let numbers = parse_numbers_line(&line, line_num)?;
        
        let draw = Draw::new(numbers);
        draw.validate().map_err(|e| anyhow::anyhow!(e)).with_context(|| format!("Linha {}: sorteio inválido", line_num))?;
        history.add_draw(draw);
    }
    
    if history.is_empty() {
        anyhow::bail!("Arquivo vazio ou sem sorteios válidos");
    }
    
    Ok(history)
}

/// Parseia uma linha de números (suporta vírgula, espaço, ponto e vírgula)
pub fn parse_numbers_line(line: &str, line_num: usize) -> Result<[u8; 6]> {
    // Substitui separadores por espaço e split
    let cleaned = line.replace(',', " ").replace(';', " ");
    let parts: Vec<&str> = cleaned.split_whitespace().collect();
    
    if parts.len() != 6 {
        anyhow::bail!("Linha {}: esperado 6 números, encontrado {}", line_num, parts.len());
    }
    
    let mut numbers = [0u8; 6];
    for (i, part) in parts.iter().enumerate() {
        let n = part.trim().parse::<u8>()
            .with_context(|| format!("Linha {}: '{}' não é um número válido", line_num, part))?;
        
        if n < 1 || n > 60 {
            anyhow::bail!("Linha {}: número {} fora do intervalo 1-60", line_num, n);
        }
        numbers[i] = n;
    }
    
    // Verifica duplicatas
    let mut seen = [false; 60];
    for &n in &numbers {
        if seen[(n - 1) as usize] {
            anyhow::bail!("Linha {}: número {} repetido", line_num, n);
        }
        seen[(n - 1) as usize] = true;
    }
    
    numbers.sort_unstable();
    Ok(numbers)
}

/// Entrada manual de sorteios
pub fn manual_input() -> Result<DrawHistory> {
    let mut history = DrawHistory::new();
    
    // Pergunta quantidade
    print!("Quantos sorteios você vai informar? ");
    io::stdout().flush()?;
    
    let mut input = String::new();
    io::stdin().read_line(&mut input)?;
    let count: usize = input.trim().parse()
        .context("Quantidade inválida")?;
    
    if count == 0 {
        anyhow::bail!("Quantidade deve ser maior que zero");
    }
    
    if count < 30 {
        println!("⚠️  Aviso: {} sorteios é pouco para análise estatística confiável (recomendado: 30+). Continuando mesmo assim...", count);
    }
    
    println!("Digite os sorteios (um por linha), cada um com 6 números de 1 a 60.");
    println!("Separadores aceitos: vírgula, espaço ou ponto e vírgula.");
    println!("Exemplo: 01, 05, 12, 23, 45, 59");
    println!();
    
    for i in 1..=count {
        loop {
            print!("Sorteio {}/{}: ", i, count);
            io::stdout().flush()?;
            
            input.clear();
            io::stdin().read_line(&mut input)?;
            let line = input.trim();
            
            if line.is_empty() {
                println!("  Linha vazia. Tente novamente.");
                continue;
            }
            
            match parse_numbers_line(line, i) {
                Ok(numbers) => {
                    let draw = Draw::new(numbers);
                    if let Err(e) = draw.validate() {
                        println!("  Erro: {}. Tente novamente.", e);
                        continue;
                    }
                    history.add_draw(draw);
                    break;
                }
                Err(e) => {
                    println!("  Erro: {}. Tente novamente.", e);
                }
            }
        }
    }
    
    Ok(history)
}

/// Salva histórico em CSV
pub fn save_to_csv(history: &DrawHistory, path: &str) -> Result<()> {
    let file = File::create(path)?;
    let mut wtr = csv::Writer::from_writer(file);
    
    for draw in &history.draws {
        let record: Vec<String> = draw.numbers.iter().map(|n| format!("{:02}", n)).collect();
        wtr.write_record(&record)?;
    }
    
    wtr.flush()?;
    Ok(())
}

/// Carrega histórico de JSON
pub fn load_from_json(path: &str) -> Result<DrawHistory> {
    let file = File::open(path)?;
    let history: DrawHistory = serde_json::from_reader(file)?;
    Ok(history)
}

/// Salva histórico em JSON
pub fn save_to_json(history: &DrawHistory, path: &str) -> Result<()> {
    let file = File::create(path)?;
    serde_json::to_writer_pretty(file, history)?;
    Ok(())
}

/// Valida se arquivo existe e é legível
pub fn validate_input_file(path: &str) -> Result<()> {
    let path = Path::new(path);
    if !path.exists() {
        anyhow::bail!("Arquivo não encontrado: {}", path.display());
    }
    if !path.is_file() {
        anyhow::bail!("Não é um arquivo: {}", path.display());
    }
    // Tenta abrir
    File::open(path)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;
    use tempfile::NamedTempFile;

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
    fn test_csv_roundtrip() {
        let mut history = DrawHistory::new();
        history.add_draw(Draw::new([1, 2, 3, 4, 5, 6]));
        history.add_draw(Draw::new([7, 8, 9, 10, 11, 12]));
        
        let mut tmp = NamedTempFile::new().unwrap();
        save_to_csv(&history, tmp.path().to_str().unwrap()).unwrap();
        
        let loaded = load_from_csv(tmp.path().to_str().unwrap()).unwrap();
        assert_eq!(loaded.len(), 2);
        assert_eq!(loaded.draws[0].numbers, [1, 2, 3, 4, 5, 6]);
    }
}