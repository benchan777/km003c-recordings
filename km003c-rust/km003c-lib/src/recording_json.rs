//! Raw recording format shared by the desktop helper and the Android bridge.
use crate::{LogMetadata, OfflineLog};
use serde_json::{Value, json};
use std::io::Write;
use uom::si::{power::watt, time::second};

pub fn metadata_json(metadata: &LogMetadata) -> serde_json::Value {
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

#[derive(Clone, Copy)]
pub enum Layout {
    Pretty,
    Compact,
}

/// Keep every original signed counter, including both sources for the final totals.
/// Only whitespace differs between desktop files and mobile files.
pub fn write_recording(mut out: impl Write, log: &OfflineLog, layout: Layout) -> serde_json::Result<()> {
    let metadata = metadata_json(&log.metadata);
    let interval = log.metadata.interval.get::<second>();
    let samples = log.samples.iter().enumerate().map(|(index, sample)| {
        let raw = sample.raw();
        json!({
            "index": index,
            "elapsed_seconds": index as f64 * interval,
            "voltage_uv": raw.voltage_uv,
            "current_ua": raw.current_ua,
            "power_w": sample.power.get::<watt>(),
            "charge_uah": raw.charge_uah,
            "energy_uwh": raw.energy_uwh,
        })
    });
    match layout {
        Layout::Pretty => {
            let samples = samples.collect::<Vec<Value>>();
            serde_json::to_writer_pretty(&mut out, &json!({"metadata":metadata, "samples":samples}))?;
        }
        Layout::Compact => {
            out.write_all(br#"{"metadata":"#).map_err(serde_json::Error::io)?;
            serde_json::to_writer(&mut out, &metadata)?;
            out.write_all(br#","samples":["#).map_err(serde_json::Error::io)?;
            for (i, sample) in samples.enumerate() {
                if i != 0 {
                    out.write_all(b",").map_err(serde_json::Error::io)?;
                }
                serde_json::to_writer(&mut out, &sample)?;
            }
            out.write_all(b"]}").map_err(serde_json::Error::io)?;
        }
    }
    out.write_all(b"\n").map_err(serde_json::Error::io)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::offline::FinalCounters;

    #[test]
    fn layouts_preserve_the_same_signed_samples_and_summary() {
        let mut m = LogMetadata::from_bytes(
            &hex::decode(
                "4130312e640000000000000000000000450a09021027000050140000a1a2f3ffe04da8ff000000000000000000000000",
            )
            .unwrap(),
        )
        .unwrap();
        m.sample_count = 2;
        let data = [
            11900000i32,
            -1900000,
            -100,
            -200,
            11900000,
            -200000,
            -1721211,
            -20405210,
        ]
        .into_iter()
        .flat_map(i32::to_le_bytes)
        .collect::<Vec<_>>();
        let log = OfflineLog::decode_with_counters(m, &data, FinalCounters::Preserve).unwrap();
        let encode = |layout| {
            let mut bytes = vec![];
            write_recording(&mut bytes, &log, layout).unwrap();
            assert!(bytes.ends_with(b"\n"));
            serde_json::from_slice::<Value>(&bytes).unwrap()
        };
        let pretty = encode(Layout::Pretty);
        assert_eq!(pretty, encode(Layout::Compact));
        assert_eq!(
            pretty["metadata"]["final_energy_uwh"],
            log.metadata.final_energy_raw_uwh()
        );
        assert_eq!(pretty["samples"][1]["energy_uwh"], -20405210);
        assert_eq!(pretty["samples"][0]["current_ua"], -1900000);
    }
}
