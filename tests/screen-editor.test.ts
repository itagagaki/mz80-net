import { describe, expect, it } from 'vitest';
import { Z80 } from 'z80-emulator';
import { buildMonitorRom } from '../scripts/build-rom.js';
import { TestHal } from '../src/core/test-hal.js';

import * as fs from 'node:fs';
import * as path from 'node:path';

interface KeyStroke {
  code: string;
  key: string;
  shift?: boolean;
}

/* 
 * Helper tables for converting ASCII to Display Code and Display Code to ASCII
 */
const ASCII_TO_DISP: Record<string, number> = { ' ': 0x00, '_': 0x3c };
const DISP_TO_ASCII: Record<number, string> = { 0x00: ' ', 0x3c: '_' };
for (let i = 0; i < 26; i++) {
  const ch = String.fromCharCode(0x41 + i);
  ASCII_TO_DISP[ch] = 1 + i;
  DISP_TO_ASCII[1 + i] = ch;
}
for (let i = 0; i < 10; i++) {
  const ch = String.fromCharCode(0x30 + i);
  ASCII_TO_DISP[ch] = 0x20 + i;
  DISP_TO_ASCII[0x20 + i] = ch;
}

function writeVramText(hal: TestHal, row: number, text: string): void {
  const base = 0xd000 + row * 40;
  for (let col = 0; col < 40; col++) {
    const ch = text[col] ?? ' ';
    hal.writeMemory(base + col, ASCII_TO_DISP[ch] ?? 0x00);
  }
}

