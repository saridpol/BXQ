# BXQ V3.0 — Risk Management Specification

> [!WARNING]
> **Critical Disclaimer:** The `2.00%` Daily Equity Drawdown limit, `2.00%` Account Peak-to-Valley Drawdown limit, and `0.75%` Maximum Planned Cycle Risk are **software trigger and design limits**, **NOT guarantees** of maximum realized loss. Market gaps, extreme slippage, illiquidity, spread widening, broker outages, or rejected close orders can cause realized loss to overshoot these triggers.

## 1. Core Risk Parameters (Defaults)

| Parameter | Default | Role |
| :--- | :---: | :--- |
| `InpInitRiskPct` | `0.25%` | Max planned risk for initial entry (of cycle starting equity) |
| `InpRecoveryRiskBudgetPct` | `0.25%` | Max planned risk for the 1 controlled recovery addition |
| `InpMaxCycleRiskPct` | `0.75%` | Hard cap on **combined** planned risk across main + recovery + unwind + amort + realized cycle losses |
| `InpDailyDDLimitPct` | `2.00%` | Daily Equity Drawdown hard lock trigger |
| `InpAccountDDLimitPct` | `2.00%` | Account Peak-to-Valley (HWM) Drawdown hard lock trigger |
| `InpMaxRecoveryAdds` | `1` | Max controlled recovery additions |
| `InpMaxConsecLosingCycles` | `3` | Consecutive losing cycles before cooldown (`30m`) |
| `InpMaxTotalLots` | `2.00` | Combined hard lot ceiling (main + recovery + amort) |
| `InpMinMarginLevelPct` | `300.0%` | Min margin level required before adding new exposure |
| `InpSlippageRiskPts` | `30 pts` | Slippage allowance added to planned risk calculations |

Hard equity limits cannot be disabled by entering `0.0` (sanitized back to `2.00%` in `BuildConfig()`).

## 2. Exact Sizing & Risk Formula (`BXQ_RiskManager.mqh`)

All sizing and risk approval uses MT5's **`OrderCalcProfit()`** and **`OrderCalcMargin()`** — **never** an arbitrary fixed fallback lot.

- For each open managed position:
  - Missing broker SL (`SL <= 0`) ⇒ snapshot marked `calculationValid = false` ⇒ **all new exposure blocked**.
  - `PlannedLoss = max(0, -OrderCalcProfit(entry, SL)) + max(0, -(swap + entryComm)) + slippageCost + extraCommRT`.
- For proposed new order:
  - `SafeLot` floored to broker `SYMBOL_VOLUME_STEP` using dynamic `volDigits`.
  - If `SafeLot < SYMBOL_VOLUME_MIN` OR verification `actualRisk > budget * 1.02` OR `OrderCalcProfit()` returns `false` ⇒ **trade is rejected**.
- Combined cycle check:
  - `remainingBudget = cycleMaxRiskUSD - (existingMainRisk + existingAmortRisk) - max(0, -cycleRealizedNetPnL)`.
  - Proposed order must satisfy:
    1. No hard locks active (`emergencyActive`, `dailyDDLock`, `accountDDLock`)
    2. `totalLots + newLot <= InpMaxTotalLots`
    3. `freeMargin >= requiredMargin * 1.10` and margin level `>= InpMinMarginLevelPct`
    4. Role budget (`0.25%` initial / `0.25%` recovery / `0.15%` amort)
    5. `proposedRisk <= remainingBudget`
    6. Remaining Daily `2.00%` DD headroom covers `currentDailyLoss + existingRisk + proposedRisk`.

## 3. Dual Independent Equity Protection (`BXQ_EquityProtection.mqh`)

### A. Daily Equity Drawdown
$$\text{DailyDD\%} = \frac{\text{DailyStartEquity} - \text{EvalEquity}}{\text{DailyStartEquity}} \times 100$$
- `DailyStartEquity` is captured at the broker-server trading day boundary and **persisted** across restarts.

### B. Account Peak-to-Valley Drawdown
$$\text{AccountDD\%} = \frac{\text{EquityHighWaterMark} - \text{EvalEquity}}{\text{EquityHighWaterMark}} \times 100$$
- `EquityHighWaterMark` ratchets upward only and **persists** across restarts.

### C. Scope Distinction
- `EQ_SCOPE_BXQ_ONLY` (default): `EvalEquity = ACCOUNT_BALANCE + BXQ managed floating P/L`. Protects BXQ exposure without closing unrelated manual/EA trades.
- `EQ_SCOPE_WHOLE_ACCOUNT`: `EvalEquity = ACCOUNT_EQUITY`. Non-BXQ positions are **never closed** unless `InpAllowCloseOtherOnEmerg = true` is explicitly configured.

### D. Authorized Manual Reset Procedure
To unlock after a hard lock:
1. Inspect broker account, journal logs, and root cause of the drawdown.
2. Confirm no unintended positions remain open.
3. Set `InpResetConfirmToken = "RESET_LOCK_V3"`.
4. Set `InpManualResetDailyLock = true` (and/or `InpManualResetAccountHWM = true`).
5. Once unlocked (verified in Journal & Dashboard), immediately set the reset flag(s) back to `false` and clear `InpResetConfirmToken`.
