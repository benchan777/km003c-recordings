// Mac app transport. A completed A06 read returned 25 messages of 2544
// bytes and one of 2512. Avoid a long unsolicited stream by requesting
// at most one such message at a time, with a fresh confirmation for each.
use super::{FinalCounters, KM003C, LogMetadata, OfflineLog, event};
use km003c_lib::error::KMError;
use km003c_lib::offline::OFFLINE_LOG_SAMPLE_SIZE;
use std::time::Duration;
use tokio::time::timeout;

const BLOCK_SAMPLES: usize = 159;
const BLOCK_LIMIT: Duration = Duration::from_millis(750);

async fn fetch(
    metadata: &LogMetadata,
    mut read: impl AsyncFnMut(u32, u32) -> Result<Vec<u8>, KMError>,
    mut progress: impl FnMut(usize, usize),
) -> Result<Vec<u8>, KMError> {
    let base = metadata.data_address()?;
    let expected = metadata.data_size() as usize;
    let total = usize::from(metadata.sample_count);
    if total == 0 || base.checked_add(metadata.data_size() - 1).is_none() {
        return Err(KMError::InvalidPacket("Empty or invalid recording range".into()));
    }
    let mut data = Vec::with_capacity(expected);
    event(format_args!(
        "block mode samples={BLOCK_SAMPLES} timeout_ms={}",
        BLOCK_LIMIT.as_millis()
    ));
    while data.len() < expected {
        let offset = data.len();
        let size = (expected - offset).min(BLOCK_SAMPLES * OFFLINE_LOG_SAMPLE_SIZE);
        event(format_args!("block offset={offset} size={size}"));
        // The caller drops the entire connection on failure. Never reuse an
        // endpoint with unread ciphertext or combine bytes from two attempts.
        let block = timeout(BLOCK_LIMIT, read(base + offset as u32, size as u32))
            .await
            .inspect_err(|_| event(format_args!("block timeout offset={offset}")))??;
        if block.len() != size {
            return Err(KMError::InvalidPacket(format!(
                "Incomplete block at byte {offset}: expected {size}, received {}",
                block.len()
            )));
        }
        data.extend_from_slice(&block);
        progress(data.len() / OFFLINE_LOG_SAMPLE_SIZE, total);
    }
    Ok(data)
}

fn check_entry(original: &LogMetadata, current: Option<&LogMetadata>) -> Result<(), KMError> {
    if current != Some(original) {
        return Err(KMError::Protocol(
            "The selected recording changed during transfer. Refresh and try again.".into(),
        ));
    }
    Ok(())
}

pub(super) async fn download(
    device: &mut KM003C,
    index: usize,
    metadata: LogMetadata,
    counters: FinalCounters,
    progress: impl FnMut(usize, usize),
) -> Result<OfflineLog, KMError> {
    let bytes = fetch(
        &metadata,
        async |address, size| device.read_memory_block(address, size).await,
        progress,
    )
    .await?;
    if usize::from(metadata.sample_count) > BLOCK_SAMPLES {
        event(format_args!("blocks complete, checking recording again"));
        let catalog = timeout(super::CATALOG_LIMIT, device.request_log_metadata()).await??;
        check_entry(&metadata, catalog.get(index))?;
    }
    OfflineLog::decode_with_counters(metadata, &bytes, counters)
}

#[cfg(test)]
mod tests {
    use super::super::tests::metadata;
    use super::*;

    #[tokio::test]
    async fn reads_are_contiguous_and_cover_exactly_the_selected_log() {
        for total in [1u16, 4, 158, 159, 160, 318, 1126, 4132, 4376, 10_000, u16::MAX] {
            let mut m = metadata(b"A06.d");
            m.sample_count = total;
            m.data_offset = 226_048;
            let base = m.data_address().unwrap();
            let original = (0..m.data_size()).map(|i| (i % 251) as u8).collect::<Vec<_>>();
            let mut position = 0;
            let mut sizes = vec![];
            let mut counts = vec![];
            let data = fetch(
                &m,
                async |address, size| {
                    assert_eq!(address, base + position);
                    assert!(size > 0 && size <= 2544 && size % 16 == 0);
                    sizes.push(size);
                    let start = position as usize;
                    position += size;
                    Ok(original[start..position as usize].to_vec())
                },
                |n, t| {
                    assert_eq!(t, usize::from(total));
                    counts.push(n)
                },
            )
            .await
            .unwrap();
            assert_eq!(data, original);
            assert!(counts.windows(2).all(|w| w[0] < w[1]));
            assert_eq!(counts.last(), Some(&usize::from(total)));
            if total == 4132 {
                assert_eq!(sizes, [vec![2544; 25], vec![2512]].concat());
            }
        }
    }

    #[tokio::test]
    async fn failed_transfers_never_report_or_return_partial_samples() {
        let mut m = metadata(b"A06.d");
        m.sample_count = 4132;
        for bad in [0, 4, 400, 464, 2543, 2545, 2944, 3008] {
            let mut counts = vec![];
            let r = fetch(
                &m,
                async |address, size| {
                    if address == m.data_address()? {
                        Ok(vec![0; size as usize])
                    } else {
                        Ok(vec![0; bad])
                    }
                },
                |n, _| counts.push(n),
            )
            .await;
            assert!(r.is_err());
            assert_eq!(counts, [159]);
        }
        let r = fetch(&m, async |_, _| std::future::pending().await, |_, _| panic!()).await;
        assert!(matches!(r, Err(KMError::Timeout(_))));
        m.sample_count = 0;
        assert!(fetch(&m, async |_, _| panic!(), |_, _| panic!()).await.is_err());
        m.sample_count = 32;
        m.data_offset = 0;
        m.data_offset = u32::MAX - 15 - m.data_address().unwrap();
        assert!(fetch(&m, async |_, _| panic!(), |_, _| panic!()).await.is_err());
    }

    #[test]
    fn rechecks_original_catalog_entry_before_decoding() {
        let m = metadata(b"A06.d");
        let mut moved = m.clone();
        moved.data_offset += 16;
        assert!(check_entry(&m, Some(&m)).is_ok());
        assert!(check_entry(&m, Some(&moved)).is_err());
        assert!(check_entry(&m, None).is_err());
    }
}
