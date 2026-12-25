export class CrtRenderer {
  private readonly ctx: CanvasRenderingContext2D;
  private readonly imageData: ImageData;
  private readonly pixels: Uint32Array;

  // ABGR (representation of RGBA in little-endian systems)
  private readonly fgColor = 0xff33ff33; // #33FF33 (P31 Green)
  private readonly bgColor = 0xff050a05; // Almost black dark green

  constructor(canvas: HTMLCanvasElement) {
    const ctx = canvas.getContext('2d');
    if (!ctx) {
      throw new Error('Failed to get 2D rendering context');
    }
    this.ctx = ctx;
    this.imageData = this.ctx.createImageData(320, 200);
    this.pixels = new Uint32Array(this.imageData.data.buffer);
  }

  /**
   * Render the VRAM (1000 bytes at $D000-$D3E7) to the Canvas
   */
  public render(vram: Uint8Array, cgrom: Uint8Array): void {
    const pixels = this.pixels;
    const fg = this.fgColor;
    const bg = this.bgColor;

    for (let row = 0; row < 25; row++) {
      const vramRowOffset = row * 40;
      const pixelRowBase = row * 8 * 320;

      for (let col = 0; col < 40; col++) {
        const dispCode = vram[vramRowOffset + col];
        const glyphOffset = dispCode * 8;
        const pixelColBase = pixelRowBase + col * 8;

        for (let y = 0; y < 8; y++) {
          const bits = cgrom[glyphOffset + y];
          let dst = pixelColBase + y * 320;

          pixels[dst++] = bits & 0x80 ? fg : bg;
          pixels[dst++] = bits & 0x40 ? fg : bg;
          pixels[dst++] = bits & 0x20 ? fg : bg;
          pixels[dst++] = bits & 0x10 ? fg : bg;
          pixels[dst++] = bits & 0x08 ? fg : bg;
          pixels[dst++] = bits & 0x04 ? fg : bg;
          pixels[dst++] = bits & 0x02 ? fg : bg;
          pixels[dst]   = bits & 0x01 ? fg : bg;
        }
      }
    }

    this.ctx.putImageData(this.imageData, 0, 0);
  }
}
