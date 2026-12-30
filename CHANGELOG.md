# Changelog

All notable changes to **BXQ (Autonomous Multi-Strategy Adaptive Cashflow EA)** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [3.0.0] - 2026-12-30 (`MQL5/Experts/BXQ_V.3.0.mq5` & `BXQ_V3.0/`)

### Added — Hybrid Quant + Controlled Smart Recovery (Standalone & Modular)
- **Standalone Single-File Build (`MQL5/Experts/BXQ_V.3.0.mq5`):** 4,486 lines, zero custom `.mqh` dependencies (only standard `<Trade\Trade.mqh>`), compiled cleanly with `MetaEditor64.exe` (**`0 errors, 0 warnings, 3450 ms`**).
- **Modular Source & Full Documentation Suite (`BXQ_V3.0/`):** 13 modular `Include/*.mqh` headers + `BXQ_V.3.0.mq5` orchestrator (**`0 errors, 0 warnings, 3102 ms`**) plus 7 documents (`FIVE_VERSION_AUDIT`, `CHANGELOG`, `TECHNICAL_DOCUMENTATION`, `RISK_MANAGEMENT`, `RECOVERY_ENGINE`, `TEST_REPORT`, `INPUT_GUIDE_TH`).
- **Dual Persistent Equity Protection (`BXQ_EquityProtection.mqh`):** `2.00%` Daily Equity DD (tracks floating equity, server-day boundary) + `2.00%` Account Peak-to-Valley HWM DD + Emergency Close FSM + authorized manual unlock token (`RESET_LOCK_V3`) + explicit `EQ_SCOPE_BXQ_ONLY` / `EQ_SCOPE_WHOLE_ACCOUNT`.
- **Single-Authority Unified Risk Manager (`BXQ_RiskManager.mqh`):** Excludes fallback fixed lots; exclusively uses `OrderCalcProfit()` / `OrderCalcMargin()`; enforces `0.25%` initial / `0.25%` recovery / `0.75%` max planned cycle risk across all exposure including slippage/commission estimates.
- **Verified Execution & Atomic Persistent State (`BXQ_Execution.mqh` / `BXQ_StateStore.mqh`):** Checks `CTrade` bool, `ResultRetcode()`, `ResultDeal()`, `ResultOrder()`, filled/remaining volume, StopsLevel/FreezeLevel, retries, and verified `CloseAllBXQ()` re-enumeration; versioned state keyed by `AccountLogin + Symbol + MagicNumber` with startup reconciliation.
- **Dynamic XAUUSD Compatibility (`BXQ_SymbolCompat.mqh`):** Dynamic volume digits from `SYMBOL_VOLUME_STEP`, dynamic stops/freeze/filling/trade modes, Hedging vs Netting detection.
- **Validated Closed-M5 Quant Engine (`BXQ_MarketAnalysis.mqh` / `BXQ_RegimeAndEntry.mqh`):** Validates all 18 active indicator handles and `CopyBuffer()` calls; strict wick-rejected `SMC_SWEEP`, `KER`, `Z-Score`, `M15 S/R`, fixed rollover wraparound (blocks hour 23), Max Daily Entries (`12`), optional Pre-Break Flatten, Reopen Gap Protection (`1.5× ATR`), and cycle-based Consecutive Loss Guard (`3` cycles / `30m`).
- **Precision Position Management (`BXQ_PositionManager.mqh`):** Coherent single-decision precedence (`2.0 ATR` Hard SL, `2.0R` TP, persisted `40%` Partial TP @ `1.0R`, `+0.10R` BE, `1.8×12` Chandelier trail, `5h` Time-Stop).
- **Controlled Smart Recovery & Smart Pairing (`BXQ_SmartRecovery.mqh`):** Max `1` add, `<= 50%` initial lot, `>= 1.8× ATR` spacing, **keeps Hard Broker SL active** (fixes V2.8 `SL=0.0` bug); Smart Pairing closes loser slice first with dynamic `tickSize` tolerance and `CloseBy` check.
- **Optional Experimental Modules (OFF by default):** `BXQ_SwingUnwind.mqh` (persisted state, max attempts, cooldown, Risk-Manager gated) and `BXQ_DebtAmort.mqh` (separate magic, max 1 open, `OrderCalcProfit()`, persisted deal watermark).
- **Upper-Right Throttled Dashboard (`BXQ_Dashboard.mqh`):** Account, Risk, Trading, Recovery, Protection, and Execution panels.
- **Safety Changes:** `InpManageManualPos` defaults to **`false`**; removed blocking 25s AI `WebRequest()` from execution loop; excluded legacy progressive grid, martingale, auto partial hedge, and lock-breaker.
- **Repository Tooling:** Updated `scripts/build.ps1` default target to `BXQ_V.3.0.mq5` and refreshed bilingual `README.md`.
- *Note:* `BXQ_V.2.9.mq5` was absent from the repository; documented transparently in `BXQ_V3.0/BXQ_V3.0_FIVE_VERSION_AUDIT.md`.

