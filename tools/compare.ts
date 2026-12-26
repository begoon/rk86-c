// Small-C 1.1 compiled by the C compilers of the time, against the code of
// BEST-C. Results: docs/COMPILER.md. The compilers come from vendor/, an absent
// one is skipped; "cc" builds Small-C itself.
// usage: bun tools/compare.ts
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { type Files, run } from "./cpm.ts";

const ROOT = join(import.meta.dir, "..");
const OUT = join(ROOT, "build/compare");
const vendor = (path: string) => join(ROOT, "vendor", path);

type Code = Map<string, string[]>; // function name -> instructions

// ---- The text given to the compilers

// The copy in vendor/ has comments longer than the 80 characters of a line that
// Small-C accepts, so comments and indents go.
const source = readFileSync(vendor("small-c/main.c"), "latin1");
const stripped = [
  "#define NULL 0",
  ...source
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .split("\n")
    .filter((line) => !line.includes("include<stdio.h>"))
    .map((line) => line.replace(/[ \t]+/g, " ").trimEnd())
    .filter((line) => line.trim()),
];

const FUNCTION = /^([a-z]\w*)\([^;]*\)\s*$/;

// BDS C takes at most 63 functions in a file.
function parts(size: number): string[][] {
  const starts = stripped.flatMap((line, i) => (FUNCTION.test(line) ? [i] : []));
  const head = stripped.slice(0, starts[0]);
  const result: string[][] = [];
  for (let i = 0; i < starts.length; i += size) {
    result.push([...head, ...stripped.slice(starts[i], starts[i + size])]);
  }
  return result;
}

const cpmText = (lines: string[]) =>
  new Uint8Array(Buffer.from(lines.join("\r\n") + "\r\n\x1a", "latin1"));

// ---- Instructions without addresses and constants

const OPCODES = new Set(
  `nop lxi mvi mov lda sta lhld shld ldax stax xchg xthl sphl pchl push pop dad
  inx dcx inr dcr add adc sub sbb ana xra ora cmp adi aci sui sbi ani xri ori cpi
  call ret jmp jz jnz jc jnc jp jm jpe jpo cz cnz cc cnc cp cm cpe cpo rz rnz rc
  rnc rp rm rpe rpo cma cmc stc daa ral rar rlc rrc di ei hlt rst in out`.split(
    /\s+/,
  ),
);
const WITH_REGISTERS = new Set(
  `mov ldax stax push pop dad inx dcx inr dcr add adc sub sbb ana xra ora
  cmp`.split(/\s+/),
);

function normalize(text: string): string {
  const [, opcode, operands] = /^(\S+)\s*(.*)$/.exec(text.trim().toLowerCase())!;
  if (WITH_REGISTERS.has(opcode)) {
    return `${opcode} ${operands.replace(/\s/g, "")}`;
  }
  if (opcode === "lxi" || opcode === "mvi") {
    return `${opcode} ${operands.split(",")[0].trim()}`;
  }
  return opcode;
}

// Labels made by the compilers themselves do not start a function.
function assembly(text: string, name = (label: string) => label): Code {
  const code: Code = new Map();
  let current: string[] | undefined;
  for (const raw of text.replace(/[\r\x1a]/g, "").split("\n")) {
    if (raw.startsWith(";")) continue;
    const label = /^([a-z]\w*):/.exec(raw)?.[1];
    if (label && !/^cc\d+$/.test(label)) {
      current = code.get(name(label)) ?? [];
      code.set(name(label), current);
    }
    const line = raw
      .replace(/\s;.*/, "")
      .replace(/^[@.\w]+:/, "")
      .trim();
    if (current && OPCODES.has(line.split(/\s/)[0].toLowerCase())) {
      current.push(normalize(line));
    }
  }
  return code;
}

// BDS C writes no assembly, only .CRL: a directory of names and offsets, then for
// each function the names it calls, a length and the code.
function crl(data: Uint8Array): Code {
  const code: Code = new Map();
  const word = (at: number) => data[at] | (data[at + 1] << 8);
  function name(at: number): [string, number] {
    let result = "";
    do result += String.fromCharCode(data[at] & 0x7f);
    while (!(data[at++] & 0x80));
    return [result.toLowerCase(), at];
  }
  let entry = 0;
  while (data[entry] & 0x7f) {
    const [label, after] = name(entry);
    entry = after + 2;
    let at = word(after);
    while (data[at]) at = name(at)[1];
    const start = at + 3;
    const body = data.subarray(start, start + word(at + 1));
    // A jump over the table of called functions comes first.
    code.set(label, disassemble(body, body[0] === 0xc3 ? body[1] | (body[2] << 8) : 0));
  }
  return code;
}

