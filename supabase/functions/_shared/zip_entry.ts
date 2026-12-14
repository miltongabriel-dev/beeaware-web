// Locates the one member of a single-file ZIP by reading the central
// directory by hand, so callers can inflate it with the platform's native
// DecompressionStream("deflate-raw") instead of a JS zip library. Moved
// out of rs_ssp.ts (see its notes: JSZip held ~260-320MB RSS there and hit
// WORKER_RESOURCE_LIMIT) so prf.ts can use it too. The compressed size is
// read from the central directory, not the local header, because the
// data-descriptor bit leaves the local header's size field at 0.

export interface ZipEntryLocation {
  compressedOffset: number;
  compressedSize: number;
  method: number;
}

export function locateSingleZipEntry(zipBytes: Uint8Array): ZipEntryLocation {
  const view = new DataView(zipBytes.buffer, zipBytes.byteOffset, zipBytes.byteLength);

  const EOCD_SIGNATURE = 0x06054b50;
  let eocdOffset = -1;
  const searchStart = Math.max(0, zipBytes.length - 65557); // EOCD + max comment length
  for (let i = zipBytes.length - 22; i >= searchStart; i--) {
    if (view.getUint32(i, true) === EOCD_SIGNATURE) {
      eocdOffset = i;
      break;
    }
  }
  if (eocdOffset === -1) {
    throw new Error("zip: End Of Central Directory record not found");
  }

  const centralDirOffset = view.getUint32(eocdOffset + 16, true);
  const CENTRAL_DIR_SIGNATURE = 0x02014b50;
  if (view.getUint32(centralDirOffset, true) !== CENTRAL_DIR_SIGNATURE) {
    throw new Error("zip: central directory signature mismatch");
  }

  const method = view.getUint16(centralDirOffset + 10, true);
  const compressedSize = view.getUint32(centralDirOffset + 20, true);
  const localHeaderOffset = view.getUint32(centralDirOffset + 42, true);

  const LOCAL_FILE_SIGNATURE = 0x04034b50;
  if (view.getUint32(localHeaderOffset, true) !== LOCAL_FILE_SIGNATURE) {
    throw new Error("zip: local file header signature mismatch");
  }
  const nameLength = view.getUint16(localHeaderOffset + 26, true);
  const extraLength = view.getUint16(localHeaderOffset + 28, true);
  const compressedOffset = localHeaderOffset + 30 + nameLength + extraLength;

  return { compressedOffset, compressedSize, method };
}
