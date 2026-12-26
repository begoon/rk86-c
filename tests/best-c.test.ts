import { describe, expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { asm } from "asm8080";
import { editorText, pki } from "../tools/with-text";
import { Machine } from "./machine";

const ROOT = join(import.meta.dir, "..");
const read = (name: string) => readFileSync(join(ROOT, name), "utf8");
const original = new Uint8Array(
  readFileSync(join(ROOT, "original/best-c.bin")),
);

const RUN = "\x1f"; // from the editor to the compiler
const COMMAND = "\x1b"; // editor commands start with this key

// The whole source as one text, with the include files in place.
const source = read("src/best-c.asm").replace(
  /^\s*include "(.+)"$/gm,
  (_, name) => read(`src/${name}`),
);

type Build = { image: Uint8Array; textStart: number };

function assemble(text: string): Build {
  const sections = asm(text);
  expect(sections.length).toBe(1);
  const image = new Uint8Array(sections[0].data);
  return { image, textStart: image.length };
}

// A zero byte goes in front of routines that nothing falls into. Everything
// after it moves, so an address left as a number breaks the program.
function shift(text: string, first: number, step: number) {
  const lines = text.split("\n");
  const result: string[] = [];
  let last = "";
  let places = 0;
  let pads = 0;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const header = line.startsWith(";---") && !lines[i - 1]?.startsWith(";");
    if (header && /^(jmp .*|ret|pchl)$/.test(last)) {
      if (places >= first && (places - first) % step === 0) {
        result.push("  db 0");
        pads++;
      }
      places++;
      last = "";
    }
    result.push(line);
    const code = line
      .replace(/;.*/, "")
      .replace(/^[@\w]+:/, "")
      .trim();
    if (code) last = code;
  }
  return { text: result.join("\n"), pads };
}

const ORIGINAL: Build = { image: original, textStart: original.length };

