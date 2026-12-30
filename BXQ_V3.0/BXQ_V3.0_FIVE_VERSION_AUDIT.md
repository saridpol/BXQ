# BXQ V3.0 — Five-Version Forensic Source Code Audit & Migration Plan

> **Audit Scope:** `BXQ_V.2.5.mq5`, `BXQ_V.2.6.mq5`, `BXQ_V.2.7.mq5`, `BXQ_V.2.8.mq5`, and `BXQ_V.2.9.mq5`  
> **Repository:** `https://github.com/saridpol/BXQ.git` (branch `main`, commit `b4ee2d730d01e2125cd04093a608f3676b4da1c8`)  
> **Workspace:** `d:\Antigravity\BXQ`  
> **V3.0 Working Directory:** `d:\Antigravity\BXQ\BXQ_V3.0\` (all original files in `MQL5\Experts\` left untouched)  
> **Audit Date:** 2026-12-30  
> **Tooling Verified:** `MetaEditor64.exe` found at `C:\Program Files\MetaTrader 5\MetaEditor64.exe`; Python 3.11.9; Git 2.56.1.windows.1  

> [!CAUTION]
> **Critical Missing Source File Disclosure (`BXQ_V.2.9.mq5`)**  
> `BXQ_V.2.9.mq5` is **NOT present** in the repository (`MQL5/Experts/`), any git branch, tag, commit, or remote ref (`git ls-remote origin` returns only `refs/heads/main -> b4ee2d7`). A full-repo text search for `2.9` returned **zero matches**.  
> Likewise, `BXQ_V3.0_Antigravity_Master_Prompt.md` is not stored as a file in the repository (the specification was provided directly in the user request).  
> **No V2.9 implementation details have been fabricated.** Section 10 documents the exact V2.9 audit checklist to be completed immediately once `BXQ_V.2.9.mq5` is supplied, and Phase 2+ coding is held at this audit gate until the user reviews this audit and decides whether to supply `BXQ_V.2.9.mq5` or proceed using `BXQ_V.2.8.mq5` + the V3.0 specification.

---

## 1. Executive Summary & Source Inventory

All audited files are **standalone single-file Expert Advisors** with **no custom `.mqh` files** in the repository. Their sole include dependency is MT5's standard library `#include <Trade\Trade.mqh>`.

| File | Version | Lines | Size (bytes) | Enums | Structs | Inputs | Functions | Primary Focus | Audit Status |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- | :---: |
| `MQL5/Experts/BXQ_V.2.5.mq5` | `2.50` | 2,898 | 123,643 | 2 | 5 | 53 | 61 | Anti-Deadlock Recovery (Smart Trim + Partial Hedge + Lock-Breaker + Hard Cycle SL) | Audited |
| `MQL5/Experts/BXQ_V.2.6.mq5` | `2.60` | 3,384 | 145,200 | 2 | 5 | 60 | 71 | 4-Layer Recovery (+ Swing-Extreme Unwind + Debt Amortization + `CloseBy`) | Audited |
| `MQL5/Experts/BXQ_V.2.7.mq5` | `2.70` | 3,490 | 149,634 | 2 | 5 | 62 | 72 | Zero-Loss Velocity Recovery (+ Early Offset BE/TSL + HTF Guard + `CycleSL=0`) | Audited |
| `MQL5/Experts/BXQ_V.2.8.mq5` | `2.80` | 2,607 | 112,152 | 2 | 4 | 61 | 61 | Positive-Expectancy Quant Engine (Closed-M5, KER, Z-Score, Kelly, Chandelier, Micro-Rec) | Audited |
| `BXQ_V.2.9.mq5` | `2.90` | — | — | — | — | — | — | Closed-M5, Strict Wick SMC Sweep, Pre-Break Flatten, Gap Protect, 2 ATR SL | **MISSING** |

### Top Critical Defects Found Across V2.5–V2.8

1. **Zero `OrderCalcProfit()` / `OrderCalcMargin()` risk validation** in all four versions — lot sizing uses `tickVal / tickSz` approximation and **hardcoded fallback formulas** when symbol tick specs fail (`V2.5–V2.7` `ComputeEntryLot`, `V2.6–V2.7` `ManageDebtAmortization` `0.05` lot, `V2.8` `ComputeEntryLotForSL`).
2. **Zero execution verification** — `ResultRetcode()`, `ResultDeal()`, `ResultOrder()`, actual filled volume, and retry logic are **absent across all four versions**. `CloseAllBXQ()` return value is **ignored by every caller**, and `ResetCycleState()` runs unconditionally even if positions remain open.
3. **No Account Peak-to-Valley Drawdown (HWM) protection and no floating Daily Equity Drawdown protection** — `dailyLossHit` checks only **realized closed deals** (`g_cf.todayPnL`), allowing catastrophic open floating drawdowns.
4. **No persistent trading state** — zero `GlobalVariable` usage; only `bxq_ai_quota_v1.txt` (AI API quota) is persisted via `FileOpen`. Restarting MT5 loses `g_cycleBaseBal`, `g_unwindActive` (leaving peeled basket naked without re-lock stop), `g_amortBankUSD`, `g_seenAmortDeals[64]`, `g_cyclePartialDone` (can trigger duplicate 50% partial closes in V2.8), and `g_lossCooldownUntil`.
5. **Unbounded risk regressions in V2.6/V2.7**: `InpCycleStopLossPct = 0.0` in V2.7 disables Cycle SL completely; `AmortMagic` (`InpMagicNumber + 1`) bypasses `IsManagedPos()` and `InpMaxTotalLots`; `CloseAllAmortPositions()` is omitted on `CASHFLOW`, `REC_EXIT`, `TRAIL_CF_CLOSE`, and `TIME_ESCAPE`.
6. **Hard SL removal in V2.8 `MODE_FAST_RECOVERY`**: when the first micro-recovery add opens (`L2080`, `L2093`), `g_trade.PositionModify(tk, 0.0, 0.0)` **wipes out broker-side Stop Loss and Take Profit** on all open positions.
7. **25-second synchronous `WebRequest()` blocking** (`L1099` in V2.8; identical pattern in V2.5–V2.7) freezes `OnTick()`/`OnTimer()` — delaying SL trailing, equity protection, and emergency close during news/volatility spikes.
8. **Intrabar repainting in V2.5–V2.7**: `AnalyzeMarketBrain()` evaluates all indicators and M5 OHLC at `Shift 0` (fixed to `Shift 1` in V2.8).
9. **Manual trade hijacking by default**: `InpManageManualPos = true` across V2.5–V2.8 sweeps `magic == 0` manual positions into EA cycles, SL mods, trims, and `CloseAllBXQ()`.

