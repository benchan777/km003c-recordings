#[path = "offline_log/blocks.rs"]
mod blocks;
#[path = "offline_log/diagnostics.rs"]
mod diagnostics;
use diagnostics::event;
use std::error::Error;
use std::fs::File;
use std::io::{BufWriter, Write};
use std::path::{Path, PathBuf};
use std::time::Duration;

use clap::{Parser, Subcommand, ValueEnum};
use km003c_lib::offline::FinalCounters;
use km003c_lib::uom::si::electric_charge::milliampere_hour;
use km003c_lib::uom::si::electric_current::ampere;
use km003c_lib::uom::si::electric_potential::volt;
use km003c_lib::uom::si::energy::milliwatt_hour;
use km003c_lib::uom::si::power::watt;
use km003c_lib::uom::si::time::second;
use km003c_lib::{DeviceConfig, DeviceSelector, KM003C, LogMetadata, OfflineLog};
use serde_json::json;

/// Inspect or download the selected offline recording from a POWER-Z KM003C.
#[derive(Debug, Parser)]
#[command(
    version,
    about = "Inspect or download offline recordings from a POWER-Z KM003C",
    long_about = None
)]
struct Args {
    #[command(subcommand)]
    command: Command,

    /// Show protocol and USB debug logs.
    #[arg(short, long, global = true)]
    verbose: bool,

    /// Skip USB reset (defaults to true on macOS for compatibility).
    #[arg(long, default_value_t = cfg!(target_os = "macos"), global = true)]
    no_reset: bool,

    /// Force USB reset even on macOS (overrides --no-reset).
    #[arg(long, global = true)]
    reset: bool,

    /// USB bus ID returned by the devices command.
    #[arg(long, global = true, requires = "usb_address")]
    usb_bus: Option<String>,

    /// Device address returned by the devices command.
    #[arg(long, global = true, requires = "usb_bus")]
    usb_address: Option<u8>,

    /// Optional serial to confirm the chosen unit when opening by bus/address.
    #[arg(long, global = true, requires = "usb_bus")]
    usb_serial: Option<String>,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// List attached KM003C meters as JSON without opening or resetting them.
    Devices,
    /// Display metadata without downloading sample data.
    Metadata {
        /// Print machine-readable JSON.
        #[arg(long)]
        json: bool,
    },
    /// Download all samples and write them to a file.
    Download {
        /// Stream line-delimited sample counts to stdout during USB reads.
        #[arg(long)]
        progress: bool,

        /// Stream timing records to the Mac app alongside progress.
        #[arg(long, requires = "progress")]
        diagnostics: bool,

        /// Request small, individually confirmed blocks for Mac app exports.
        #[arg(long, requires_all = ["progress", "expected_name", "expected_samples", "expected_interval"])]
        block_reads: bool,

        /// Zero-based index shown by the metadata command.
        #[arg(short, long, default_value_t = 0)]
        index: usize,

        /// Output format.
        #[arg(short, long, value_enum, default_value_t = OutputFormat::Csv)]
        format: OutputFormat,

        /// The Mac app will use the sample counters and recording summary for CSV.
        #[arg(long, requires_all = ["expected_name", "expected_samples", "expected_interval"])]
        for_csv: bool,

        /// Return both counter sources for explicit review by the Mac JSON export UI.
        #[arg(long, conflicts_with = "for_csv", requires_all = ["expected_name", "expected_samples", "expected_interval"])]
        review_counters: bool,

        /// Output path. Defaults to `<device-filename>.csv` or `.json`.
        #[arg(short, long)]
        output: Option<PathBuf>,

        /// Recording filename from the caller's last catalog snapshot.
        #[arg(long)]
        expected_name: Option<String>,

        /// Sample count from the caller's last catalog snapshot.
        #[arg(long)]
        expected_samples: Option<u32>,

        /// Sampling interval in milliseconds from the last catalog snapshot.
        #[arg(long)]
        expected_interval: Option<u64>,
    },
}

#[derive(Debug, Clone, Copy, ValueEnum)]
enum OutputFormat {
    Csv,
    Json,
}

