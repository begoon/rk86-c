// Just enough CP/M 2.2 to run a compiler: a .COM on the 8080 core of the tests,
// with the files kept in memory. Nothing outside that memory is reachable.
import { I8080 } from "../tests/rk86/i8080.ts";

export type Files = Map<string, Uint8Array>;

const BDOS = 0xf006;
const BIOS = 0xf200;
const BIOS_TRAPS = BIOS + 0x80;
const BIOS_ENTRIES = 17;
const RECORD = 128;
const EOF = 0x1a;
const NOT_FOUND = 0xff;

export function run(
  files: Files,
  com: string,
  args: string[] = [],
  timeoutMs = 50_000,
): { files: Files; text: string } {
  const disk: Files = new Map(files);
  const written = new Set<string>();
  const mem = new Uint8Array(0x10000);
  const cpu: any = new I8080({
    memory: {
      read: (address: number) => mem[address & 0xffff],
      write: (address: number, value: number) => {
        mem[address & 0xffff] = value;
      },
    },
    io: { input: () => 0, output: () => {}, interrupt: () => {} },
  } as any);

  const program = disk.get(`${com}.COM`);
  if (!program) throw new Error(`no ${com}.COM`);
  mem.set([0xc3, 3, BIOS >> 8, 0, 0, 0xc3, BDOS & 0xff, BDOS >> 8]);
  for (let i = 0; i < BIOS_ENTRIES; i++) {
    const trap = BIOS_TRAPS + i;
    mem.set([0xc3, trap & 0xff, trap >> 8], BIOS + i * 3);
  }
  mem.set(program, 0x100);
  const tail = Buffer.from(args.map((arg) => ` ${arg}`).join("").toUpperCase());
  mem[0x80] = tail.length;
  mem.set(tail, 0x81);

  // File control blocks: drive, name (8), type (3), extent, ..., record.
  function setName(fcb: number, name = "") {
    const [base, type = ""] = name.toUpperCase().split(".");
    mem.fill(0, fcb, fcb + 16);
    mem.fill(0x20, fcb + 1, fcb + 12);
    mem.set(Buffer.from(base.slice(0, 8)), fcb + 1);
    mem.set(Buffer.from(type.slice(0, 3)), fcb + 9);
  }
  const rawName = (fcb: number) =>
    Array.from(mem.subarray(fcb + 1, fcb + 12), (c) =>
      String.fromCharCode(c & 0x7f),
    ).join("");
  function getName(fcb: number): string {
    const raw = rawName(fcb);
    const type = raw.slice(8).trim();
    return raw.slice(0, 8).trim() + (type ? `.${type}` : "");
  }
  setName(0x5c, args[0]);
  setName(0x6c, args[1]);

  let dma = 0x80;
  let found: string[] = [];
  let text = "";
  const print = (c: number) => {
    text += String.fromCharCode(c & 0x7f);
  };

  const position = (fcb: number) =>
    (mem[fcb + 14] * 32 + mem[fcb + 12]) * 128 + (mem[fcb + 32] & 0x7f);
  function seek(fcb: number, record: number) {
    mem[fcb + 32] = record & 0x7f;
    mem[fcb + 12] = (record >> 7) & 0x1f;
    mem[fcb + 14] = record >> 12;
  }
  const random = (fcb: number) => mem[fcb + 33] | (mem[fcb + 34] << 8);
  function setRandom(fcb: number, record: number) {
    mem[fcb + 33] = record;
    mem[fcb + 34] = record >> 8;
    mem[fcb + 35] = 0;
  }
  const records = (name: string) =>
    Math.ceil((disk.get(name)?.length ?? 0) / RECORD);

  function read(fcb: number, record: number): number {
    const data = disk.get(getName(fcb));
    if (!data || record * RECORD >= data.length) return 1;
    mem.fill(EOF, dma, dma + RECORD);
    mem.set(data.subarray(record * RECORD, (record + 1) * RECORD), dma);
    return 0;
  }
  function write(fcb: number, record: number): number {
    const name = getName(fcb);
    let data = disk.get(name);
    if (!data) return NOT_FOUND;
    const end = (record + 1) * RECORD;
    if (data.length < end || !written.has(name)) {
      const longer = new Uint8Array(Math.max(end, data.length));
      longer.set(data);
      data = longer;
      disk.set(name, data);
      written.add(name);
    }
    data.set(mem.subarray(dma, dma + RECORD), record * RECORD);
    return 0;
  }
  function nextFound(): number {
    const name = found.shift();
    if (!name) return NOT_FOUND;
    mem.fill(0, dma, dma + RECORD);
    setName(dma, name);
    mem[dma + 15] = 128;
    return 0;
  }

  // The result, or null when the program ends.
  function bdos(): number | null {
    const call = cpu.c();
    const de = (cpu.d() << 8) | cpu.e();
    switch (call) {
      case 0:
        return null;
      case 1:
        return EOF;
      case 2:
        print(cpu.e());
        return 0;
      case 6:
        if (cpu.e() < 0xfe) print(cpu.e());
        return 0;
      case 9:
        for (let i = de; mem[i] !== 0x24; i++) print(mem[i]);
        return 0;
      case 10:
        mem[de + 1] = 0;
        return 0;
      case 12:
        return 0x22;
      case 13:
        dma = 0x80;
        return 0;
      case 11:
      case 14:
      case 25:
      case 32:
      case 37:
        return 0;
      case 15: {
        const name = getName(de);
        if (!disk.has(name)) return NOT_FOUND;
        const left = records(name) - mem[de + 12] * 128;
        mem[de + 15] = Math.max(0, Math.min(128, left));
        return 0;
      }
      case 16:
        return disk.has(getName(de)) ? 0 : NOT_FOUND;
      case 17: {
        const pattern = rawName(de);
        found = [...disk.keys()].filter((name) => {
          const [base, type = ""] = name.split(".");
          const raw = base.padEnd(8) + type.padEnd(3);
          return [...pattern].every((c, i) => c === "?" || c === raw[i]);
        });
        return nextFound();
      }
      case 18:
        return nextFound();
      case 19:
        written.delete(getName(de));
        return disk.delete(getName(de)) ? 0 : NOT_FOUND;
      case 20:
      case 21: {
        const record = position(de);
        const status = call === 20 ? read(de, record) : write(de, record);
        if (status === 0) seek(de, record + 1);
        return status;
      }
      case 22:
        disk.set(getName(de), new Uint8Array(0));
        written.add(getName(de));
        return 0;
      case 23: {
        const [from, to] = [getName(de), getName(de + 16)];
        const data = disk.get(from);
        if (!data) return NOT_FOUND;
        disk.delete(from);
        written.delete(from);
        disk.set(to, data);
        written.add(to);
        return 0;
      }
      case 24:
        return 1;
      case 26:
        dma = de;
        return 0;
      case 33:
      case 34:
        seek(de, random(de));
        return call === 33 ? read(de, random(de)) : write(de, random(de));
      case 35:
        setRandom(de, records(getName(de)));
        return 0;
      case 36:
        setRandom(de, position(de));
        return 0;
      default:
        throw new Error(`BDOS call ${call}`);
    }
  }

  cpu.sp = 0xeffe; // a zero word there: RET ends the program
  cpu.jump(0x100);
  const started = Date.now();
  for (let count = 1; ; count++) {
    const pc = cpu.pc;
    if (pc === 0 || pc === BIOS || pc === BIOS + 3) break;
    if (pc === BDOS) {
      const result = bdos();
      if (result === null) break;
      cpu.set_a(result);
      cpu.set_rp(4, result);
      cpu.set_rp(0, cpu.c()); // B = 0, as in HL
      cpu.pc = cpu.ret();
    } else if (pc >= BIOS_TRAPS && pc < BIOS_TRAPS + BIOS_ENTRIES) {
      const entry = pc - BIOS_TRAPS;
      if (entry < 2) break;
      if (entry === 4) print(cpu.c());
      cpu.set_a(entry === 3 ? EOF : 0);
      cpu.pc = cpu.ret();
    } else {
      cpu.instruction();
    }
    if (count % 0x100000 === 0 && Date.now() - started > timeoutMs) {
      throw new Error(`${com}: still running after ${timeoutMs} ms`);
    }
  }
  return {
    files: new Map([...written].map((name) => [name, disk.get(name)!])),
    text: text.replaceAll("\r", ""),
  };
}
