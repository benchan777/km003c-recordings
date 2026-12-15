// JNI owns only a duplicate of the fd. Kotlin keeps UsbDeviceConnection alive
// until read() returns. No USB enumeration, reset or writes to meter storage.
use km003c_lib::{LogMetadata, OfflineLog, offline::FinalCounters};
use km003c_lib::uom::si::{time::second, power::watt};
use serde_json::json;
use std::io::Write;
type Result<T> = std::result::Result<T,String>;

fn catalog(entries:&[LogMetadata]) -> Vec<u8> {
    let items:Vec<_>=entries.iter().map(|m|json!({
        "name":m.filename_lossy(),"count":m.sample_count,
        "ms":m.interval_millis(),
        "limit":m.max_samples,"reported":m.recorded_duration.get::<second>() as u32,
        "key":hex::encode(m.to_bytes())
    })).collect();
    serde_json::to_vec(&items).unwrap()
}

fn selected(entries:Vec<LogMetadata>,key:&str)->Result<(usize,LogMetadata)>{
    let mut matching=entries.into_iter().enumerate().filter(|(_,m)|hex::encode(m.to_bytes())==key);
    match (matching.next(),matching.next()){
        (Some((index,m)),None) if m.sample_count>0 => Ok((index,m)),
        _=>Err("KM_STALE".into())
    }
}