---

## 2. Dependency Map & Architecture Overview

```mermaid
flowchart TD
    MT5["MetaTrader 5 Terminal"] --> STD["#include <Trade/Trade.mqh>"]
    MT5 --> CAL["Native MT5 Calendar API<br/>(CalendarValueHistory)"]
    MT5 --> NET["WebRequest API<br/>(Gemini / Groq / OpenRouter / Telegram)"]
    MT5 --> FS["Common\\Files\\bxq_ai_quota_v1.txt<br/>(AI Quota Only)"]

    subgraph EA["Standalone Single-File EA (BXQ_V.2.5 - V.2.8)"]
        INIT["OnInit() / OnDeinit()<br/>23-31 Indicator Handles<br/>(No INVALID_HANDLE checks)"]
        LOOP["OnTick() & OnTimer(1000ms)<br/>-> ProcessBXQ()"]
        BRAIN["AnalyzeMarketBrain()<br/>M1 / M5 / M15 / H1 + Adaptive SL"]
        AI["QueryGeminiBrain() / InitAPIPool()<br/>Synchronous 25s Blocking HTTP"]
        NEWS["UpdateNewsFilter()<br/>USD High-Impact ±30m"]
        EXEC["OpenBXQOrder* / ClosePartialTicketBXQ<br/>CloseTicketBXQ / CloseAllBXQ"]
        REC25["V2.5-V2.7 Recovery:<br/>Grid + Hedge + Smart Trim + Lock-Breaker"]
        REC26["V2.6-V2.7 Extra Layers:<br/>Swing Unwind + Debt Amort (Magic+1)"]
        POS28["V2.8 Quant Manager:<br/>Precision R + Chandelier + Micro-Rec"]
        UI["UpdateDashboard() + OnChartEvent()<br/>Chart Objects (PFX)"]
    end

    STD --> EXEC
    CAL --> NEWS
    NET --> AI
    FS --> AI
    INIT --> LOOP
    LOOP --> BRAIN
    LOOP --> NEWS
    LOOP --> AI
    LOOP --> REC25
    LOOP --> REC26
    LOOP --> POS28
    REC25 --> EXEC
    REC26 --> EXEC
    POS28 --> EXEC
    LOOP --> UI
```

### Unused Indicator Handles & Dead Code Discovered

| Version | Declared / Initialized / Released Handles | Never Read in Logic (`<= 3` references) | Other Dead Code / Unused State |
| :--- | :---: | :--- | :--- |
| V2.5 | 23 handles (31 `g_h*` globals incl. non-handles) | `g_hBb_M1`, `g_hEma200_H1`, `g_hEma50_M15`, `g_hRsi_M15` | — |
| V2.6 | 23 handles | `g_hBb_M1`, `g_hEma200_H1`, `g_hEma50_M15`, `g_hRsi_M15` | `g_hedgeHarvestCnt` written but never read for gating |
| V2.7 | 23 handles | `g_hBb_M1`, `g_hEma200_H1`, `g_hEma50_M15`, `g_hRsi_M15` | `g_hedgeHarvestCnt` |
| V2.8 | 23 handles | `g_hBb_M1`, `g_hEma200_H1`, `g_hEma50_M15`, `g_hRsi_M15`, `g_hStoch_M1` | `ComputeAdaptiveSLProfile()` called at `L1741` but `ManageBreakevenAndTrailing()` removed; `g_hedgeActive` never set `true` |

---

## 3. Complete Function & Module Matrix (V2.5 – V2.8)