---

## [2.8.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.8.mq5`)

### Redesigned (Forensic MT5 Report Overhaul — Positive Expectancy Engine)
- **Root-Cause Fixes From Real June 2026 MT5 Report:**
  - Eliminated `1,710`-trade M1 churn (Thursday `790` entries, Hour `0` `PF 0.46`, `~$12k–$15k` spread drag) via **Closed-M5 bar execution (`shift=1`)**, **1 trade per M5 bar**, **`180s` cooldown**, **`InpSkipRollover` (21–22 & 0)**, and **`Spread / ATR_M5 <= 14%` cost gate**.
  - Fixed inverted `MFE/MAE` payoff (winners choked at `+$80–$120` by premature BE vs `-$1,240` to `-$3,100` multi-day tail losses at `14h–163h`).
- **Mathematical Regime & Structure Brain (`AnalyzeMarketBrain` v2.8):**
  - **Kaufman Efficiency Ratio (`KER`, 14 closed M5 bars):** separates clean trends (`>= 0.38`) from choppy mean-reversion (`<= 0.28`).
  - **Statistical Z-Score (`20` closed M5 bars):** blocks chasing tops/bottoms (`|Z| > 1.80`) and requires `|Z| >= 1.80` + rejection wick/pinbar for mean-reversion.
  - **M15 20-bar Swing S/R Proximity Guard:** blocks buying right under resistance or selling right above support.
- **Two Clean Operating Modes (`ENUM_V28_MODE`):**
  - **`MODE_QUANT_PRECISION` (Default):** Real broker hard SL (`1.6×ATR`), Initial TP (`2.6R`), **`50%` Partial TP @ `+1.2R` + BE lock `+0.15R`**, **Chandelier ATR Runner (`1.8×ATR`, `10` M5 bars)**, and **`6h` Time-Stop**.
  - **`MODE_FAST_RECOVERY`:** Bounded mean-reversion micro-recovery — max `2` KER-gated adds (`KER <= 0.28`, `|Z| >= 1.6`, `1.8×ATR` spacing, `1.15×` lot), geometric breakeven exit, **`6h` Time-Stop**, and **hard `1.50%` basket loss cap**.
- **Adaptive Fractional Kelly Sizing & Loss-Streak Circuit Breaker:**
  - Rolling 30-trade quarter-Kelly risk clamped `[0.20%, 0.75%]`, daily loss cap `3.0%`, and `30m` pause after `3` consecutive losses.

---

## [2.7.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.7.mq5`)

### Changed & Added (Zero-Loss Velocity Recovery)
- **Sniper Sizing + M15/H1 Trend-Alignment Entry Guard (`InpEntryTrendGuard`):**
  - Reduced default `InpRiskLotPct` from `0.50%` to `0.25%` and capped grid to `3` gentle levels (`1.00×ATR`, `1.25×` step mult, `1.12×` lot mult) to halve floating DD and recovery time.
  - Blocks `EMA_MOMENTUM`, `VOL_BREAKOUT`, and `TREND_PULLBACK` entries from fighting `M15+H1` trend alignment.
- **Early Continuous Offset Scalper (`ManageAmortBreakevenAndTrailing` + `InpAmortStartDDPct`):**
  - Starts running parallel `AmortMagic` offset scalps immediately at `-0.80%` DD or `2+` orders (instead of waiting for a full `-6%`/`-10%` lock), protected by the exact same Auto-BE + Auto-TSL engine.
  - Shaves worst far-away losers immediately even on **one-sided stuck grids**, pulling weighted average price rapidly toward market, and cancels opposing pairs via `CloseBy` when hedged.
