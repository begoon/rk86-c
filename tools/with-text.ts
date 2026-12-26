// The compiler and a C text in one .pki file: load it, answer N to "NEW ?".
// usage: bun tools/with-text.ts program.c program.pki
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const TEXT_START = 0x4800;
const MAX_LINE = 62;

// The editor keeps lines separated by 0Dh and the text closed by 0FFh.
export function editorText(source: string): Uint8Array {
  const lines = source.trimEnd().split(/\r?\n/);
  for (const [i, line] of lines.entries()) {
    if (line.length > MAX_LINE) throw new Error(`line ${i + 1} is too long`);
    if (/[^\x20-\x7e]/.test(line)) throw new Error(`line ${i + 1}: not ASCII`);
  }
  return new Uint8Array([
    ...new TextEncoder().encode(lines.join("\r") + "\r"),
    0xff,
  ]);
}

// Checksum of the Radio-86RK monitor.
function checksum(data: Uint8Array): number {
  let low = 0;
  let high = 0;
  data.forEach((byte, i) => {
    low += byte;
    if (i < data.length - 1) {
      high += byte + (low >> 8);
    }
    low &= 0xff;
    high &= 0xff;
  });
  return (high << 8) | low;
}

export function pki(data: Uint8Array): Uint8Array {
  const end = data.length - 1;
  const sum = checksum(data);
  return new Uint8Array([
    ...[0xe6, 0, 0, end >> 8, end & 0xff],
    ...data,
    ...[0, 0xe6, sum >> 8, sum & 0xff],
  ]);
}

if (import.meta.main) {
  const [input, output] = process.argv.slice(2);
  const compiler = readFileSync(
    join(import.meta.dir, "../original/best-c.bin"),
  );
  const text = editorText(readFileSync(input, "utf8"));
  const image = new Uint8Array(TEXT_START + text.length);
  image.set(compiler);
  image.set(text, TEXT_START);
  writeFileSync(output, pki(image));
}
