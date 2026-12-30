# BXQ V3.0 — Recovery Engine Specification

BXQ V3.0 replaces the legacy unbounded 4-layer recovery system with a **strictly bounded, Risk-Manager-gated recovery architecture**.

## 1. Legacy Features Excluded (Archived in V2.5–V2.7)

| Legacy Feature | Status in V3.0 | Reason |
| :--- | :---: | :--- |
| Progressive / Unlimited ATR Grid | **Excluded** | Unbounded adverse exposure conflicts with 2% DD limit |
| Aggressive Martingale Lot Scaling | **Excluded** | Exponential drawdown acceleration |
| Automatic Partial Hedge | **Excluded** | Creates deadlocks and margin lock-ups |
| Lock-Breaker | **Excluded** | Unnecessary without legacy hedging deadlocks |
| `CycleSL = 0.0` (V2.7) | **Removed** | Leaves baskets with unlimited loss |
| SL Removal on Add (`V2.8 L2080/L2093`) | **Fixed** | Every recovery order retains mandatory broker Hard SL |

## 2. Active Recovery Engine A — Controlled Smart Recovery (`BXQ_SmartRecovery.mqh`)

Enabled by default in `BXQ_MODE_PRECISION_REC`:
- **Max additions:** `1` (`InpMaxRecoveryAdds = 1`)
- **Max lot:** `<= 50%` of initial lot (`InpMaxRecoveryLotRatio = 0.50`), further capped by `OrderCalcProfit()` risk calculation
- **Min spacing:** `1.8 × ATR(14) M5` (`InpRecoveryStepATR = 1.80`)
- **Mandatory conditions (ALL must pass):**
  1. Single-sided managed basket is active
  2. No hard lock / emergency state
  3. News, rollover, spread, volatility, and gap filters all pass
  4. `KER <= 0.28` (non-trending / mean-reverting environment)
  5. No strong trend against the basket (blocks if `STRONG_TREND` against OR `M15 ADX >= 26` against)
  6. `|Z-Score| >= 1.60` in the adverse direction
  7. Closed M5 reversal candle (`bullPin1`/bull close for BUY, `bearPin1`/bear close for SELL)
  8. Recovery cooldown (`180s`) elapsed
  9. **Unified Risk Manager approves** (`<= 0.25%` recovery budget, `<= 0.75%` total cycle risk)
- **Stop Loss:** Mandatory broker-side Hard SL (`1.6 × ATR M5` default) — **never `0.0`**.

## 3. Active Recovery Engine B — Smart Pairing (`BXQ_SmartRecovery.mqh`)

Retained selectively from V2.5/V2.6 with critical safety fixes:
1. Priority 1: **Opposite-side offset** (uses `CloseBy` only when `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING` AND `SYMBOL_ORDER_CLOSEBY` are true AND full smaller leg matches).
2. Priority 2: **Same-side worst-loser trim** (only if weighted average price genuinely improves within `2 * tickSize` tolerance — replacing V2.5 hardcoded `+0.05`).
3. **Failure-safe execution order:** closes the **loser slice FIRST** so if execution fails, the winning position is never sacrificed alone.
4. Verifies net profit exceeds `max(InpPairMinNetProfitUSD, InpPairMinNetProfitPct)` after commissions/swap/fees.

## 4. Optional Experimental Module C — Swing-Extreme Unwind (`BXQ_SwingUnwind.mqh`)

- **Default:** `InpEnableSwingUnwind = false` (**DISABLED**)
- Improvements over V2.6/V2.7:
  - Full state persistence (restart cannot strand a peeled position without its re-lock stop)
  - Hard `InpUnwindMaxAttempts` limit (default `2`) + cooldown (`240s`)
  - Strictly closed-M5 confirmation (`RSI`, `BB`, `KER`, `Z-Score`, pinbar/close)
  - Worst-case peel re-lock risk must pass Unified Risk Manager
  - Re-lock order attaches mandatory broker Hard SL
  - Clean emergency-abort clears state under any hard lock

## 5. Optional Experimental Module D — Debt Amortization (`BXQ_DebtAmort.mqh`)

- **Default:** `InpEnableDebtAmort = false` (**DISABLED**)
- Risk disclosure: Opening an additional micro-scalp position adds **real market risk**; it is **not guaranteed debt repayment**.
- Improvements over V2.6/V2.7:
  - Separate Magic Number (`InpMagicNumber + 1`), max `1` open position
  - Mandatory independent SL & TP
  - `OrderCalcProfit()` lot sizing — **zero `0.05` fallback lot**
  - Included in the **same** Unified Risk Manager budget and `InpMaxTotalLots`
  - Separate Gross vs Net P/L tracking via persisted `amortLastDealTicket` watermark (prevents restart double-counting)
  - Deal harvesting continues even when main basket is flat; hard locks immediately block new entries
