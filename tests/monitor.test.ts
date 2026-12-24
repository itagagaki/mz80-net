import { describe, expect, it } from 'vitest';
import { Z80 } from 'z80-emulator';
import { buildMonitorRom } from '../scripts/build-rom.js';
import { TestHal } from '../src/core/test-hal.js';

// MZ-80K ディスプレイコード -> ASCII 逆変換テーブル（テスト検証用）
const DISP_TO_ASCII: Record<number, string> = {
  0x00: ' ', 0x61: '!', 0x62: '"', 0x63: '#', 0x64: '$', 0x65: '%', 0x66: '&', 0x67: "'",
  0x68: '(', 0x69: ')', 0x6b: '*', 0x6a: '+', 0x2f: ',', 0x2a: '-', 0x2e: '.', 0x2d: '/',
  0x20: '0', 0x21: '1', 0x22: '2', 0x23: '3', 0x24: '4', 0x25: '5', 0x26: '6', 0x27: '7',
  0x28: '8', 0x29: '9', 0x4f: ':', 0x2c: ';', 0x51: '<', 0x2b: '=', 0x57: '>', 0x49: '?',
  0x55: '@', 0x1a: '[', 0x52: '\\', 0x59: ']', 0x54: '^', 0x50: '_', 0x3c: '_',
};
for (let i = 1; i <= 26; i++) {
  DISP_TO_ASCII[i] = String.fromCharCode(0x40 + i); // $01..$1A -> 'A'..'Z'
}

/**
 * VRAM ($D000 + row * 40) の1行分を文字列として読み出すヘルパー
 */
function readVramLine(hal: TestHal, row: number): string {
  const base = 0xd000 + row * 40;
  let line = '';
  for (let col = 0; col < 40; col++) {
    const code = hal.readMemory(base + col);
    line += DISP_TO_ASCII[code] ?? '?';
  }
  return line.trimEnd();
}

describe('Monitor ROM screen output test', () => {
  it('clears screen and prints banner message on boot', () => {
    const rom = buildMonitorRom();
    const hal = new TestHal(rom);
    const cpu = new Z80(hal);

    // 画面クリア(1000バイト) + 文字列出力分まで十分ステップを実行
    for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
      cpu.step();
    }

    expect(cpu.regs.halted).toBe(1);
    expect(readVramLine(hal, 0)).toBe('**  MONITOR MZ80.NET-1002  **');
    expect(readVramLine(hal, 1)).toBe('');

    // バナー末尾の $0D (CR) により、カーソルが (0, 1) に進んでいることを確認
    expect(hal.readMemory(0x1171)).toBe(0); // DSP_X
    expect(hal.readMemory(0x1172)).toBe(1); // DSP_Y
  });

  it('scrolls up when printing past line 25', () => {
    const rom = buildMonitorRom();
    const hal = new TestHal(rom);
    const cpu = new Z80(hal);

    // まずコールドスタートを完了させる
    for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
      cpu.step();
    }
    cpu.regs.halted = 0;

    // 25回改行 ($0006 = LETNL) を呼んでスクロールを発生させる
    // テスト用に $2000 に「CALL $0006 を25回繰り返して HALT」するコードを配置
    let addr = 0x2000;
    for (let n = 0; n < 25; n++) {
      hal.writeMemory(addr++, 0xcd); // CALL
      hal.writeMemory(addr++, 0x06); // $0006 (LETNL)
      hal.writeMemory(addr++, 0x00);
    }
    hal.writeMemory(addr, 0x76); // HALT

    cpu.regs.pc = 0x2000;
    for (let i = 0; i < 50000 && !cpu.regs.halted; i++) {
      cpu.step();
    }

    expect(cpu.regs.halted).toBe(1);
    // 1行目にあったバナーが画面上端から押し出されて消えていること
    expect(readVramLine(hal, 0)).toBe('');
    // カーソルYは最下行 (24) に留まっていること
    expect(hal.readMemory(0x1172)).toBe(24);
  });
});