- **Zero Blind Losing Cuts:**
  - Set `InpCycleStopLossPct` default to `0.0` (zero forced big stop-outs) and changed hedge reversal cut so losing hedge legs are only cut when 100% funded by `g_amortBankUSD` (`HDG_BANKCUT`).
  - Lowered `InpRecoveryExitPct` to `0.01%` for instant zero-greed exit as soon as equity turns net positive.

---

## [2.6.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.6.mq5`)

### Added
- **4-Layer Institutional Anti-Deadlock Recovery Engine:**
  - **Layer 1 (Prevention):** Progressive ATR grid + M1 turn filter + non-locking partial hedge + fast recovery exit (`0.05%`) + hard Cycle SL (`15.0%` default).
  - **Layer 2 (`CloseBy` Spread-Saver):** Uses `CTrade::PositionCloseBy` when supported (`SYMBOL_ORDER_CLOSEBY`) to cancel opposing Buy/Sell legs paying 1 spread instead of 2.
  - **Layer 3 (`ManageSwingExtremeUnwind`):** Prop-desk swing-extreme asymmetric unwind — peels a bounded slice (`InpSwingUnwindPct = 15%`, capped at `0.35L`) at RSI/BB extremes with a strict breakout re-lock stop (`1.25×ATR`) and mean-reversion debt-erasing target (`2.00×ATR`).
  - **Layer 4 (`ManageDebtAmortization`):** Dedicated micro-scalp engine on separate Magic (`InpMagicNumber + 1`) with broker SL/TP (`InpAmortRiskPct = 0.30%`, `InpAmortRR = 1.60`) utilizing idle hedged free margin. Accumulates net realized profit in `g_amortBankUSD` and cancels matching locked Buy+Sell slices until `0.00` lots.
- **Zero-Warning Build:** Replaced all deprecated `POSITION_COMMISSION` references with `GetSelectedPositionNetPnL()` via `HistorySelectByPosition`.

---

## [2.5.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.5.mq5`)

### Fixed
- **Eliminated Permanent `Net = 0.00` Deadlock Trap ("แก้ไม่จบ"):**
  - Removed blind `LOCK_B` / `LOCK_S` zone-flip traps and permanent `EMERG_LOCK` freeze that locked opposing sides at the bottom/top with zero exit path.
  - Fixed `InpMaxTotalLots` clipping bug where hedges got clipped (e.g. `1.77` instead of `2.48`), leaving an unbalanced hedge that bypassed the lot cap to trigger `LOCK_S`.
  - Fixed `ManageSmartOrderPairing` cannibalizing low-entry recovery buys while stranding worst high-entry buys (`SameSideTrimImprovesAvg` guard).
  - Fixed stale `g_beTriggered` / `g_tslTriggered` flags when transitioning into two-sided baskets.

### Added
- **Anti-Deadlock Recovery Engine (`ENUM_RECOVERY_MODE`):**
  - `REC_PARTIAL_TRIM` (default), `REC_HEDGE_UNWIND`, and `REC_CLEAN_SL` (strict no-grid / no-hedge mode).
- **True Partial Lot Shaving (`ClosePartialTicketBXQ` & `ShaveWorstLoserWithBudget`):**
  - Sorts losers by worst loss-per-lot (furthest entry from market) and shaves exact lot slices using profit from winning orders or harvested hedge legs, with dust-volume safety (`SYMBOL_VOLUME_MIN`).
- **Active Hedge Profit Harvest & Reversal Cut (`ManageHedgeUnwind`):**
  - Partial non-locking hedge (`InpHedgeRatio`, default `0.60`, triggered at `InpHedgeDDPct = 6.0%` with momentum confirmation) harvests profit on pullback/reversal and puts 85% toward shaving the worst losing main-basket leg.
  - Cuts losing hedge legs on confirmed trend reversal back toward the main basket instead of holding a giant losing anchor.
