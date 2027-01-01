// MZ-80K Hardware Abstraction Layer (HAL)
import { Hal } from 'z80-emulator';
import { CHAR_MAP, CODE_MAP, MatrixPos } from './keyboard-matrix.js';

export class TestHal implements Hal {
  public tStateCount = 0;
  public readonly memory = new Uint8Array(65536);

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

  readMemory(address: number): number {
    const addr = address & 0xffff;

    // $E001: 8255 Port B (選択中の行のキー状態)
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

    return this.memory[addr];
  }

  writeMemory(address: number, value: number): void {
    const addr = address & 0xffff;
    if (addr < 0x1000) return;

    // $E000: 8255 Port A (lower 4 bits select the key scan row)
    if (addr === 0xe000) {
      this.selectedKeyRow = value & 0x0f;
      return;
    }

    this.memory[addr] = value & 0xff;
  }

  contendMemory(_address: number): void {}
  readPort(_address: number): number { return 0xff; }
  writePort(_address: number, _value: number): void {}
  contendPort(_address: number): void {}

  public loadRom(romData: Uint8Array): void {
    const len = Math.min(romData.length, 0x1000);
    for (let i = 0; i < len; i++) {
      this.memory[i] = romData[i];
    }
  }
}
