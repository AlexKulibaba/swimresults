import { deflateSync as deflateRawSync, Inflate } from "fflate";

// Wire format (after '#'): z1.<base64url> = RFC 1951 raw DEFLATE of UTF-8
// JSON (no zlib/gzip header, trailer, or checksum); u1.<base64url> = the same
// UTF-8 JSON without compression. Base64URL uses '-' and '_' and no '=' padding.
// Swift: Data.compressed(using: .zlib) / COMPRESSION_ZLIB uses this raw framing.
// Web: fflate raw DEFLATE; Node: zlib.deflateRawSync.
// Both prefixes carry a JSON object with v:1, at most 65,536 bytes before compression.
export interface SharePayloadV1 {
  v: 1;
  m: string;
  s: string;
  k: string;
  c?: string;
  y?: number;
  u?: string;
  wa?: number;
  g?: string;
  e: ShareSwimV1[];
}

export interface ShareSwimV1 {
  d: string;
  t?: string;
  n: string;
  wk?: number;
  r?: string;
  h?: number;
  l?: number;
  et?: number;
  st?: number;
  q?: string;
  p?: number;
}

const MAX_JSON_BYTES = 64 * 1024;
// Leave room for DEFLATE framing overhead even for incompressible data.
const MAX_DEFLATE_BYTES = MAX_JSON_BYTES + 1024;

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isName(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function isOptionalText(value: unknown): boolean {
  return value === undefined || typeof value === "string";
}

function isOptionalInt(value: unknown): boolean {
  return value === undefined || (typeof value === "number" && Number.isSafeInteger(value) && value >= 0);
}

function isDate(value: unknown): value is string {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value) || value.startsWith("0000")) return false;
  const date = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

function isHttpsUrl(value: unknown): boolean {
  if (typeof value !== "string" || !/^https:\/\//i.test(value)) return false;
  try {
    const url = new URL(value);
    return url.protocol === "https:" && !url.username && !url.password;
  } catch {
    return false;
  }
}

function isShareSwim(value: unknown): value is ShareSwimV1 {
  return isRecord(value) && isDate(value.d) && isName(value.n) &&
    (value.t === undefined || (typeof value.t === "string" && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(value.t))) &&
    isOptionalText(value.r) && isOptionalText(value.q) &&
    [value.wk, value.h, value.l, value.et, value.st, value.p].every(isOptionalInt);
}

function isSharePayload(value: unknown): value is SharePayloadV1 {
  return isRecord(value) && value.v === 1 && isName(value.m) && isName(value.s) && isName(value.k) &&
    isOptionalText(value.c) && isOptionalInt(value.y) && isOptionalInt(value.wa) &&
    (value.g === undefined || isDate(value.g)) && (value.u === undefined || isHttpsUrl(value.u)) &&
    Array.isArray(value.e) && value.e.every(isShareSwim);
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function decodeBase64Url(encoded: string, limit: number): Uint8Array<ArrayBuffer> {
  if (encoded.length > Math.ceil(limit * 4 / 3) || !/^[\w-]+$/.test(encoded)) {
    throw new Error("Invalid share payload encoding");
  }
  const bytes = Uint8Array.from(atob(encoded.replace(/-/g, "+").replace(/_/g, "/")), (char) => char.charCodeAt(0));
  if (bytes.length > limit || base64Url(bytes) !== encoded) throw new Error("Invalid share payload encoding");
  return bytes;
}

/** Returns the encoded fragment without the leading '#'. */
export async function encodeSharePayload(payload: SharePayloadV1): Promise<string> {
  if (!isSharePayload(payload)) throw new Error("Invalid share payload");
  const bytes = new TextEncoder().encode(JSON.stringify(payload));
  if (bytes.length > MAX_JSON_BYTES) throw new Error("Share payload too large");
  return `z1.${base64Url(deflateRawSync(bytes))}`;
}

function inflate(bytes: Uint8Array): Uint8Array {
  const output = new Uint8Array(MAX_JSON_BYTES);
  let length = 0;
  const inflater = new Inflate((chunk) => {
    if (chunk.length > output.length - length) throw new Error("Share payload too large");
    output.set(chunk, length);
    length += chunk.length;
  });
  // Inflate emits once per push. Small compressed slices bound the work before
  // the callback can reject an overrun; never feed the remaining bomb to fflate.
  for (let offset = 0; offset < bytes.length;) {
    const end = Math.min(offset + 32, bytes.length);
    inflater.push(bytes.subarray(offset, end), end === bytes.length);
    offset = end;
  }
  return output.subarray(0, length);
}

/** Accepts an encoded fragment with or without the leading '#'. */
export async function decodeSharePayload(fragment: string): Promise<SharePayloadV1> {
  const input = fragment.startsWith("#") ? fragment.slice(1) : fragment;
  const prefix = input.slice(0, 3);
  if (prefix !== "z1." && prefix !== "u1.") throw new Error("Unsupported share payload version");
  const bytes = decodeBase64Url(input.slice(3), prefix === "z1." ? MAX_DEFLATE_BYTES : MAX_JSON_BYTES);
  const json = prefix === "z1." ? inflate(bytes) : bytes;
  const value: unknown = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(json));
  if (!isSharePayload(value)) throw new Error("Invalid share payload");
  return value;
}
