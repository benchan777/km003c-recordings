// The USB callback must never wait on the progress pipe. Only structured
// transfer metadata reaches the app, never the raw nusb records or buffers.
use std::io::Write;
use std::sync::{
    OnceLock,
    atomic::{AtomicUsize, Ordering},
    mpsc::{self, SyncSender},
};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

struct Trace {
    start: Instant,
    tx: SyncSender<Option<(u128, String)>>,
    dropped: AtomicUsize,
}
static TRACE: OnceLock<Trace> = OnceLock::new();

pub struct Guard(Option<JoinHandle<()>>);
impl Drop for Guard {
    fn drop(&mut self) {
        if let (Some(thread), Some(trace)) = (self.0.take(), TRACE.get()) {
            let _ = trace.tx.send(None);
            let _ = thread.join();
        }
    }
}

pub fn start() -> Guard {
    let start = Instant::now();
    let (tx, rx) = mpsc::sync_channel::<Option<(u128, String)>>(2048);
    let worker = std::thread::Builder::new()
        .name("transfer-timing".into())
        .spawn(move || {
            let mut heartbeat = Instant::now();
            let mut stdout = std::io::stdout();
            loop {
                match rx.recv_timeout(Duration::from_millis(500)) {
                    Ok(Some((us, line))) => {
                        let _ = writeln!(stdout.lock(), "KMDBG {us} {line}");
                    }
                    Ok(None) | Err(mpsc::RecvTimeoutError::Disconnected) => break,
                    Err(mpsc::RecvTimeoutError::Timeout) => {}
                }
                if heartbeat.elapsed() >= Duration::from_secs(1) {
                    heartbeat = Instant::now();
                    let _ = writeln!(stdout.lock(), "KMDBG {} helper alive", start.elapsed().as_micros());
                }
            }
            if let Some(trace) = TRACE.get() {
                let _ = writeln!(
                    stdout,
                    "KMDBG {} helper end dropped={}",
                    start.elapsed().as_micros(),
                    trace.dropped.load(Ordering::Relaxed)
                );
            }
        });
    let Ok(worker) = worker else { return Guard(None) };
    let Ok(()) = TRACE.set(Trace {
        start,
        tx,
        dropped: AtomicUsize::new(0),
    }) else {
        return Guard(None);
    };
    if log::set_logger(TRACE.get().unwrap()).is_ok() {
        log::set_max_level(log::LevelFilter::Debug);
        event(format_args!("helper start nusb=0.2.7 IOKit trace enabled"));
    } else {
        event(format_args!("helper start IOKit trace unavailable"));
    }
    Guard(Some(worker))
}

pub fn event(msg: std::fmt::Arguments<'_>) {
    if let Some(trace) = TRACE.get() {
        trace.record(trace.start.elapsed().as_micros(), msg.to_string());
    }
}
impl Trace {
    fn record(&self, us: u128, line: String) {
        if self.tx.try_send(Some((us, line))).is_err() {
            self.dropped.fetch_add(1, Ordering::Relaxed);
        }
    }
}

// Only parse known nusb 0.2.7 formats. The second field of a completion
// contains a process address. Discard it and any unrecognized fields.
fn usb_event(msg: &str) -> Option<String> {
    let parts = msg.split_ascii_whitespace().collect::<Vec<_>>();
    match &parts[..] {
        [
            "Submitted",
            dir @ ("In" | "Out"),
            "transfer",
            _,
            "of",
            "len",
            n,
            "on",
            "endpoint",
            ep,
        ] => Some(format!(
            "submit {dir} ep={:02x} n={}",
            u8::from_str_radix(ep, 16).ok()?,
            n.parse::<u32>().ok()?
        )),
        ["Completion", "for", "transfer", _, status, len] => {
            let code = u32::from_str_radix(status.strip_prefix("status=")?.strip_suffix(',')?, 16).ok()?;
            let size = len.strip_prefix("len=")?.parse::<u32>().ok()?;
            Some(format!("complete n={size} status={code:x}"))
        }
        ["Failed", "to", "submit", ..] => Some("USB submit failed".into()),
        ["Cancelled", "all", "transfers", ..] => Some("endpoint cancel".into()),
        _ => None,
    }
}
impl log::Log for Trace {
    fn enabled(&self, m: &log::Metadata<'_>) -> bool {
        matches!(m.target(), "nusb::platform::macos_iokit::device" | "km_usb_timing")
    }
    fn log(&self, r: &log::Record<'_>) {
        if !self.enabled(r.metadata()) {
            return;
        }
        let us = self.start.elapsed().as_micros();
        let msg = r.args().to_string();
        if r.target() == "km_usb_timing" {
            self.record(us, msg);
        } else if let Some(line) = usb_event(&msg) {
            self.record(us, line);
        }
    }
    fn flush(&self) {}
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn usb_trace_strips_addresses_and_ignores_other_messages() {
        assert_eq!(
            usb_event("Submitted In transfer 0x123abc of len 512 on endpoint 81").unwrap(),
            "submit In ep=81 n=512"
        );
        assert_eq!(
            usb_event("Completion for transfer 0x123abc, status=0, len=496").unwrap(),
            "complete n=496 status=0"
        );
        assert_eq!(
            usb_event("Completion for transfer 0x123abc, status=e00002eb, len=0").unwrap(),
            "complete n=0 status=e00002eb"
        );
        assert!(usb_event("Device serial: private").is_none());
        assert!(usb_event("Completion for transfer 0x123abc, status=0, len=496 data").is_none());
    }
}
