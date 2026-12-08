//! Barra de progresso horizontal em uma linha

use indicatif::{ProgressBar as IndicatfProgressBar, ProgressStyle};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Mutex;
use std::time::{Duration, Instant};

/// Wrapper para barra de progresso com atualização controlada
#[allow(dead_code)]
pub struct ProgressBar {
    bar: IndicatfProgressBar,
    start_time: Instant,
    speed_samples: Mutex<Vec<(Instant, u64)>>,
    max_samples: usize,
    is_tty: bool,
    no_color: bool,
}

impl ProgressBar {
    /// Cria nova barra de progresso
    pub fn new(total: u64, no_color: bool) -> Self {
        let is_tty = atty::is(atty::Stream::Stdout) && !no_color;

        let bar = if is_tty {
            IndicatfProgressBar::new(total)
        } else {
            IndicatfProgressBar::hidden()
        };

        // Template de uma linha
        let template = "{msg} [{bar:40.cyan/blue}] {percent:>6}% | {pos:>12}/{len:12} | {per_sec:>10} | ETA {eta}";

        if let Ok(style) = ProgressStyle::default_bar().template(template) {
            bar.set_style(style.progress_chars("█▓▒░ "));
        }
        bar.set_message("GOROS");

        Self {
            bar,
            start_time: Instant::now(),
            speed_samples: Mutex::new(Vec::with_capacity(100)),
            max_samples: 100,
            is_tty,
            no_color,
        }
    }

    /// Cria barra oculta (para não-TTY)
    pub fn hidden() -> Self {
        let bar = IndicatfProgressBar::hidden();
        Self {
            bar,
            start_time: Instant::now(),
            speed_samples: Mutex::new(Vec::new()),
            max_samples: 0,
            is_tty: false,
            no_color: true,
        }
    }

    /// Define total
    pub fn set_total(&self, total: u64) {
        self.bar.set_length(total);
    }

    /// Define posição atual
    pub fn set_current(&self, current: u64) {
        self.bar.set_position(current);
        self.update_speed(current);
    }

    /// Incrementa posição
    pub fn inc(&self, delta: u64) {
        self.bar.inc(delta);
        self.update_speed(self.bar.position());
    }

    /// Define mensagem
    pub fn set_message(&self, msg: &str) {
        self.bar.set_message(format!("GOROS {}", msg));
    }

    /// Atualiza amostras de velocidade para ETA suave
    fn update_speed(&self, current: u64) {
        let now = Instant::now();
        let mut samples = self.speed_samples.lock().unwrap();
        samples.push((now, current));

        if samples.len() > self.max_samples && self.max_samples > 0 {
            samples.remove(0);
        }
    }

    /// Calcula velocidade média (itens/seg)
    pub fn current_speed(&self) -> f64 {
        let samples = self.speed_samples.lock().unwrap();
        if samples.len() < 2 {
            return 0.0;
        }

        let (first_time, first_pos) = samples[0];
        let (last_time, last_pos) = *samples.last().unwrap();

        let dt = last_time.duration_since(first_time).as_secs_f64();
        if dt <= 0.0 {
            return 0.0;
        }

        (last_pos - first_pos) as f64 / dt
    }

    /// Calcula ETA baseado na velocidade média
    pub fn eta(&self) -> Duration {
        let speed = self.current_speed();
        if speed <= 0.0 {
            return Duration::from_secs(0);
        }

        let remaining = self.bar.length().unwrap_or(0) - self.bar.position();
        if remaining == 0 {
            return Duration::from_secs(0);
        }

        Duration::from_secs_f64(remaining as f64 / speed)
    }

    /// Formata ETA como HH:MM:SS
    pub fn eta_str(&self) -> String {
        let eta = self.eta();
        let secs = eta.as_secs();
        let hrs = secs / 3600;
        let mins = (secs % 3600) / 60;
        let secs = secs % 60;
        format!("{:02}:{:02}:{:02}", hrs, mins, secs)
    }

    /// Finaliza a barra
    pub fn finish(&self) {
        self.bar.finish_and_clear();
    }

    /// Finaliza com mensagem
    pub fn finish_with_message(&self, msg: &str) {
        self.bar.finish_with_message(msg.to_string());
    }

    /// Verifica se está visível
    pub fn is_visible(&self) -> bool {
        self.is_tty && !self.no_color
    }
}

/// Barra de progresso simples para fallback não-TTY
pub struct SimpleProgress {
    total: u64,
    current: AtomicU64,
    start_time: Instant,
    last_print: Mutex<Instant>,
    message: Mutex<String>,
}

impl SimpleProgress {
    pub fn new(total: u64) -> Self {
        Self {
            total,
            current: AtomicU64::new(0),
            start_time: Instant::now(),
            last_print: Mutex::new(Instant::now()),
            message: Mutex::new("GOROS".to_string()),
        }
    }

