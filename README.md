# Atari 2600 — Four-Paddle Tester

A tiny Atari 2600 (VCS) program that reads **all four paddles at once** and shows
each as a colored vertical bar with its raw value in hex underneath. Handy as a
controller test cartridge — and as a worked example of two techniques that come
up constantly on the 2600.

![screenshot](docs/screenshot.png)

**Just want to run it?** Download the prebuilt ROM (`.a26`) from the
[latest release](https://github.com/alijani1/atari2600-4paddle-tester/releases/latest)
and open it in [Stella](https://stella-emu.github.io/) — no assembler needed.

---

## What you see

Four columns, left to right, one per paddle:

| Column | Paddle | Input  | Color  |
|--------|--------|--------|--------|
| 1      | 0      | INPT0  | red    |
| 2      | 1      | INPT1  | green  |
| 3      | 2      | INPT2  | blue   |
| 4      | 3      | INPT3  | yellow |

Each bar's height tracks its paddle's position, and the two-digit **hex value**
(`00`–`FC`) beneath it is the raw scanline count. Turn a paddle and its bar and
number move together.

Paddles are wired two-per-port: paddle 0/1 on the left port, paddle 2/3 on the
right port.

---

## The two techniques this demonstrates

### 1. Reading paddles at maximum range

An Atari paddle is just a potentiometer in an RC circuit. You read it by:

1. **Dumping** the capacitor — set bit 7 of `VBLANK` (`$82`).
2. **Releasing** it — clear bit 7 (`$02`). The cap now charges through the pot.
3. **Counting scanlines** until the input line `INPTx` bit 7 flips high. A
   higher pot resistance charges slower → a larger count.

The usual mistake is to count only during the 192 visible scanlines, which
clips resolution at both ends of the dial. This program counts over the
**entire frame** — vertical blank **+** visible **+** overscan, ~250 lines —
so the value spans roughly `$00`–`$FC` instead of `$00`–`$C0`. See
[`Count4`](src/paddle4.asm) and the three counting loops (`VbCount`, the inline
counter inside `BarLoop`, and `OsLoop`).

### 2. Four colors on the same scanline (flicker)

The TIA only has **three** independent foreground color registers (`COLUP0`,
`COLUP1`, `COLUPF`), so four differently-colored bars cannot coexist on one
scanline. The fix is the classic 2600 trick — **alternate frames**:

```
even frame -> draw paddles 0 & 2   (columns 1 & 3)
odd  frame -> draw paddles 1 & 3   (columns 2 & 4)
```

Two bars per frame means only two colors are needed per frame. Your eye fuses
the alternating pair into four steady columns, at the cost of a gentle ~30 Hz
flicker. All four paddles are still **read every frame** — only the *drawing*
alternates.

As a bonus, the hex strip reuses the same two players as **two copies each**
(`NUSIZ` "2 copies wide") and reloads `GRP0`/`GRP1` mid-scanline, so two sprites
draw all four digits.

---

## Build & run

You need [DASM](https://dasm-assembler.github.io/) and the
[Stella](https://stella-emu.github.io/) emulator (or real hardware).

### Windows (PowerShell)

A Windows `dasm.exe` and the `vcs.h` / `macro.h` headers are bundled, plus
helper scripts:

```powershell
# Build + launch in Stella
.\run.ps1

# Build only -> bin\paddle4.bin
.\build.ps1
```

`run.ps1` auto-detects Stella in the usual install locations; set
`$env:STELLA` to point at your `Stella.exe` if it can't find it.

In VS Code, **Ctrl+Shift+B** runs "Build + Run (Stella)".

### macOS / Linux (or your own DASM)

```sh
dasm src/paddle4.asm -Iinclude -f3 -obin/paddle4.bin
stella bin/paddle4.bin
```

The output is a 4 KB raw NTSC ROM.

> **Stella tip — paddle sensitivity.** When testing with Stella's emulated
> paddle, the **Analog Paddle: Sensitivity** setting controls how much of the
> range your input produces. Set it to **75–100%** — too low and the values are
> clipped, so you won't see the full `00`–`FC` sweep. (Options →
> Input/Controllers → Paddles.)

---

## Using real paddles & controllers

Want to drive this with actual Atari paddles instead of an emulated one? The
[**iCode Duo Ultimate**](https://www.icode.com) lets you use all your real Atari
controllers on a computer — paddles (including **4-player** mode), joysticks,
trackballs, keypads, driving controllers, and more. It also supports controllers
from other classic systems: ColecoVision, Intellivision, Vectrex, and Sega.

This tester was developed and verified against real Atari paddles through a Duo
Ultimate, which reports the full 0–255 range.

---

## Repository layout

```
src/paddle4.asm     the whole program (heavily commented)
include/            vcs.h + macro.h (TIA/RIOT equates and helper macros)
tools/dasm.exe      DASM assembler (Windows build)
build.ps1 run.ps1   build / build+run helpers
.vscode/tasks.json  VS Code build tasks
```

The single source file `src/paddle4.asm` is the interesting part and is
commented throughout, including the frame structure (VSYNC / VBLANK / visible /
overscan) and the cycle-timing notes.

---

## Notes & ideas

- **NTSC**, 262 scanlines. A PAL version would need the line counts retuned.
- Bar height is a simple `×3/4` scale of the raw count. A natural improvement is
  a per-paddle **lookup table** so each physical paddle can be calibrated and
  the mapping made exact.
- Possible follow-ups: a **jitter readout** (max−min of a stationary paddle over
  N frames), and support for **driving controllers** (which are gray-code
  quadrature encoders, read very differently from paddles).
- Raw RC paddle reads are inherently noisy — temperature, component tolerances,
  and worn pots all cause jitter. [*Demystifying Atari Paddle Jitter*](https://www.icode.com/demystifying-atari-paddle-jitter-how-the-icode-ultimate-adapter-delivers-the-smoothest-paddle-experience/)
  breaks down the causes and the filtering (spike rejection, moving average,
  hysteresis, auto-calibration) the Duo Ultimate uses to smooth it.

---

## License

[MIT](LICENSE).