- **Active Lock-Breaker (`ManageLockBreaker`):**
  - Automatically detects and incrementally unwinds any `Net ≈ 0` locked basket (including legacy `BXQ_V.2.4` locked trades) in controlled `12%` slices on confirmed M5/M15 directional moves (`ADX >= 20`).
- **Progressive ATR Grid + Anti-Knife Turn Filter:**
  - Replaces tight static-ish grid with `InpGridStepATR = 1.20` × `InpGridStepMult = 1.35` progressive spacing, gentler `InpGridLotMult = 1.15`, `InpGridMaxOrders = 4`, M1 turn/exhaustion filter (`InpGridRequireTurn`), spike-candle skip, and `65%` lot-cap headroom reservation for hedging.
- **Dynamic Fast-Escape Exit, Time Escape & Hard Cycle Stop-Loss:**
  - Lowers exit target to `InpRecoveryExitPct` (`0.05%`) once in recovery, adds `InpMaxCycleHours` near-BE escape, and replaces emergency lock with `InpCycleStopLossPct` (`12.0%`) + `InpSLCooldownMin` (`15m`).

---

## [2.4.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.4.mq5`)

### Added
- **Full MT5 Strategy Tester (Backtest) Support (Quant-Only Fast Mode):**
  - Automatically detects `MQL_TESTER` and `MQL_VISUAL_MODE` in `OnInit()`.
  - Disables all `WebRequest` calls (AI API & Telegram), `CalendarValueHistory()` calls, and live quota file I/O (`SaveQuota`/`LoadQuota`) during backtesting so Strategy Tester never blocks, errors (`4014`), or pollutes live quota files—even if AI/Telegram inputs remain enabled.
  - Bypasses `AI_STRICT_GATE` in Strategy Tester so backtests run seamlessly in 100% Quantitative Mode.
  - Skips dashboard object rendering in non-visual backtests/optimizations (`!g_isVisual`) for maximum backtest speed, and throttles Visual Mode dashboard updates to once every 2 simulated seconds.

---

## [2.3.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.3.mq5`)

### Added
- **Smart Order Pairing (`ManageSmartOrderPairing`):**
  - Automatically pairs profitable open positions (sorted largest profit first) with losing positions (sorted smallest loss first) and closes them together once net profit reaches `InpPairMinProfitPct` (% of Balance).
  - Realizes continuous cashflow while simultaneously clearing losing orders to reduce floating drawdown and margin usage.
- **Percentage-Based Risk Management (`%` of Balance):**
  - Added `InpRiskLotPct` (ATR-normalized % risk lot sizing, fallback `InpFixedLot` when `0`), `InpCycleTargetPct`, `InpCycleTrailPct`, and `InpDailyGoalPct` so targets and lot sizing scale automatically with any account balance.
- **Provider-Agnostic Multi-AI Pool & Auto-Model Selection:**
  - `InpAIModel` now defaults to blank (Auto-Select) and auto-detects + auto-discovers models across **Gemini (`AIza...`)**, **Groq (`gsk_...`)**, **OpenRouter (`sk-or-...` via `DiscoverOpenRouterModel`)**, and **OpenAI (`sk-...`)**.

### Changed
- **Streamlined & Clarified Inputs:** Removed redundant low-level ATR/UI/step inputs into smart internal defaults and rewrote all input labels and groups for clarity.

---

## [2.2.1] - 2026-12-28 (One-Click Windows Updater & Builder)

### Added
- **Turnkey Windows Updater (`scripts/update_bxq.bat`):** Double-click script that automatically runs `git pull --ff-only origin main` and invokes `scripts/build.ps1` to compile and deploy the latest BXQ EA into MetaTrader 5.

---

## [2.2.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.2.mq5`)

### Fixed
- **Groq `HTTP 403 Forbidden` (Cloudflare / MT5 `WebRequest`) Compatibility:**
  - Added standard `Accept: application/json` and `User-Agent` headers to `SendProviderAIRequest()` and `DiscoverGroqModel()` so Cloudflare in front of `api.groq.com` does not reject bare MT5 `WebRequest` calls.
  - Added `HTTP 403` model fallback & `DiscoverGroqModel()` retry for Groq (in case a specific model is restricted on the account) and detailed `HTTP 403` response body logging in the MT5 Experts tab.

