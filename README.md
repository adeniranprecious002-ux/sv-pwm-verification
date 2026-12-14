# SystemVerilog PWM Generator with Dead-Time Insertion: Design and Verification

A small, fully verified PWM generator of the kind used to drive a half-bridge in a power stage, built to practise spec-driven verification: write the spec, write a verification plan, build a self-checking testbench with an independent reference model, and prove the testbench can catch bugs.

## Contents
| Folder | What it is |
|---|---|
| `counter/` | Warm-up: 4-bit counter with a self-checking testbench |
| `pwm/` | PWM generator: `SPEC.md`, `pwm_gen.sv` (RTL), `tb_pwm.sv` (testbench) |

## The design
- 8-bit duty input, 256-cycle period
- 4-bit configurable dead time (0 to 15 clock cycles)
- Complementary outputs `pwm_hs` / `pwm_ls`, never high together
- `duty` and `dead_time` are latched at the start of each period, so a mid-period change cannot glitch the outputs
- `en` low or `rst` high forces both outputs low
- Documented limits: a pulse no longer than the dead time is swallowed, and true 100% duty is not reachable (maximum is 255/256)

The full behaviour and the verification plan are in [`pwm/SPEC.md`](pwm/SPEC.md).

![Dead-time gap](pwm/dead_time_waveform.png)

*duty = 128, dead_time = 2: two clock cycles between `pwm_hs` falling and `pwm_ls` rising, with both outputs low in between.*

## Verification approach
- **Reference model:** the testbench contains a cycle-accurate model written differently from the RTL (it keeps a history of the raw signal and ANDs the last `dead_time + 1` samples), so the two are not copies of each other.
- **Checks on every cycle:** DUT outputs vs. model, plus the safety property that both outputs are never high together.
- **Independent count check from the spec:** over one period, `pwm_hs` is high for `duty - dead_time` cycles (or 0), and `pwm_ls` for `256 - duty - dead_time` cycles (or 0).
- **Directed tests:** `en`/`rst` toggled mid-period; a sweep of all 256 duty values; edge cases (duty 0, 1, 254, 255 against dead_time 0, 1, 15); dead_time at or above the on-time.
- **Random test:** 30,000 cycles with duty, dead_time, `en` and `rst` changed at random, including mid-period.
- **Functional coverage:** duty bins (0, 1, middle, 254, 255), dead-time bins (0, 1, middle, 15), swallowed pulses, `en`/`rst` mid-period. The testbench fails if any bin is never hit.

## Does the testbench actually catch bugs?
A passing testbench only means something if it can fail. I injected five bugs into the RTL, one at a time, and each was caught:

| Injected bug | Result |
|---|---|
| Dead time off by one | FAIL |
| No dead time on the low-side output | FAIL |
| `duty` not latched at the period start | FAIL |
| Period of 255 cycles instead of 256 | FAIL |
| Outputs not cleared when `en` goes low | FAIL |

The unmodified design passes: about 263,000 cycles checked, no mismatches, all coverage bins hit.

## Running it
Requires [Icarus Verilog](https://steveicarus.github.io/iverilog/) 12 and, optionally, GTKWave:
```
cd pwm
iverilog -g2012 -Wall -o sim pwm_gen.sv tb_pwm.sv
vvp sim
gtkwave dump.vcd
```
The last line of the output should read `PASS`.

## Limitations and next steps
- The testbench is plain SystemVerilog with directed and constrained-random stimulus, not UVM.
- Verification is at RTL level in simulation only; there is no gate-level or formal check.
- Possible next steps: reimplement the testbench in UVM, add SystemVerilog assertions for the spec properties, add a Simulink behavioural model and compare it against the RTL, and try formal verification of the no-overlap property.

## Author
Precious Adeniran: MSECE, Carnegie Mellon University Africa