| Module / Function | V2.5 | V2.6 | V2.7 | V2.8 | V2.9 | V3.0 Disposition |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **Core Utilities** | | | | | | |
| `SafeComment` | L267–270 | L300–303 | L303–306 | L278–281 | — | **Retain** |
| `NormalizeLot` | L272–283 | L305–316 | L308–319 | L283–294 | — | **Refactor** (dynamic volume digits from `SYMBOL_VOLUME_STEP`) |
| `ComputeCycleTargetUSD` | L285–289 | L318–322 | L321–325 | L296–300 | — | **Refactor** (equity-based & Risk Manager aligned) |
| `ComputeRecoveryExitUSD` | L291–295 | L324–328 | L327–331 | — | — | **Refactor** (account for costs & net cycle P/L) |
| `ComputeEffectiveCycleTargetUSD` | L297–304 | L330–337 | L333–340 | — | — | **Refactor** |
| `ComputeProgressiveGridStep` | L306–313 | L339–346 | L342–349 | — | — | **Reject** (legacy grid disabled in V3.0) |
| `IsHedgeComment` | L315–318 | L348–351 | L351–354 | — | — | **Archive** (legacy hedge disabled) |
| `ResetCycleState` | L320–343 | L353–383 | L356–386 | L302–320 | — | **Rewrite** (guard: never reset while managed positions remain open) |
| `ComputeCycleTrailUSD` | L345–350 | L427–432 | L430–435 | L498–503 | — | **Refactor** |
| `ComputeDailyGoalUSD` | L352–356 | L434–438 | L437–441 | L505–509 | — | **Retain** (optional informational target) |
| `ComputeEntryLot` | L358–375 | L440–457 | L443–460 | — | — | **Reject / Replace** (use `OrderCalcProfit()`, zero fallback lot) |
| `Buf` | L377–383 | L459–465 | L462–468 | L511–517 | — | **Rewrite** (return `bool` success + `CopyBuffer` validation, no silent `0.0`) |
| `GetMarketSession` | L385–397 | L467–479 | L470–482 | L519–531 | — | **Retain** |
| `MakeBar` | L399–407 | L481–489 | L484–492 | L533–541 | — | **Retain** |
| **Basket & Stats** | | | | | | |
| `IsManagedPos` | L412–418 | L494–500 | L497–503 | L546–552 | — | **Refactor** (default `InpManageManualPos = false`, support netting notes) |
| `EstimateProfitAtPrice` | L420–427 | L502–509 | L505–512 | L554–561 | — | **Rewrite** (replace with `OrderCalcProfit()`) |
| `InspectBasket` | L429–484 | L511–566 | L514–569 | L563–618 | — | **Refactor** (include comm/fee/swap, amortized exposure, dynamic lot digits) |
| `RefreshCashflowStats` | L486–520 | L568–602 | L571–605 | L620–654 | — | **Refactor** (filter by Magic & account, add `DEAL_FEE`) |
| `GetSelectedPositionNetPnL` | L1641–1664 | L2105–2128 | L2207–2230 | L1821–1842 | — | **Retain & Refactor** (include `DEAL_FEE`, out/partial scaling) |
| **V2.8 Quant Helpers** | | | | | | |
| `ComputeKER_M5` | — | — | — | L323–338 | — | **Retain** (validate closed bars 1..period+1) |
| `ComputeZScore_M5` | — | — | — | L341–361 | — | **Retain** (validate bar availability) |
| `IsRolloverOrBadSession` | — | — | — | L364–373 | — | **Refactor** (fix wraparound bug skipping hour 23) |
| `ComputeFractionalKellyRiskPct` | — | — | — | L376–434 | — | **Refactor** (group by position/cycle, not partial deal; cap at V3.0 max risk) |
| `UpdateConsecLossGuard` | — | — | — | L437–477 | — | **Rewrite** (cycle-based, persist cooldown, remove `-$1` magic threshold) |
| `ComputeEntryLotForSL` | — | — | — | L479–496 | — | **Rewrite** (`OrderCalcProfit()`, equity-based, reject on failure) |
| **Adaptive BE/TSL & Precision R** | | | | | | |
| `ComputeAdaptiveSLProfile` | L525–578 | L607–660 | L610–663 | L659–712 | — | **Refactor** (optional reference profile; remove dead call when unused) |
| `ManageBreakevenAndTrailing` | L580–703 | L662–785 | L665–788 | L714–837 | — | **Refactor** (check `ResultRetcode()`, coordinate precedence with Chandelier) |
| `ComputeChandelierSL` | — | — | — | L1845–1861 | — | **Retain & Refactor** (validate bars & stops/freeze level) |
| `ManagePrecisionRPosition` | — | — | — | L1898–2005 | — | **Retain & Refactor** (V3.0 defaults: 2.0 ATR SL, 2.0R TP, 40% @ 1.0R, +0.10R BE, 1.8×12 Chandelier, 5h time-stop) |
| **Market Brain & News** | | | | | | |
| `MatchNewsCurrency` | L1338–1350 | L1420–1432 | L1423–1435 | L1472–1484 | — | **Retain** |
| `UpdateNewsFilter` | L1352–1406 | L1434–1488 | L1437–1491 | L1486–1540 | — | **Retain & Harden** (handle `CalendarValueHistory` errors/empty arrays) |
| `AnalyzeMarketBrain` | L1411–1547 | L1493–1629 | L1496–1648 | L1545–1743 | — | **Rewrite** (V2.8 closed-M5 base + explicit 6-strategy priority + indicator error gating) |
| **Execution** | | | | | | |
| `OpenBXQOrder` | L1552–1565 | L1634–1647 | L1653–1666 | — | — | **Reject** (opens with `SL=0, TP=0`) |
| `OpenBXQOrderSLTP` | — | — | — | L1748–1763 | — | **Rewrite** (validate retcode/deal/order/fill/stops/margin/risk) |
| `ClosePartialTicketBXQ` | L1567–1600 | L1649–1682 | L1668–1701 | L1765–1794 | — | **Rewrite** (bounded retry, check filled vs remaining volume, dynamic filling mode) |
| `CloseTicketBXQ` | L1602–1606 | L1684–1688 | L1703–1707 | L1796–1800 | — | **Rewrite** (check retcode/residual, bounded retry) |
| `CloseAllBXQ` | L1608–1625 | L2072–2089 | L2174–2191 | L1802–1819 | — | **Rewrite** (re-enumerate after every attempt, verify 0 managed left, return `false` otherwise) |
| `SupportsCloseBy` | — | L397–401 | L400–404 | — | — | **Retain** (also verify `ACCOUNT_MARGIN_MODE_RETAIL_HEDGING`) |
| **Recovery Engines** | | | | | | |
| `ShaveWorstLoserWithBudget` | L1667–1729 | L2131–2193 | L2233–2295 | — | — | **Refactor** (verify net P/L & risk improvement before/after trim) |
| `SameSideTrimImprovesAvg` | inside pairing | inside pairing | inside pairing | — | — | **Refactor** (replace hardcoded `+0.05` tolerance with `_Point`/tick-based check) |
| `ManageSmartOrderPairing` | L1760–1894 | L2224–2358 | L2326–2460 | — | — | **Refactor** (check execution pair atomically, verify remaining risk) |
| `ManageHedgeUnwind` | L1971–2113 | L2435–2577 | L2537–2682 | — | — | **Reject / Archive** (legacy hedge disabled by default) |
| `ManageLockBreaker` | L2116–2180 | L2580–2644 | L2685–2749 | — | — | **Reject / Archive** (legacy deadlock breaker) |
| `ManageSwingExtremeUnwind` | — | L1714–1920 | L1733–1939 | — | — | **Rewrite (Optional, OFF by default)** (add Risk Mgr gate, persistence, max attempts, re-lock verification) |
| `AmortMagic` / `IsAmortPos` / `CountOpenAmortPositions` / `HasSeenAmortDeal` / `MarkSeenAmortDeal` | — | L385–425 | L388–428 | — | — | **Rewrite (Optional, OFF by default)** (persist deal IDs & bank; include in Unified Risk Budget) |
| `CloseAllAmortPositions` | — | L1690–1707 | L1709–1726 | — | — | **Rewrite** (call during emergency close & verify 0 left) |
| `ManageAmortBreakevenAndTrailing` | — | — | L1946–2009 | — | — | **Refactor** (must run even if main `b.count == 0` when amort pos open) |
| `HarvestAmortDealsAndRetireDebt` | — | L1927–2020 | L2011–2120 | — | — | **Rewrite** (fix `okB || okS` partial-failure unhedge bug, track gross/net separately) |
| `ManageDebtAmortization` | — | L2022–2070 | L2122–2172 | — | — | **Rewrite (Optional, OFF by default)** (`OrderCalcProfit()`, zero `0.05` fallback, hard-lock aware) |
| `ManageFastMicroRecovery` | — | — | — | L2008–2101 | — | **Rewrite** (max 1 add, max 50% initial lot, keep Hard SL active — NEVER modify SL to `0.0`, 0.75% planned cycle risk cap) |
| **AI Pool & Telegram** | | | | | | |
| `UTCDateStr` / `SaveQuota` / `LoadQuota` / `CheckDailyQuotaReset` / `CountKeys` / `GetQuotaTotals` / `PickAvailableKey` / `ResetKeyCooldowns` / `InitAPIPool` | L708–852 | L790–934 | L793–937 | L842–986 | — | **Optional / Defer** (must NOT block execution thread; default OFF in risk-first V3.0 core) |
| `EscapeJson` / `ExtractJsonStr` / `ExtractJsonInt` | L857–910 | L939–992 | L942–995 | L991–1044 | — | **Optional / Defer** |
| `DiscoverGeminiModel` / `DiscoverGroqModel` / `DiscoverOpenRouterModel` / `QueryGeminiBrain` | L972–1333 | L1054–1415 | L1057–1418 | L1106–1467 | — | **Defer / Gate Behind Hard Safety** (25s blocking `WebRequest` risk!) |
| `SendTelegram` | L866–879 | L948–961 | L951–964 | L1000–1013 | — | **Refactor** (reduce timeout, rate-limit, disable during emergency close loop) |
| **Lifecycle & UI** | | | | | | |
| `StartNewCycle` | L1896–1968 | L2360–2432 | L2462–2534 | L1863–1895 | — | **Rewrite** (reconcile persisted state vs broker positions/deals) |
| `ProcessBXQ` | L2185–2469 | L2649–2950 | L2754–3056 | L2106–2184 | — | **Rewrite** (Equity Protection Gate first, then modular engines) |
| `Rect` / `Lbl` / `Btn` / `HLine` | L2474–2531 | L2955–3012 | L3061–3118 | L2189–2246 | — | **Refactor** (throttled updates, upper-right layout, minimal objects) |
| `UpdateDashboard` | L2536–2778 | L3017–3257 | L3123–3363 | L2251–2485 | — | **Rewrite** (Account, Risk, Trading, Recovery, Protection, Execution panels) |
| `OnChartEvent` | L2783–2809 | L3262–3289 | L3368–3395 | L2490–2516 | — | **Refactor** (require verification on manual Close All, persist pause state) |
| `OnInit` / `OnDeinit` / `OnTick` / `OnTimer` | L2814–2897 | L3294–3383 | L3400–3489 | L2521–2606 | — | **Rewrite** (validate handles, symbol trade mode, margin mode, restore state) |