impl OutputFormat {
    const fn extension(self) -> &'static str {
        match self {
            Self::Csv => "csv",
            Self::Json => "json",
        }
    }
}

const USB_VENDOR: u16 = 0x5fc9;
const USB_PRODUCT: u16 = 0x0063;
const OPEN_LIMIT: Duration = Duration::from_secs(20);
const CATALOG_LIMIT: Duration = Duration::from_secs(20);
const DOWNLOAD_LIMIT: Duration = Duration::from_secs(180);

// In nusb 0.2.7 a macOS completion can take the pending waker before it
// publishes the completed transfer. A reader subscribing in that gap can
// sleep until another completion or the 10 s message deadline. Poll the
// SAME pinned download periodically as a backstop. No new device commands,
// cancelled reads, synthetic progress, or changes to the existing deadlines.
#[cfg(any(target_os = "macos", test))]
async fn recheck_download<F: Future>(download: F) -> F::Output {
    use tokio::time::{Instant, MissedTickBehavior, interval_at};

    const RECHECK: Duration = Duration::from_millis(25);
    let mut tick = interval_at(Instant::now() + RECHECK, RECHECK);
    tick.set_missed_tick_behavior(MissedTickBehavior::Delay);
    tokio::pin!(download);
    let mut heartbeat = Instant::now();
    let mut polls = 0;
    loop {
        tokio::select! {
            biased;
            result = &mut download => return result,
            _ = tick.tick() => {
                polls += 1;
                if heartbeat.elapsed() >= Duration::from_millis(1000) {
                    event(format_args!("rechecks={polls} in {}ms", heartbeat.elapsed().as_millis()));
                    heartbeat = Instant::now();
                    polls = 0;
                }
            }
        }
    }
}

async fn connected_meters() -> Result<Vec<nusb::DeviceInfo>, nusb::Error> {
    Ok(nusb::list_devices()
        .await?
        .filter(|device| device.vendor_id() == USB_VENDOR && device.product_id() == USB_PRODUCT)
        .collect())
}

fn selection_matches(
    metadata: &LogMetadata,
    name: Option<&str>,
    samples: Option<u32>,
    interval_ms: Option<u64>,
) -> bool {
    name.is_none_or(|name| metadata.filename_lossy() == name)
        && samples.is_none_or(|count| u32::from(metadata.sample_count) == count)
        && interval_ms.is_none_or(|ms| u64::from(metadata.interval_millis()) == ms)
}