// Compile a program and, if there are no errors, run it. The examples wait for
// a key at the end, because the Monitor clears the screen.
function compile(program: string, build = ORIGINAL, mode = "3") {
  const text = editorText(program);
  const image = new Uint8Array(build.textStart + text.length);
  image.set(build.image);
  image.set(text, build.textStart);
  const machine = new Machine(image);
  machine.start(0);
  machine.type("N" + RUN);
  const log = machine.type("NN" + mode).replaceAll("\r", "");
  expect(log).toEndWith("programmu zapuskatx ?  ( Y/N )");
  const errors = Number(/konec\.o\{ibok:(\d\d)/.exec(log)?.[1]);
  let output = "";
  if (errors === 0) {
    output = machine.type("Y ").slice(1).replaceAll("\r", "");
    expect(machine.stopped).toBe("monitor");
  }
  return { errors, output, log };
}

const NUMBER = `
NUMBER(N) INT N;
[[
  IF (N<0) [[ PUTCHAR('-'); N=-N; ]]
  IF (N/10) NUMBER(N/10);
  PUTCHAR(N%10+'0');
]]`;

function value(expression: string, globals = "", before = "") {
  const program = `${globals}
MAIN() [[
INT I; CHAR C; INT *P;
I=7; ${before}
NUMBER(${expression});
]]${NUMBER}`;
  const { errors, output } = compile(program.trim());
  return errors ? `errors: ${errors}` : output;
}

const EXAMPLES: Record<string, string> = {
  hello: "1 2 6 24 120 720 5040 \nHELLO, RK86\nCALLS: 28\n",
  sieve:
    "2 3 5 7 11 13 17 19 23 29 31 37 41 43 47 53 59 61 67 71 73 79 83 89 97 ",
  queens: "92",
};

test("the source gives the original bytes", () => {
  const { image } = assemble(source);
  expect(image.length).toBe(original.length);
  expect(Buffer.compare(image, original)).toBe(0);
});

test("the .pki wrapper gives the original file", () => {
  const file = readFileSync(join(ROOT, "original/C.PKI"));
  expect(Buffer.compare(pki(original), file)).toBe(0);
});

describe("examples", () => {
  for (const [name, expected] of Object.entries(EXAMPLES)) {
    test(name, () => {
      const { errors, output } = compile(read(`examples/${name}.c`));
      expect(errors).toBe(0);
      expect(output).toBe(expected);
    });
  }
});

describe("the language", () => {
  const VALUES: [string, string][] = [
    ["2+3*4", "14"],
    ["10-3-2", "5"],
    ["100/10*2", "20"],
    ["(2+3)*4", "20"],
    ["-5/2", "-2"],
    ["7/0", "0"],
    ["300*300", "24464"],
    ["32767+2", "-32767"],
    ["6!1", "7"],
    ["6&3", "2"],
    ["6^3", "5"],
    ["1<<4", "16"],
    ["1<<16", "0"],
    ["256>>3", "32"],
    ["I==7", "1"],
    ["I!=7", "0"],
    ["-1<1", "1"],
    ["I++", "7"],
    ["++I", "8"],
    ["'A'", "65"],
    ["'\\N'", "10"],
    // not as in modern C
    ["-5%2", "1"],
    ["-8>>1", "32764"],
    ["'\\T'", "27"],
    // a string has no type, so two bytes are read: 'Y'+256*'Z'
    ["*(\"XYZ\"+1)", "23129"],
  ];
  for (const [expression, expected] of VALUES)
    test(expression, () => expect(value(expression)).toBe(expected));

  for (const expression of [
    "6|1",
    "!1",
    "~1",
    "1&&1",
    "1?2:3",
    "0X10",
    "I+=1",
    "SIZEOF(I)",
  ])
    test(`${expression} is not supported`, () =>
      expect(value(expression)).toStartWith("errors"));

  test("CHAR has no sign", () =>
    expect(value("C", "", "C=200;")).toBe("200"));

  test("pointers count in elements", () => {
    const fill = "V[0]=5; V[1]=6; V[2]=9; P=V;";
    expect(value("*(P+2)", "INT V[3];", fill)).toBe("9");
    expect(value("*(2+P)", "INT V[3];", fill)).toBe("9");
    expect(value("P[1]", "INT V[3];", fill)).toBe("6");
    // but the name of an array is not a pointer: this is an odd address
    expect(value("V+2-V", "INT V[3];")).toBe("2");
  });

  test("arguments may be described in any order", () => {
    const { errors, output } = compile(`
MAIN() [[ NUMBER(SUB(9,2)); ]]
SUB(X,Y) INT Y; INT X; [[ RETURN X-Y; ]]${NUMBER}`.trim());
    expect(errors).toBe(0);
    expect(output).toBe("7");
  });

  test("a function is called through a pointer", () => {
    const { errors, output } = compile(`
MAIN() [[ INT Q; Q=NEXT; NUMBER(Q(4)); ]]
NEXT(X) INT X; [[ RETURN X+1; ]]${NUMBER}`.trim());
    expect(errors).toBe(0);
    expect(output).toBe("5");
  });

  test("#ASM", () => {
    const { errors, output } = compile(`
MAIN() [[
#ASM
 MVI C,'Q'
 CALL 0F809H
#ENDASM
]]`.trim());
    expect(errors).toBe(0);
    expect(output).toBe("Q");
  });

  test("braces of standard C are letters", () => {
    const { errors } = compile("MAIN() { PUTCHAR('A'); }\nX() [[ ]]");
    expect(errors).toBeGreaterThan(0);
  });

  test("names are told apart by 6 characters in the assembler", () => {
    const { errors } = compile(`
INT LONGNAME1,LONGNAME2;
MAIN() [[ LONGNAM1=1; ]]`.trim());
    expect(errors).toBeGreaterThan(0);
  });

  test("a global name must not be a register", () => {
    const program = (name: string) => `INT ${name};\nMAIN() [[ ${name}=1; ]]`;
    expect(compile(program("X")).errors).toBe(0);
    expect(compile(program("A")).errors).toBeGreaterThan(0);
  });

  const loops = (n: number) =>
    `MAIN() [[\n${"WHILE (1) [[\n".repeat(n)}${"BREAK; ]]\n".repeat(n)}]]`;
  test("depth of loops", () => {
    let depth = 1;
    while (compile(loops(depth + 1)).errors === 0) depth++;
    expect(depth).toBe(6);
  });
});

// Everything the shifted builds have to repeat.
function session(build: Build): string[] {
  const log: string[] = [];
  const clean = (text: string) =>
    text
      .replaceAll("\r", "")
      .replace(/[\dA-F]{4}-[\dA-F]{4}\/[\dA-F]{4}-[\dA-F]{4}/g, "(bounds)");

  for (const name of Object.keys(EXAMPLES)) {
    const { errors, output, log: messages } = compile(
      read(`examples/${name}.c`),
      build,
    );
    log.push(name, String(errors), output, clean(messages));
  }
  // operators, comparisons and messages of the whole runtime library
  const everything = `
#DEFINE TEN 10
INT V[4],*Q,W; CHAR S[5],*T;
MAIN()
[[
  INT I,J; CHAR L[6],*M;
  I=-7; J=3; Q=V; T=S; M=L; W=TEN;
  NUMBER(I*J); NUMBER(I/J); NUMBER(I%J); NUMBER(I>>1);
  NUMBER(I<<J); NUMBER(I<J); NUMBER(I<=J); NUMBER(I>J);
  NUMBER(I>=J); NUMBER(I==J); NUMBER(I!=J); NUMBER(I&J);
  NUMBER(I!J); NUMBER(I^J); NUMBER(Q<V); NUMBER(Q<=V+1);
  NUMBER(Q>V); NUMBER(Q>=V); *(Q+1)=5; V[2]=6; Q++;
  NUMBER(*Q++); NUMBER(*Q--); NUMBER(--J); NUMBER(J--);
  *T++='A'; *T=0; PUTCHAR(S[0]); L[2]='B'; PUTCHAR(*(M+2));
  WHILE (1) [[ J++; IF (J<5) CONTINUE; ELSE BREAK; ]]
  NUMBER(J+W); PUTCHAR('\\C');
]]${NUMBER}`.trim();
  const wrong = `
INT X,X; INT Y[-2]; FOO() [[ 5=1; BREAK; RETURN &7 ]]
MAIN() [[ PUTCHAR('A'); INT K; X[1]=2; "ABC ; ]]
BAR(M,N) INT M; [[ PUTCHAR(M'; ]]
INT Z(5);`.trim();
  for (const program of [everything, wrong])
    for (const mode of ["1", "2", "3"]) {
      const { errors, output, log: messages } = compile(program, build, mode);
      log.push(String(errors), output);
      if (mode === "3") log.push(clean(messages));
    }

  // the editor and the tape
  const machine = new Machine(build.image);
  const type = (keys: string) => log.push(clean(machine.type(keys)));
  machine.start(0);
  type("Y");
  type("MAIN()\r[[ PUTCHAR('A'); ]]\r\t/* END */\r" + RUN);
  type(COMMAND + "B\x0c\x1a\x18\x18\x18\x19\x18\x08"); // cursor
  type("\x03\x01\x01\x03X"); // insert and delete characters
  type(COMMAND + "LPUTCHAR=GETCHAR\r");
  type(COMMAND + "LGETCHAR=PUTCHAR\r");
  type(COMMAND + "LPUT\r");
  type(COMMAND + "R");
  type(COMMAND + "B" + COMMAND + "E" + COMMAND + "S" + COMMAND + "T");
  type(COMMAND + "B\x0c" + COMMAND + "ANEW LINE\r" + RUN);
  type(COMMAND + "B\x0c\x1a\x18\x18\r"); // split a line
  type(COMMAND + "B\x0c" + COMMAND + "D" + COMMAND + "E");
  type(COMMAND + "OPROG\r");
  type(COMMAND + "NY" + RUN);
  expect(machine.tape.length).toBeGreaterThan(512);
  for (const command of ["I", "V", "M"]) {
    machine.tapePosition = 0;
    type(COMMAND + command + "PROG\r");
    expect(machine.stopped).toBe("key");
  }
  type(COMMAND + "B");
  return log;
}

test("changing the settings", () => {
  const machine = new Machine(original);
  machine.start(0);
  machine.type("Y" + RUN + RUN);
  machine.type("Y");
  const log = machine.type("1000\r\r\r\r\r\r\r");
  expect(log).toContain("koli~estwo globalxnyh imen-30");
  expect(machine.memory[0x33dc] + 256 * machine.memory[0x33dd]).toBe(1000);
});

describe("moved routines", () => {
  const expected = session(ORIGINAL);

  test("the session of the original", () => {
    expect(expected).toMatchSnapshot();
  });

  for (const [first, step] of [
    [0, 1],
    [0, 2],
    [1, 2],
    [3, 7],
  ])
    test(`first ${first}, step ${step}`, () => {
      const { text, pads } = shift(source, first, step);
      expect(pads).toBeGreaterThan(20);
      const build = assemble(text);
      expect(build.image.length).toBe(original.length + pads);
      expect(session(build)).toEqual(expected);
    });
});