---

## 4. Complete Input Parameter Comparison (V2.5 – V2.8)

| Parameter | V2.5 | V2.6 | V2.7 | V2.8 | V3.0 Target Default |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `InpMagicNumber` | `880880` | `880880` | `880880` | `880880` | `880880` (configurable) |
| `InpManageManualPos` | `true` | `true` | `true` | `true` | **`false`** (safe default) |
| `InpAutoTrading` | `true` | `true` | `true` | `true` | `true` |
| `InpSystemMode` | — | — | — | `MODE_QUANT_PRECISION` | `MODE_PRECISION_SMART_REC` |
| `InpMaxSpreadPts` | `350` | `350` | `350` | `350` | Configurable (with ATR gate) |
| `InpMaxSpreadATRRatio` | — | — | — | `0.14` | `0.14` |
| `InpEntryCooldownSec` | `20` | `20` | `20` | `180` | `180` |
| `InpOneTradePerM5Bar` | — | — | — | `true` | `true` |
| `InpSkipRollover` | — | — | — | `true` | `true` |
| `InpRolloverStartHr` / `EndHr` | — | — | — | `21` / `0` | Fix wraparound (e.g. `21`–`01`) |
| `InpRiskLotPct` | `0.50` | `0.50` | `0.25` | `0.50` | **`0.25`** (initial risk) |
| `InpFixedLot` | `0.10` | `0.10` | `0.10` | `0.10` | **Removed as fallback** (only explicit mode if needed, still capped by risk) |
| `InpUseFractionalKelly` | — | — | — | `true` | `false` default (optional, capped <= 0.75% cycle) |
| `InpMinRiskPct` / `InpMaxRiskPct` | — | — | — | `0.20` / `0.75` | Cap initial risk appropriately |
| `InpCycleTargetPct` | `0.40` | `0.40` | `0.40` | `0.40` | Ref / configurable |
| `InpCycleTrailPct` | `0.15` | `0.15` | `0.15` | `0.15` | Ref / configurable |
| `InpDailyGoalPct` / `InpStopAtDailyGoal` | `5.00` / `false` | `5.00` / `false` | `5.00` / `false` | `5.00` / `false` | Optional |
| `InpMaxDailyLossPct` | `15.0` | `15.0` | `15.0` | `3.00` | **`2.00`** (Daily Equity DD) |
| *(New)* Account Peak-to-Valley DD | — | — | — | — | **`2.00`** (Persistent HWM) |
| *(New)* Max Planned Cycle Risk % | — | — | — | — | **`0.75`** |
| `InpMaxConsecLosses` / `PauseMin` | — | — | — | `3` / `30` | `3` cycles / `30` min |
| `InpMaxTotalLots` | `4.00` | `4.00` | `4.00` | `3.00` | Dynamic + hard cap |
| `InpMinMarginLevel` | `300.0` | `300.0` | `300.0` | `300.0` | `300.0` |
| `InpRecoveryMode` | `REC_PARTIAL_TRIM` | `REC_PARTIAL_TRIM` | `REC_PARTIAL_TRIM` | — | Controlled Smart Recovery |
| `InpEntryTrendGuard` | — | — | `true` | — | Always enforced in V3.0 |
| `InpEnableSmartPair` | `true` | `true` | `true` | — | Optional / risk-gated |
| `InpPairMinOrders` / `MinProfitPct` | `2` / `0.08` | `2` / `0.08` | `2` / `0.08` | — | Configurable |
| `InpEnableGrid` / `MaxOrders` | `true` / `4` | `true` / `4` | `true` / `3` | — | **Disabled** (legacy grid excluded) |
| `InpGridStepATR` / `StepMult` / `LotMult` | `1.20`/`1.35`/`1.15` | `1.20`/`1.35`/`1.15` | `1.00`/`1.25`/`1.12` | — | **Archived** |
| `InpEnableHedge` / `DDPct` / `Ratio` | `true`/`6.0`/`0.60` | `true`/`6.0`/`0.60` | `true`/`4.5`/`0.80` | — | **Disabled** (legacy hedge excluded) |
| `InpRecoveryExitPct` | `0.05` | `0.05` | `0.01` | — | Configurable |
| `InpEnableLockBreaker` | `true` | `true` | `true` | — | **Archived** |
| `InpCycleStopLossPct` | `12.0` | `15.0` | **`0.0` (OFF!)** | — | Replaced by **`0.75%` planned cycle risk** + 2% hard DD |
| `InpEnableSwingUnwind` | — | `true` | `true` | — | **`false`** (experimental, OFF) |
| `InpSwingUnwindPct` / `SLATR` / `TPATR` | — | `15.0`/`1.25`/`2.00` | `15.0`/`1.25`/`2.00` | — | `15.0` / `1.25` / `2.00` (configurable) |
| `InpEnableDebtAmort` | — | `true` | `true` | — | **`false`** (experimental, OFF) |
| `InpAmortRiskPct` / `RR` / `StartDDPct` | — | `0.30`/`1.60`/— | `0.40`/`1.80`/`0.80` | — | Budgeted inside Unified Risk Manager |
| `InpHardSL_ATR` / `InpInitialTP_R` | — | — | — | `1.60` / `2.60` | **`2.00`** / **`2.00`** |
| `InpPartialTP_R` / `Pct` / `BELock_R` | — | — | — | `1.20`/`50.0`/`0.15` | **`1.00`** / **`40.0`** / **`0.10`** |
| `InpChandelierATR` / `Bars` | — | — | — | `1.80` / `10` | **`1.80`** / **`12`** |
| `InpMaxHoldHours` | `6` | `6` | `6` | `6` | **`5`** |
| `InpMaxKER_Reversion` / `MinKER_Trend` | — | — | — | `0.28` / `0.38` | `0.28` / `0.38` |
| `InpMaxChaseZScore` / `MinRevZScore` | — | — | — | `1.80` / `1.80` | `1.80` / `1.80` |
| `InpFastMaxAdds` / `StepATR` / `LotMult` | — | — | — | `2` / `1.80` / `1.15` | **`1`** / **`1.80`** / max **50% init lot** |
| `InpMaxBasketLossPct` | — | — | — | `1.50` | **`0.75`** planned cycle risk |
| `InpEnableNewsFilter` / `Currencies` / `Before` / `After` | `true`/`USD`/`30`/`30` | same | same | same | `true` / `USD` / `30` / `30` |
| `InpEnableAI` / Keys / `Quota` / `Interval` | `true`/4 keys/`500`/`300` | same | same | same | Optional / non-blocking (OFF by default for safety) |
| `InpEnableTelegram` | `false` | `false` | `false` | `false` | `false` (rate-limited, non-blocking where possible) |

