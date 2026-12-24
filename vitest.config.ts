import * as path from 'node:path';
import { defineConfig } from 'vitest/config';

const pkg = (name: string) =>
  path.resolve(import.meta.dirname, `vendor/trs80/packages/${name}/src/index.ts`);

export default defineConfig({
  test: {
    include: ['tests/**/*.test.ts'],
  },
  resolve: {
    alias: {
      'z80-base': pkg('z80-base'),
      'z80-inst': pkg('z80-inst'),
      'z80-logger': pkg('z80-logger'),
      'z80-asm': pkg('z80-asm'),
      'z80-disasm': pkg('z80-disasm'),
      'z80-emulator': pkg('z80-emulator'),
    },
  },
});
