import { Z80 } from 'z80-emulator';
import { buildCgrom } from './core/cgrom-data.js';
import { Mz80kHal } from './core/mz80k-hal.js';
import { CrtRenderer } from './ui/crt-renderer.js';
import { loadMztBlock, MztBlock, parseMztBlocks } from './core/mzt-loader.js';

const VRAM_START = 0xd000;
const VRAM_SIZE = 40 * 25;

let CPU_CLOCK_HZ = 2_000_000;

function setClock(clockHz: number): void {
  CPU_CLOCK_HZ = clockHz;
  document.querySelectorAll<HTMLButtonElement>('button[data-clock]').forEach((btn) => {
    btn.blur();
    btn.style.borderWidth = Number(btn.dataset.clock) === clockHz ? '2px' : '1px';
  });
  const statusEl = document.getElementById('status');
  if (statusEl) {
    statusEl.textContent = `MZ-80K Running (${(clockHz / 1_000_000).toFixed(1)} MHz)`;
  }
}

function setScale(canvas: HTMLCanvasElement, scale: number): void {
  const dpr = window.devicePixelRatio || 1;
  const physicalW = 320 * scale;
  const physicalH = 200 * scale;
  // Set the CSS logical size by calculating back from the physical size (resulting in an exact integer multiple of physical pixels).
  canvas.style.width = `${physicalW / dpr}px`;
  canvas.style.height = `${physicalH / dpr}px`;
  document.querySelectorAll<HTMLButtonElement>('button[data-scale]').forEach((btn) => {
    btn.blur();
    btn.style.borderWidth = Number(btn.dataset.scale) === scale ? '2px' : '1px';
  });
}