---

## 5. Execution-Flow Comparison Across Versions

```mermaid
flowchart LR
    subgraph V25["V2.5 - V2.7 Flow"]
        A1["Shift-0 MarketBrain<br/>(Repaints!)"] --> A2["Closed-only DailyLoss<br/>(15%!)"]
        A2 --> A3["OpenBXQOrder<br/>(SL=0, TP=0)"]
        A3 --> A4["Cycle SL (12%/15%/0%)"]
        A4 --> A5["V2.6/2.7: Amort (Magic+1)<br/>+ Swing Unwind"]
        A5 --> A6["Lock-Breaker (off if Unwind=true)<br/>+ Smart Trim + Hedge Unwind"]
        A6 --> A7["Adaptive BE/TSL<br/>+ Progressive ATR Grid"]
    end

    subgraph V28["V2.8 Flow"]
        B1["Closed-M5 Brain<br/>(KER + Z-Score + M15 S/R)"] --> B2["Rollover/Spread/Bar<br/>+ ConsecLoss + Closed DailyLoss(3%)"]
        B2 --> B3["OpenBXQOrderSLTP<br/>(1.6 ATR SL, 2.6R TP)"]
        B3 --> B4{"InpSystemMode"}
        B4 -->|Precision| B5["50% Partial @ 1.2R<br/>+ BE +0.15R + Chandelier + 6h"]
        B4 -->|Fast Rec| B6["1.5% Cap, Max 2 Adds<br/>BUG: Clears SL/TP to 0.0!"]
    end
```

### Key Logic Differences by Version Transition

- **V2.5 → V2.6:** Added Layer 3 (`ManageSwingExtremeUnwind`, `L1714–1920`) and Layer 4 (`ManageDebtAmortization` + `HarvestAmortDealsAndRetireDebt` using `AmortMagic = InpMagicNumber + 1` and `PositionCloseBy`). Raised `InpCycleStopLossPct` from `12.0` to `15.0`. Disabled `ManageLockBreaker` whenever `InpEnableSwingUnwind == true` (`L2756`).
- **V2.6 → V2.7:** Added `InpEntryTrendGuard` (`L1616–1630`) blocking counter-HTF trend entries; lowered `InpRiskLotPct` `0.50 → 0.25`, `InpGridMaxOrders` `4 → 3`, `InpGridStepATR` `1.20 → 1.00`, `InpGridStepMult` `1.35 → 1.25`, `InpGridLotMult` `1.15 → 1.12`, `InpHedgeDDPct` `6.0 → 4.5`, `InpHedgeRatio` `0.60 → 0.80`, `InpRecoveryExitPct` `0.05 → 0.01`. Added `ManageAmortBreakevenAndTrailing()` (`L1946–2009`), changed amort trigger to early (`b.count >= 2 || floatingPnL <= -0.80%`), added one-sided worst-loser shaving inside `HarvestAmortDealsAndRetireDebt` (`L2039–2055`), changed hedge reversal cut to **bank-funded only** (`HDG_BANKCUT`, `L2650`), and set **`InpCycleStopLossPct = 0.0`** (disabling hard Cycle SL!).
- **V2.7 → V2.8:** Replaced entire Shift-0 brain & 4-layer recovery with Closed-M5 (`shift=1`) `KER` + `Z-Score` + `M15 S/R` guard, `Spread/ATR <= 0.14`, 1 trade/M5 bar, rollover filter, Quarter-Kelly sizing, consecutive-loss guard (`3` losses / `30m`), `InpMaxDailyLossPct = 3.0%`, hard ATR SL (`1.6×ATR`), `2.6R` TP, `50%` partial TP @ `1.2R`, Chandelier trail (`1.8×ATR`, `10` bars), `6h` time-stop, and optional `MODE_FAST_RECOVERY` (max 2 adds, `1.5%` basket cap). Removed `Smart Pairing`, `Swing Unwind`, `Debt Amortization`, `Lock-Breaker`, and legacy `Grid/Hedge`.

---

## 6. Forensic Bug, Risk & Execution Defect Register

