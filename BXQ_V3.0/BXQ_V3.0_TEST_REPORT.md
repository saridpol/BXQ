# BXQ V3.0 — Test & Verification Report

> **Integrity Notice:** No backtest, forward-test, or live trading metrics have been fabricated. Only tests actually executed in this environment are marked complete; remaining tests require live/demo MT5 terminal or Strategy Tester execution using the reproducible checklist below.

## 1. Real Compiler Output (EXECUTED — PASS)

- **Compiler:** `C:\Program Files\MetaTrader 5\MetaEditor64.exe`
- **Target:** `d:\Antigravity\BXQ\BXQ_V3.0\BXQ_V.3.0.mq5` (including all 13 `Include\*.mqh` headers)
- **Command:** `MetaEditor64.exe /compile:"d:\Antigravity\BXQ\BXQ_V3.0\BXQ_V.3.0.mq5" /log:"<scratch>\v3_compile.log"`
- **Actual Result:**
  ```text
  : information: code generated
  Result: 0 errors, 0 warnings, 3102 ms elapsed, cpu='X64 Regular'
  ```
- **Binary Generated:** `d:\Antigravity\BXQ\BXQ_V3.0\BXQ_V.3.0.ex5` (`True`)

### Standalone Single-File Build (EXECUTED — PASS)
- **Target:** `d:\Antigravity\BXQ\MQL5\Experts\BXQ_V.3.0.mq5` (4,486 lines; standard `<Trade\Trade.mqh>` only)
- **Actual Result:**
  ```text
  : information: code generated
  Result: 0 errors, 0 warnings, 3450 ms elapsed, cpu='X64 Regular'
  ```
- **Binary Generated:** `d:\Antigravity\BXQ\MQL5\Experts\BXQ_V.3.0.ex5` (`True`)

## 2. Environment Capabilities & Disclosures

| Tool / Environment | Status | Notes |
| :--- | :---: | :--- |
| `MetaEditor64.exe` compiler | **Available** | Compiled cleanly (0 errors, 0 warnings) |
| MT5 Strategy Tester (headless/UI XAUUSD tick data) | **Not executed** | No verified XAUUSD historical tick quality dataset configured for automated run in this session |
| Demo broker live execution & disconnect simulation | **Not executed** | Requires user's MT5 demo account & broker connection |
| `BXQ_V.2.9.mq5` source audit | **Blocked / Missing** | File absent from repository (see `BXQ_V3.0_FIVE_VERSION_AUDIT.md` Section 9) |

## 3. Reproducible Manual Test Checklist (For User Demo & Strategy Tester)

### A. Strategy Tester — Core Logic & Backtesting
1. Copy `BXQ_V3.0/` into `<MT5 Data Folder>\MQL5\Experts\BXQ_V3.0\`.
2. Open **Strategy Tester (`Ctrl+R`)**, select `BXQ_V3.0\BXQ_V.3.0.ex5`, Symbol `XAUUSD` (or broker suffix), Timeframe `M5`, Modeling **`Every tick based on real ticks`**.
3. Run across separate **In-Sample** and **Out-of-Sample** windows covering trending, ranging, high-volatility, and news periods.
4. Record: Net Profit, Profit Factor, Win Rate, Max Equity Drawdown %, Recovery Factor, Average Trade, Max Floating Loss, Total Trades, Recovery Cycles, Equity Curve, Regime Breakdown.
5. Verify:
   - [ ] Initial BUY/SELL opens with broker SL (`2.0 ATR`) and TP (`2.0R`)
   - [ ] Partial TP closes `40%` at `+1.0R` and moves SL to `+0.10R` BE
   - [ ] Chandelier trail (`1.8 × ATR`, `12` bars) ratchets strictly one-way
   - [ ] Time-Stop executes after `5h`
   - [ ] Controlled Smart Recovery triggers max `1` time, lot `<= 50%` initial, keeps Hard SL active (never `0.0`)
   - [ ] Recovery rejected during strong opposing trend (`KER > 0.28` or `M15 ADX >= 26`)

### B. Equity Protection Simulation (Demo Account)
- [ ] DD `< 2.00%`: normal trading continues
- [ ] DD `>= 2.00%` Daily Equity DD: `dailyDDLock = true`, Emergency Close executes, pending cancelled, cycle stays locked
- [ ] DD `>= 2.00%` Account HWM DD: `accountDDLock = true`, stays locked across restart & next server day
- [ ] Manual reset requires `InpResetConfirmToken = "RESET_LOCK_V3"` + flag `true`
- [ ] Verify `CloseAllBXQ` behavior during market close / rejected execution (stays in `emergencyActive`, does NOT reset cycle)

### C. Restart Recovery Tests (Demo Account)
- [ ] Restart while initial position open — verify `cycleStartEquity`, `cyclePartialDone` (no duplicate 40% partial close!)
- [ ] Restart while recovery position open — verify `recoveryCount == 1` (no 2nd add!)
- [ ] Restart while `dailyDDLock` / `accountDDLock` active — verify locks remain active
- [ ] Restart while optional Swing Unwind active — verify stop/target/lot restored
- [ ] Restart while optional Debt Amortization active — verify `amortLastDealTicket` prevents double-counting

### D. Market Stress Tests
- [ ] High spread (> `InpMaxSpreadPts` or `Spread/ATR > 14%`) blocks entries
- [ ] Rollover window (`21:00–00:59` server time) blocks entries
- [ ] Large reopen gap (`>= 1.5 × ATR`) activates `gapCooldownUntil`
- [ ] High-impact USD news (`±30m`) sets `REGIME_NEWS_WINDOW`
- [ ] Pre-Break Flatten closes positions inside configured window