---

## [2.1.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.1.mq5`)

### Added
- **Groq Auto-Model Selection & Live Auto-Discovery (`DiscoverGroqModel`):**
  - Replaced hardcoded `llama-3.3-70b-versatile` in `SendProviderAIRequest()` with dynamic model selection (`openai/gpt-oss-20b` default).
  - Added `DiscoverGroqModel()` querying `GET https://api.groq.com/openai/v1/models`, filtering out inactive (`"active":false`) and non-chat/unsuitable models (`whisper`, `tts`, `playai`, `guard`, `safeguard`, `embed`, `vision`, `llava`, `compound`), and ranking fast, JSON-capable free-tier chat models (`openai/gpt-oss-20b` → `llama-3.1-8b-instant` → `qwen/qwen3-32b` → `openai/gpt-oss-120b` → `llama-3.3-70b-versatile`).
  - Added dedicated `g_discoveredGroqModel` cache so mixed Gemini + Groq key pools do not overwrite each other.
  - Added Groq model fallback chain and automatic retry/discovery on model-specific `HTTP 400`, `404`, `503`, `1003`, and `err 5203`, plus explicit `HTTP 401` (`KEY!`) invalid-key handling.
  - Updated dashboard status (`g_apiConnText`) to display the active auto-selected Groq model name and latency.

---

## [2.0.1] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.0.mq5` — API Compatibility Fix)

### Fixed
- **Eliminated `HTTP 400` on Fresh Installs:** Removed the `thinkingConfig.thinking_level` field (which triggered `HTTP 400` on certain Gemini endpoints) and switched default primary model to **`gemini-flash-lite-latest`** (proven ~1.0s response time), with automatic fallback to `gemini-flash-latest` and `gemini-3.8-flash`.
- **Smart `HTTP 400` Recovery & Diagnostics:** Model-specific `HTTP 400` responses now automatically retry the next fallback model; invalid API keys are clearly flagged as `KEY!` (`Invalid API Key`) on the dashboard and printed to the MT5 Experts log.

---

## [2.0.0] - 2026-12-28 (`MQL5/Experts/BXQ_V.2.0.mq5`)

### Added
- **Auto-Adaptive Breakeven & Broker-Side Trailing Stop (`ManageBreakevenAndTrailing`):**
  - Automatically computes live **SL Profiles** based on detected Market Regime and `ATR(14) M5`:
    - `TREND_RUNNER` (`STRONG_TREND`): BE `0.50x ATR`, TSL Start `0.80x ATR`, Trail Distance `0.72x ATR`
    - `BALANCED` (`MODERATE_TREND` / `SQUEEZE_BREAKOUT`): BE `0.42x ATR`, TSL Start `0.65x ATR`, Trail Distance `0.52x ATR`
    - `TIGHT_SCALP` (`CLEAN_RANGE` / `LIQUIDITY_SWEEP`): BE `0.35x ATR`, TSL Start `0.52x ATR`, Trail Distance `0.38x ATR`
    - `NEWS_SHIELD` (`HIGH_VOLATILITY` / `NEWS_WINDOW`): BE `0.30x ATR`, TSL Start `0.45x ATR`, Trail Distance `0.35x ATR`
  - Supports both **single-order runner mode** (`InpLetTSLRideSingle = true`, lets adaptive Broker TSL ride profitable waves past base Scalp Target) and **unified basket BE/TSL** (computes weighted average open price for multi-order same-side baskets).
  - Enforces broker `SYMBOL_TRADE_STOPS_LEVEL` & `SYMBOL_TRADE_FREEZE_LEVEL` safety margins, one-way ratcheting SL updates, and throttled server modifications (`<= 1/sec`).
  - Automatically suspends individual SL modification while in `HEDGE` mode to preserve the No-Loss-Close Zone Hedge structure.
- **Dashboard v2.0 Upgrades:**
  - Added live **SL Profile**, **BE / TSL State** (`ARM` → `BE LOCKED` → `TSL ACTIVE`), and **Guaranteed Locked Profit (`+$XX.XX`)** metrics.
  - Added live green solid horizontal price line (`BXQ2 Auto BE/TSL Stop Loss`) on the chart.
  - Added Telegram notifications when Auto Breakeven or Auto Trailing Stop first locks in profit.
