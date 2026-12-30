# Changelog — BXQ V3.0

All notable changes for **BXQ V3.0 (Hybrid Quant + Controlled Smart Recovery)** are documented here.
All original source versions (`MQL5/Experts/BXQ*.mq5`) remain preserved and unmodified.

---

## [3.0.0] - 2026-12-30 (`BXQ_V3.0/BXQ_V.3.0.mq5`)

### Architecture (Modular Redesign)
- Rebuilt as a modular 13-header architecture inside `BXQ_V3.0/Include/` plus thin orchestrator `BXQ_V.3.0.mq5`.
- Removed 25-second synchronous AI `WebRequest()` calls from the trading/protection execution loop to eliminate main-thread blocking stalls.
- Explicitly documented that `BXQ_V.2.9.mq5` was absent from the repository; V3.0 integrates audited V2.5–V2.8 sources with the V3.0 Master Specification requirements (including Closed-M5 signal, strict wick-rejected SMC sweep, Z-Score reversion, Spread/ATR gate, max daily entries, pre-break flatten, reopen gap protection, 2.0 ATR SL, partial TP, Chandelier trailing, and time-stop).

### Added — Capital Protection & Execution Reliability
- **Dual Hard Equity Protection (`BXQ_EquityProtection.mqh`):**
  - Persistent **Daily Equity Drawdown Lock (`2.00%`)** anchored to broker-server trading day boundary (tracks floating equity, fixing V2.5–V2.8 closed-only bug).
  - Persistent **Account Peak-to-Valley Drawdown Lock (`2.00%`)** anchored to Equity High-Water Mark.
  - Emergency Close State Machine: blocks all new/recovery/unwind/amort entries, cancels managed pending orders, closes managed positions, verifies zero remain via re-enumeration, retries with bounded logging, and requires authorized manual reset token (`RESET_LOCK_V3`).
  - Explicit `EQ_SCOPE_BXQ_ONLY` vs `EQ_SCOPE_WHOLE_ACCOUNT` toggle (never closes other systems unless explicitly enabled).
- **Single-Authority Unified Risk Manager (`BXQ_RiskManager.mqh`):**
  - Exclusively uses `OrderCalcProfit()` and `OrderCalcMargin()`.
  - **Zero arbitrary fallback lots** — rejects trades if risk calculation fails.
  - Accounts for existing main, recovery, unwind, and amortization positions + slippage/commission/spread estimates + realized cycle loss drag.
  - Defaults: `0.25%` initial risk, `0.25%` recovery budget, `0.75%` max planned cycle risk.
- **Verified Execution Layer (`BXQ_Execution.mqh`):**
  - Checks `CTrade` boolean return, `ResultRetcode()`, `ResultDeal()`, `ResultOrder()`, actual executed volume, remaining volume, slippage, StopsLevel/FreezeLevel, filling mode, and trade mode.
  - `CloseAllBXQ()` re-enumerates positions after every attempt and returns `true` only when confirmed `0` managed positions remain.
  - Blocks accidental SL clearing to `0.0`.
- **Versioned Atomic State Store (`BXQ_StateStore.mqh`):**
  - Keyed by `AccountLogin + Symbol + MagicNumber` in `FILE_COMMON\BXQ_V3\`.
  - Atomic write-to-temp + `FileMove` swap with `END_MARKER` validation.
  - Startup reconciliation against live broker positions and deals.
- **Dynamic XAUUSD / Multi-Broker Compatibility (`BXQ_SymbolCompat.mqh`):**
  - Dynamic `volDigits` from `SYMBOL_VOLUME_STEP` (fixes hardcoded `NormalizeDouble(out, 2)`).
  - Supports Hedging & Netting detection and verifies `SYMBOL_ORDER_CLOSEBY` only on Hedging accounts.

### Added / Refactored — Strategy, Position Management & Recovery
- **Validated Market Analysis (`BXQ_MarketAnalysis.mqh`):**
  - All 18 active indicator handles checked against `INVALID_HANDLE`; every `CopyBuffer()` validated (removed 5 unused handles & silent `0.0` fallback).
  - Strictly closed M5 (`shift=1`) core signals with `KER`, `Z-Score`, `M15` 20-bar S/R, and strict wick-rejected `SMC_SWEEP`.
- **Regime Classifier & 6-Strategy Hybrid Entry (`BXQ_RegimeAndEntry.mqh`):**
  - Explicit priority: `DEFENSE` -> `SMC_SWEEP` -> `VOL_BREAKOUT` -> `TREND_PULLBACK` -> `EMA_MOMENTUM` -> `BB_REVERSION`.
  - Fixed rollover wraparound bug (now blocks hour 23 properly).
  - Added Max Daily Entries (`12`), Pre-Break Flatten (optional), Reopen Gap Protection (`1.5x ATR`), and cycle-based consecutive-loss guard (`3` cycles / `30m`).
- **Precision Position Management (`BXQ_PositionManager.mqh`):**
  - Single coherent decision per event with strict precedence: Hard Basket SL -> Basket TP -> Pre-Break Flatten -> Time Stop (`5h`) -> Partial TP (`40% @ 1.0R`, persisted) -> Breakeven (`+0.10R`) -> Chandelier (`1.8x ATR`, `12` bars).
- **Controlled Smart Recovery & Smart Pairing (`BXQ_SmartRecovery.mqh`):**
  - Max **1** recovery add, max **50%** of initial lot, min `1.8x ATR` spacing, `KER <= 0.28`, `|Z| >= 1.60`, closed-M5 reversal, **keeps Hard Broker SL active** (fixes V2.8 `SL=0` bug).
  - Smart Pairing checks loser slice close **first** (prevents sacrificing winner alone), uses dynamic `tickSize` tolerance (removes hardcoded `+0.05`), and checks `CloseBy` capability.
- **Optional Experimental Modules (DISABLED by default):**
  - `BXQ_SwingUnwind.mqh` — persisted state, max attempts, cooldown, Risk-Manager gated, emergency abort.
  - `BXQ_DebtAmort.mqh` — separate magic, max 1 open, `OrderCalcProfit()` sizing, persisted deal watermark (no restart double-counting), unified risk budget.
- **Upper-Right Throttled Dashboard (`BXQ_Dashboard.mqh`):**
  - In-place object updates covering Account, Risk, Trading, Recovery, Protection, and Execution panels.
- **Safety Default Changes:**
  - `InpManageManualPos` changed from `true` to **`false`**.
  - Legacy progressive grid, martingale, auto partial hedge, and lock-breaker **excluded** from active V3.0 execution.

### Verified Build
- **Modular build (`BXQ_V3.0/BXQ_V.3.0.mq5`):** Compiled cleanly with `MetaEditor64.exe` — **`Result: 0 errors, 0 warnings, 3102 ms elapsed, cpu='X64 Regular'`**.
- **Standalone single-file build (`MQL5/Experts/BXQ_V.3.0.mq5`, 4,486 lines):** Compiled cleanly with `MetaEditor64.exe` — **`Result: 0 errors, 0 warnings, 3450 ms elapsed, cpu='X64 Regular'`**. Zero custom `.mqh` dependencies required.
