# PWM Generator with Dead-Time Insertion: Specification

## Ports
| Port | Dir | Width | Description |
|---|---|---|---|
| clk | in | 1 | Clock |
| rst | in | 1 | Synchronous reset, active high |
| en | in | 1 | Enable. Low forces the safe state |
| duty | in | 8 | Duty cycle, latched at the start of each period |
| dead_time | in | 4 | Dead time in clock cycles (0 to 15), latched at the start of each period |
| pwm_hs | out | 1 | High-side gate drive |
| pwm_ls | out | 1 | Low-side gate drive |

## Behaviour
- Period is 256 clock cycles, set by a free-running 8-bit counter.
- raw = (counter < duty). Duty = duty/256, so 0 gives 0% and 255 gives 255/256 (about 99.6%). True 100% is not reachable.
- pwm_hs is high only after raw has been high for dead_time + 1 consecutive cycles. pwm_ls is the same using ~raw. Turn-off is immediate; turn-on is delayed.
- Safety: pwm_hs and pwm_ls are never high in the same cycle, including dead_time = 0.
- Short pulses: if an on-time is not longer than dead_time, that output stays low for the period.
- duty and dead_time are latched at the start of each period. Mid-period changes take effect next period.
- en low: both outputs low, counter held at 0.
- rst: both outputs low, counter at 0.

## Verification plan
| Feature | Check | Type |
|---|---|---|
| Period is 256 cycles | Edge-to-edge time vs reference model | Directed, assertion |
| Duty accuracy | High time equals duty for all 256 values | Directed sweep |
| No overlap | !(pwm_hs && pwm_ls) every cycle | Assertion |
| Dead-time gap | Gap between one output falling and the other rising equals dead_time | Directed, random |
| Edge cases | duty 0, 1, 254, 255; dead_time 0, 1, 15; dead_time >= on-time | Directed |
| Latching | Change duty and dead_time mid-period; no effect until next period | Directed |
| en and rst | Toggle mid-period; check safe state and recovery | Directed |
| Everything else | Cycle-accurate reference model compares both outputs every cycle | Random |

## Coverage goals
- Duty bins: 0, 1, middle, 254, 255
- Dead-time bins: 0, 1, middle, 15
- Swallowed-pulse case
- en or rst asserted mid-period
