#!/bin/sh
# Builds the GameDrive BIOS blob: gdbios.bin plus gdbios.mif, gdbios.hex and
# gdbios_size.vh for the core. Fails if the blob is not position independent
# or does not fit the 4096-byte install buffer. Then the extension ROM
# (ext.S + gpuread.s, linked at $F16040): gdext.bin, gdext.mif, gdext.hex.
# Needs rmac (RMAC= or on PATH) for the GPU handler.
set -eu

SRC=$(cd "$(dirname "$0")" && pwd)
OUT=${GDBIOS_OBJ:-$SRC/../../.agents/tmp/gdbios_build}
CROSS=${CROSS:-m68k-elf-}
RMAC=${RMAC:-rmac}
ASFLAGS="-m68000 -Wa,--fatal-warnings"
LIMIT=4096

mkdir -p "$OUT"
for f in crt0 fat gd; do
	${CROSS}gcc $ASFLAGS -c "$SRC/$f.S" -o "$OUT/$f.o"
done

# Link at two addresses; identical bytes prove there is nothing to relocate.
link() {
	${CROSS}ld -nostdlib --no-warn-rwx-segments -T "$SRC/link.ld" --defsym BASE="$1" -q \
		-o "$OUT/gdbios_$1.elf" "$OUT/crt0.o" "$OUT/fat.o" "$OUT/gd.o"
	${CROSS}objcopy -O binary "$OUT/gdbios_$1.elf" "$OUT/gdbios_$1.bin"
}
link 0
link 0x3000
cmp -s "$OUT/gdbios_0.bin" "$OUT/gdbios_0x3000.bin" || {
	echo "gdbios: image changes with load address" >&2
	exit 1
}
if ${CROSS}objdump -r "$OUT/gdbios_0.elf" | grep -E 'R_68K_(32|16|8)[[:space:]]' >&2; then
	echo "gdbios: absolute relocations present" >&2
	exit 1
fi

set -- $(${CROSS}size "$OUT/gdbios_0.elf" | tail -1)
TEXT=$1 DATA=$2 BSS=$3
TOTAL=$((TEXT + DATA + BSS))
echo "gdbios: text $TEXT data $DATA bss $BSS total $TOTAL of $LIMIT"
[ "$TOTAL" -le "$LIMIT" ] || { echo "gdbios: over budget" >&2; exit 1; }

cp "$OUT/gdbios_0.bin" "$SRC/gdbios.bin"
python3 - "$SRC" <<'EOF'
import sys
src = sys.argv[1]
blob = open(f"{src}/gdbios.bin", "rb").read()
depth = (len(blob) + 1023) // 1024 * 1024
data = blob + bytes(depth - len(blob))
with open(f"{src}/gdbios.mif", "w") as f:
	f.write(f"WIDTH=8;\nDEPTH={depth};\nADDRESS_RADIX=HEX;\nDATA_RADIX=HEX;\nCONTENT BEGIN\n")
	for i, b in enumerate(data):
		f.write(f"\t{i:03X} : {b:02X};\n")
	f.write("END;\n")
with open(f"{src}/gdbios.hex", "w") as f:
	f.write("".join(f"{b:02X}\n" for b in data))
with open(f"{src}/gdbios_size.vh", "w") as f:
	f.write(f"localparam GDBIOS_BYTES = {len(blob)};\nlocalparam GDBIOS_DEPTH = {depth};\n")
EOF

# The extension: blob routines at their offsets, the GPU handler, all linked at $F16040.
${CROSS}nm "$OUT/gdbios_0.elf" | awk '$3 ~ /^(h_fread|fh|seek|flush_all|fat_get)$/ {
	print "\t.equ    OFF_" $3 ", 0x" $1 }' > "$OUT/blobsyms.inc"
[ "$(wc -l < "$OUT/blobsyms.inc")" -eq 5 ] || { echo "gdext: blob symbols missing" >&2; exit 1; }
command -v "$RMAC" >/dev/null 2>&1 || { echo "gdext: rmac not found (set RMAC=)" >&2; exit 1; }
"$RMAC" -fe -o "$OUT/gpuread.o" "$SRC/gpuread.s"
${CROSS}gcc $ASFLAGS -I"$OUT" -c "$SRC/ext.S" -o "$OUT/ext.o"
${CROSS}ld -nostdlib --no-warn-rwx-segments -T "$SRC/ext.ld" -o "$OUT/gdext.elf" "$OUT/ext.o" "$OUT/gpuread.o"
${CROSS}objcopy -O binary "$OUT/gdext.elf" "$SRC/gdext.bin"
python3 - "$SRC" <<'PY'
import sys
src = sys.argv[1]
img = open(f"{src}/gdext.bin", "rb").read()
data = bytes(0x40) + img                        # (the first 64 bytes sit under the registers)
data += bytes(1024 - len(data))
words = [data[i] << 8 | data[i + 1] for i in range(0, 1024, 2)]
with open(f"{src}/gdext.mif", "w") as f:
	f.write("WIDTH=16;\nDEPTH=512;\nADDRESS_RADIX=HEX;\nDATA_RADIX=HEX;\nCONTENT BEGIN\n")
	for i, w in enumerate(words):
		f.write(f"\t{i:03X} : {w:04X};\n")
	f.write("END;\n")
with open(f"{src}/gdext.hex", "w") as f:
	f.write("".join(f"{w:04X}\n" for w in words))
print(f"gdext: {len(img)} of 960 bytes")
PY
