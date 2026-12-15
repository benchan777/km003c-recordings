use std::array::TryFromSliceError;
use std::io;
use thiserror::Error;

/// The primary error type for the `km003c-rs` library.
#[derive(Error, Debug)]
pub enum KMError {
    #[error("USB device not found. Is the POWER-Z KM003C connected?")]
    DeviceNotFound,

    #[error("USB error: {0}")]
    Usb(#[from] nusb::Error),

    #[error("I/O error: {0}")]
    Io(#[from] io::Error),

    #[error("Timeout during USB operation: {0}")]
    Timeout(#[from] tokio::time::error::Elapsed),

    #[error("The selected recording changed. Refresh and try again.")]
    RecordingChanged,

    #[error("MemoryRead at 0x{0:08X} was rejected")]
    ReadRejected(u32),

    #[error("Memory address 0x{0:08X} is not readable")]
    NotReadable(u32),

    #[error("Protocol error: {0}")]
    Protocol(String),

    #[error("Invalid packet: {0}")]
    InvalidPacket(String),

    #[error("Insufficient data: expected at least {expected} bytes, got {actual}")]
    InsufficientData { expected: usize, actual: usize },

    #[error("Parse error at offset {offset}: {message}")]
    ParseError { offset: usize, message: String },

    #[error("Attribute mismatch: expected {expected:?}, got {actual:?}")]
    AttributeMismatch { expected: Vec<u16>, actual: Vec<u16> },

    #[error("Serialization is not supported for {packet}")]
    UnsupportedSerialization { packet: &'static str },
}

impl From<TryFromSliceError> for KMError {
    fn from(_: TryFromSliceError) -> Self {
        KMError::InvalidPacket("Failed to convert slice to array".to_string())
    }
}

impl KMError {
    /// Stable tags for the bundled helper and JNI. Each app owns its connection,
    /// cancellation and retry budget. Unclassified failures never trigger a retry.
    pub fn app_message(&self, stage: &str) -> String {
        let tag = match self {
            Self::RecordingChanged => "KM_STALE|",
            Self::ReadRejected(_) | Self::NotReadable(_) => "KM_REFUSED|",
            Self::Timeout(_) => "KM_TIMEOUT|",
            Self::Io(e) if e.kind() == io::ErrorKind::TimedOut => "KM_TIMEOUT|",
            _ => "",
        };
        format!("{tag}{stage}: {self}")
    }
}

/// Apply identical deadlines and error classification to both app transports.
pub enum UsbStage {
    Open,
    Catalog,
    Download,
}

impl UsbStage {
    pub async fn run<T>(self, operation: impl Future<Output = Result<T, KMError>>) -> Result<T, String> {
        let (seconds, label) = match self {
            Self::Open => (20, "Opening the USB connection to the meter"),
            Self::Catalog => (20, "Reading the saved-recording list over USB"),
            Self::Download => (180, "Downloading the saved samples over USB"),
        };
        tokio::time::timeout(std::time::Duration::from_secs(seconds), operation)
            .await
            .unwrap_or_else(|elapsed| Err(elapsed.into()))
            .map_err(|e| e.app_message(label))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn usb_recovery_is_based_on_the_cause() {
        for e in [KMError::ReadRejected(32), KMError::NotReadable(64)] {
            assert!(e.app_message("Read").starts_with("KM_REFUSED|"));
        }
        assert!(KMError::RecordingChanged.app_message("Read").starts_with("KM_STALE|"));
        assert!(
            KMError::Io(io::ErrorKind::TimedOut.into())
                .app_message("Open")
                .starts_with("KM_TIMEOUT|")
        );
        let timeout = tokio::time::timeout(std::time::Duration::ZERO, std::future::pending::<()>())
            .await
            .unwrap_err();
        let result = UsbStage::Download.run(async { Err::<(), _>(timeout.into()) }).await;
        assert!(result.unwrap_err().starts_with("KM_TIMEOUT|"));
        let bad = KMError::InvalidPacket("timeout in filename".into());
        assert!(!bad.app_message("Read").starts_with("KM_"));
    }
}