// Progress is optional. A failed progress sink must never change validation.
fn report(out: &mut impl Write, done: usize, total: usize) {
    let _ = writeln!(out, "KMUSB {done} {total}").and_then(|()| out.flush());
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn Error>> {
    let args = Args::parse();
    let log_level = if args.verbose {
        tracing::Level::DEBUG
    } else {
        tracing::Level::WARN
    };
    let _trace = matches!(args.command, Command::Download { diagnostics: true, .. }).then(diagnostics::start);
    let subscriber = tracing_subscriber::fmt().with_max_level(log_level).with_writer(std::io::stderr);
    if _trace.is_some() {
        // Keep the dedicated nusb event filter installed.
        tracing::subscriber::set_global_default(subscriber.finish())?;
    } else {
        subscriber.init();
    }

    if matches!(args.command, Command::Devices) {
        let devices: Vec<_> = connected_meters().await?.iter().map(|device| json!({
            "bus": device.bus_id(),
            "address": device.device_address(),
            "serial": device.serial_number(),
        })).collect();
        println!("{}", serde_json::to_string(&devices)?);
        return Ok(());
    }

    event(format_args!("select device"));
    let mut config = DeviceConfig::vendor();
    if let (Some(bus_id), Some(device_address)) = (args.usb_bus, args.usb_address) {
        if args.reset {
            return Err("Cannot reset a meter selected by USB address; a reset can change the address.".into());
        }
        let serial = args.usb_serial.as_deref();
        let found = connected_meters().await?.iter().any(|device| {
            device.bus_id() == bus_id && device.device_address() == device_address
                && serial.is_none_or(|serial| device.serial_number() == Some(serial))
        });
        if !found {
            return Err("The selected Power-Z meter is no longer connected. Refresh the device list.".into());
        }
        config = config.skip_reset().select(DeviceSelector::BusAddress { bus_id, device_address });
    } else if args.no_reset && !args.reset {
        config = config.skip_reset();
    }

    event(format_args!("open and initialize"));
    let mut device = tokio::time::timeout(OPEN_LIMIT, KM003C::new(config))
        .await
        .map_err(|_| "Opening the USB connection to the meter timed out.")?
        .map_err(|err| format!("Opening the USB connection to the meter: {err}"))?;
    event(format_args!("read catalog"));
    let entries = tokio::time::timeout(CATALOG_LIMIT, device.request_log_metadata())
        .await
        .map_err(|_| "Reading the saved-recording list over USB timed out.")?
        .map_err(|err| format!("Reading the saved-recording list over USB: {err}"))?;

    event(format_args!("catalog entries={}",entries.len()));
    match args.command {
        Command::Devices => unreachable!("device enumeration is handled before connecting"),
        Command::Metadata { json } => {
            drop(device);
            if entries.is_empty() && !json {
                println!("No offline logs are stored on the device.");
            } else {
                print_metadata_list(&entries, json)?;
            }
        }
        Command::Download { progress, diagnostics: _, block_reads, index, format, for_csv, review_counters, output, expected_name, expected_samples, expected_interval } => {
            let metadata = entries.get(index).cloned()
                .ok_or("The selected recording is no longer in the list. List the recordings again.")?;
            if !selection_matches(&metadata, expected_name.as_deref(), expected_samples, expected_interval) {
                return Err("The selected recording changed. List the recordings again.".into());
            }
            let path = output.unwrap_or_else(|| default_output_path(&metadata, format));
            // Keep the catalog check and download on the same USB handle.
            let counters = if review_counters {
                if !matches!(format, OutputFormat::Json) {
                    return Err("--review-counters requires --format json".into());
                }
                FinalCounters::PreserveForReview
            } else if for_csv {
                FinalCounters::RecalculateForCsv
            } else {
                FinalCounters::RequireMatch
            };
            event(format_args!("download count={} bytes={} interval_ms={} marker={} flags={} limit_s=180",
                metadata.sample_count, metadata.data_size(), metadata.interval_millis(), metadata.completion_marker, metadata.flags));
            let stdout = std::io::stdout();
            if progress {
                report(&mut stdout.lock(), 0, usize::from(metadata.sample_count));
            }
            let on_progress = |done, total| {
                if progress {
                    let start = std::time::Instant::now();
                    report(&mut stdout.lock(), done, total);
                    let us = start.elapsed().as_micros();
                    if us > 1000 { event(format_args!("progress pipe blocked {us}us at {done}")); }
                }
            };
            let download = async {
                if block_reads {
                    blocks::download(&mut device, index, metadata, counters, on_progress).await
                } else {
                    event(format_args!("whole recording mode"));
                    device.download_offline_log_with_progress(metadata, counters, on_progress).await
                }
            };
            #[cfg(target_os = "macos")]
            let download = recheck_download(download);
            let log = tokio::time::timeout(DOWNLOAD_LIMIT, download)
                .await
                .map_err(|_| {
                    event(format_args!("overall download timeout"));
                    "Downloading the saved samples over USB timed out."
                })?
                .inspect_err(|err| {
                    use km003c_lib::error::KMError::*;
                    let kind = match err {
                        Timeout(_) => "timeout", Usb(_) => "usb", Io(_) => "io", Protocol(_) => "protocol",
                        InvalidPacket(_) => "invalid-packet", InsufficientData {..} => "short-data", _ => "other"
                    };
                    event(format_args!("download error {kind}"));
                })
                .map_err(|err| format!("Downloading the saved samples over USB: {err}"))?;
            event(format_args!("decoded={} closing USB",log.samples.len()));
            drop(device);
            event(format_args!("USB closed, encoding capture"));
            write_log(&path, format, &log)?;
            event(format_args!("capture written"));
            if !progress {
                println!("Wrote {} samples to {}", log.samples.len(), path.display());
            }
        }
    }

    Ok(())
}

fn metadata_json(metadata: &LogMetadata) -> serde_json::Value {
    json!({
        "filename": metadata.filename_lossy(),
        "filename_raw": metadata.filename_raw,
        "sample_count": metadata.sample_count,
        "interval_ms": metadata.interval_millis(),
        "flags": metadata.flags,
        "recorded_duration_seconds": metadata.recorded_duration.get::<second>(),
        "calculated_duration_seconds": metadata.calculated_duration().get::<second>(),
        "unknown_0x10": metadata.legacy_word_0x10(),
        "completion_marker": metadata.completion_marker,
        "max_samples": metadata.max_samples,
        "final_charge_uah": metadata.final_charge_raw_uah(),
        "final_energy_uwh": metadata.final_energy_raw_uwh(),
        "data_offset": metadata.data_offset,
        "data_address": metadata.data_address().ok(),
        "reserved_tail": hex::encode(metadata.reserved_tail),
    })
}

fn print_metadata(metadata: &LogMetadata, as_json: bool) -> Result<(), Box<dyn Error>> {
    if as_json {
        println!("{}", serde_json::to_string_pretty(&metadata_json(metadata))?);
    } else {
        println!("Filename:            {}", metadata.filename_lossy());
        println!("Samples:             {}", metadata.sample_count);
        println!("Interval:            {} ms", metadata.interval_millis());
        println!("Recorded duration:   {} s", metadata.recorded_duration.get::<second>());
        println!(
            "Calculated duration: {} s",
            metadata.calculated_duration().get::<second>()
        );
        println!("Data size:           {} bytes", metadata.data_size());
        println!("Flags:               0x{:04x}", metadata.flags);
        println!("Sample limit:        {}", metadata.max_samples);
        println!("Final charge:        {} µAh", metadata.final_charge_raw_uah());
        println!("Final energy:        {} µWh", metadata.final_energy_raw_uwh());
        println!("Data offset:         0x{:08x}", metadata.data_offset);
        println!("Data address:        0x{:08x}", metadata.data_address()?);
        println!("Reserved tail:       {}", hex::encode(metadata.reserved_tail));
    }
    Ok(())
}

fn print_metadata_list(metadata: &[LogMetadata], as_json: bool) -> Result<(), Box<dyn Error>> {
    if as_json {
        let entries = metadata.iter().map(metadata_json).collect::<Vec<_>>();
        println!("{}", serde_json::to_string_pretty(&entries)?);
    } else {
        for (index, entry) in metadata.iter().enumerate() {
            if index > 0 {
                println!();
            }
            println!("Offline log #{index}");
            print_metadata(entry, false)?;
        }
    }
    Ok(())
}

fn default_output_path(metadata: &LogMetadata, format: OutputFormat) -> PathBuf {
    let device_filename = metadata.filename_lossy();
    let filename = Path::new(device_filename.as_ref())
        .file_name()
        .and_then(|name| name.to_str())
        .filter(|name| !name.is_empty())
        .unwrap_or("offline-log");
    PathBuf::from(format!("{filename}.{}", format.extension()))
}

fn write_log(path: &Path, format: OutputFormat, log: &OfflineLog) -> Result<(), Box<dyn Error>> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    match format {
        OutputFormat::Csv => write_csv(&mut writer, log)?,
        OutputFormat::Json => write_json(&mut writer, log)?,
    }
    writer.flush()?;
    Ok(())
}