function readVramRow(hal: TestHal, row: number): string {
  const base = 0xd000 + row * 40;
  let s = '';
  for (let col = 0; col < 40; col++) {
    s += DISP_TO_ASCII[hal.readMemory(base + col)] ?? '?';
  }
  return s;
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
 * Helper that boots the CPU and runs until it completes the initial boot sequence
 */
function bootCpu(): { hal: TestHal; cpu: Z80 } {
  const rom = buildMonitorRom();
  const hal = new TestHal(rom);
  const cpu = new Z80(hal);
  for (let i = 0; i < 10000 && !cpu.regs.halted; i++) {
    cpu.step();
  }
  return { hal, cpu };
}

/**
 * Helper that advances the Z80 by 1 frame (33,333 T-states)
 */function runFrames(hal: TestHal, cpu: Z80, frames = 1): void {
  const target = hal.tStateCount + frames * 33333;
  while (hal.tStateCount < target && !cpu.regs.halted) {
    cpu.step();
  }
}

function runPrntSequence(hal: TestHal, cpu: Z80, codes: number[]): void {
  cpu.regs.halted = 0;
  let addr = 0x2000;
  for (const code of codes) {
    hal.writeMemory(addr++, 0x3e); // LD A, code
    hal.writeMemory(addr++, code);
    hal.writeMemory(addr++, 0xcd); // CALL $0012 (PRNT)
    hal.writeMemory(addr++, 0x12);
    hal.writeMemory(addr++, 0x00);
  }
  hal.writeMemory(addr, 0x76); // HALT
  cpu.regs.pc = 0x2000;

  for (let i = 0; i < 50000 && !cpu.regs.halted; i++) {
    cpu.step();
  }
  expect(cpu.regs.halted).toBe(1);
}

function startGetlAt(hal: TestHal, cpu: Z80, bufAddr: number, withPrompt = false): void {
  const prog: number[] = [];
  if (withPrompt) {
    prog.push(0x3e, 0x2a, 0xcd, 0x12, 0x00); // LD A, '*' ; CALL $0012
  }
  prog.push(
    0x11, bufAddr & 0xff, (bufAddr >> 8) & 0xff, // LD DE, bufAddr
    0xcd, 0x03, 0x00,                            // CALL $0003 (GETL)
    0x76                                         // HALT
  );
  prog.forEach((b, i) => hal.writeMemory(0x2100 + i, b));

  cpu.regs.halted = 0;
  cpu.regs.pc = 0x2100;
  runFrames(hal, cpu, 1);
}

/**
 * Helper that sends a sequence of key inputs in order
 */
function typeKeys(hal: TestHal, cpu: Z80, keys: KeyStroke[]): void {
  for (const k of keys) {
    if (k.shift) {
      hal.keyDown('ShiftLeft', 'Shift');
      runFrames(hal, cpu, 1);
    }
    hal.keyDown(k.code, k.key);
    runFrames(hal, cpu, 2);
    hal.keyUp(k.code);
    if (k.shift) {
      hal.keyUp('ShiftLeft');
    }
    runFrames(hal, cpu, 2);
  }
}

/**
 * Helper that reads a string from bufAddr until the $0D terminator
 */
function readBufferUntilCr(hal: TestHal, bufAddr: number, maxLen = 80): string {
  let result = '';
  for (let i = 0; i < maxLen; i++) {
    const ch = hal.readMemory(bufAddr + i);
    if (ch === 0x0d) break;
    result += String.fromCharCode(ch);
  }
  return result;
}

describe('Screen Editor: INS / DEL & Line Link Table', () => {
  it('INS ($16) shifts 2-line linked window without affecting row 2', () => {
    const { hal, cpu } = bootCpu();

    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 0);
    hal.writeMemory(0x1172, 0);
    const text45 = 'ABCDE' + 'F'.repeat(34) + 'Z' + 'GHIJK';
    runPrntSequence(hal, cpu, [...text45].map((c) => c.charCodeAt(0)));

    writeVramText(hal, 2, 'ROW2_UNTOUCHED');

    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 0);
    hal.writeMemory(0x1172, 0);
    runPrntSequence(hal, cpu, [0x16]);
    hideCursor(hal, cpu); 

    expect(readVramRow(hal, 0)).toBe(' ' + 'ABCDE' + 'F'.repeat(34));
    expect(readVramRow(hal, 1).startsWith('ZGHIJK')).toBe(true);
    expect(readVramRow(hal, 2).startsWith('ROW2_UNTOUCHED')).toBe(true);
  });

  it('DEL ($08) pulls first char from linked next line into current line end', () => {
    const { hal, cpu } = bootCpu();

    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 0);
    hal.writeMemory(0x1172, 0);
    const text43 = 'X' + 'B'.repeat(39) + 'Y' + 'CD';
    runPrntSequence(hal, cpu, [...text43].map((c) => c.charCodeAt(0)));

    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 1);
    hal.writeMemory(0x1172, 0);
    runPrntSequence(hal, cpu, [0x08]);
    hideCursor(hal, cpu); 

    expect(readVramRow(hal, 0)).toBe('B'.repeat(39) + 'Y');
    expect(readVramRow(hal, 1).startsWith('CD ')).toBe(true);
  });

  it('preserves Line Link Table alignment after scrolling up', () => {
    const { hal, cpu } = bootCpu();

    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 0);
    hal.writeMemory(0x1172, 23);
    const line45 = '1'.repeat(39) + '9' + '23456';
    runPrntSequence(hal, cpu, [...line45].map((c) => c.charCodeAt(0)));

    runPrntSequence(hal, cpu, [0x0d]);
    hideCursor(hal, cpu); 

    expect(readVramRow(hal, 22)).toBe('1'.repeat(39) + '9');
    expect(readVramRow(hal, 23).startsWith('23456')).toBe(true);

    hideCursor(hal, cpu);
    hal.writeMemory(0x1171, 0);
    hal.writeMemory(0x1172, 22);
    runPrntSequence(hal, cpu, [0x16]);
    hideCursor(hal, cpu); 

    expect(readVramRow(hal, 22)).toBe(' ' + '1'.repeat(39));
    expect(readVramRow(hal, 23).startsWith('923456')).toBe(true);
  });
});

