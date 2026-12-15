// JNI owns only a duplicate of the fd. Kotlin keeps UsbDeviceConnection alive
// until read() returns. No USB enumeration, reset or writes to meter storage.
use km003c_lib::error::KMError;
use km003c_lib::recording_json::{Layout, write_recording};
use km003c_lib::uom::si::time::second;
use km003c_lib::{LogMetadata, OfflineLog, offline::FinalCounters};
use serde_json::json;

type Result<T> = std::result::Result<T, String>;

fn catalog(entries: &[LogMetadata]) -> Vec<u8> {
    let items: Vec<_> = entries
        .iter()
        .map(|m| {
            json!({
                "name":m.filename_lossy(),"count":m.sample_count,
                "ms":m.interval_millis(),
                "limit":m.max_samples,"reported":m.recorded_duration.get::<second>() as u32,
                "key":hex::encode(m.to_bytes())
            })
        })
        .collect();
    serde_json::to_vec(&items).unwrap()
}

fn selected(entries: Vec<LogMetadata>, key: &str) -> Result<(usize, LogMetadata)> {
    let mut matching = entries
        .into_iter()
        .enumerate()
        .filter(|(_, m)| hex::encode(m.to_bytes()) == key);
    match (matching.next(), matching.next()) {
        (Some((index, m)), None) if m.sample_count > 0 => Ok((index, m)),
        _ => Err(KMError::RecordingChanged.app_message("Checking recording")),
    }
}

fn output(log: OfflineLog, raw: bool) -> Vec<u8> {
    if !raw {
        return log.to_bytes();
    }
    let mut buf = Vec::new();
    write_recording(&mut buf, &log, Layout::Compact).expect("serialize to memory");
    buf
}

#[cfg(target_os = "android")]
mod bridge {
    use super::*;
    use jni::{
        EnvUnowned, jni_sig, jni_str,
        objects::{JObject, JString},
        strings::JNIString,
        sys::{jboolean, jbyteArray, jint},
    };
    use km003c_lib::KM003C;
    use km003c_lib::error::UsbStage;
    use std::{
        os::fd::{BorrowedFd, OwnedFd},
        time::Duration,
    };

    async fn transfer(
        fd: OwnedFd,
        key: String,
        raw: bool,
        blocks: bool,
        counts: &std::cell::Cell<(usize, usize)>,
    ) -> Result<Vec<u8>> {
        let mut meter = UsbStage::Open.run(KM003C::from_android_fd(fd)).await?;
        let entries = UsbStage::Catalog.run(meter.request_log_metadata()).await?;
        if key.is_empty() {
            return Ok(catalog(&entries));
        }
        let (index, entry) = selected(entries, &key)?;
        counts.set((0, usize::from(entry.sample_count)));
        let download = async {
            let progress = |n, total| counts.set((n, total));
            if blocks {
                meter
                    .download_offline_log_in_blocks(index, entry, FinalCounters::Preserve, progress)
                    .await
            } else {
                meter
                    .download_offline_log_with_progress(entry, FinalCounters::Preserve, progress)
                    .await
            }
        };
        let log = UsbStage::Download.run(download).await?;
        drop(meter);
        if log.samples.is_empty() {
            return Err("Empty recording.".into());
        }
        Ok(output(log, raw))
    }

