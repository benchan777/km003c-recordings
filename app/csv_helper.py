"""Create offline-log-csv before signing the bundle. Use the original 1.4.1 helper."""
from pathlib import Path
import hashlib,sys
src=Path(sys.argv[1])
data=bytearray(src.read_bytes())
if hashlib.sha256(data).hexdigest()!='843b93365dfea1823bf0752898c1084f108fd24c64e942fea8af7aa62e601534':
    raise SystemExit("Expected the exact v1.4.1 Universal offline-log binary")
# km003c-rs 0.4.0 offline.rs OfflineLog::from_bytes lines 365-376.
# Take the existing success path after decoding, regardless of samples.last().
# The vector length, sample data and metadata remain unchanged.
for offset,old,new in [
    (0x4000+0x6b820,'690300b4','1b000014'), # ARM64 B 0x6b88c
    (0x25c000+0x7e7d4,'0f84b3000000','90e9b3000000') # Intel NOP/JMP 0x7e88d
]:
    if data[offset:offset+len(bytes.fromhex(old))]!=bytes.fromhex(old):
        raise SystemExit("Unexpected instruction")
    data[offset:offset+len(bytes.fromhex(old))]=bytes.fromhex(new)
out=src.with_name("offline-log-csv")
out.write_bytes(data)
out.chmod(0o755)
