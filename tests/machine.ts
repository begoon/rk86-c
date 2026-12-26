// The 8080 with the Monitor calls replaced: keys come from a queue, the screen
// is a string, the tape is an array of bytes.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { I8080 } from "./rk86/i8080.ts";

const MONITOR = join(import.meta.dir, "rk86/mon32.bin");
const RAM_END = 0x8000;
const LIMIT = 3e8;

export class Machine {
  memory = new Uint8Array(0x10000);
  output = "";
  keys: number[] = [];
  tape: number[] = [];
  tapePosition = 0;
  stopped = "";
  cpu: I8080;

  constructor(image: Uint8Array) {
    const memory = this.memory;
    memory.set(image);
    memory.set(readFileSync(MONITOR).subarray(0, 0x800), 0xf800);
    this.cpu = new I8080({
      memory: {
        read: (address: number) => memory[address & 0xffff],
        write: (address: number, value: number) => {
          address &= 0xffff;
          if (address < RAM_END) memory[address] = value;
        },
      },
      io: { input: () => 0xff, output: () => {}, interrupt: () => {} },
    } as any);
  }

  private readTape(): number | undefined {
    if (this.cpu.a() === 0xff) {
      const sync = this.tape.indexOf(0xe6, this.tapePosition);
      if (sync < 0) return undefined;
      this.tapePosition = sync + 1;
    }
    return this.tape[this.tapePosition++];
  }

  // Runs until the program returns to the Monitor or waits for a key.
  run() {
    const { cpu, memory } = this;
    for (let n = 0; n < LIMIT; n++) {
      switch (cpu.pc) {
        case 0xf800:
        case 0xf86c:
          this.stopped = "monitor";
          return;
        case 0xf803: {
          const key = this.keys.shift();
          if (key === undefined) {
            this.stopped = "key";
            return;
          }
          cpu.set_a(key);
          break;
        }
        case 0xf806: {
          const byte = this.readTape();
          if (byte === undefined) {
            this.stopped = "tape";
            return;
          }
          cpu.set_a(byte);
          break;
        }
        case 0xf809:
          this.output += String.fromCharCode(cpu.c());
          break;
        case 0xf80c:
          this.tape.push(cpu.c());
          break;
        case 0xf812:
          cpu.set_a(0);
          cpu.zf = 1;
          break;
        case 0xf815:
          this.output += cpu.a().toString(16).padStart(2, "0").toUpperCase();
          break;
        case 0xf818:
          // HL is left on the final zero: the editor relies on it
          for (; memory[cpu.hl()]; cpu.set_rp(4, cpu.hl() + 1))
            this.output += String.fromCharCode(memory[cpu.hl()]);
          break;
        case 0xf82d:
          break;
        default:
          if (cpu.pc >= RAM_END)
            throw new Error(`jump to ${cpu.pc.toString(16)}`);
          cpu.instruction();
          continue;
      }
      cpu.pc = cpu.ret();
    }
    throw new Error(`no end, pc=${cpu.pc.toString(16)}`);
  }

  start(address: number) {
    this.cpu.jump(address);
    this.cpu.sp = 0x7600;
    this.run();
  }

  type(text: string): string {
    this.output = "";
    this.keys.push(...Array.from(text, (c) => c.charCodeAt(0)));
    this.run();
    return this.output;
  }
}