fn write_csv(mut writer: impl Write, log: &OfflineLog) -> Result<(), std::io::Error> {
    writeln!(
        writer,
        "index,elapsed_seconds,voltage_uv,current_ua,power_w,charge_uah,energy_uwh,voltage_v,current_a,charge_mah,energy_mwh"
    )?;
    let interval_seconds = log.metadata.interval.get::<second>();
    for (index, sample) in log.samples.iter().enumerate() {
        let raw = sample.raw();
        writeln!(
            writer,
            "{index},{},{},{},{},{},{},{},{},{},{}",
            index as f64 * interval_seconds,
            raw.voltage_uv,
            raw.current_ua,
            sample.power.get::<watt>(),
            raw.charge_uah,
            raw.energy_uwh,
            sample.voltage.get::<volt>(),
            sample.current.get::<ampere>(),
            sample.charge.get::<milliampere_hour>(),
            sample.energy.get::<milliwatt_hour>(),
        )?;
    }
    Ok(())
}

fn write_json(mut writer: impl Write, log: &OfflineLog) -> Result<(), Box<dyn Error>> {
    let interval_seconds = log.metadata.interval.get::<second>();
    let samples = log
        .samples
        .iter()
        .enumerate()
        .map(|(index, sample)| {
            let raw = sample.raw();
            json!({
                "index": index,
                "elapsed_seconds": index as f64 * interval_seconds,
                "voltage_uv": raw.voltage_uv,
                "current_ua": raw.current_ua,
                "power_w": sample.power.get::<watt>(),
                "charge_uah": raw.charge_uah,
                "energy_uwh": raw.energy_uwh,
            })
        })
        .collect::<Vec<_>>();
    serde_json::to_writer_pretty(
        &mut writer,
        &json!({
            "metadata": metadata_json(&log.metadata),
            "samples": samples,
        }),
    )?;
    writeln!(writer)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use km003c_lib::LogMetadata;
    use km003c_lib::uom::si::electric_charge::microampere_hour;
    use km003c_lib::uom::si::energy::microwatt_hour;
    use km003c_lib::uom::si::f64::Time;

    use super::*;

    #[tokio::test]
    async fn queued_tail_without_wakeup_finishes_on_same_download() {
        use std::task::Poll;
        use tokio::time::timeout;

        for (done, total) in [(4006, 4132), (996, 1126)] {
            let bytes = (0..total * 16).map(|i| i as u8).collect::<Vec<_>>();
            let mut starts = 0;
            let mut progress = vec![];
            let download = async {
                starts += 1;
                let mut data = bytes[..done * 16].to_vec();
                progress.push(done);
                for chunk in bytes[done * 16..].chunks(512) {
                    let mut pending = true;
                    // The completion becomes visible, but no wake is delivered.
                    std::future::poll_fn(|_| {
                        if std::mem::take(&mut pending) { Poll::Pending } else { Poll::Ready(()) }
                    }).await;
                    data.extend_from_slice(chunk);
                    progress.push(data.len() / 16);
                }
                data
            };
            let result = timeout(Duration::from_secs(2), recheck_download(download)).await.unwrap();
            assert_eq!(result, bytes);
            assert_eq!(starts, 1);
            assert_eq!(progress.last(), Some(&total));
            assert!(progress.windows(2).all(|p| p[0] < p[1]));
        }
    }

    #[tokio::test]
    async fn rechecks_preserve_timeouts_and_transfer_errors() {
        let stalled = tokio::time::timeout(Duration::from_millis(90), std::future::pending::<()>());
        let result = tokio::time::timeout(Duration::from_secs(1), recheck_download(stalled)).await;
        assert!(result.unwrap().is_err());
        let error = recheck_download(async { Err::<(), _>("incomplete data") }).await;
        assert_eq!(error, Err("incomplete data"));
    }

    pub(super) fn metadata(filename: &[u8]) -> LogMetadata {
        let mut filename_raw = [0; 16];
        filename_raw[..filename.len()].copy_from_slice(filename);
        LogMetadata {
            filename_raw,
            completion_marker: 0x45,
            max_samples: 10_000,
            sample_count: 0,
            interval: Time::new::<second>(1.0),
            flags: 0,
            recorded_duration: Time::new::<second>(0.0),
            final_charge: km003c_lib::uom::si::f64::ElectricCharge::new::<microampere_hour>(0.0),
            final_energy: km003c_lib::uom::si::f64::Energy::new::<microwatt_hour>(0.0),
            data_offset: 0,
            reserved_tail: [0; 8],
        }
    }

    #[test]
    fn diagnostics_use_progress_pipe_for_both_export_modes() {
        for mode in ["--for-csv", "--review-counters"] {
            let args = Args::try_parse_from(["offline-log","download","--progress",mode,
                "--expected-name=A06.d","--expected-samples=4132","--expected-interval=1000",
                "--format","json","--block-reads","--diagnostics","--output","capture.json"]).unwrap();
            assert!(matches!(args.command, Command::Download {diagnostics:true, progress:true, block_reads:true, ..}));
        }
        assert!(Args::try_parse_from(["offline-log","download","--diagnostics"]).is_err());
    }

    #[test]
    fn progress_uses_complete_samples_and_keeps_csv_mode() {
        let args = Args::try_parse_from(["offline-log","download","--progress","--for-csv",
            "--expected-name=A04.d","--expected-samples=4376","--expected-interval=1000","--format","json"]).unwrap();
        assert!(matches!(args.command,Command::Download{progress:true,for_csv:true,..}));
        let mut out = Vec::new();
        for n in [0,159,318,4376] { report(&mut out,n,4376); }
        assert_eq!(out,b"KMUSB 0 4376\nKMUSB 159 4376\nKMUSB 318 4376\nKMUSB 4376 4376\n");
    }

    #[test]
    fn default_path_preserves_the_device_extension() {
        assert_eq!(
            default_output_path(&metadata(b"A01.d"), OutputFormat::Csv),
            PathBuf::from("A01.d.csv")
        );
    }

    #[test]
    fn default_path_drops_device_directories() {
        assert_eq!(
            default_output_path(&metadata(b"../A01.d"), OutputFormat::Json),
            PathBuf::from("A01.d.json")
        );
    }

    #[test]
    fn recognizes_the_macos_command_line() {
        let args = Args::try_parse_from(["offline-log", "--usb-bus=usb0", "--usb-address=2",
            "--usb-serial=abc", "download", "--index", "1", "--format", "json",
            "--output", "capture.json", "--expected-name=A02.d", "--expected-samples=7681",
            "--expected-interval=1000"]).unwrap();
        assert_eq!(args.usb_address, Some(2));
        assert!(matches!(args.command, Command::Download { index: 1, format: OutputFormat::Json, for_csv: false,
            expected_samples: Some(7681), expected_interval: Some(1000), .. }));
        assert!(Args::try_parse_from(["offline-log", "--usb-bus=usb0", "metadata"]).is_err());
    }

    #[test]
    fn csv_mode_requires_catalog_selection() {
        let args = Args::try_parse_from(["offline-log", "download", "--format", "json",
            "--for-csv", "--expected-name=A02.d", "--expected-samples=7681",
            "--expected-interval=1000"]).unwrap();
        assert!(matches!(args.command, Command::Download { for_csv: true, .. }));
        assert!(Args::try_parse_from(["offline-log", "download", "--for-csv"]).is_err());
    }

    #[test]
    fn detects_changed_recording_before_export() {
        let mut entry = metadata(b"A02.d");
        entry.sample_count = 7681;
        assert!(selection_matches(&entry, Some("A02.d"), Some(7681), Some(1000)));
        assert!(!selection_matches(&entry, Some("A01.d"), Some(7681), Some(1000)));
        assert!(!selection_matches(&entry, Some("A02.d"), Some(7680), Some(1000)));
        assert!(!selection_matches(&entry, Some("A02.d"), Some(7681), Some(5000)));
    }

    #[test]
    fn mac_catalog_selection_and_json_use_recorded_seconds() {
        for seconds in [1u8, 5, 10, 120] {
            let mut wire = metadata(b"A02.d").to_bytes();
            wire[0x11] = seconds;
            wire[0x12..0x14].copy_from_slice(&2u16.to_le_bytes());
            wire[0x14..0x16].copy_from_slice(&10_000u16.to_le_bytes());
            let m = LogMetadata::from_bytes(&wire).unwrap();
            let ms = u64::from(seconds) * 1000;
            assert_eq!(metadata_json(&m)["interval_ms"], ms);
            assert!(selection_matches(&m, Some("A02.d"), Some(2), Some(ms)));
            let log = OfflineLog::from_bytes(m, &[0; 32]).unwrap();
            let mut bytes = Vec::new();
            write_json(&mut bytes, &log).unwrap();
            let json: serde_json::Value = serde_json::from_slice(&bytes).unwrap();
            assert_eq!(json["metadata"]["interval_ms"], ms);
            assert_eq!(json["metadata"]["max_samples"], 10_000);
            assert_eq!(json["samples"][1]["elapsed_seconds"], f64::from(seconds));
        }
    }

    #[test]
    fn raw_review_preserves_signed_samples_and_distinct_metadata() {
        let args = ["offline-log","download","--review-counters","--format","json",
            "--expected-name=A06.d","--expected-samples=1","--expected-interval=1000"];
        assert!(matches!(Args::try_parse_from(args).unwrap().command,
            Command::Download {review_counters:true, for_csv:false, ..}));
        assert!(Args::try_parse_from(&args[..5]).is_err());
        assert!(Args::try_parse_from(args.into_iter().chain(["--for-csv"])).is_err());
        let mut meta = metadata(b"A06.d");
        meta.sample_count = 1;
        meta.final_charge = km003c_lib::uom::si::f64::ElectricCharge::new::<microampere_hour>(-1_721_221.0);
        meta.final_energy = km003c_lib::uom::si::f64::Energy::new::<microwatt_hour>(-20_405_332.0);
        let bytes: Vec<_> = [11_966_000_i32,-216_000,-1_721_211,-20_405_210]
            .into_iter().flat_map(i32::to_le_bytes).collect();
        let error = OfflineLog::from_bytes(meta.clone(), &bytes).unwrap_err();
        assert!(error.to_string().contains("final accumulators do not match"));
        let policy = FinalCounters::PreserveForReview;
        assert!(OfflineLog::decode_with_counters(meta.clone(), &bytes[..15], policy).is_err());
        let log = OfflineLog::decode_with_counters(meta, &bytes, policy).unwrap();
        assert_eq!(log.to_bytes(), bytes);
        let mut json = Vec::new();
        write_json(&mut json, &log).unwrap();
        let value: serde_json::Value = serde_json::from_slice(&json).unwrap();
        assert_eq!(value["metadata"]["final_charge_uah"], -1_721_221);
        assert_eq!(value["metadata"]["final_energy_uwh"], -20_405_332);
        assert_eq!(value["samples"][0]["current_ua"], -216_000);
        assert_eq!(value["samples"][0]["charge_uah"], -1_721_211);
        assert_eq!(value["samples"][0]["energy_uwh"], -20_405_210);
    }

    #[test]
    fn exports_exact_raw_sample_values() {
        let mut metadata = metadata(b"A01.d");
        metadata.sample_count = 1;
        metadata.final_charge = km003c_lib::uom::si::f64::ElectricCharge::new::<microampere_hour>(-5_290.0);
        metadata.final_energy = km003c_lib::uom::si::f64::Energy::new::<microwatt_hour>(-26_439.0);
        let bytes = hex::decode("81494c0021f0e2ff56ebffffb998ffff").unwrap();
        let log = OfflineLog::from_bytes(metadata, &bytes).unwrap();

        let mut csv = Vec::new();
        write_csv(&mut csv, &log).unwrap();
        let csv = String::from_utf8(csv).unwrap();
        assert!(csv.contains("0,0,4999553,-1904607,"));
        assert!(csv.contains(",-5290,-26439,"));

        let mut json = Vec::new();
        write_json(&mut json, &log).unwrap();
        let value: serde_json::Value = serde_json::from_slice(&json).unwrap();
        assert_eq!(value["samples"][0]["voltage_uv"], 4_999_553);
        assert_eq!(value["samples"][0]["current_ua"], -1_904_607);
        assert_eq!(value["samples"][0]["charge_uah"], -5_290);
        assert_eq!(value["samples"][0]["energy_uwh"], -26_439);
    }
}