| ID | Severity | Versions | File / Function / Lines | Defect Description & Risk Impact |
| :--- | :---: | :---: | :--- | :--- |
| **BUG-01** | **CRITICAL** | V2.5–V2.8 | `ComputeEntryLot` (V2.5 L358–375, V2.6 L440–457, V2.7 L443–460); `ComputeEntryLotForSL` (V2.8 L479–496); `ManageDebtAmortization` (V2.6 L2052, V2.7 L2155) | **No `OrderCalcProfit()` & unsafe fallback lots.** Falls back to `(bal/1000)*0.01*risk*2` or hardcoded `0.05` lot when `tickVal <= 0` or `tickSz <= 0`. Ignores commission/swap/slippage and uses `ACCOUNT_BALANCE` instead of equity. |
| **BUG-02** | **CRITICAL** | V2.5–V2.8 | `ProcessBXQ` (`dailyLossHit`: V2.5 L2203, V2.8 L2124) | **Daily loss checks closed deals only (`g_cf.todayPnL`).** Open floating equity losses do NOT trigger `dailyLossHit`. Zero Account Peak-to-Valley HWM protection. |
| **BUG-03** | **CRITICAL** | V2.7 | `InpCycleStopLossPct = 0.0` (V2.7 L77) | **Hard Cycle SL disabled by default** while `HDG_BANKCUT` (L2650) refuses to cut losing hedges unless funded by `g_amortBankUSD`. A losing hedge/basket can remain trapped with unbounded drawdown. |
| **BUG-04** | **CRITICAL** | V2.8 | `ManageFastMicroRecovery` (V2.8 L2080, L2093) | **Wipes broker SL and TP to `0.0` (`PositionModify(tk, 0.0, 0.0)`)** on all open positions when the first micro-recovery add triggers. Connection loss leaves basket completely unprotected. |
| **BUG-05** | **CRITICAL** | V2.5–V2.8 | `CloseAllBXQ` & all callers (V2.5 L1608–1625, V2.6 L2072–2089, V2.7 L2174–2191, V2.8 L1802–1819) | **Unverified closes & premature state reset.** Return value of `CloseAllBXQ()` is ignored by every caller (`CYCLE_SL`, `TIME_STOP`, `CASHFLOW`, `MREC_CAP`, `MANUAL_CLOSE`); `ResetCycleState()` executes even if positions remain open. No `ResultRetcode()` / retry beyond 4×200ms. |
| **BUG-06** | **CRITICAL** | V2.6–V2.7 | `ManageSwingExtremeUnwind` (V2.6 L1714–1920, V2.7 L1733–1939) | **In-memory only unwind state + no max attempts.** Restarting MT5 while `g_unwindActive == true` loses `g_unwindStopPx`/`g_unwindLot`, leaving peeled basket naked/unhedged. No cap on repeated peel/re-lock losses. Uses Shift-0 M1/M5 signals. |
| **BUG-07** | **HIGH** | V2.6–V2.7 | `HarvestAmortDealsAndRetireDebt` (V2.6 L2002–2009, V2.7 L2102–2109) | **Asymmetric partial-close failure bug.** Fallback sets `ok = (okB || okS)`; if BUY closes and SELL fails, basket becomes unhedged/directional while logging `AMORT PAY` success. |
| **BUG-08** | **HIGH** | V2.6–V2.7 | `AmortMagic` / `ManageDebtAmortization` (V2.6 L385–425, L2022–2070; V2.7 L388–428, L2122–2172) | **Exposure bypass & orphan positions.** `IsManagedPos()` excludes `AmortMagic`, so amort lots bypass `InpMaxTotalLots`, basket risk, and `CASHFLOW`/`TIME_ESCAPE` closures. When `b.count == 0`, `ManageDebtAmortization` isn't called, abandoning open amort trades. `g_amortBankUSD` and `g_seenAmortDeals[64]` are lost on restart (double-counting risk). |
| **BUG-09** | **HIGH** | V2.5–V2.8 | `QueryGeminiBrain` (`WebRequest` timeout `25000ms`, V2.8 L1099); `SendTelegram` (`6000ms`, L1012); Discover (`8000ms`, L1112/1151/1209) | **Main-thread blocking.** Synchronous `WebRequest` stalls `OnTick()`/`OnTimer()` up to 25 seconds per AI scan, delaying equity stops, SL trailing, and emergency close during gold spikes. |
| **BUG-10** | **HIGH** | V2.5–V2.8 | `OnInit` (V2.5 L2822–2849, V2.6 L3309–3336, V2.7 L3415–3442, V2.8 L2531–2558); `Buf` | **Unvalidated indicator handles & silent zero poisoning.** None of the 23 handles are checked against `INVALID_HANDLE`. `Buf()` returns `0.0` on `CopyBuffer` failure, causing false crossovers/signals instead of blocking trading. |
| **BUG-11** | **HIGH** | V2.5–V2.7 | `AnalyzeMarketBrain` (V2.5 L1411–1547, V2.6 L1493–1629, V2.7 L1496–1648) | **Shift-0 repainting.** All indicators and M5 candles read at index `0`, causing intrabar flicker, premature entries, and backtest/live mismatch. |
| **BUG-12** | **HIGH** | V2.5–V2.8 | `StartNewCycle` (V2.5 L1896–1968, V2.8 L1863–1895) | **No persistent cycle/lock state.** Restart overwrites `g_cycleBaseBal = ACCOUNT_BALANCE`. In V2.8, `g_cyclePartialDone` is NOT reconstructed on restart, enabling **duplicate 50% partial closes** on the remaining runner. |
| **BUG-13** | **MEDIUM** | V2.5–V2.8 | `IsManagedPos` (V2.5 L412, V2.8 L546); `InpManageManualPos = true` | **Manual trade hijacking by default.** Automatically absorbs user's `magic == 0` manual positions on the same symbol into SL edits, trims, and `CloseAllBXQ()`. |
| **BUG-14** | **MEDIUM** | V2.5–V2.8 | `OpenBXQOrder*` / `ClosePartialTicketBXQ` / `ManageBreakevenAndTrailing` | **No `ResultRetcode()` / `ResultDeal()` / `ResultOrder()` / `OrderCalcMargin()` / `ACCOUNT_MARGIN_MODE` / `SYMBOL_TRADE_MODE` checks.** Cannot distinguish netting vs hedging accounts or confirm actual filled volume/price/slippage. |
| **BUG-15** | **MEDIUM** | V2.5–V2.8 | `NormalizeLot` (V2.5 L272–283, V2.8 L283–294) | **Hardcoded `NormalizeDouble(out, 2)`.** Breaks brokers with `0.001` (3-decimal) or `0.1`/`1.0` volume steps. |
| **BUG-16** | **MEDIUM** | V2.5–V2.8 | `RefreshCashflowStats` (V2.5 L486–520, V2.8 L620–654) | **Missing `DEAL_MAGIC` & `DEAL_FEE` filtering.** Counts all deals on `_Symbol` (including manual/other EAs/amortization) toward daily P/L circuit breaker. |
| **BUG-17** | **MEDIUM** | V2.8 | `ComputeFractionalKellyRiskPct` (L376–434) & `UpdateConsecLossGuard` (L437–477) | **Deal-level instead of cycle-level stats.** Partial TP splits 1 trade into 2 `DEAL_ENTRY_OUT` deals, distorting win rate/payoff and streak counts. Uses magic `±$1.0` threshold regardless of account currency. |
| **BUG-18** | **MEDIUM** | V2.8 | `IsRolloverOrBadSession` (L364–373) | **Hour wraparound bug.** Checks `h >= InpRolloverStartHr && h <= 22` and `h == InpRolloverEndHr`, accidentally **allowing hour 23** and ignoring `InpRolloverEndHr > 0` ranges (e.g. `0` to `1`). |
| **BUG-19** | **MEDIUM** | V2.5–V2.7 | `ManageSmartOrderPairing` (V2.5 L1885); `SameSideTrimImprovesAvg` | **Sequential unhedged trim & magic constant.** Closes winner first without checking if loser partial close will succeed; uses hardcoded `+0.05` price tolerance assuming XAUUSD ~$2000–4000. |
| **BUG-20** | **MEDIUM** | V2.6–V2.7 | `ProcessBXQ` (V2.6 L2756, V2.7 L2862) | **Lock-Breaker silently disabled** whenever `InpEnableSwingUnwind == true` (default). |
| **BUG-21** | **LOW** | V2.5–V2.8 | `DEF_GRID_STEP_MIN = 3.00`; `MathMax(3.0, ...)` | **Hardcoded gold dollar distances** across sizing, stops, unwind SL/TP, and Chandelier fallback (`rDist`). Fails on non-standard contract sizes or price scales. |
| **BUG-22** | **LOW** | V2.5–V2.8 | `OnInit` / `AnalyzeMarketBrain` | **4–5 unused indicator handles** created and refreshed on every chart load (`g_hBb_M1`, `g_hEma200_H1`, `g_hEma50_M15`, `g_hRsi_M15`, plus `g_hStoch_M1` in V2.8). V2.8 also calls unused `ComputeAdaptiveSLProfile()`. |