    #[unsafe(no_mangle)]
    pub extern "system" fn Java_com_km003c_recordings_Bridge_read(
        mut unowned: EnvUnowned,
        _: JObject,
        fd: jint,
        selection: JString,
        raw: jboolean,
        blocks: jboolean,
        monitor: JObject,
    ) -> jbyteArray {
        unowned
            .with_env(|env| -> jni::errors::Result<jbyteArray> {
                let result = (|| -> Result<Vec<u8>> {
                    if fd < 0 {
                        return Err("USB connection closed.".into());
                    }
                    let key: String = selection.to_string();
                    // SAFETY: the Android caller scopes the connection to this call.
                    let owned = unsafe { BorrowedFd::borrow_raw(fd) }
                        .try_clone_to_owned()
                        .map_err(|e| e.to_string())?;
                    let rt = tokio::runtime::Builder::new_current_thread()
                        .enable_all()
                        .build()
                        .map_err(|e| e.to_string())?;
                    // This single-thread runtime polls the Android monitor on the calling
                    // JNI thread, including when the meter has not sent a packet yet.
                    rt.block_on(async {
                        let counts = std::cell::Cell::new((0usize, 0usize));
                        let work = transfer(owned, key, raw, blocks, &counts);
                        tokio::pin!(work);
                        let mut timer = tokio::time::interval(Duration::from_millis(75));
                        timer.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
                        loop {
                            tokio::select! {
                                value = &mut work => return value,
                                _ = timer.tick() => {
                                    let (done, total) = counts.get();
                                    let keep = env.call_method(
                                        &monitor, jni_str!("report"), jni_sig!("(II)Z"),
                                        &[(done as jint).into(), (total as jint).into()],
                                    ).and_then(|v| v.z()).map_err(|e| e.to_string())?;
                                    if !keep {
                                        return Err("Transfer cancelled.".into());
                                    }
                                }
                            }
                        }
                    })
                })();
                match result {
                    Ok(data) => Ok(env.byte_array_from_slice(&data)?.into_raw()),
                    Err(msg) => {
                        if !env.exception_check() {
                            env.throw_new(jni_str!("java/io/IOException"), JNIString::from(msg))?;
                        }
                        Ok(std::ptr::null_mut())
                    }
                }
            })
            .resolve::<jni::errors::ThrowRuntimeExAndDefault>()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn metadata() -> LogMetadata {
        LogMetadata::from_bytes(&hex::decode("4130312e640000000000000000000000450a09021027000050140000a1a2f3ffe04da8ff000000000000000000000000").unwrap()).unwrap()
    }
    #[test]
    fn catalog_reorder_and_stale_selection() {
        let a = metadata();
        let key = hex::encode(a.to_bytes());
        let mut b = a.clone();
        b.sample_count += 1;
        assert_eq!(
            selected(vec![b.clone(), a.clone()], &key).unwrap(),
            (1, a.clone())
        );
        assert_eq!(
            selected(vec![b], &key).unwrap_err(),
            KMError::RecordingChanged.app_message("Checking recording")
        );
        assert!(selected(vec![a.clone(), a.clone()], &key).is_err());
        assert!(String::from_utf8(catalog(&[a])).unwrap().contains(&key));
    }
    #[test]
    fn android_catalog_and_export_use_recorded_seconds() {
        for seconds in [1u8, 5, 10, 120, 255] {
            let mut wire = metadata().to_bytes();
            wire[0x11] = seconds;
            wire[0x12..0x14].copy_from_slice(&2u16.to_le_bytes());
            let m = LogMetadata::from_bytes(&wire).unwrap();
            let rows: serde_json::Value = serde_json::from_slice(&catalog(&[m.clone()])).unwrap();
            assert_eq!(rows[0]["ms"], u32::from(seconds) * 1000);
            assert_eq!(rows[0]["limit"], 10000);
            assert_eq!(rows[0]["reported"], 5200);
            assert_eq!(rows[0]["key"], hex::encode(&wire));
            let (_, picked) = selected(vec![m], rows[0]["key"].as_str().unwrap()).unwrap();
            let log = OfflineLog::decode_with_counters(picked, &[0; 32], FinalCounters::Preserve)
                .unwrap();
            let j: serde_json::Value = serde_json::from_slice(&output(log, true)).unwrap();
            assert_eq!(j["metadata"]["interval_ms"], rows[0]["ms"]);
            assert_eq!(j["metadata"]["max_samples"], 10_000);
            assert_eq!(j["samples"][1]["elapsed_seconds"], f64::from(seconds));
        }
    }

    #[test]
    fn formats() {
        let mut m = metadata();
        m.sample_count = 1;
        let data = [11900000i32, 1920000, 398440, 4745834]
            .into_iter()
            .flat_map(i32::to_le_bytes)
            .collect::<Vec<_>>();
        assert!(
            OfflineLog::decode_with_counters(m.clone(), &data, FinalCounters::RequireMatch)
                .is_err()
        );
        let reviewed =
            OfflineLog::decode_with_counters(m.clone(), &data, FinalCounters::Preserve).unwrap();
        let raw: serde_json::Value = serde_json::from_slice(&output(reviewed, true)).unwrap();
        assert_eq!(
            raw["metadata"]["final_energy_uwh"],
            m.final_energy_raw_uwh()
        );
        assert_eq!(
            raw["metadata"]["final_charge_uah"],
            m.final_charge_raw_uah()
        );
        assert_eq!(raw["samples"][0]["charge_uah"], 398440);
        let log = OfflineLog::decode_with_counters(m, &data, FinalCounters::Preserve).unwrap();
        assert_eq!(output(log.clone(), false), data);
        let j: serde_json::Value = serde_json::from_slice(&output(log, true)).unwrap();
        assert_eq!(j["samples"][0]["energy_uwh"], 4745834);
        assert_eq!(j["metadata"]["sample_count"], 1);
    }
}
