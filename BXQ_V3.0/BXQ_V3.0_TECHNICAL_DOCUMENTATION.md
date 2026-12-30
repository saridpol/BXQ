# BXQ V3.0 — Technical Documentation

## 1. System Overview

**BXQ V3.0 (`BXQ_V.3.0.mq5`)** is a modular MetaTrader 5 Expert Advisor designed for **XAUUSD** (and broker-suffixed variants such as `XAUUSDm`, `XAUUSD.a`) combining **closed-bar quantitative signal generation**, **single-authority risk gating**, **dual persistent equity protection**, and **controlled bounded smart recovery**.

Priority hierarchy:
1. Capital protection
2. Execution reliability
3. Controlled exposure
4. Stable recovery behavior
5. High-quality entry signals
6. Measurable, repeatable performance

## 2. Module Architecture

```text
BXQ_V3.0/
├── BXQ_V.3.0.mq5                         # Orchestrator, 13 input groups, lifecycle
└── Include/
    ├── BXQ_Types.mqh                     # Enums, structs, constants, helper formatters
    ├── BXQ_SymbolCompat.mqh              # Dynamic broker specs, OrderCalcProfit/Margin
    ├── BXQ_StateStore.mqh                # Versioned atomic persistence (Login+Symbol+Magic)
    ├── BXQ_Execution.mqh                 # Verified CTrade/OrderSend, retries, CloseAllBXQ
    ├── BXQ_EquityProtection.mqh          # Daily 2% DD + Account HWM 2% DD + Emergency FSM
    ├── BXQ_RiskManager.mqh               # Single-authority exposure & lot approval gate
    ├── BXQ_MarketAnalysis.mqh            # Validated M1/M5/M15/H1 handles, KER, Z-Score
    ├── BXQ_RegimeAndEntry.mqh            # Regime classifier, News/Gap/Rollover, 6 strategies
    ├── BXQ_PositionManager.mqh           # Precision R precedence engine
    ├── BXQ_SmartRecovery.mqh             # Controlled Smart Recovery (max 1) + Smart Pairing
    ├── BXQ_SwingUnwind.mqh               # Optional experimental unwind (OFF by default)
    ├── BXQ_DebtAmort.mqh                 # Optional experimental amortization (OFF by default)
    └── BXQ_Dashboard.mqh                 # Upper-right throttled in-place UI
```

## 3. Tick / Timer Execution Pipeline

```mermaid
flowchart TD
    T["OnTick() / OnTimer(1s)"] --> SPEC["RefreshSymbolSpec() + News.Update() + ScanManagedPositions()"]
    SPEC --> EQ["1. UpdateEquityAnchors() & EvaluateEquityProtection()"]
    EQ -->|Locked or Emergency| EMG["Emergency Close FSM (Cancel Pending + CloseAllBXQ Verified)"]
    EMG --> SAVE1["Persist State + Update Dashboard + RETURN"]
    EQ -->|Safe| BRAIN["2. MarketAnalysis.Update() + GapProtect + EvaluateRegimeAndSignal()"]
    BRAIN --> HARV["HarvestAmortDeals() (keeps accounting synced even flat)"]
    HARV --> FLAT{"mainCount == 0?"}
    FLAT -->|Yes| ENTRY["Gate Checks -> ComputeSafeLotByRisk() -> ApproveExposureIncrease() -> OpenMarket()"]
    FLAT -->|No| POS["4a. ManagePrecisionPositions() (single coherent decision)"]
    POS -->|Acted| END["Persist State + Update Dashboard"]
    POS -->|Idle| PAIR["4b. ManageSmartPairing()"]
    PAIR -->|Idle| REC["4c. ManageControlledSmartRecovery()"]
    REC -->|Idle| UNW["4d. ManageSwingExtremeUnwind() (OFF default)"]
    UNW -->|Idle| AMR["4e. ManageDebtAmortization() (OFF default)"]
    PAIR & REC & UNW & AMR --> END
```

## 4. Persistent State Schema (`BXQ_V3_STATE_VERSION = 300`)

Stored at `FILE_COMMON\BXQ_V3\state_<login>_<symbol>_<magic>.dat` using temp-file write + `FileFlush` + `FileClose` + `FileMove(..., FILE_REWRITE)` with `END_MARKER=OK`.

Persisted groups:
- Identity & version (`schemaVersion`, `accountLogin`, `symbol`, `magic`)
- Equity protection (`dailyBoundaryDayKey`, `dailyStartEquity`, `dailyDDLock`, `equityHighWaterMark`, `accountDDLock`, reset timestamps)
- Emergency FSM (`emergencyActive`, `emergencyReason`, `emergencyRetries`, `emergencyStartedAt`)
- Active cycle (`cycleID`, `inCycle`, `cycleStartEquity`, `cycleStartTime`, `cycleInitLot`, `cycleInitEntryPx`, `cycleInitRPrice`, `cycleInitRiskUSD`, `cyclePlannedRiskUSD`, `cycleRealizedNetPnL`, `cyclePartialDone`, `cycleTimeStopHit`, `cycleBeLocked`, `cycleTslActive`, `recoveryCount`, timestamps)
- Entry & loss guards (`dailyEntriesDayKey`, `dailyEntriesCount`, `lastEntryBarM5`, `consecLosingCycles`, `lossCooldownUntil`, `gapCooldownUntil`, `lastSeenM5BarTime`, `lastSeenM5Close`, `runtimeAutoOn`)
- Swing Unwind & Debt Amortization state (`unwind*`, `amort*`, including `amortLastDealTicket` watermark)

## 5. Broker Compatibility & Account Modes

- Reads `Digits`, `Point`, `TickSize`, `TickValue`, `ContractSize`, `VolumeMin`, `VolumeMax`, `VolumeStep` (`CalcVolumeDigits()`), `StopsLevel`, `FreezeLevel`, `FillingMode`, `TradeMode`, `OrderMode`, `ACCOUNT_MARGIN_MODE`.
- **Hedging accounts:** Full support for position-scoped SL/TP, partial closes, optional amortization, and `CloseBy` (when `SYMBOL_ORDER_CLOSEBY` is flagged).
- **Netting accounts:** `supportsCloseBy` automatically evaluates to `false`. Opposite-side hedging/pairing is disabled; keep `_Symbol` dedicated to BXQ to avoid manual/mixed position ownership conflicts on netting positions.

## 6. Deployment Notes

Copy the entire `BXQ_V3.0/` folder structure (`BXQ_V.3.0.mq5` and `Include/`) into MT5's `MQL5/Experts/BXQ_V3.0/` directory and compile `BXQ_V.3.0.mq5` with MetaEditor (`F7`). Relative `#include "Include\..."` paths resolve automatically.
