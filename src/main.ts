import { Z80 } from 'z80-emulator';
import { buildCgrom } from './core/cgrom-data.js';
import { TestHal } from './core/test-hal.js';
import { CrtRenderer } from './ui/crt-renderer.js';

const CPU_CLOCK_HZ = 2_000_000; // MZ-80K: 2.0 MHz
const FPS = 60;
const TSTATES_PER_FRAME = Math.floor(CPU_CLOCK_HZ / FPS);

const VRAM_START = 0xd000;
const VRAM_SIZE = 40 * 25;

function fitCanvasToIntegerScale(canvas: HTMLCanvasElement, targetPhysicalWidth = 800): void {
  const dpr = window.devicePixelRatio || 1;
  // Calculate the magnification factor that produces an integer multiple of 320 physical pixels (e.g. 2x, 3x, etc.).
  const scale = Math.max(1, Math.round((targetPhysicalWidth * dpr) / 320));
  const physicalW = 320 * scale;
  const physicalH = 200 * scale;

  // Set the CSS logical size by calculating back from the physical size (resulting in an exact integer multiple of physical pixels).
  canvas.style.width = `${physicalW / dpr}px`;
  canvas.style.height = `${physicalH / dpr}px`;
}

async function bootstrap(): Promise<void> {
  const statusEl = document.getElementById('status');
  const canvas = document.getElementById('crt') as HTMLCanvasElement | null;
  if (!canvas) {
    throw new Error('Canvas #crt not found');
  }
  fitCanvasToIntegerScale(canvas);

  // 1. Load custom CGROM and the monitor ROM
  const cgrom = buildCgrom();
  const res = await fetch('/monitor.rom');
  if (!res.ok) {
    throw new Error(`Failed to fetch monitor.rom: ${res.status}`);
  }
  const rom = new Uint8Array(await res.arrayBuffer());

  // 2. Initialize the Z80, HAL, and renderer
  const hal = new TestHal(rom);
  const cpu = new Z80(hal);
  const renderer = new CrtRenderer(canvas);

  window.addEventListener('keydown', (e) => {
    e.preventDefault();
    // if (e.repeat || e.key === 'Process') return;
    // console.log('DOWN:', { code: e.code, key: e.key, shift: e.shiftKey });
    hal.keyDown(e.code, e.key);
  });
  window.addEventListener('keyup', (e) => {
    e.preventDefault();
    // console.log('UP:', { code: e.code, key: e.key, shift: e.shiftKey });
    hal.keyUp(e.code);
  });

  if (statusEl) {
    statusEl.textContent = 'MZ-80K Running (2.0 MHz) ** UNDER CONSTRUCTION **';
  }

  // 3. 60fps main loop
  let targetTStates = 0;

  function frame(): void {
    targetTStates += TSTATES_PER_FRAME;

    while (hal.tStateCount < targetTStates && !cpu.regs.halted) {
      cpu.step();
    }

    // Extract and render the VRAM ($D000 - $D3E7)
    const vram = hal.memory.subarray(VRAM_START, VRAM_START + VRAM_SIZE);
    renderer.render(vram, cgrom);

    requestAnimationFrame(frame);
  }

  requestAnimationFrame(frame);
}

bootstrap().catch((err) => {
  console.error(err);
  const statusEl = document.getElementById('status');
  if (statusEl) {
    statusEl.textContent = `Error: ${err.message}`;
  }
});