async function bootstrap(): Promise<void> {
  let userProgramRunning = false;

  const statusEl = document.getElementById('status');
  const canvas = document.getElementById('crt') as HTMLCanvasElement | null;
  if (!canvas) {
    throw new Error('Canvas #crt not found');
  }
  setScale(canvas, 4);
  document.querySelectorAll<HTMLButtonElement>('button[data-scale]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const scale = Number(btn.dataset.scale);
      setScale(canvas, scale);
    });
  });
  
  // 1. Load custom CGROM and the monitor ROM
  const cgrom = buildCgrom();
  const res = await fetch('/monitor.rom');
  if (!res.ok) {
    throw new Error(`Failed to fetch monitor.rom: ${res.status}`);
  }
  const rom = new Uint8Array(await res.arrayBuffer());

  // 2. Initialize the Z80, HAL, and renderer
  const hal = new Mz80kHal(rom);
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

  setClock(2_000_000);  // Set CPU clock to 2.0 MHz
  document.querySelectorAll<HTMLButtonElement>('button[data-clock]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const clock = Number(btn.dataset.clock);
      setClock(clock);
    });
  });

  if (statusEl) {
    statusEl.textContent = 'MZ-80K Running (2.0 MHz)';
  }

  const romInput = document.getElementById('rom-input') as HTMLInputElement | null;
  romInput?.addEventListener('change', async (e) => {
    const input = e.target as HTMLInputElement;
    const file = input.files?.[0];
    input.blur();
    if (!file) return;

    const buffer = await file.arrayBuffer();
    hal.setRom(new Uint8Array(buffer));
    cpu.regs.sp = 0x10f0;
    cpu.regs.halted = 0;
    cpu.regs.pc = 0x0000;
    // if (statusEl) {
    //   statusEl.textContent = `ROM LOADED: ${file.name} (${buffer.byteLength}B) - Reset to $0000`;
    // }
    input.value = '';
  });

  const restoreRomBtn = document.getElementById('restore-rom-btn') as HTMLButtonElement | null;
  restoreRomBtn?.addEventListener('click', async (e) => {
    restoreRomBtn.blur();
    hal.setRom(rom);
    cpu.regs.sp = 0x10f0;
    cpu.regs.halted = 0;
    cpu.regs.pc = 0x0000;
    // if (statusEl) {
    //   statusEl.textContent = `ROM RESTORED - Reset to $0000`;
    // }
  });

  const mztInput = document.getElementById('mzt-input') as HTMLInputElement | null;
  const resetBtn = document.getElementById('reset-btn') as HTMLButtonElement | null;
  const mztStatusEl = document.getElementById('mzt-status');
  const mztBlocksEl = document.getElementById('mzt-blocks');

  const hex = (n: number) => '$' + n.toString(16).toUpperCase().padStart(4, '0');
    
  const launchBlock = (block: MztBlock, fallbackName: string) => {
    const h = loadMztBlock(hal, block);
    const isExecutable = h.attribute === 0x01 && h.execAddr !== 0x0000;

    // Debug: dump memory ranges for inspection
    // for (const [start, end] of [[0x1340, 0x1370], [0x3D80, 0x3DB0]]) {
    //   const dump: string[] = [];
    //   for (let addr = start; addr <= end; addr += 16) {
    //     const bytes = [];
    //     for (let i = 0; i < 16; i++) {
    //       bytes.push(hal.readMemory(addr + i).toString(16).toUpperCase().padStart(2, '0'));
    //     }
    //     dump.push(`$${addr.toString(16).toUpperCase()}: ${bytes.join(' ')}`);
    //   }
    //   console.log(dump.join('\n'));
    // }

    if (isExecutable) {
      cpu.regs.sp = 0x10f0;
      cpu.regs.halted = 0;
      cpu.regs.pc = h.execAddr;
      userProgramRunning = true;
      if (mztStatusEl) {
        mztStatusEl.textContent = `RUNNING [Block ${block.index + 1}]: ${h.filename || fallbackName} (LOAD:${hex(h.loadAddr)} EXEC:${hex(h.execAddr)})`;
      }
    } else {
      if (mztStatusEl) {
        mztStatusEl.textContent = `LOADED [Block ${block.index + 1}]: ${h.filename || fallbackName} (ATTR:0x${h.attribute.toString(16)} LOAD:${hex(h.loadAddr)})`;
      }
    }
  };

  mztInput?.addEventListener('change', async (e) => {
    const input = e.target as HTMLInputElement;
    const file = input.files?.[0];
    input.blur();
    if (!file) return;

    try {
      const buffer = await file.arrayBuffer();
      const blocks = parseMztBlocks(buffer);

      if (mztBlocksEl) mztBlocksEl.innerHTML = '';

      if (blocks.length === 1) {
        launchBlock(blocks[0], file.name);
      } else {
        if (mztStatusEl) {
          mztStatusEl.textContent = `${file.name}: ${blocks.length} blocks found. Select a block to run:`;
        }
        blocks.forEach((block) => {
          const btn = document.createElement('button');
          const name = block.header.filename || `Block ${block.index + 1}`;
          btn.textContent = `#${block.index + 1} ${name} (LOAD:${hex(block.header.loadAddr)} EXEC:${hex(block.header.execAddr)} / ${block.header.size}B)`;
          btn.style.cssText =
            'background: #102010; color: #33ff33; border: 1px solid #33ff33; padding: 5px 10px; cursor: pointer; font-family: monospace; font-size: 12px;';
          btn.addEventListener('click', () => {
            btn.blur();
            launchBlock(block, file.name);
          });
          mztBlocksEl?.appendChild(btn);
        });
      }
    } catch (err) {
      if (mztStatusEl) {
        mztStatusEl.textContent = err instanceof Error ? err.message : 'Failed to load MZT/MZF';
      }
    } finally {
      input.value = '';
    }
  });

  resetBtn?.addEventListener('click', () => {
    resetBtn.blur();
    cpu.regs.sp = 0x10f0;
    cpu.regs.halted = 0;
    cpu.regs.pc = 0x0000;
    userProgramRunning = false;
    if (mztStatusEl) mztStatusEl.textContent = 'Reset to $0000';
  });

  document.getElementById('clock-2mhz-btn')?.addEventListener('click', () => setClock(2_000_000));
  document.getElementById('clock-4mhz-btn')?.addEventListener('click', () => setClock(4_000_000));
  document.getElementById('clock-10mhz-btn')?.addEventListener('click', () => setClock(10_000_000));

  // 3. main loop
  let lastTime: number | null = null;
  let targetTStates = hal.tStateCount;
  function frame(now: number): void {
    if (lastTime === null) lastTime = now;
    // タブ非アクティブ復帰時の急激なジャンプを防ぐため最大 50ms に制限
    const dt = Math.min(now - lastTime, 50);
    lastTime = now;
    targetTStates += dt * (CPU_CLOCK_HZ / 1000);

    // For debugging purposes
    const recentPcs: string[] = [];
    let prevPc = 0;

    while (hal.tStateCount < targetTStates && !cpu.regs.halted) {
      // Debug
      if (false && userProgramRunning) {
        const pc = cpu.regs.pc;
        if (recentPcs.length > 25) recentPcs.shift();
        recentPcs.push('$' + pc.toString(16).toUpperCase().padStart(4, '0'));
        if (pc < 0x1000 && prevPc >= 0x1000) {
          console.log(`RAM ($${prevPc.toString(16).toUpperCase().padStart(4, '0')}) -> ROM ($${pc.toString(16).toUpperCase().padStart(4, '0')})`);
        }        
        prevPc = pc;
      }

      const prevTStates = hal.tStateCount;
      cpu.step();
      const elapsed = hal.tStateCount - prevTStates;

      // 8253 PIT を経過 Tステート分だけ進める
      hal.pit.tick(elapsed);

      // IM 1 割り込み要求（IFF1 が有効な場合のみ受理してエッジラッチをクリア）
      if (hal.pit.irqPending && cpu.regs.iff1) {
        hal.pit.irqPending = false;
        cpu.maskableInterrupt();
      }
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
