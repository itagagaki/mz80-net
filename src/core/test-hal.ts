import { Hal } from 'z80-emulator';

export class TestHal implements Hal {
  public tStateCount = 0;
  public readonly memory = new Uint8Array(65536);
  public readonly portWrites: Array<{ port: number; value: number }> = [];

  constructor(rom: Uint8Array) {
    // $0000 - $0FFF にモニターROMを配置
    this.memory.set(rom.subarray(0, 0x1000), 0x0000);
  }

  readMemory(address: number): number {
    return this.memory[address & 0xffff];
  }

  writeMemory(address: number, value: number): void {
    const addr = address & 0xffff;
    // $0000 - $0FFF はROM領域なので書き込み保護
    if (addr < 0x1000) return;
    this.memory[addr] = value & 0xff;
  }

  contendMemory(_address: number): void {
    // MZ-80K初期検証ではメモリウェイトなし
  }

  readPort(_address: number): number {
    return 0xff;
  }

  writePort(address: number, value: number): void {
    // 下位8ビットのみ有効（Hal.ts仕様準拠）
    this.portWrites.push({ port: address & 0xff, value: value & 0xff });
  }

  contendPort(_address: number): void {
    // ポートウェイトなし
  }
}
