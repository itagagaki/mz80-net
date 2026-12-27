import { describe, expect, it } from 'vitest';
import { Z80 } from 'z80-emulator';
import { buildMonitorRom } from '../scripts/build-rom.js';
import { TestHal } from '../src/core/test-hal.js';

import * as fs from 'node:fs';
import * as path from 'node:path';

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

function hideCursor(hal: TestHal, cpu: Z80): void {
  const symPath = path.resolve('public/monitor.sym.json');
  const symbols: Record<string, number> = JSON.parse(fs.readFileSync(symPath, 'utf-8'));
  const cursorOffAddr = symbols['CURSOR_OFF'];
  if (cursorOffAddr === undefined) {
    throw new Error('CURSOR_OFF symbol not found in monitor.sym.json');
  }

  // $2200 に「CALL CURSOR_OFF ; HALT」を置いて実行し、カーソル退避文字をVRAMへ復元する
  hal.writeMemory(0x2200, 0xcd);
  hal.writeMemory(0x2201, cursorOffAddr & 0xff);
  hal.writeMemory(0x2202, (cursorOffAddr >> 8) & 0xff);
  hal.writeMemory(0x2203, 0x76); // HALT

  cpu.regs.halted = 0;
  cpu.regs.pc = 0x2200;
  for (let i = 0; i < 500 && !cpu.regs.halted; i++) {
    cpu.step();
  }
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

function bootUntilPrompt(hal: TestHal, cpu: Z80): void {
  // $0003 (GETL) に到達するまで実行する
  while (cpu.regs.pc !== 0x0003) {
    cpu.step();
  }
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

    // expect(cpu.regs.halted).toBe(1);

    expect(readVramLine(hal, 0)).toBe('**  MONITOR MZ80.NET-1002  **');
    expect(hal.readMemory(0x1171)).toBe(1); // DSP_X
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

describe('Monitor ROM PRNTT ($000F) tab output test', () => {
  it('advances cursor to the next 10-column tab stop with spaces', () => {
    const rom = buildMonitorRom();
    const hal = new TestHal(rom);
    const cpu = new Z80(hal);

    // コールドスタート完了まで実行
    // for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
    //   cpu.step();
    // }
    bootUntilPrompt(hal, cpu);
    cpu.regs.halted = 0;

    // カーソルを (0, 2) にセットし、
    // 1) "AB" (2文字) 出力 -> DSP_X = 2
    // 2) CALL $000F (PRNTT) -> 次のタブストップ (DSP_X = 10) まで空白出力
    // 3) "C" (1文字) 出力 -> DSP_X = 11
    // 4) CALL $000F (PRNTT) -> 次のタブストップ (DSP_X = 20) まで空白出力
    // 5) "D" (1文字) 出力 -> DSP_X = 21
    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 0); // DSP_X = 0
    hal.writeMemory(0x1172, 2); // DSP_Y = 2

    const prog = [
      0x3e, 0x41, 0xcd, 0x12, 0x00, // LD A, 'A' ; CALL PRNT
      0x3e, 0x42, 0xcd, 0x12, 0x00, // LD A, 'B' ; CALL PRNT
      0xcd, 0x0f, 0x00,             // CALL $000F (PRNTT)
      0x3e, 0x43, 0xcd, 0x12, 0x00, // LD A, 'C' ; CALL PRNT
      0xcd, 0x0f, 0x00,             // CALL $000F (PRNTT)
      0x3e, 0x44, 0xcd, 0x12, 0x00, // LD A, 'D' ; CALL PRNT
      0x76,                         // HALT
    ];
    prog.forEach((b, i) => hal.writeMemory(0x2000 + i, b));

    cpu.regs.pc = 0x2000;
    cpu.regs.halted = 0;
    for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
      cpu.step();
    }
    hideCursor(hal, cpu);

    expect(cpu.regs.halted).toBe(1);
    expect(hal.readMemory(0x1171)).toBe(21); // DSP_X が 21 になっていること
    expect(readVramLine(hal, 2)).toBe('AB        C         D');
  });

  it('wraps to next line when PRNTT is called at or past column 30', () => {
    const rom = buildMonitorRom();
    const hal = new TestHal(rom);
    const cpu = new Z80(hal);

    for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
      cpu.step();
    }
    cpu.regs.halted = 0;

    // すでに 30桁目 (最後のタブゾーン: col 30..39) にいる状態で PRNTT を呼ぶ
    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 30); // DSP_X = 30
    hal.writeMemory(0x1172, 3);  // DSP_Y = 3

    const prog = [
      0xcd, 0x0f, 0x00,             // CALL $000F (PRNTT) -> 40桁目到達で次の行 (0, 4) へ折り返し
      0x3e, 0x45, 0xcd, 0x12, 0x00, // LD A, 'E' ; CALL PRNT
      0x76,                         // HALT
    ];
    prog.forEach((b, i) => hal.writeMemory(0x2000 + i, b));

    cpu.regs.pc = 0x2000;
    cpu.regs.halted = 0;
    for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
      cpu.step();
    }
    hideCursor(hal, cpu);

    expect(cpu.regs.halted).toBe(1);
    expect(hal.readMemory(0x1171)).toBe(1); // 次の行の1桁目
    expect(hal.readMemory(0x1172)).toBe(4); // DSP_Y が 4 に進んでいること
    expect(readVramLine(hal, 4)).toBe('E');
  });
});