describe('GETL ($0003) line input & screen editing', () => {
  const BUF_ADDR = 0x3000;

  it('captures edited line with prompt into DE buffer and terminates with $0D', () => {
    const { hal, cpu } = bootCpu();
    startGetlAt(hal, cpu, BUF_ADDR, false);

    typeKeys(hal, cpu, [
      { code: 'KeyG', key: 'g' },
      { code: 'Digit1', key: '1' },
      { code: 'Digit2', key: '2' },
      { code: 'Digit0', key: '0' },
      { code: 'Digit0', key: '0' },
      { code: 'Backspace', key: 'Backspace' },
      { code: 'Digit9', key: '9' },
      { code: 'Enter', key: 'Enter' },
    ]);

    expect(cpu.regs.halted).toBe(1);
    expect(readBufferUntilCr(hal, BUF_ADDR)).toBe('*G1209');
    expect(hal.readMemory(BUF_ADDR + 6)).toBe(0x0d);
  });

  it('captures 2-line linked input (45 chars) across line wrap', () => {
    const { hal, cpu } = bootCpu();
    startGetlAt(hal, cpu, BUF_ADDR, false);

    const keys: KeyStroke[] = Array.from({ length: 45 }, () => ({ code: 'KeyA', key: 'a' }));
    keys.push({ code: 'Enter', key: 'Enter' });
    typeKeys(hal, cpu, keys);

    expect(cpu.regs.halted).toBe(1);
    const captured = readBufferUntilCr(hal, BUF_ADDR, 80);
    expect(captured.length).toBe(46);
    expect(captured).toBe('*' + 'A'.repeat(45));
    expect(hal.readMemory(BUF_ADDR + 46)).toBe(0x0d);
  });

  it('supports cursor movement and mid-line INS/DEL editing during GETL', () => {
    const { hal, cpu } = bootCpu();
    startGetlAt(hal, cpu, BUF_ADDR, false);

    typeKeys(hal, cpu, [
      { code: 'KeyX', key: 'x' },
      { code: 'KeyA', key: 'a' },
      { code: 'KeyC', key: 'c' },
      { code: 'ArrowLeft', key: 'ArrowLeft' },
      { code: 'Insert', key: 'Insert' },
      { code: 'KeyB', key: 'b' },
      { code: 'ArrowLeft', key: 'ArrowLeft' },
      { code: 'ArrowLeft', key: 'ArrowLeft' },
      { code: 'Backspace', key: 'Backspace' },
      { code: 'Enter', key: 'Enter' },
    ]);

    expect(cpu.regs.halted).toBe(1);
    //expect(readBufferUntilCr(hal, BUF_ADDR)).toBe('*ABC');
    expect(readBufferUntilCr(hal, BUF_ADDR)).toBe('*ABC');
  });

  it('edits and captures 2-line linked input accurately after screen scrolls up', () => {
    const { hal, cpu } = bootCpu();

    hal.writeMemory(0x1171, 0);
    hal.writeMemory(0x1172, 23);
    startGetlAt(hal, cpu, BUF_ADDR, false);

    const keys: KeyStroke[] = [
      ...Array.from({ length: 40 }, () => ({ code: 'KeyA', key: 'a' })),
      ...Array.from({ length: 5 }, () => ({ code: 'KeyB', key: 'b' })),
      ...Array.from({ length: 40 }, () => ({ code: 'KeyC', key: 'c' })),
      { code: 'ArrowUp', key: 'ArrowUp' },
      { code: 'KeyZ', key: 'z' },
      { code: 'Enter', key: 'Enter' },
    ];
    typeKeys(hal, cpu, keys);

    expect(cpu.regs.halted).toBe(1);
    const captured = readBufferUntilCr(hal, BUF_ADDR, 80);
    expect(captured.length).toBe(80);
    expect(captured.includes('Z')).toBe(true);
    expect(hal.readMemory(BUF_ADDR + 80)).toBe(0x0d);
  });
});