---

## 7. Missing Protections Required by V3.0 Specification

- **Persistent Daily Equity Drawdown Lock (`2.00%`)** anchored to broker-server trading day boundary (including floating P/L, not just closed deals).
- **Persistent Account Peak-to-Valley Drawdown Lock (`2.00%`)** anchored to persistent Equity High-Water Mark with explicit authorized manual reset.
- **Unified Risk Manager** using `OrderCalcProfit()` across ALL open + proposed positions (initial + recovery + unwind + amort) + commission/swap/spread/slippage budget; **reject trade if calculation fails**.
- **Emergency Close State Machine**: block all entries/recovery/unwind/amort, close all managed positions + cancel any managed pending orders, verify closure via re-enumeration, bounded retry, persist emergency lock until unlock procedure is satisfied.
- **Dynamic XAUUSD broker compatibility**: `Digits`, `Point`, `TickSize`, `TickValue`, `ContractSize`, `VolumeMin/Max/Step` (dynamic rounding digits), `StopsLevel`, `FreezeLevel`, `FillingMode`, `TradeMode`, `ACCOUNT_MARGIN_MODE` (Hedging vs Netting).
- **Explicit BXQ-only vs Whole-Account Equity Protection toggle** (never silently close manual or other-EA trades).
- **Versioned persistent state** keyed by `AccountLogin + Symbol + MagicNumber`.

---

## 8. Feature Disposition Table (Retain / Refactor / Rewrite / Reject)

| Feature / Concept | Source | Disposition | Rationale |
| :--- | :---: | :---: | :--- |
| Closed-M5 (`shift=1`) core analysis | V2.8 | **Retain & Refactor** | Eliminates intrabar repainting & M1 churn; add strict handle & `CopyBuffer` validation |
| `KER`, `Z-Score`, `M15 S/R` proximity guard | V2.8 | **Retain** | High-value regime separation & chase protection |
| `Spread/ATR` cost gate & 1 trade/M5 bar | V2.8 | **Retain** | Directly controls XAUUSD spread drag |
| Rollover session block | V2.8 | **Refactor** | Fix hour-23 wraparound bug |
| Six strategy concepts (`TREND_PULLBACK`, `EMA_MOMENTUM`, `VOL_BREAKOUT`, `BB_REVERSION`, `SMC_SWEEP`, `DEFENSE`) | V2.5–V2.8 | **Refactor** | Explicit priority, MTF + closed-M5 confirmation, single-authority Risk Mgr approval |
| Native MT5 Economic Calendar news filter | V2.5–V2.8 | **Retain & Harden** | Zero external dependency; add error handling |
| Hard ATR SL + R-Multiple TP + Partial TP + BE + Chandelier + Time-Stop | V2.8 | **Retain & Refactor** | Apply V3.0 defaults (2.0 ATR SL, 2.0R TP, 40% @ 1.0R, +0.10R BE, 1.8×12, 5h) & unified precedence |
| Controlled Smart Recovery (max 1 add, KER/Z-Score gated) | V2.8 | **Rewrite** | Max 1 add, <=50% init lot, 1.8×ATR spacing, **keep hard SL**, <=0.75% planned cycle risk |
| Smart Pairing (same-side trim / opposite offset / worst-loser) | V2.5–V2.6 | **Refactor** | Atomic risk-check before/after, verify `ACCOUNT_MARGIN_MODE` for `CloseBy`, dynamic tolerance |
| Swing-Extreme Unwind | V2.6–V2.7 | **Rewrite (OFF by default)** | Experimental only; add Risk Mgr gate, state persistence, max attempts, re-lock verification |
| Debt Amortization (`Magic+1`) | V2.6–V2.7 | **Rewrite (OFF by default)** | Experimental only; `OrderCalcProfit()`, zero fallback lot, persisted deal IDs/bank, unified risk budget |
| Fractional Kelly sizing | V2.8 | **Refactor (OFF by default)** | Cycle-based stats (not partial-deal), clamped to V3.0 limits |
| Consecutive Loss Guard | V2.8 | **Rewrite** | Cycle-based (3 cycles / 30m), persisted cooldown |
| Progressive / Unlimited Grid | V2.5–V2.7 | **Reject (Archive)** | Unbounded adverse exposure incompatible with 2% DD limit |
| Aggressive Martingale / Auto Partial Hedge | V2.5–V2.7 | **Reject (Archive)** | Deadlock & margin-blowup risk |
| `Lock-Breaker` & `CycleSL = 0.0` | V2.5–V2.7 | **Reject (Archive)** | Replaced by Hard Cycle Risk + Daily/Account 2% Equity Protection |
| Fallback fixed lot formulas | V2.5–V2.8 | **Reject** | Replaced by strict rejection on risk calculation failure |
| Blocking 25s AI `WebRequest` in trade loop | V2.5–V2.8 | **Reject from Core Loop** | Cannot stall equity protection & execution; keep out of V3.0 risk-critical path |