function disassemble(code: Uint8Array, from: number): string[] {
  const R = [..."bcdehlma"];
  const RP = ["b", "d", "h", "sp"];
  const CC = ["nz", "z", "nc", "c", "po", "pe", "p", "m"];
  const ALU = ["add", "adc", "sub", "sbb", "ana", "xra", "ora", "cmp"];
  const ALI = ["adi", "aci", "sui", "sbi", "ani", "xri", "ori", "cpi"];
  function decode(op: number): [string, number] | undefined {
    const [x, y, z] = [op >> 6, (op >> 3) & 7, op & 7];
    const pair = RP[y >> 1];
    const odd = y & 1;
    if (op === 0x76) return ["hlt", 1];
    if (x === 1) return [`mov ${R[y]},${R[z]}`, 1];
    if (x === 2) return [`${ALU[y]} ${R[z]}`, 1];
    if (x === 0) {
      if (z === 0) return op ? undefined : ["nop", 1];
      if (z === 1) return odd ? [`dad ${pair}`, 1] : [`lxi ${pair}`, 3];
      if (z === 2) {
        if (y < 4) return [`${odd ? "ldax" : "stax"} ${pair}`, 1];
        return [["shld", "lhld", "sta", "lda"][y - 4], 3];
      }
      if (z === 3) return [`${odd ? "dcx" : "inx"} ${pair}`, 1];
      if (z === 4) return [`inr ${R[y]}`, 1];
      if (z === 5) return [`dcr ${R[y]}`, 1];
      if (z === 6) return [`mvi ${R[y]}`, 2];
      return [["rlc", "rrc", "ral", "rar", "daa", "cma", "stc", "cmc"][y], 1];
    }
    const stack = ["b", "d", "h", "psw"][y >> 1];
    if (z === 0) return [`r${CC[y]}`, 1];
    if (z === 1) {
      if (!odd) return [`pop ${stack}`, 1];
      return y === 3 ? undefined : [["ret", "", "pchl", "sphl"][y >> 1], 1];
    }
    if (z === 2) return [`j${CC[y]}`, 3];
    if (z === 3) {
      if (y === 1) return undefined;
      const names = ["jmp", "", "out", "in", "xthl", "xchg", "di", "ei"];
      return [names[y], y === 0 ? 3 : y < 4 ? 2 : 1];
    }
    if (z === 4) return [`c${CC[y]}`, 3];
    if (z === 5) {
      if (!odd) return [`push ${stack}`, 1];
      return y === 1 ? ["call", 3] : undefined;
    }
    return z === 6 ? [ALI[y], 2] : ["rst", 1];
  }
  const result: string[] = [];
  for (let at = from; at < code.length; ) {
    const [text, length] = decode(code[at]) ?? ["", 1];
    if (text) result.push(text);
    at += length;
  }
  return result;
}

// ---- The compilers

function unzip(archive: string, folder: string, names: string[]): Files {
  return new Map(
    names.map((name) => [
      name,
      new Uint8Array(
        execFileSync("unzip", ["-p", archive, folder + name], {
          maxBuffer: 1 << 24,
        }),
      ),
    ]),
  );
}

const latin1 = (data: Uint8Array) => Buffer.from(data).toString("latin1");

function save(name: string, data: Uint8Array | string) {
  writeFileSync(join(OUT, name), data);
}

function compile(
  label: string,
  files: Files,
  com: string,
  lines: string[],
  output: string,
  options: string[] = [],
): Uint8Array {
  const disk = new Map(files).set("SC.C", cpmText(lines));
  const result = run(disk, com, [...options, "SC.C"]);
  const data = result.files.get(output);
  const errors = /([1-9]\d*) errors? in|too many|\^/i.test(result.text);
  if (!data || errors) throw new Error(`${label}:\n${result.text}`);
  return data;
}

function aztec(archive: string, folder: string, com: string): Code {
  const files = unzip(vendor(archive), folder, [`${com}.COM`]);
  const data = compile(archive, files, com, stripped, "SC.ASM");
  save(`${com}-aztec.asm`, latin1(data));
  return assembly(latin1(data), (label) => label.replace(/_$/, ""));
}

function bds(archive: string): Code {
  const names = ["CC.COM", "CC2.COM", "C.CCC"];
  const files = unzip(vendor(archive), "bdsc160/", names);
  const code: Code = new Map();
  for (const [i, lines] of parts(50).entries()) {
    const data = compile(archive, files, "CC", lines, "SC.CRL");
    save(`bds-${i}.crl`, data);
    for (const [name, body] of crl(data)) code.set(name, body);
  }
  return code;
}

function c80(archive: string): Code {
  const files = unzip(vendor(archive), "", ["C.COM"]);
  // Larger tables of symbols and strings.
  const options = ["-s400", "-c3000"];
  const data = compile(archive, files, "C", stripped, "SC.ASM", options);
  save("c80.asm", latin1(data));
  return assembly(latin1(data));
}

