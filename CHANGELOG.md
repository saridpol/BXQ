# Changelog

All notable changes to **BXQ (Autonomous Multi-Strategy Adaptive Cashflow EA)** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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