- **Multi-PC Development Tooling:**
  - Added `scripts/build.ps1` to auto-detect MetaEditor and MT5 Terminal Data Folder for one-command compilation and deployment on any Windows machine.

---

## [1.1.0] - 2026-12-28 (`MQL5/Experts/BXQ.mq5` — API & Diagnostics Update)

### Fixed
- **Gemini Model Compatibility (`HTTP 404`):** Updated default free-tier model to `gemini-3.8-flash` with deduplicated fallback chain (`gemini-3.8-flash` → `gemini-flash-lite-latest` → `gemini-flash-latest`).
- **Gemini 3.x Latency Timeout (`err 5203`):** Added `"thinkingConfig": {"thinking_level": "LOW"}` for Gemini 3.x requests and increased `WebRequest` timeout from `12s` to `25s`.
- **Auto-Discovery Model Filtering:** Added `DiscoverGeminiModel()` via `GET /v1beta/models` with strict filtering to exclude non-text models (`tts`, `audio`, `image`, `imagen`, `embedding`, `veo`, `lyria`, `robotics`, `computer`, `live`, `aqa`, `dialog`).
- **Accurate Quota Tracking:** Counted daily API quota strictly on `HTTP 200` responses instead of failed requests.
- **Interactive `AI SCAN NOW`:** Clicking `AI SCAN NOW` now clears temporary error cooldowns before re-testing keys.
- **Dashboard Idle Preview:** Displayed live estimated Smart Hedge and Emergency Lock dollar thresholds even when no positions are open.

### Added
- **Multi-Provider Auto-Detection:** Automatically detects API provider by key prefix (`AIza...` → Gemini, `gsk_...` → Groq, `sk-or-...` → OpenRouter, `sk-...` → OpenAI).
- **Detailed Error Reporting:** Displays exact HTTP status codes (`400`, `403`, `404`, `429`, `TMO`, `URL!`) per slot (`K1–K4`) and logs server error messages to the MT5 Experts tab.

---

## [1.0.0] - 2026-12-28 (`MQL5/Experts/BXQ.mq5`)

### Added
- **Timeframe-Agnostic Multi-TF Market Brain (`M1` / `M5` / `M15` / `H1`):**
  - Simultaneously calculates `EMA(9/21/50/200)`, `ADX/+DI/-DI`, `ATR(14/50)`, `Bollinger Bands`, `RSI`, `Stochastic`, `CCI`, and Swing Liquidity.
  - Auto-selects from **6 Adaptive Scalping Strategies**: `SMC_SWEEP`, `VOL_BREAKOUT`, `TREND_PULLBACK`, `EMA_MOMENTUM`, `BB_REVERSION`, and `DEFENSE`.
- **Continuous Cashflow Engine + No-Loss-Close Recovery Safety Net:**
  - Per-cycle scalp target with dynamic Basket Equity Trailing, daily cashflow goal tracker, daily max-loss circuit breaker, and max spread filter.
  - Built-in Smart Multi-Grid averaging, Smart Hedge / Zone Recovery, and Emergency Neutral Lock (`Net = 0.00`) without realizing mid-recovery losses.
  - Standardized ASCII order comments on every open and close (`BXQ|...`).
- **Free 4-Key Gemini AI Pool:** Supports up to 4 free API keys with automatic failover on `429`/errors, persistent UTC daily quota file (`Common\Files\bxq_ai_quota_v1.txt`), live thinking status, and automatic fallback to 100% free Quantitative mode.
- **Native MT5 Economic Calendar News Filter:** Filters High-Importance news events directly via MT5's built-in `CalendarValueHistory()` API (zero external dependencies).
- **Telegram Bot Alerts:** Native MQL5 `WebRequest` notifications for entries, recovery actions, news defense, API failover, and closed cashflow cycles.
- **Institutional 2-Column On-Chart Dashboard:** Live telemetry panel with interactive buttons (`AUTO SCALP ON/PAUSE`, `AI SCAN NOW`, `CLOSE ALL POSITIONS`) and horizontal chart price lines.