fn output(log:OfflineLog,raw:bool)->Vec<u8>{
    if !raw {return log.to_bytes()}
    let mut buf=Vec::new();
    buf.extend_from_slice(b"{\"metadata\":");
    serde_json::to_writer(&mut buf,&metadata_json(&log.metadata)).unwrap();
    buf.extend_from_slice(b",\"samples\":[");
    let dt=log.metadata.interval.get::<second>();
    for (i,s) in log.samples.iter().enumerate(){
        if i>0 {buf.push(b',')}
        let r=s.raw();
        serde_json::to_writer(&mut buf,&json!({
            "index":i,"elapsed_seconds":dt*i as f64,"power_w":s.power.get::<watt>(),
            "voltage_uv":r.voltage_uv,"current_ua":r.current_ua,
            "charge_uah":r.charge_uah,"energy_uwh":r.energy_uwh
        })).unwrap();
    }
    buf.write_all(b"]}\n").unwrap();
    buf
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

fn mode(raw:bool)->FinalCounters {
    if raw { FinalCounters::PreserveForReview } else { FinalCounters::RecalculateForCsv }
}

fn totals(log:&OfflineLog)->Result<[i32;4]>{
    let last=log.samples.last().ok_or("Empty recording.")?.raw();
    Ok([last.charge_uah,last.energy_uwh,
        log.metadata.final_charge_raw_uah(),log.metadata.final_energy_raw_uwh()])
}

#[cfg(target_os="android")]
mod bridge {
    use super::*;
    use jni::{JNIEnv,objects::{JObject,JString},sys::{jbyteArray,jint,jboolean}};
    use std::{os::fd::{BorrowedFd,OwnedFd},time::Duration};
    use tokio::time::timeout;
    use km003c_lib::KM003C;

    async fn transfer(fd:OwnedFd,key:String,raw:bool,blocks:bool, counts:&std::cell::Cell<(usize,usize)>)->Result<(Vec<u8>,Option<[i32;4]>)>{
        let mut meter=timeout(Duration::from_secs(20),KM003C::from_android_fd(fd)).await
            .map_err(|_|"Opening the meter timed out.")?.map_err(|e|format!("Open meter: {e}"))?;
        let entries=timeout(Duration::from_secs(20),meter.request_log_metadata()).await
            .map_err(|_|"Catalog timed out.")?.map_err(|e|format!("Read catalog: {e}"))?;
        if key.is_empty() {return Ok((catalog(&entries),None))}
        let (index,entry)=selected(entries,&key)?;
        counts.set((0,usize::from(entry.sample_count)));
        let download=async {
            let progress=|n,total|counts.set((n,total));
            if blocks {
                meter.download_offline_log_in_blocks(index,entry,mode(raw),progress).await
            } else {
                meter.download_offline_log_with_progress(entry,mode(raw),progress).await
            }
        };
        let log=timeout(Duration::from_secs(180),download).await
            .map_err(|_|"Download timed out.")?.map_err(|e|match e {
                km003c_lib::error::KMError::Protocol(ref msg) if msg.starts_with("The selected recording changed") => "KM_STALE".into(),
                _ => format!("Download: {e}"),
            })?;
        drop(meter);
        let counters=totals(&log)?;
        Ok((output(log,raw),Some(counters)))
    }

    #[unsafe(no_mangle)]
    pub extern "system" fn Java_com_km003c_recordings_Bridge_read(
        mut env:JNIEnv, _:JObject, fd:jint, selection:JString, raw:jboolean, blocks:jboolean, monitor:JObject
    )->jbyteArray{
        let result=std::panic::catch_unwind(std::panic::AssertUnwindSafe(||->Result<Vec<u8>>{
            if fd<0 {return Err("USB connection closed.".into())}
            let key:String=env.get_string(&selection).map_err(|e|e.to_string())?.into();
            // SAFETY: the Android caller scopes the connection to this call.
            let owned=unsafe {BorrowedFd::borrow_raw(fd)}.try_clone_to_owned().map_err(|e|e.to_string())?;
            let rt=tokio::runtime::Builder::new_current_thread().enable_all().build().map_err(|e|e.to_string())?;
            // This single-thread runtime polls the Android monitor on the calling
            // JNI thread, including when the meter has not sent a packet yet.
            rt.block_on(async {
                let counts=std::cell::Cell::new((0usize,0usize));
                let work=transfer(owned,key,raw!=0,blocks!=0,&counts);
                tokio::pin!(work);
                let mut timer=tokio::time::interval(Duration::from_millis(75));
                timer.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
                loop {
                    tokio::select! {
                        value=&mut work => {
                            let (payload,counters)=value?;
                            if let Some([q,e,fq,fe])=counters {
                                env.call_method(&monitor,"recordTotals","(IIII)V",
                                    &[q.into(),e.into(),fq.into(),fe.into()]).map_err(|e|e.to_string())?;
                            }
                            return Ok(payload)
                        },
                        _=timer.tick() => {
                            let (done,total)=counts.get();
                            let keep=env.call_method(&monitor,"report","(II)Z",
                                &[(done as jint).into(),(total as jint).into()])
                                .and_then(|v|v.z()).map_err(|e|e.to_string())?;
                            if !keep { return Err("Transfer cancelled.".into()) }
                        }
                    }
                }
            })
        })).unwrap_or_else(|_|Err("USB reader stopped. Reconnect the meter.".into()));
        match result {
            Ok(data)=>env.byte_array_from_slice(&data).map(|a|a.into_raw()).unwrap_or(std::ptr::null_mut()),
            Err(msg)=>{let _=env.throw_new("java/io/IOException",msg);std::ptr::null_mut()}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn metadata()->LogMetadata{
        LogMetadata::from_bytes(&hex::decode("4130312e640000000000000000000000450a09021027000050140000a1a2f3ffe04da8ff000000000000000000000000").unwrap()).unwrap()
    }
    #[test]
    fn catalog_reorder_and_stale_selection(){
        let a=metadata();
        let key=hex::encode(a.to_bytes());
        let mut b=a.clone();b.sample_count+=1;
        assert_eq!(selected(vec![b.clone(),a.clone()],&key).unwrap(),(1,a.clone()));
        assert_eq!(selected(vec![b],&key).unwrap_err(),"KM_STALE");
        assert!(selected(vec![a.clone(),a.clone()],&key).is_err());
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
            assert_eq!(rows[0]["ms"], u32::from(seconds)*1000);
            assert_eq!(rows[0]["limit"], 10000); assert_eq!(rows[0]["reported"], 5200);
            assert_eq!(rows[0]["key"], hex::encode(&wire));
            let (_,picked) = selected(vec![m], rows[0]["key"].as_str().unwrap()).unwrap();
            let log = OfflineLog::decode_with_counters(picked, &[0; 32], mode(false)).unwrap();
            let j: serde_json::Value = serde_json::from_slice(&output(log,true)).unwrap();
            assert_eq!(j["metadata"]["interval_ms"], rows[0]["ms"]);
            assert_eq!(j["metadata"]["max_samples"], 10_000);
            assert_eq!(j["samples"][1]["elapsed_seconds"], f64::from(seconds));
        }
    }

    #[test]
    fn formats(){
        let mut m=metadata();m.sample_count=1;
        let data=[11900000i32,1920000,398440,4745834].into_iter().flat_map(i32::to_le_bytes).collect::<Vec<_>>();
        assert!(OfflineLog::decode_with_counters(m.clone(),&data,FinalCounters::RequireMatch).is_err());
        let reviewed=OfflineLog::decode_with_counters(m.clone(),&data,mode(true)).unwrap();
        assert_eq!(totals(&reviewed).unwrap(),[398440,4745834,m.final_charge_raw_uah(),m.final_energy_raw_uwh()]);
        let raw:serde_json::Value=serde_json::from_slice(&output(reviewed,true)).unwrap();
        assert_eq!(raw["metadata"]["final_energy_uwh"],m.final_energy_raw_uwh());
        assert_eq!(raw["samples"][0]["charge_uah"],398440);
        let log=OfflineLog::decode_with_counters(m,&data,mode(false)).unwrap();
        assert_eq!(output(log.clone(),false),data);
        let j:serde_json::Value=serde_json::from_slice(&output(log,true)).unwrap();
        assert_eq!(j["samples"][0]["energy_uwh"],4745834);
        assert_eq!(j["metadata"]["sample_count"],1);
    }
}
