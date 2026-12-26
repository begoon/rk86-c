asm8080 := "bunx --bun --no-install asm8080"

default: verify test

install:
    bun install

# build/best-c.pki, .bin, .lst, .sym
build: install
    mkdir -p build
    {{asm8080}} src/best-c.asm -l -o build
    {{asm8080}} src/best-c.asm --format pki --trailer-padding 1 -o build

# byte-for-byte comparison with the published program
verify: build
    cmp build/best-c.pki original/C.PKI
    @echo "identical to original/C.PKI"

# behaviour, and the same with the routines moved
test: install
    bun test

# build/<name>.pki: the compiler with examples/<name>.c already in memory
example name="hello": build
    bun tools/with-text.ts examples/{{name}}.c build/{{name}}.pki

# Small-C built by the compilers in vendor/, against BEST-C (needs cc, unzip)
compare: install
    bun tools/compare.ts