---

## 9. V2.9 Audit Checklist (Pending Source File)

Once `BXQ_V.2.9.mq5` is provided, inspect and merge these exact items into this audit before finalizing V3.0 Entry/Execution details:

- [ ] Closed-M5 signal exact rules & bar indexing (`shift=1` vs `shift=0`)
- [ ] Strict wick-rejected `SMC_SWEEP` definition (wick ratio, body close, volume/ATR filter)
- [ ] Z-Score Reversion threshold & confirmation logic
- [ ] Spread/ATR gate formula & default threshold
- [ ] Maximum Daily Entries enforcement & rollover reset logic
- [ ] Pre-Break Flatten (daily/weekend break close timing, verification, retry)
- [ ] Reopen Gap Protection (pause duration, spread check, gap-size check)
- [ ] `2.0 ATR` Hard SL, Partial TP, Chandelier Trailing, Time-Stop exact parameters
- [ ] Fast Micro Recovery rules & whether SL=0 bug from V2.8 was fixed
- [ ] Any execution/retcode/persistence/risk improvements added since V2.8

---

## 10. Modular V3.0 Architecture & Incremental Migration Plan

All V3.0 development will live in **`d:\Antigravity\BXQ\BXQ_V3.0\`** (preserving `MQL5/Experts/BXQ_V.2.5.mq5`–`BXQ_V.2.8.mq5` untouched).

```text
BXQ_V3.0/
├── BXQ_V.3.0.mq5                         # Thin orchestrator & input definitions
├── Include/
│   ├── BXQ_Types.mqh                     # Enums, structs, constants, result codes
│   ├── BXQ_SymbolCompat.mqh              # Dynamic XAUUSD broker specs, lot step digits, modes
│   ├── BXQ_StateStore.mqh                # Versioned persistence (Login+Symbol+Magic) & reconciliation
│   ├── BXQ_Execution.mqh                 # Verified CTrade/OrderSend, retries, CloseAllBXQ, CloseBy
│   ├── BXQ_EquityProtection.mqh          # Daily 2% DD + Account HWM 2% DD + Emergency Close FSM
│   ├── BXQ_RiskManager.mqh               # Single-authority OrderCalcProfit() Unified Risk Manager
│   ├── BXQ_MarketAnalysis.mqh            # Validated handles, M1/M5/M15/H1 indicators, KER, Z-Score
│   ├── BXQ_RegimeAndEntry.mqh            # Regime classifier + 6-strategy Hybrid Entry Engine
│   ├── BXQ_PositionManager.mqh           # Precision R (2 ATR SL, 2R TP, 40%@1R, +0.1R BE, Chandelier, 5h)
│   ├── BXQ_SmartRecovery.mqh             # Controlled Smart Recovery (max 1 add) + Smart Pairing
│   ├── BXQ_SwingUnwind.mqh               # Optional experimental Swing Unwind (OFF by default)
│   ├── BXQ_DebtAmort.mqh                 # Optional experimental Debt Amortization (OFF by default)
│   └── BXQ_Dashboard.mqh                 # Upper-right throttled dashboard & structured logging
└── Docs/                                 # Remaining V3.0 deliverables (CHANGELOG, RISK, RECOVERY, etc.)
```

### Staged Migration Gates (No Stage Proceeds With Unresolved Safety Defects)

| Stage | Scope | Gate / Verification Criteria |
| :---: | :--- | :--- |
| **Step 1** | Five-Version Audit & Function/Dependency Map *(Current)* | Complete `BXQ_V3.0_FIVE_VERSION_AUDIT.md`; confirm V2.9 availability |
| **Step 2** | Architecture Review & Sign-Off | User confirms handling of missing `BXQ_V.2.9.mq5` and approves modular plan |
| **Step 3** | `Types` + `SymbolCompat` + `StateStore` + `Execution` + `RiskManager` + `EquityProtection` | Clean compile; unit-check `OrderCalcProfit()`, 2% Daily/HWM locks, Emergency Close FSM, restart persistence |
| **Step 4** | `MarketAnalysis` + `RegimeAndEntry` (V2.8/V2.9 closed-M5 base + 6 strategies + news/spread/rollover) | Clean compile; verify handle checks, `CopyBuffer` error blocking, no Shift-0 repainting |
| **Step 5** | `PositionManager` (2.0 ATR SL, 2.0R TP, 40% @ 1.0R, +0.10R BE, Chandelier 1.8×12, 5h Time-Stop) | Clean compile; verify precedence & no duplicate partial close after restart |
| **Step 6** | `SmartRecovery` (max 1 add, <=50% lot, 1.8×ATR, <=0.75% cycle risk, hard SL kept) + `Smart Pairing` | Clean compile; verify Risk Mgr approval/rejection & atomic pairing |
| **Step 7** | `SwingUnwind` (optional, OFF by default) | Clean compile; verify Risk Mgr gate, state persistence, max attempts, re-lock |
| **Step 8** | `DebtAmort` (optional, OFF by default) | Clean compile; verify separate magic, `OrderCalcProfit()`, no fallback lot, unified budget |
| **Step 9** | `Dashboard` + `BXQ_V.3.0.mq5` integration + Thai/English docs | Clean compile; verify upper-right UI, retcode/error display, manual close safety |
| **Step 10** | Full MetaEditor compile audit, available logic/stress/backtest checks & `BXQ_V3.0_TEST_REPORT.md` | Zero errors; disclose any unavailable test environment & provide reproducible manual test steps |

> **Important Note on Drawdown Limits:** The `2.00%` Daily Equity DD, `2.00%` Account Peak-to-Valley DD, and `0.75%` planned Cycle Risk are **trigger/design limits**, **not guarantees** against realized overshoot from market gaps, slippage, illiquidity, spread spikes, or broker execution failures.
