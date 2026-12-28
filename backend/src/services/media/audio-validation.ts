import { ValidationError } from "../../utils/errors.js";

export const chatAudioMimeTypes = [
  "audio/mp4",
  "audio/m4a",
  "audio/aac",
  "audio/mpeg",
  "audio/ogg",
  "audio/webm",
] as const;

export const MAX_CHAT_AUDIO_BYTES = 5 * 1024 * 1024;
export const MIN_CHAT_AUDIO_DURATION_MS = 500;
export const MAX_CHAT_AUDIO_DURATION_MS = 300_000;

export function isChatAudioMimeType(mimeType: string): boolean {
  return (chatAudioMimeTypes as readonly string[]).includes(mimeType);
}

function isFtypContainer(bytes: Buffer): boolean {
  return bytes.length >= 12 && bytes.toString("ascii", 4, 8) === "ftyp";
}

function hasAdtsSync(bytes: Buffer): boolean {
  return bytes.length >= 4 && bytes[0] === 0xff && (bytes[1]! & 0xf0) === 0xf0;
}

function hasMp3Header(bytes: Buffer): boolean {
  if (bytes.length < 4) return false;
  if (bytes.toString("ascii", 0, 3) === "ID3") return true;
  return bytes[0] === 0xff && (bytes[1]! & 0xe0) === 0xe0;
}

function matchesAudioMagic(bytes: Buffer, declaredType: string): boolean {
  switch (declaredType) {
    case "audio/mp4":
    case "audio/m4a":
      return isFtypContainer(bytes);
    case "audio/aac":
      return hasAdtsSync(bytes) || isFtypContainer(bytes);
    case "audio/ogg":
      return bytes.length >= 4 && bytes.toString("ascii", 0, 4) === "OggS";
    case "audio/webm":
      return (
        bytes.length >= 4 &&
        bytes[0] === 0x1a &&
        bytes[1] === 0x45 &&
        bytes[2] === 0xdf &&
        bytes[3] === 0xa3
      );
    case "audio/mpeg":
      return hasMp3Header(bytes);
    default:
      return false;
  }
}

export function validateAudio(
  bytes: Buffer,
  declaredType: string,
  maxBytes: number = MAX_CHAT_AUDIO_BYTES,
): { bytes: Buffer; mimeType: string } {
  if (
    !isChatAudioMimeType(declaredType) ||
    bytes.length <= 16 ||
    bytes.length > maxBytes ||
    !matchesAudioMagic(bytes, declaredType)
  ) {
    throw new ValidationError(
      "Uploaded audio does not match its declared size or format",
    );
  }
  return { bytes, mimeType: declaredType };
}
