// src/pit8253.ts
interface PitChannel {
  reloadValue: number;
  counter: number;
  latchedValue: number | null;
  mode: number;
  rwMode: number;
  writePhase: 'LSB' | 'MSB';
  readPhase: 'LSB' | 'MSB';
  pendingLsb: number;
  running: boolean;
  out: boolean;
}

export class Pit8253 {
  private readonly channels: [PitChannel, PitChannel, PitChannel];
  private ch1Prescaler = 0; // 2MHz -> 31.25kHz (64 T-states per clock)

  // $E008 Control Register
  public soundGate = false;       // $E008 bit 0 (GATE0)
  public interruptEnabled = true; // $E008 bit 2 (INT mask)
  public irqPending = false;

  constructor() {
    this.channels = [
      this.createChannel(),
      this.createChannel(),
      this.createChannel(),
    ];
  }

  private createChannel(): PitChannel {
    return {
      reloadValue: 0,
      counter: 0,
      latchedValue: null,
      mode: 3,
      rwMode: 3,
      writePhase: 'LSB',
      readPhase: 'LSB',
      pendingLsb: 0,
      running: false,
      out: true,
    };
  }

  public readCounter(chIndex: 0 | 1 | 2): number {
    const ch = this.channels[chIndex];
    const val = ch.latchedValue !== null ? ch.latchedValue : ch.counter;

    if (ch.rwMode === 1) {
      ch.latchedValue = null;
      return val & 0xff;
    }
    if (ch.rwMode === 2) {
      ch.latchedValue = null;
      return (val >> 8) & 0xff;
    }
    if (ch.readPhase === 'LSB') {
      ch.readPhase = 'MSB';
      return val & 0xff;
    } else {
      ch.readPhase = 'LSB';
      ch.latchedValue = null;
      return (val >> 8) & 0xff;
    }
  }

  public writeCounter(chIndex: 0 | 1 | 2, value: number): void {
    const ch = this.channels[chIndex];
    const byte = value & 0xff;

    if (ch.rwMode === 1) {
      this.loadCounter(ch, byte);
    } else if (ch.rwMode === 2) {
      this.loadCounter(ch, byte << 8);
    } else {
      if (ch.writePhase === 'LSB') {
        ch.pendingLsb = byte;
        ch.writePhase = 'MSB';
      } else {
        this.loadCounter(ch, (byte << 8) | ch.pendingLsb);
        ch.writePhase = 'LSB';
      }
    }
  }

  private loadCounter(ch: PitChannel, value16: number): void {
    ch.reloadValue = value16 === 0 ? 0x10000 : value16;
    ch.counter = ch.reloadValue;
    ch.running = true;
    ch.out = ch.mode !== 0;
  }

  public writeControl(value: number): void {
    const sc = (value >> 6) & 0x03;
    if (sc === 3) return;

    const ch = this.channels[sc];
    const rl = (value >> 4) & 0x03;

    if (rl === 0) {
      if (ch.latchedValue === null) {
        ch.latchedValue = ch.counter & 0xffff;
      }
      return;
    }

    const mode = (value >> 1) & 0x07;
    ch.rwMode = rl;
    ch.mode = mode >= 6 ? mode - 4 : mode;
    ch.writePhase = 'LSB';
    ch.readPhase = 'LSB';
    ch.latchedValue = null;
    ch.running = false;
    ch.out = ch.mode !== 0;
  }

  public writePortE008(value: number): void {
    this.soundGate = (value & 0x01) !== 0;
    this.interruptEnabled = (value & 0x04) !== 0;
    if (!this.interruptEnabled) {
      this.irqPending = false;
    }
  }

  public tick(tStates: number): void {
    if (tStates <= 0) return;

    // CH0: Sound (2MHz clock, gated by $E008 bit 0)
    if (this.soundGate && this.channels[0].running) {
      this.stepChannel(this.channels[0], tStates);
    }

    // CH1 -> CH2 Cascade (31.25kHz = 1 clock per 64 T-states)
    this.ch1Prescaler += tStates;
    const ch1Ticks = Math.floor(this.ch1Prescaler / 64);
    if (ch1Ticks > 0) {
      this.ch1Prescaler %= 64;
      const ch1RisingEdges = this.stepChannel(this.channels[1], ch1Ticks);
      if (ch1RisingEdges > 0) {
        const ch2RisingEdges = this.stepChannel(this.channels[2], ch1RisingEdges);
        if (ch2RisingEdges > 0 && this.interruptEnabled) {
          this.irqPending = true;
        }
      }
    }
  }

  /**
   * Advances the channel by `clocks` ticks and returns the number of
   * rising edges (false -> true transitions) on OUT.
   */
  private stepChannel(ch: PitChannel, clocks: number): number {
    if (!ch.running || ch.reloadValue <= 0) return 0;

    let risingEdges = 0;
    let rem = clocks;

    while (rem > 0) {
      if (rem >= ch.counter) {
        rem -= ch.counter;
        if (ch.mode === 0) {
          if (!ch.out) risingEdges++;
          ch.counter = 0xffff;
          ch.out = true;
          ch.running = false;
          break;
        } else if (ch.mode === 2) {
          // Rate generator: OUT pulses Low for 1 clock at terminal count, then rises High
          ch.counter = ch.reloadValue;
          ch.out = true;
          risingEdges++;
        } else {
          // Mode 3 (Square wave) & others: toggles every half-period (or full period)
          ch.counter = ch.reloadValue;
          const prevOut = ch.out;
          ch.out = !ch.out;
          if (!prevOut && ch.out) {
            risingEdges++;
          }
        }
      } else {
        ch.counter -= rem;
        rem = 0;
      }
    }
    return risingEdges;
  }

  public getSoundFrequency(): number {
    const ch0 = this.channels[0];
    if (!this.soundGate || !ch0.running || ch0.reloadValue <= 0) {
      return 0;
    }
    // Mode 3 toggles twice per full cycle if reloadValue is half-period, or 2MHz / reloadValue
    return 2_000_000 / ch0.reloadValue;
  }
}
