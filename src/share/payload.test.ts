import { deflateRawSync, deflateSync, inflateRawSync } from "node:zlib";
import { afterEach, describe, expect, it, vi } from "vitest";
import { decodeSharePayload, encodeSharePayload, type SharePayloadV1 } from "./payload";

const sample: SharePayloadV1 = {
  v: 1, m: "Frühjahr 🏊", s: "Zoë Müller", k: "42",
  e: [{ d: "2026-11-12", t: "08:05", n: "200m Schmetterling m", wk: 1 }],
};
// Fixed RFC 1951 fixture generated with Node zlib.deflateRawSync on the sample's UTF-8 JSON.
const rawFixture = "z1.q1YqU7Iy1FHKVbJScis6vCcjKzGjSOHD_P4uJR2lYqBgVP7h1Qq-h_fk5KQWAYWygUImRkBGqpJVdLVSCpBrZGBkpmtoqGsIEi4BChhYWBmYAtl5YEmDXIXg5Izc1JKS1KKczLx0hVygVDnQHMPa2FoA";
const plain = (value: unknown) => `u1.${Buffer.from(JSON.stringify(value)).toString("base64url")}`;

afterEach(() => vi.unstubAllGlobals());

describe("share payload v1", () => {
  it("decodes a fixed raw DEFLATE fixture and produces UTF-8 JSON that Node can inflate", async () => {
    await expect(decodeSharePayload(`#${rawFixture}`)).resolves.toEqual(sample);
    const full = {
      ...sample, c: "SC Süd", y: 2008, u: "https://meet.example/starts.lxf", wa: 5052, g: "2026-11-12",
      e: [{ ...sample.e[0]!, r: "Vorlauf", h: 2, l: 0, et: 66000, st: 66530, q: "DQ", p: 8 }],
    };
    const encoded = await encodeSharePayload(full);
    expect(encoded).toMatch(/^z1\.[A-Za-z0-9_-]+$/);
    const json = inflateRawSync(Buffer.from(encoded.slice(3), "base64url")).toString("utf8");
    expect(JSON.parse(json)).toEqual(full);
    await expect(decodeSharePayload(encoded)).resolves.toEqual(full);
  });

  it("supports raw DEFLATE and legacy uncompressed UTF-8 without native streams", async () => {
    vi.stubGlobal("CompressionStream", undefined);
    vi.stubGlobal("DecompressionStream", undefined);
    const encoded = await encodeSharePayload(sample);
    expect(encoded).toMatch(/^z1\./);
    await expect(decodeSharePayload(encoded)).resolves.toEqual(sample);
    await expect(decodeSharePayload(rawFixture)).resolves.toEqual(sample);
    await expect(decodeSharePayload(plain(sample))).resolves.toEqual(sample);
  });

  it.each([
    "", "#", "u2.e30", "u1.e30=", "u1.e31", "u1.A", "u1._w", "u1.bm90LWpzb24", "z1.e30",
    `z1.${deflateSync(JSON.stringify(sample)).toString("base64url")}`,
    rawFixture.slice(0, -4),
  ])("rejects malformed, truncated or unsupported fragments (%s)", async (fragment) => {
    await expect(decodeSharePayload(fragment)).rejects.toThrow();
  });

  it.each([
    { v: 2 }, { m: "" }, { s: 7 }, { k: undefined }, { g: "2026-02-29" }, { e: {} },
    { e: [null] }, { e: [{ ...sample.e[0], d: "2026-11-31" }] },
    { e: [{ ...sample.e[0], t: "24:00" }] }, { e: [{ ...sample.e[0], et: -1 }] },
    { u: "http://meet.example/starts.lxf" }, { u: "javascript:alert(1)" }, { u: "not a URL" },
  ])("rejects invalid schema fields (%j)", async (patch) => {
    await expect(decodeSharePayload(plain({ ...sample, ...patch }))).rejects.toThrow();
  });

  it("rejects an oversized inflate before reaching its truncated tail", async () => {
    const bomb = deflateRawSync(JSON.stringify({ ...sample, m: "x".repeat(8 * 1024 * 1024) }));
    const truncated = `z1.${bomb.subarray(0, bomb.length - 32).toString("base64url")}`;
    await expect(decodeSharePayload(truncated)).rejects.toThrow("Share payload too large");
  });

  it("enforces 64 KiB of decoded UTF-8, including for highly compressed JSON", async () => {
    const overhead = Buffer.byteLength(JSON.stringify(sample));
    const atLimit = { ...sample, m: sample.m + "x".repeat(65_536 - overhead) };
    const oversized = { ...atLimit, m: `${atLimit.m}ü` };
    const compressed = (value: SharePayloadV1) => `z1.${deflateRawSync(JSON.stringify(value)).toString("base64url")}`;
    await expect(decodeSharePayload(plain(atLimit))).resolves.toEqual(atLimit);
    await expect(decodeSharePayload(compressed(atLimit))).resolves.toEqual(atLimit);
    await expect(decodeSharePayload(plain(oversized))).rejects.toThrow();
    await expect(decodeSharePayload(compressed(oversized))).rejects.toThrow();
    await expect(encodeSharePayload(oversized)).rejects.toThrow();
    await expect(encodeSharePayload({ ...sample, u: "http://meet.example/" })).rejects.toThrow();
  });
});
