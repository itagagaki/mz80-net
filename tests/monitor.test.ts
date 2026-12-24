import { describe, expect, it } from 'vitest';
import { Z80 } from 'z80-emulator';
import { buildMonitorRom } from '../scripts/build-rom.js';
import { TestHal } from '../src/core/test-hal.js';

describe('Monitor ROM boot test', () => {
  it('initializes SP and writes HI to VRAM ($D000)', () => {
    const rom = buildMonitorRom();
    const hal = new TestHal(rom);
    const cpu = new Z80(hal);

    // 最大100ステップ実行してHALTするのを待つ
    for (let i = 0; i < 100 && !cpu.regs.halted; i++) {
      cpu.step();
    }

    expect(cpu.regs.halted).toBe(1);
    expect(cpu.regs.sp).toBe(0x10f0);
    expect(hal.readMemory(0xd000)).toBe(0x08); // 'H'
    expect(hal.readMemory(0xd001)).toBe(0x09); // 'I'
  });
});
