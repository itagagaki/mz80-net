import * as fs from 'node:fs';
import * as path from 'node:path';
import { Asm, FileSystem } from 'z80-asm';
import { pathToFileURL } from 'node:url';

class NodeFileSystem implements FileSystem {
  readTextFile(pathname: string): string[] | undefined {
    try {
      return fs.readFileSync(pathname, 'utf-8').split(/\r?\n/);
    } catch {
      return undefined;
    }
  }

  readBinaryFile(pathname: string): Uint8Array | undefined {
    try {
      return new Uint8Array(fs.readFileSync(pathname));
    } catch {
      return undefined;
    }
  }

  readDirectory(pathname: string): string[] | undefined {
    try {
      return fs.readdirSync(pathname);
    } catch {
      return undefined;
    }
  }
}

export function buildMonitorRom(
  entryAsm = path.resolve('monitor/main.asm'),
  outRom = path.resolve('public/monitor.rom'),
  outSym = path.resolve('public/monitor.sym.json')
): Uint8Array {
  const asm = new Asm(new NodeFileSystem());
  const normalizedEntry = entryAsm.replace(/\\/g, '/');
  const sourceFile = asm.assembleFile(normalizedEntry);

  if (!sourceFile) {
    throw new Error(`Failed to load assembly file: ${entryAsm}`);
  }

  // エラー収集
  const errors = asm.assembledLines
    .filter((line) => line.error !== undefined)
    .map((line) => `${line.fileInfo.pathname}:${line.lineNumber + 1}: ${line.error}`);

  if (errors.length > 0) {
    console.error('Assemble Errors:\n' + errors.join('\n'));
    process.exit(1);
  }

  // 4KiB (4096 bytes) ROMイメージ生成（未使用領域は $FF で埋める）
  const rom = new Uint8Array(4096).fill(0xff);
  const written = new Uint8Array(4096);
  let maxAddrWritten = -1;
  for (const line of asm.assembledLines) {
    if (line.binary.length > 0) {
      if (line.address <= maxAddrWritten) {
        const targetHex = '$' + line.address.toString(16).toUpperCase().padStart(4, '0');
        const maxHex = '$' + maxAddrWritten.toString(16).toUpperCase().padStart(4, '0');
        throw new Error(
          `ROM overflow / address backward at ${line.fileInfo.pathname}:${line.lineNumber + 1}: ` +
            `tries to write at ${targetHex}, but previous block reached ${maxHex}`
        );
      }

      if (line.address + line.binary.length > rom.length) {
        throw new Error(
          `ROM overflow at $${line.address.toString(16)}: exceeds 4096 bytes (address: $${(line.address).toString(16)} length: ${line.binary.length} end: $${(line.address + line.binary.length - 1).toString(16)})`
        );
      }

      for (let i = 0; i < line.binary.length; i++) {
        if (written[line.address + i] !== 0) {
          const addrHex = '$' + (line.address + i).toString(16).toUpperCase().padStart(4, '0');
          throw new Error(
            `ROM overlap at ${addrHex} (${line.fileInfo.pathname}:${line.lineNumber + 1})`
          );
        }
        written[line.address + i] = 1;
      }

      rom.set(line.binary, line.address);
      maxAddrWritten = line.address + line.binary.length - 1;
    }
  }

  // Collect all line/file (including included files) information for debugging purposes
  const symbols: Record<string, number> = {};
  for (const sym of asm.symbols) {
    symbols[sym.originalSpelling] = sym.value;
  }
  for (const line of asm.assembledLines) {
    for (const def of line.symbolsDefined) {
      symbols[def.symbol.originalSpelling] = def.symbol.value;
    }
  }

  fs.mkdirSync(path.dirname(outRom), { recursive: true });
  fs.writeFileSync(outRom, rom);
  fs.writeFileSync(outSym, JSON.stringify(symbols, null, 2));

  console.log(`Built ${outRom} (${rom.length} bytes, ${asm.symbols.length} symbols)`);
  return rom;
}

// CLIから直接実行された場合
if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  buildMonitorRom();
}