// Small-C keeps pointers in int: on a 64-bit host int becomes long.
function smallC(): Code {
  const names = new Set(
    [...source.matchAll(/^([a-z]\w*)\([^;\n]*\)[ \t]*(?:\/\*.*)?$/gm)]
      .map((match) => match[1])
      .filter((name) => name !== "main"),
  );
  const list = [...names].join("|");
  const host = [
    "#include <stdio.h>",
    "#define int long",
    "#define inline sc_inline",
    "#define div sc_div",
    ...[...names].map((name) => `long ${name}();`),
    source
      .replace(/^#include<stdio.h>.*$/m, "")
      .replace(
        new RegExp(`^(${list})(\\([^;\\n]*\\)[ \\t]*(?:/\\*.*)?)$`, "gm"),
        "long $1$2",
      ),
  ];
  save("small-c.c", host.join("\n"));
  save("self.c", stripped.join("\n") + "\n");
  const quiet = [
    "return-mismatch",
    "implicit-int",
    "implicit-function-declaration",
    "int-conversion",
  ].map((name) => `-Wno-${name}`);
  execFileSync(
    "cc",
    ["-std=gnu89", "-w", ...quiet, "-fno-builtin", "-o", "small-c", "small-c.c"],
    { cwd: OUT },
  );
  // C text as comments: yes; define the globals: yes; first label; files.
  execFileSync("./small-c", {
    cwd: OUT,
    input: "y\ny\n1\nsmall-c.asm\nself.c\n\n",
    stdio: ["pipe", "ignore", "ignore"],
    timeout: 30_000,
  });
  const text = readFileSync(join(OUT, "small-c.asm"), "latin1");
  if (text.includes(";******")) throw new Error("Small-C: errors in small-c.asm");
  return assembly(text);
}

// ---- Comparison

const HABITS: [string, string[]][] = [
  ["слово со стека в DE", ["lxi h", "dad sp", "mov e,m", "inx h", "mov d,m"]],
  ["HL в локальную через DE", ["xchg", "lxi h", "dad sp", "mov m,e", "inx h", "mov m,d"]],
  ["проверка на 0 через ORA M", ["lxi h", "dad sp", "mov a,m", "inx h", "ora m"]],
  ["кадр LXI H / DAD SP / SPHL", ["lxi h", "dad sp", "sphl"]],
  ["CALL, POP B", ["call", "pop b"]],
  ["CALL, POP D", ["call", "pop d"]],
  ["CALL, POP H", ["call", "pop h"]],
];

function count(code: Code, habit: string[]): number {
  let total = 0;
  for (const body of code.values()) {
    for (let i = 0; i < body.length; i++) {
      if (habit.every((text, k) => body[i + k] === text)) total++;
    }
  }
  return total;
}

function sequences(code: Code, length: number): string[] {
  return [...code.values()].flatMap((body) => {
    const pops = body.map((text) => (/^pop [bdh]$/.test(text) ? "pop" : text));
    return pops
      .slice(0, Math.max(0, pops.length - length + 1))
      .map((_, i) => pops.slice(i, i + length).join("|"));
  });
}

// Part of the sequences of `code` that `other` has as well, %.
function shared(code: Code, other: Code, length: number): string {
  const known = new Set(sequences(other, length));
  const all = sequences(code, length);
  const same = all.filter((text) => known.has(text)).length;
  return ((100 * same) / all.length).toFixed(1);
}

function ours(name: string): Code {
  return assembly(readFileSync(join(ROOT, "src", name), "utf8"));
}

mkdirSync(OUT, { recursive: true });
const best = ours("compiler.asm");
const editor = ours("editor.asm"); // not from Small-C: a control
const compilers: [string, string, () => Code][] = [
  ["Aztec 1.05", "aztec-c/az80105f.zip", () => aztec("aztec-c/az80105f.zip", "AZ80105F/BIN80/", "CII")],
  ["Aztec 1.06d", "aztec-c/az80106d.zip", () => aztec("aztec-c/az80106d.zip", "AZ80106D/BIN80/", "CC")],
  ["C/80 3.1", "c80/c80v31.zip", () => c80("c80/c80v31.zip")],
  ["Small-C 1.1", "small-c/main.c", smallC],
  ["BDS C 1.60", "bds-c/bdsc-all.zip", () => bds("bds-c/bdsc-all.zip")],
];

const results: [string, Code][] = [];
for (const [name, file, build] of compilers) {
  if (existsSync(vendor(file))) results.push([name, build()]);
  else console.error(`${name}: no vendor/${file}, skipped (see vendor/README.md)`);
}

const all: [string, Code][] = [["BEST-C", best], ...results];
const row = (cells: (string | number)[]) => console.log(`| ${cells.join(" | ")} |`);
row(["", ...all.map(([name]) => name)]);
row(["---", ...all.map(() => "---:")]);
row(["команд", ...all.map(([, code]) => [...code.values()].flat().length)]);
for (const [name, habit] of HABITS) {
  row([name, ...all.map(([, code]) => count(code, habit))]);
}
for (const length of [5, 8, 12]) {
  row([`общие с BEST-C цепочки из ${length} команд, %`, "", ...results.map(([, code]) => shared(best, code, length))]);
}
row(["то же для редактора, 8 команд, %", "", ...results.map(([, code]) => shared(editor, code, 8))]);
