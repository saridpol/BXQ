# BXQ — Hybrid Quant + Controlled Smart Recovery EA (MT5)

> **[English](#-english)** | **[ภาษาไทย](#-ภาษาไทย)** | **[Changelog](CHANGELOG.md)** | **[V3.0 Thai Input Guide](BXQ_V3.0/BXQ_V3.0_INPUT_GUIDE_TH.md)** | **[V3.0 Audit](BXQ_V3.0/BXQ_V3.0_FIVE_VERSION_AUDIT.md)**

---

<a name="-english"></a>
## 🇬🇧 English

**BXQ V3.0 (`MQL5/Experts/BXQ_V.3.0.mq5` — Standalone Single-File)** is a production-oriented **MetaTrader 5 (MQL5)** Expert Advisor designed for **XAUUSD** (including broker suffixes like `XAUUSDm`, `XAUUSD.a`). It combines **closed-M5 quantitative signal generation** (`KER`, `Z-Score`, `M15 S/R`, strict wick-rejected `SMC_SWEEP`), a **single-authority Unified Risk Manager (`OrderCalcProfit()`)**, **dual persistent equity protection (`2.00%` Daily DD & `2.00%` Account Peak-to-Valley HWM DD)**, **verified trade execution**, and **controlled bounded Smart Recovery** (max `1` add, `<= 50%` initial lot, mandatory Hard SL).

> **Important Risk Disclaimer:** The `2.00%` Daily Equity DD, `2.00%` Account Peak-to-Valley DD, and `0.75%` Maximum Planned Cycle Risk are **software trigger/design limits**, **NOT guarantees** against slippage, market gaps, illiquidity, spread spikes, or broker execution failures. Always test on Demo / Strategy Tester first.

### Key Highlights in V3.0

1. **Dual Persistent Equity Protection (`BXQ_EquityProtection`):**
   - **Daily Equity Drawdown (`2.00%`)** anchored to the broker-server trading day boundary (includes floating equity, not just closed deals).
   - **Account Peak-to-Valley Drawdown (`2.00%`)** anchored to a persistent Equity High-Water Mark.
   - **Emergency Close FSM:** blocks all new/recovery/unwind/amort entries, cancels managed pending orders, closes managed positions, verifies `0` remain via re-enumeration, persists lock state, and requires authorized manual unlock (`InpResetConfirmToken = "RESET_LOCK_V3"`).
   - Explicit **`EQ_SCOPE_BXQ_ONLY`** vs **`EQ_SCOPE_WHOLE_ACCOUNT`** mode (never closes other systems' positions unless explicitly enabled).

2. **Single-Authority Unified Risk Manager (`BXQ_RiskManager`):**
   - Exclusively uses **`OrderCalcProfit()`** and **`OrderCalcMargin()`** — **zero arbitrary fallback lots** (rejects trade if calculation fails).
   - Defaults: **`0.25%`** initial risk, **`0.25%`** recovery risk budget, **`0.75%`** max planned cycle risk (including existing main + recovery + unwind + amort + slippage/commission estimates + realized cycle losses).

3. **Verified Execution & Persistent State (`BXQ_Execution` / `BXQ_StateStore`):**
   - Verifies `CTrade` boolean return, `ResultRetcode()`, `ResultDeal()`, `ResultOrder()`, actual filled volume, remaining volume, StopsLevel/FreezeLevel, filling mode, and trade mode.
   - `CloseAllBXQ()` re-enumerates positions after every attempt and returns `true` only when confirmed `0` remain.
   - Versioned atomic state persistence keyed by **`AccountLogin + Symbol + MagicNumber`**, reconciled against live broker positions on startup.
   - Zero 25-second blocking AI `WebRequest()` calls in the trading/protection loop.

4. **Quant Market Analysis & 6-Strategy Closed-M5 Entry (`BXQ_MarketAnalysis` / `BXQ_RegimeAndEntry`):**
   - Validates all 18 active indicator handles (`INVALID_HANDLE`) and every `CopyBuffer()` call.
   - Uses **closed M5 bars (`shift=1`)** with `EMA 9/21/50`, `ADX+DI`, `ATR 14/50`, `RSI`, `Stoch`, `BB`, `CCI`, `KER`, `Z-Score`, and `M15` 20-bar S/R.
   - Explicit priority: `DEFENSE` → `SMC_SWEEP` → `VOL_BREAKOUT` → `TREND_PULLBACK` → `EMA_MOMENTUM` → `BB_REVERSION`.
   - Includes Native MT5 High-Impact News Filter, fixed Rollover wraparound filter (`21:00–00:59`), Spread/ATR gate (`<= 14%`), Max Daily Entries (`12`), optional Pre-Break Flatten, Reopen Gap Protection (`1.5× ATR`), and cycle-based Consecutive Loss Guard (`3` cycles / `30m`).

5. **Precision Position Management & Controlled Smart Recovery:**
   - **Defaults:** `2.0 ATR` Hard SL, `2.0R` TP, `40%` Partial TP @ `1.0R` (persisted flag), `+0.10R` Breakeven, `1.8× ATR` / `12`-bar Chandelier trail, `5h` Time-Stop.
   - **Controlled Smart Recovery:** max **`1`** add, `<= 50%` initial lot, `>= 1.8× ATR` spacing, `KER <= 0.28`, `|Z| >= 1.60`, closed-M5 reversal, **keeps Hard Broker SL active** (never wipes SL to `0.0`).
   - **Smart Pairing:** failure-safe order (closes loser slice first), dynamic `tickSize` tolerance, `CloseBy` only when Hedging + `SYMBOL_ORDER_CLOSEBY`.
   - **Optional Experimental Modules (OFF by default):** Swing-Extreme Unwind & Debt Amortization (both Risk-Manager gated and persisted).
   - **Legacy Excluded:** Unlimited/progressive grid, martingale, auto partial hedge, and lock-breaker are excluded from V3.0 execution (archived in V2.5–V2.7).

6. **Dynamic XAUUSD Compatibility & Upper-Right Dashboard:**
   - Dynamic `Digits`, `Point`, `TickSize`, `TickValue`, `ContractSize`, `VolumeMin/Max/Step`, `StopsLevel`, `FreezeLevel`, `FillingMode`, and Hedging/Netting detection.
   - Throttled upper-right dashboard displaying **Account, Risk, Trading, Recovery, Protection, and Execution** panels.

### Repository Structure

```text
BXQ/
├── MQL5/
│   └── Experts/
│       ├── BXQ_V.3.0.mq5      # Latest Standalone Single-File EA (v3.00 — Recommended, 0 errors/0 warnings)
│       ├── BXQ_V.2.8.mq5      # Legacy v2.80 (Positive-Expectancy Quant Engine)
│       ├── BXQ_V.2.7.mq5      # Legacy v2.70 (Zero-Loss Velocity Recovery)
│       ├── BXQ_V.2.6.mq5      # Legacy v2.60 (4-Layer Recovery + Unwind + Amort)
│       ├── BXQ_V.2.5.mq5      # Legacy v2.50 (Anti-Deadlock Recovery)
│       ├── BXQ_V.2.4.mq5      # Legacy v2.40 (Backtest-Ready Quant-Only)
│       ├── BXQ_V.2.3.mq5      # Legacy v2.30 (Smart Order Pairing & % Risk)
│       ├── BXQ_V.2.2.mq5      # Legacy v2.20 (Groq HTTP 403 fix)
│       ├── BXQ_V.2.1.mq5      # Legacy v2.10 (Groq auto-model selection)
│       ├── BXQ_V.2.0.mq5      # Legacy v2.00 (Auto BE/TSL baseline)
│       └── BXQ.mq5            # Legacy v1.10 baseline
├── BXQ_V3.0/                  # Modular V3.0 source & full documentation suite
│   ├── BXQ_V.3.0.mq5          # Modular orchestrator
│   ├── Include/*.mqh          # 13 modular header files
│   ├── BXQ_V3.0_FIVE_VERSION_AUDIT.md
│   ├── BXQ_V3.0_CHANGELOG.md
│   ├── BXQ_V3.0_TECHNICAL_DOCUMENTATION.md
│   ├── BXQ_V3.0_RISK_MANAGEMENT.md
│   ├── BXQ_V3.0_RECOVERY_ENGINE.md
│   ├── BXQ_V3.0_TEST_REPORT.md
│   └── BXQ_V3.0_INPUT_GUIDE_TH.md
├── scripts/
│   ├── build.ps1              # Compile & deploy EA to MT5 (defaults to BXQ_V.3.0.mq5)
│   └── update_bxq.bat         # One-click Git pull + compile + deploy for Windows
├── CHANGELOG.md
├── README.md
└── .gitignore
```

> **Note:** `BXQ_V.2.9.mq5` is not present in this repository; see [`BXQ_V3.0/BXQ_V3.0_FIVE_VERSION_AUDIT.md`](BXQ_V3.0/BXQ_V3.0_FIVE_VERSION_AUDIT.md) Section 9 for the disclosure and checklist.

### Quick Start (Windows / MetaTrader 5)

1. **Clone or pull latest:**
   ```powershell
   git clone https://github.com/saridpol/BXQ.git
   cd BXQ
   ```
2. **Compile & deploy `BXQ_V.3.0.mq5` to MT5:**
   - **One-click:** Double-click **`scripts\update_bxq.bat`**, **or**
   - **PowerShell:**
     ```powershell
     powershell -ExecutionPolicy Bypass -File .\scripts\build.ps1
     ```
   - **Manual:** Copy `MQL5/Experts/BXQ_V.3.0.mq5` into `<MT5 Data Folder>\MQL5\Experts\` and press **`F7`** in MetaEditor (requires no custom `.mqh` files).
3. **Optional Telegram WebRequest (only if `InpEnableTelegram = true`):**
   `Tools → Options → Expert Advisors → Allow WebRequest for listed URL` → add `https://api.telegram.org`.
4. **Attach to Chart:** Refresh Expert Advisors in Navigator, drag **`BXQ_V.3.0`** onto an `XAUUSD` chart (works on any timeframe; core signals evaluate closed `M5` bars), review inputs (`InpManageManualPos` defaults to `false`), and test on Demo / Strategy Tester first.

---

<a name="-ภาษาไทย"></a>
## 🇹🇭 ภาษาไทย

**BXQ V3.0 (`MQL5/Experts/BXQ_V.3.0.mq5` — ไฟล์เดียวจบในตัว)** คือ **Expert Advisor (EA) สำหรับ MetaTrader 5** ที่ออกแบบมาเพื่อเทรด **`XAUUSD`** (รวมถึง suffix ของโบรกเกอร์ เช่น `XAUUSDm`, `XAUUSD.a`) โดยเน้น **การรักษาเงินทุน ความเสถียรในการส่งคำสั่ง และการควบคุมความเสี่ยงสูงสุด** ผสานสัญญาณเชิงปริมาณจากแท่ง M5 ปิดแล้ว (`KER`, `Z-Score`, `M15 S/R`, `SMC_SWEEP` แบบคัดไส้เทียน) เข้ากับระบบป้องกันพอร์ต 2 ชั้น และ Smart Recovery แบบจำกัดความเสี่ยง

> **คำเตือนด้านความเสี่ยง:** ค่า `Daily DD 2.00%`, `Account DD 2.00%` และ `Max Cycle Risk 0.75%` คือ **เกณฑ์สั่งตัดและออกแบบของระบบ** ไม่ใช่การรับประกันผลขาดทุนสูงสุดจริง หากเกิด Gap, Slippage, สภาพคล่องต่ำ หรือโบรกเกอร์ปฏิเสธคำสั่ง ผลขาดทุนจริงอาจสูงกว่าเกณฑ์ได้ ควรทดสอบบน Demo / Strategy Tester ก่อนใช้งานจริงเสมอ

### ความสามารถเด่นใน V3.0

1. **ระบบปกป้องพอร์ต 2 ชั้นแบบบันทึกถาวร:**
   - **Daily Equity DD (`2.00%`)** อิงต้นวันเซิร์ฟเวอร์ (นับรวมกำไร/ขาดทุนลอยตัวจริง แก้บั๊กเดิมที่นับเฉพาะไม้ปิด)
   - **Account Peak-to-Valley DD (`2.00%`)** อิงจุดสูงสุดของ Equity (`High-Water Mark`) ไม่รีเซ็ตเมื่อปิดเปิด MT5 ใหม่
   - **Emergency Close FSM:** หยุดทุกการเข้า/แก้ไม้ → ยกเลิก Pending → ปิดไม้ที่ EA ดูแล → re-enumerate ยืนยันเหลือ `0` ไม้ → ล็อคค้างไว้จนกว่าจะปลดล็อคมือด้วย Token **`RESET_LOCK_V3`**
2. **Unified Risk Manager จุดเดียว (`OrderCalcProfit()`):**
   - คำนวณความเสี่ยงจาก `OrderCalcProfit()` และ `OrderCalcMargin()` เท่านั้น **ไม่มี fallback fixed lot** (หากคำนวณไม่ได้จะปฏิเสธการเข้าเทรดทันที)
   - ค่าเริ่มต้น: ไม้แรก `0.25%`, ไม้แก้ `0.25%`, ความเสี่ยงรวมสูงสุดทั้งรอบ `0.75%`
3. **ยืนยันคำสั่ง & บันทึกสถานะทนการรีสตาร์ท:**
   - ตรวจ `CTrade` bool, `ResultRetcode()`, `ResultDeal()`, `ResultOrder()`, volume ที่ปิด/เปิดได้จริง, `StopsLevel/FreezeLevel` และ retry
   - บันทึกสถานะแบบ atomic แยกตาม `AccountLogin + Symbol + MagicNumber` และ reconcile กับพอร์ตจริงเมื่อเปิดเครื่องใหม่
   - ตัดการเรียก AI `WebRequest()` แบบบล็อกเธรด 25 วินาทีออกจากลูปเทรดหลัก
4. **กลยุทธ์ Quant ปิดแท่ง M5 + ตัวกรองครบชุด:**
   - ตรวจ indicator handle ทั้ง 18 ตัวและ `CopyBuffer()` ทุกครั้ง
   - 6 กลยุทธ์ตามลำดับความสำคัญ: `DEFENSE` → `SMC_SWEEP` → `VOL_BREAKOUT` → `TREND_PULLBACK` → `EMA_MOMENTUM` → `BB_REVERSION`
   - กรองข่าวแดง MT5 ฟรี, แก้บั๊ก Rollover ชม. 23 (`21:00–00:59`), Spread/ATR (`<= 14%`), Max Daily Entries (`12`), Pre-Break Flatten, Reopen Gap Protection และ Consecutive Loss Guard (`3` รอบ / `30m`)
5. **จัดการตำแหน่ง Precision R & Controlled Smart Recovery:**
   - ค่าเริ่มต้น: `SL = 2.0 ATR`, `TP = 2.0R`, **Partial TP `40% @ 1.0R`** (ไม่ตัดซ้ำหลังรีสตาร์ท), **BE `+0.10R`**, **Chandelier `1.8× ATR` (12 แท่ง)**, **Time-Stop `5 ชม.`**
   - **Smart Recovery:** เพิ่มได้สูงสุด **1 ไม้** ไม่เกิน **50%** ของล็อตเริ่มต้น ระยะห่าง `>= 1.8× ATR`, `KER <= 0.28`, `|Z| >= 1.60` และ **คง Broker Hard SL ไว้เสมอ**
   - **Smart Pairing:** ปิดฝั่งขาดทุนก่อนเพื่อป้องกันเสียไม้กำไรฟรี ใช้ `CloseBy` เฉพาะบัญชี Hedging ที่รองรับ
   - **โมดูลทดลอง (ปิดเป็นค่าเริ่มต้น):** Swing Unwind & Debt Amortization (อยู่ภายใต้ Risk Manager เดียวกัน)
   - **ตัดระบบเสี่ยงเดิมออก:** Progressive/Unlimited Grid, Martingale, Auto Partial Hedge และ Lock-Breaker
6. **แดชบอร์ดมุมขวาบน:** แสดงครบ 6 หมวด (Account, Risk, Trading, Recovery, Protection, Execution)

### เอกสารประกอบ V3.0 ทั้งหมด
- [Audit 5 เวอร์ชัน (V2.5–V2.9)](BXQ_V3.0/BXQ_V3.0_FIVE_VERSION_AUDIT.md)
- [คู่มือการตั้งค่า Input ภาษาไทย](BXQ_V3.0/BXQ_V3.0_INPUT_GUIDE_TH.md)
- [รายละเอียดเทคนิค](BXQ_V3.0/BXQ_V3.0_TECHNICAL_DOCUMENTATION.md)
- [รายละเอียดระบบบริหารความเสี่ยง](BXQ_V3.0/BXQ_V3.0_RISK_MANAGEMENT.md)
- [รายละเอียดระบบแก้พอร์ต](BXQ_V3.0/BXQ_V3.0_RECOVERY_ENGINE.md)
- [รายงานการ Compile และแผนทดสอบ](BXQ_V3.0/BXQ_V3.0_TEST_REPORT.md)
- [Changelog V3.0](BXQ_V3.0/BXQ_V3.0_CHANGELOG.md)

### วิธีติดตั้งใช้งาน (ไฟล์เดียวจบ)
1. **Clone / Pull โค้ดล่าสุด:**
   ```powershell
   git clone https://github.com/saridpol/BXQ.git
   cd BXQ
   ```
2. **Compile และติดตั้งลง MT5:**
   - **คลิกเดียว:** ดับเบิลคลิก **`scripts\update_bxq.bat`**
   - **PowerShell:** `powershell -ExecutionPolicy Bypass -File .\scripts\build.ps1` (ค่าเริ่มต้นเป็น `BXQ_V.3.0.mq5` แล้ว)
   - **แบบ manual:** คัดลอก `MQL5/Experts/BXQ_V.3.0.mq5` ไฟล์เดียวไปวางใน `<MT5 Data Folder>\MQL5\Experts\` แล้วกด **`F7`** ใน MetaEditor
3. *(ทางเลือก)* ถ้าเปิดใช้แจ้งเตือน Telegram ให้เพิ่ม `https://api.telegram.org` ใน **`Tools → Options → Expert Advisors → Allow WebRequest for listed URL`**
4. ลาก **`BXQ_V.3.0`** ลงกราฟ `XAUUSD` (Timeframe ใดก็ได้) โดย `InpManageManualPos` ถูกตั้งเป็น `false` เพื่อความปลอดภัย และควรทดสอบบน Demo / Strategy Tester ก่อนใช้งานจริงครับ