    pub fn set_current(&self, current: u64) {
        self.current.store(current, Ordering::Relaxed);
        self.maybe_print();
    }

    pub fn inc(&self, delta: u64) {
        self.current.fetch_add(delta, Ordering::Relaxed);
        self.maybe_print();
    }

    pub fn set_message(&self, msg: &str) {
        *self.message.lock().unwrap() = format!("GOROS {}", msg);
    }

    fn maybe_print(&self) {
        let now = Instant::now();
        let mut last_print = self.last_print.lock().unwrap();
        if now.duration_since(*last_print) < Duration::from_millis(500) {
            return;
        }
        *last_print = now;

        let current = self.current.load(Ordering::Relaxed);
        let percent = if self.total > 0 {
            current as f64 / self.total as f64 * 100.0
        } else {
            0.0
        };
        let elapsed = now.duration_since(self.start_time).as_secs_f64();
        let speed = if elapsed > 0.0 {
            current as f64 / elapsed
        } else {
            0.0
        };
        let eta = if speed > 0.0 && self.total > current {
            (self.total - current) as f64 / speed
        } else {
            0.0
        };

        let eta_str = if eta > 0.0 {
            let hrs = eta as u64 / 3600;
            let mins = (eta as u64 % 3600) / 60;
            let secs = eta as u64 % 60;
            format!("{:02}:{:02}:{:02}", hrs, mins, secs)
        } else {
            "--:--:--".to_string()
        };

        let msg = self.message.lock().unwrap();
        print!(
            "\r{} [{:>6.1}%] {}/{} | {:.0}/s | ETA {}",
            *msg, percent, current, self.total, speed, eta_str
        );
        std::io::Write::flush(&mut std::io::stdout()).ok();
    }

    pub fn finish(&self) {
        let current = self.current.load(Ordering::Relaxed);
        let percent = if self.total > 0 {
            current as f64 / self.total as f64 * 100.0
        } else {
            100.0
        };
        let msg = self.message.lock().unwrap();
        println!(
            "\r{} [{:>6.1}%] {}/{} | Concluído!          ",
            *msg, percent, current, self.total
        );
    }
}

/// Cria barra apropriada para o ambiente
pub fn create_progress(total: u64, no_color: bool) -> Box<dyn ProgressReporter> {
    if atty::is(atty::Stream::Stdout) && !no_color {
        Box::new(ProgressBar::new(total, no_color))
    } else {
        Box::new(SimpleProgress::new(total))
    }
}

/// Trait para unificar ProgressBar e SimpleProgress
pub trait ProgressReporter: Send + Sync {
    fn set_total(&self, total: u64);
    fn set_current(&self, current: u64);
    fn inc(&self, delta: u64);
    fn set_message(&self, msg: &str);
    fn finish(&self);
    fn finish_with_message(&self, msg: &str);
    fn is_visible(&self) -> bool;
}

impl ProgressReporter for ProgressBar {
    fn set_total(&self, total: u64) {
        self.set_total(total);
    }
    fn set_current(&self, current: u64) {
        self.set_current(current);
    }
    fn inc(&self, delta: u64) {
        self.inc(delta);
    }
    fn set_message(&self, msg: &str) {
        self.set_message(msg);
    }
    fn finish(&self) {
        self.finish();
    }
    fn finish_with_message(&self, msg: &str) {
        self.finish_with_message(msg);
    }
    fn is_visible(&self) -> bool {
        self.is_visible()
    }
}

impl ProgressReporter for SimpleProgress {
    fn set_total(&self, _total: u64) {}
    fn set_current(&self, current: u64) {
        self.set_current(current);
    }
    fn inc(&self, delta: u64) {
        self.inc(delta);
    }
    fn set_message(&self, msg: &str) {
        self.set_message(msg);
    }
    fn finish(&self) {
        self.finish();
    }
    fn finish_with_message(&self, msg: &str) {
        self.finish();
        println!("{}", msg);
    }
    fn is_visible(&self) -> bool {
        false
    }
}

impl ProgressReporter for Box<dyn ProgressReporter> {
    fn set_total(&self, total: u64) {
        (**self).set_total(total);
    }
    fn set_current(&self, current: u64) {
        (**self).set_current(current);
    }
    fn inc(&self, delta: u64) {
        (**self).inc(delta);
    }
    fn set_message(&self, msg: &str) {
        (**self).set_message(msg);
    }
    fn finish(&self) {
        (**self).finish();
    }
    fn finish_with_message(&self, msg: &str) {
        (**self).finish_with_message(msg);
    }
    fn is_visible(&self) -> bool {
        (**self).is_visible()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_simple_progress() {
        let p = SimpleProgress::new(100);
        p.set_current(50);
        p.finish();
    }

    #[test]
    fn test_progress_bar_creation() {
        let p = ProgressBar::new(1000, false);
        p.set_current(500);
        p.finish();
    }
}
