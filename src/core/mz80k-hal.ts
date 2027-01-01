// MZ-80K Hardware Abstraction Layer (HAL)
import { Hal } from 'z80-emulator';
import { CHAR_MAP, CODE_MAP, MatrixPos } from './keyboard-matrix.js';
import { Pit8253 } from './pit8253.js';

export class Mz80kHal implements Hal {
  public tStateCount = 0;
  public readonly memory = new Uint8Array(65536);
  public readonly pit = new Pit8253();

  // key matrix (10 rows x 8 bits, active Low: 0xFF when not pressed)
  private readonly keyRows = new Uint8Array(10).fill(0xff);
  private selectedKeyRow = 0;
  private physicalShift = false;
  // Forces the MZ-80K side Shift state while a character specified in CHAR_MAP is pressed (null = follow physical Shift)
  private forcedShift: boolean | null = null;
  // Record the pressed position for each e.code (to ensure correct release on keyup)
  private readonly activeKeys = new Map<string, MatrixPos>();

  constructor(rom: Uint8Array) {
    this.setRom(rom);
  }

  public setRom(rom: Uint8Array): void {
    this.memory.set(rom.subarray(0, 0x1000), 0x0000);
  }

  public keyDown(code: string, key: string): void {
    if (this.activeKeys.has(code)) return;

    if (code === 'ShiftLeft' || code === 'ShiftRight') {
      this.physicalShift = true;
      this.forcedShift = null;
      this.updateShiftBit();
      return;
    }

    // 1. First, if the logical character (e.key) is in the symbol map, prioritize it (completely absorbing keyboard layout (eg. JIS vs US) differences)
    // 2. otherwise, use the physical key (CODE_MAP: letters, numbers, Enter, Space, etc.)
    const pos = CHAR_MAP[key] ?? CODE_MAP[code];
    if (!pos) return;

    this.activeKeys.set(code, pos);
    this.keyRows[pos.row] &= ~(1 << pos.bit);

    this.forcedShift = pos.shift !== undefined ? pos.shift : null;
    this.updateShiftBit();
  }

  public keyUp(code: string): void {
    if (code === 'ShiftLeft' || code === 'ShiftRight') {
      this.physicalShift = false;
      this.forcedShift = null;
      this.updateShiftBit();
      return;
    }

    const pos = this.activeKeys.get(code);
    if (!pos) return;

    this.activeKeys.delete(code);
    this.keyRows[pos.row] |= 1 << pos.bit;

    // keep forcedShift until the shift key is released
  }

  private updateShiftBit(): void {
    const shiftActive = this.forcedShift !== null ? this.forcedShift : this.physicalShift;
    if (shiftActive) {
      this.keyRows[8] &= ~0x01;
    } else {
      this.keyRows[8] |= 0x01;
    }
  }

  public advanceTStates(tStates: number): void {
    this.tStateCount += tStates;
    this.pit.tick(tStates);
  }
 
  readMemory(address: number): number {
    const addr = address & 0xffff;

    // $E001: 8255 Port B (key state of the currently selected row)
    if (addr === 0xe001) {
      return this.selectedKeyRow < 10 ? this.keyRows[this.selectedKeyRow] : 0xff;
    }

    // $E002: 8255 Port C (Bit 7 = /VBLK: 60Hz cycle, about 33,333 T-states)
    if (addr === 0xe002) {
      const framePos = this.tStateCount % 33333;
      // clear Bit 7 to 0 if in the V-blanking period (last about 2,000 T-states), otherwise set Bit 7 = 1
      const vblk = framePos >= 31333 ? 0x00 : 0x80;
      return vblk | 0x7f; // set the other bits to High temporarily
    }

    // $E004-$E006: 8253 PIT Counter 0..2
    if (addr === 0xe004) return this.pit.readCounter(0);
    if (addr === 0xe005) return this.pit.readCounter(1);
    if (addr === 0xe006) return this.pit.readCounter(2);
    if (addr === 0xe007) return 0xff; // Write-only control register

    // if (addr >= 0xe000 && addr <= 0xffff && addr !== 0xe008) {
    //   console.log(`Read from unhandled I/O port $${addr.toString(16).toUpperCase()}`);
    // }

    return this.memory[addr];
  }

  writeMemory(address: number, value: number): void {
    const addr = address & 0xffff;
    if (addr < 0x1000) return;  // ROM area

    // $E000: 8255 Port A (lower 4 bits select the key scan row)
    if (addr === 0xe000) {
      this.selectedKeyRow = value & 0x0f;
      return;
    }

    // $E004-$E007: 8253 PIT
    if (addr === 0xe004) {
      this.pit.writeCounter(0, value);
      return;
    }
    if (addr === 0xe005) {
      this.pit.writeCounter(1, value);
      return;
    }
    if (addr === 0xe006) {
      this.pit.writeCounter(2, value);
      return;
    }
    if (addr === 0xe007) {
      this.pit.writeControl(value);
      return;
    }

    // $E008: Sound gate & PIT interrupt control
    if (addr === 0xe008) {
      this.pit.writePortE008(value);
      return;
    }

    this.memory[addr] = value & 0xff;
  }

  contendMemory(_address: number): void {}
  readPort(_address: number): number { return 0xff; }
  writePort(_address: number, _value: number): void {}
  contendPort(_address: number): void {}
}
