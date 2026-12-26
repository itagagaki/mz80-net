export interface MatrixPos {
  row: number;
  bit: number;
  shift?: boolean;
}

// 1. Physical position-based (e.code) keys that can be unified (letters, numbers, control keys)
export const CODE_MAP: Record<string, MatrixPos> = {
  ShiftLeft: { row: 8, bit: 0 },
  ShiftRight: { row: 8, bit: 5 },
  ControlLeft: { row: 8, bit: 6 },
  Space: { row: 9, bit: 4 },
  Enter: { row: 9, bit: 0 },
  Backspace: { row: 9, bit: 7, shift: false }, // DEL
  Home: { row: 9, bit: 5 },      // HOME/CLR
  Delete: { row: 9, bit: 7 }, // DEL/INS
  Insert: { row: 9, bit: 7, shift: true }, // INS
  Escape: { row: 8, bit: 7 },    // BREAK
  ArrowRight: { row: 8, bit: 3, shift: false },
  ArrowLeft: { row: 8, bit: 3, shift: true },
  ArrowDown: { row: 9, bit: 2, shift: false },
  ArrowUp: { row: 9, bit: 2, shift: true },

  KeyA: { row: 2, bit: 7 }, KeyB: { row: 3, bit: 2 }, KeyC: { row: 3, bit: 4 },
  KeyD: { row: 2, bit: 5 }, KeyE: { row: 1, bit: 5 }, KeyF: { row: 2, bit: 3 },
  KeyG: { row: 2, bit: 4 }, KeyH: { row: 2, bit: 2 }, KeyI: { row: 1, bit: 0 },
  KeyJ: { row: 2, bit: 1 }, KeyK: { row: 2, bit: 0 }, KeyL: { row: 5, bit: 7 },
  KeyM: { row: 3, bit: 0 }, KeyN: { row: 3, bit: 1 }, KeyO: { row: 4, bit: 7 },
  KeyP: { row: 4, bit: 6 }, KeyQ: { row: 1, bit: 7 }, KeyR: { row: 1, bit: 4 },
  KeyS: { row: 2, bit: 6 }, KeyT: { row: 1, bit: 3 }, KeyU: { row: 1, bit: 1 },
  KeyV: { row: 3, bit: 3 }, KeyW: { row: 1, bit: 6 }, KeyX: { row: 3, bit: 5 },
  KeyY: { row: 1, bit: 2 }, KeyZ: { row: 3, bit: 6 },

  Digit1: { row: 0, bit: 7 }, Digit2: { row: 0, bit: 6 }, Digit3: { row: 0, bit: 5 },
  Digit4: { row: 0, bit: 4 }, Digit5: { row: 0, bit: 3 }, Digit6: { row: 0, bit: 2 },
  Digit7: { row: 0, bit: 1 }, Digit8: { row: 0, bit: 0 }, Digit9: { row: 4, bit: 3 },
  Digit0: { row: 4, bit: 2 },
};

// 2. Logical character-based (e.key) symbol map to absorb differences between JIS / US layouts
export const CHAR_MAP: Record<string, MatrixPos> = {
  '!': { row: 0, bit: 7, shift: true },
  '"': { row: 0, bit: 6, shift: true },
  '#': { row: 0, bit: 5, shift: true },
  '$': { row: 0, bit: 4, shift: true },
  '%': { row: 0, bit: 3, shift: true },
  '&': { row: 0, bit: 2, shift: true },
  "'": { row: 0, bit: 1, shift: true },
  '(': { row: 0, bit: 0, shift: true },
  ')': { row: 4, bit: 3, shift: true },
  '-': { row: 4, bit: 1, shift: false },
  '=': { row: 4, bit: 0, shift: false },
  '^': { row: 4, bit: 5, shift: false },
  '@': { row: 4, bit: 4, shift: false },
  '[': { row: 5, bit: 4, shift: false },
  ']': { row: 6, bit: 4, shift: false },
  ';': { row: 5, bit: 6, shift: false },
  '+': { row: 5, bit: 6, shift: true },
  ':': { row: 5, bit: 5, shift: false },
  '*': { row: 5, bit: 5, shift: true },
  ',': { row: 6, bit: 7, shift: false },
  '<': { row: 6, bit: 7, shift: true },
  '.': { row: 6, bit: 6, shift: false },
  '>': { row: 6, bit: 6, shift: true },
  '/': { row: 6, bit: 5, shift: false },
  '?': { row: 6, bit: 5, shift: true },
  '\\': { row: 1, bit: 2, shift: true },
};
