import { TestHal } from './test-hal.js';

export interface MztHeader {
  attribute: number;
  filename: string;
  size: number;
  loadAddr: number;
  execAddr: number;
}

export interface MztBlock {
  index: number;
  header: MztHeader;
  rawHeader: Uint8Array;
  body: Uint8Array;
}

export function parseMztBlocks(buffer: ArrayBuffer): MztBlock[] {
  const bytes = new Uint8Array(buffer);
  const view = new DataView(buffer);
  const blocks: MztBlock[] = [];
  let offset = 0;

  while (offset + 128 <= bytes.length) {
    const rawHeader = bytes.slice(offset, offset + 128);
    const attribute = rawHeader[0x00];

    let filename = '';
    for (let i = 0x01; i <= 0x11; i++) {
      if (rawHeader[i] === 0x0d || rawHeader[i] === 0x00) break;
      filename += String.fromCharCode(rawHeader[i]);
    }

    const size = view.getUint16(offset + 0x12, true);
    const loadAddr = view.getUint16(offset + 0x14, true);
    const execAddr = view.getUint16(offset + 0x16, true);

    if (offset + 128 + size > bytes.length) {
      break;
    }

    const body = bytes.slice(offset + 128, offset + 128 + size);
    blocks.push({
      index: blocks.length,
      header: { attribute, filename, size, loadAddr, execAddr },
      rawHeader,
      body,
    });

    offset += 128 + size;
  }

  if (blocks.length === 0) {
    throw new Error('Invalid MZT/MZF file: no valid blocks found.');
  }

  return blocks;
}

/**
 * Load specified block into memory (execution control is handled by the caller)
 */
export function loadMztBlock(hal: TestHal, block: MztBlock): MztHeader {
  // Copy the 128-byte header to $10F0..$116F for SP-1002 compatibility
  for (let i = 0; i < 128; i++) {
    hal.writeMemory(0x10f0 + i, block.rawHeader[i]);
  }

  // Transfer the body to the load address
  for (let i = 0; i < block.body.length; i++) {
    hal.writeMemory((block.header.loadAddr + i) & 0xffff, block.body[i]);
  }

  return block.header;
}
