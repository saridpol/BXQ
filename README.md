# BXQ — Autonomous Multi-Strategy Adaptive Cashflow EA (MT5)

> **[English](#-english)** | **[ภาษาไทย](#-ภาษาไทย)** | **[Changelog](CHANGELOG.md)**

---

<a name="-english"></a>
## 🇬🇧 English

**BXQ (`BXQ_V.2.4.mq5`)** is a standalone, timeframe-agnostic **MetaTrader 5 (MQL5)** Expert Advisor built for **continuous scalping cashflow**. It analyzes **4 timeframes simultaneously (`M1`, `M5`, `M15`, `H1`)**, dynamically selects the most suitable trading strategy for live market conditions, protects profits with **Smart Order Pairing (Cashflow + Drawdown Reducer)**, **% Risk Management**, and **Auto-Adaptive Breakeven & Broker Trailing Stop**, supports **Full MT5 Strategy Tester Backtesting (Quant-Only Fast Mode)**, and pairs it with a **Multi-AI Free Pool (Auto-Model Selection across Gemini/Groq/OpenRouter/OpenAI)**, **Native MT5 News Filter**, **No-Loss-Close Recovery Safety Net**, **Telegram Alerts**, and an institutional 2-column **On-Chart Pro Dashboard**.

### Key Features

1. **Timeframe-Agnostic Multi-TF Brain (`M1` / `M5` / `M15` / `H1`):**
   Attach BXQ to *any* chart timeframe. It computes `EMA (9/21/50/200)`, `ADX (+DI/-DI)`, `ATR (14/50)`, `Bollinger Bands`, `RSI`, `Stochastic`, `CCI`, and Swing Liquidity across timeframes to auto-select the best execution TF and strategy:
   | Market Regime | Auto-Selected Strategy | Exec TF | Behavior |
   | :--- | :--- | :---: | :--- |
   | `LIQUIDITY_SWEEP` | `SMC_SWEEP` | `M1` | Fades stop-hunt wicks reclaiming swing highs/lows |
   | `SQUEEZE_BREAKOUT` | `VOL_BREAKOUT` | `M5` | Captures explosive expansion out of BB compression |
   | `STRONG_TREND` | `TREND_PULLBACK` | `M5` | Enters EMA9/21 pullbacks with Stochastic confirmation |
   | `MODERATE_TREND` | `EMA_MOMENTUM` | `M1` | Rides short-term EMA + CCI momentum pushes |
   | `CLEAN_RANGE` | `BB_REVERSION` | `M1` | Ping-pong mean reversion at Bollinger extremes + RSI/Stoch |
   | `HIGH_VOLATILITY` / `NEWS_WINDOW` | `DEFENSE` | `M15` | Pauses new entries and arms tight profit/hedge shields |

2. **Auto-Adaptive Breakeven & Broker Trailing Stop (v2.0):**
   Automatically tunes real broker-side Stop Loss (`S/L`) distances using live `ATR(14) M5`, Spread, and Market Regime:
   | Regime | SL Profile | Auto BE Trigger | Trail Start | Trail Distance |
   | :--- | :--- | :---: | :---: | :---: |
   | `STRONG_TREND` | `TREND_RUNNER` | `0.50 × ATR` | `0.80 × ATR` | `0.72 × ATR` |
   | `MODERATE_TREND` / `SQUEEZE` | `BALANCED` | `0.42 × ATR` | `0.65 × ATR` | `0.52 × ATR` |
   | `CLEAN_RANGE` / `LIQUIDITY_SWEEP` | `TIGHT_SCALP` | `0.35 × ATR` | `0.52 × ATR` | `0.38 × ATR` |
   | `HIGH_VOLATILITY` / `NEWS` | `NEWS_SHIELD` | `0.30 × ATR` | `0.45 × ATR` | `0.35 × ATR` |
   - Works for **single-order runner scalps** (`InpLetTSLRideSingle = true`) AND **unified multi-order same-side baskets** (calculated from weighted average entry price).

3. **No-Loss-Close Recovery Safety Net:**
   - **Smart Multi-Grid:** ATR-scaled averaging with gentle multiplier (`1.20x`), lot cap (`InpMaxTotalLots`), and margin check (`>= 300%`).
   - **Smart Hedge / Zone Recovery:** Triggers on drawdown (`InpHedgeDDPct`) without realizing mid-recovery losses.
   - **Emergency Neutral Lock:** Locks `Net = 0.00` at `InpEmergLockDDPct` to protect capital.
   - **Standardized Comments:** Every open/close order carries an ASCII tag (`BXQ2|SMC_SWEEP|M1`, `BXQ2|GRID_B#1`, `BXQ2|TRAIL_CF_CLOSE`, etc.).

4. **Free 4-Key AI API Pool (Auto-Failover & Persistent Quota):**
   - Configure up to **4 free API keys** (`InpAPIKey1`–`InpAPIKey4`, default `gemini-3.8-flash` with auto-discovery via `/v1beta/models`).
   - Also auto-detects **Groq (`gsk_...`)** with **automatic free-tier model selection & live `/openai/v1/models` auto-discovery**, **OpenRouter (`sk-or-...`)**, and **OpenAI (`sk-...`)** by key prefix.
   - Automatically rotates to the next key on `HTTP 429` or errors, persists daily quota in `Common\Files\bxq_ai_quota_v1.txt` (resets at `00:00 UTC`), and seamlessly falls back to **100% Free Quantitative Mode** if no keys are configured or all keys are exhausted.

5. **Native MT5 Economic Calendar News Filter & Telegram Alerts:**
   - Uses MT5's built-in `CalendarValueHistory()` (zero external news API needed) to pause entries & activate `NEWS_SHIELD` before/after High-Impact events (default: `USD`, ±30 min).
   - Free Telegram Bot API notifications for entries, BE/TSL locks, recovery triggers, news windows, API failover, and closed profit cycles.

6. **Pro 2-Column On-Chart Dashboard:**
   Displays live Account Status, Daily Cashflow Goal Progress Bar, Win Rate & Profit Factor, Auto BE/TSL & Guaranteed Locked Profit, Multi-TF Matrix, Active Strategy & Scores, API Connection & Latency, Live AI Thinking State, Daily Quota Gauge (`Used / Remaining`), News Countdown, and interactive buttons (`AUTO SCALP ON/PAUSE`, `AI SCAN NOW`, `CLOSE ALL`).

### Repository Structure
```text
BXQ/
├── MQL5/
│   └── Experts/
│       ├── BXQ_V.2.4.mq5    # Latest stable EA (v2.4.0 — Recommended, Backtest-Ready)
│       ├── BXQ_V.2.3.mq5    # v2.3.0 EA (Smart Order Pairing & % Risk)
│       ├── BXQ_V.2.2.mq5    # v2.2.0 EA (Groq HTTP 403 fix)
│       ├── BXQ_V.2.1.mq5    # v2.1.0 EA (Groq auto-model selection)
│       ├── BXQ_V.2.0.mq5    # v2.0.0 EA (Auto BE/TSL baseline)
│       └── BXQ.mq5          # v1.1.0 baseline EA
├── scripts/
│   ├── build.ps1            # One-command compile & deploy script for Windows MT5
│   └── update_bxq.bat       # One-click Git pull + compile + deploy for Windows
├── CHANGELOG.md             # Version history
├── README.md                # Bilingual documentation (EN / TH)
└── .gitignore
```

### Quick Start & Development on Another PC

1. **Clone the repository:**
   ```powershell
   git clone https://github.com/saridpol/BXQ.git
   cd BXQ
   ```
2. **Compile & deploy into MetaTrader 5 (Windows):**
   - **One-click update + build:** Double-click **`scripts\update_bxq.bat`** in File Explorer (automatically pulls the latest version from GitHub, compiles, and deploys into MT5).
   - **Or via PowerShell:**
     ```powershell
     powershell -ExecutionPolicy Bypass -File .\scripts\build.ps1
     ```
   *(Auto-detects `metaeditor64.exe` and your MT5 Terminal Data Folder. Or open `MQL5/Experts/BXQ_V.2.4.mq5` directly in MetaEditor and press `F7`.)*
3. **Configure MT5 WebRequest Whitelist (one-time setup):**
   In MT5 go to **`Tools → Options → Expert Advisors`**:
   - Check **`Allow Algorithmic Trading`**
   - Check **`Allow WebRequest for listed URL`** and add:
     - `https://generativelanguage.googleapis.com` *(Gemini Free API)*
     - `https://api.telegram.org` *(Optional: Telegram Bot Alerts)*
     - *(Optional if using other free keys: `https://api.groq.com`, `https://openrouter.ai`)*
4. **Attach to Chart:**
   Right-click **Expert Advisors → Refresh** in MT5 Navigator, drag **`BXQ_V.2.4`** onto any chart (e.g., `XAUUSDm`, any timeframe), enter your optional free API keys / Telegram token, and click **OK**.

> **Disclaimer:** Trading leveraged financial instruments (Forex/CFDs/Gold) carries substantial risk. Always test on a Demo account first and configure lot sizes and daily loss limits appropriate for your account balance.

---

<a name="-ภาษาไทย"></a>
## 🇹🇭 ภาษาไทย

**BXQ (`BXQ_V.2.4.mq5`)** คือ **Expert Advisor (EA) สำหรับ MetaTrader 5 แบบจบในตัวเดียว** ออกแบบมาเพื่อ **เทรดอัตโนมัติแนว Scalping สร้าง Cashflow อย่างต่อเนื่อง** พร้อม **รองรับการ Backtest ใน MT5 Strategy Tester เต็มรูปแบบ (โหมด Quant ล้วนความเร็วสูง)**, **ระบบจับคู่ออร์เดอร์ปิดกำไรลด Drawdown อัจฉริยะ**, **บริหารความเสี่ยงแบบ % ของ Balance**, **Auto-Adaptive Breakeven & Trailing Stop**, **Multi-AI Free Pool เลือกโมเดลอัตโนมัติ (รองรับ Gemini / Groq / OpenRouter / OpenAI)**, **กรองข่าว Native MT5 ฟรี**, **ระบบแก้พอร์ต No-Loss-Close**, **แจ้งเตือน Telegram ฟรี** และ **แดชบอร์ด 2 คอลัมน์**

### ความสามารถหลัก

1. **สมองวิเคราะห์ตลาด 4 Timeframe อัตโนมัติ (`M1 / M5 / M15 / H1`) + 6 กลยุทธ์ Scalping:**
   ลากวางบนกราฟ Timeframe ใดก็ได้ ระบบคำนวณ `EMA (9/21/50/200)`, `ADX (+DI/-DI)`, `ATR (14/50)`, `Bollinger Bands`, `RSI`, `Stochastic`, `CCI` และแนว Swing Liquidity พร้อมเลือกกลยุทธ์ให้อัตโนมัติ:
   - **`SMC_SWEEP` (`M1`):** จับจังหวะกวาด Liquidity / Stop-Hunt แล้วดึงกลับ
   - **`VOL_BREAKOUT` (`M5`):** จับจังหวะระเบิดออกจากกรอบ Bollinger Squeeze
   - **`TREND_PULLBACK` (`M5`):** ดักย่อแตะ `EMA9/21` ตามเทรนด์แข็งแกร่ง (`ADX >= 26`)
   - **`EMA_MOMENTUM` (`M1`):** ตามแรงส่ง Momentum + `CCI` ในเทรนด์ระดับกลาง
   - **`BB_REVERSION` (`M1`):** เก็บเด้งไป-กลับขอบ Bollinger Bands ในตลาดไซด์เวย์
   - **`DEFENSE` (`M15`):** พักการเข้าไม้ใหม่ช่วงข่าวแดงหรือผันผวนผิดปกติ

2. **ระบบ Breakeven & Trailing Stop ปรับค่าอัตโนมัติตามสภาพตลาด (ใหม่ใน v2.0):**
   - ขยับ **Stop Loss (`S/L`) จริงฝั่งโบรกเกอร์** โดยปรับระยะตาม `ATR(14) M5` + Spread + สภาพตลาดเป็น 4 โปรไฟล์ (`TREND_RUNNER`, `BALANCED`, `TIGHT_SCALP`, `NEWS_SHIELD`)
   - รองรับทั้ง **ไม้เดี่ยวแบบปล่อยรันเทรนด์** (`InpLetTSLRideSingle = true`) และ **ตะกร้าหลายไม้ฝั่งเดียว** (ล็อกทุนและตามกำไรอิงราคาเฉลี่ยรวม)
   - งดใส่ SL รายไม้โดยอัตโนมัติเมื่อเข้าโหมด Hedge เพื่อไม่กระทบโครงสร้าง Zone Recovery

3. **ระบบสร้าง Cashflow ต่อเนื่อง + ตาข่ายป้องกันพอร์ต (No-Loss-Close):**
   - ปิดกำไรเป็นรอบ (`InpScalpTargetUSD`) + Trailing Equity + ตัวกรอง Spread สูงสุด + Circuit Breaker คุมขาดทุนรายวัน
   - กรณีผิดทางมี **Smart Multi-Grid**, **Smart Hedge / Zone Recovery**, และ **Emergency Neutral Lock (`Net = 0`)** โดยไม่ปิดไม้ขาดทุนระหว่างทาง พร้อมแนบ Comment ชัดเจนทุกออเดอร์

4. **ระบบ 4-Key Free AI API Pool + สลับคีย์อัตโนมัติ + บันทึกโควต้า:**
   - กรอกฟรี API Key ได้สูงสุด **4 ช่อง** (`InpAPIKey1`–`InpAPIKey4`) ค่าเริ่มต้นใช้ **`gemini-3.8-flash`** (พร้อมระบบ Auto-Discovery ค้นหาโมเดล Flash ล่าสุดอัตโนมัติหาก Google เปลี่ยนรุ่น และรองรับคีย์ฟรีจาก **Groq (`gsk_...`) พร้อมระบบเลือกโมเดลฟรีและค้นหาโมเดลอัตโนมัติ** / **OpenRouter (`sk-or-...`)** ด้วย)
   - สลับไปคีย์ถัดไปทันทีเมื่อติด `HTTP 429` หรือ Error, บันทึกยอดโควต้าที่ใช้ไปแล้ว/คงเหลือลงไฟล์ไม่หายเมื่อรีสตาร์ท MT5, และสลับเป็นโหมด **Quantitative ฟรี 100%** ทันทีหากไม่มีคีย์หรือโควต้าหมด

5. **กรองข่าว Native MT5 ฟรี + แจ้งเตือน Telegram ฟรี + แดชบอร์ดมืออาชีพ:**
   - ดึงปฏิทินข่าวจาก MT5 โดยตรง (`CalendarValueHistory`) ไม่ต้องต่อเว็บข่าวภายนอก
   - แดชบอร์ดแสดงครบ: สถานะบัญชี, Cashflow วันนี้ + แถบเป้าหมาย, Win Rate / Profit Factor, โปรไฟล์ BE/TSL & กำไรที่ล็อกไว้แล้ว, เมทริกซ์ 4 Timeframe, สถานะเชื่อมต่อ API + Latency, **สถานะการคิดสด (`THINKING...`)**, **โควต้า API ใช้ไปแล้ว/คงเหลือ**, สถานะข่าวแดง และปุ่มกดควบคุม 3 ปุ่มบนกราฟ

### วิธีติดตั้งและพัฒนาต่อบนคอมพิวเตอร์เครื่องอื่น

1. **Clone โปรเจกต์จาก GitHub:**
   ```powershell
   git clone https://github.com/saridpol/BXQ.git
   cd BXQ
   ```
2. **อัปเดต + คอมไพล์ลง MT5 อัตโนมัติ (Windows):**
   - **แบบคลิกเดียว:** ดับเบิลคลิกไฟล์ **`scripts\update_bxq.bat`** (ดึงโค้ดล่าสุดจาก GitHub + คอมไพล์ + ติดตั้งลง MT5 ให้อัตโนมัติ)
   - **หรือผ่าน PowerShell:**
     ```powershell
     powershell -ExecutionPolicy Bypass -File .\scripts\build.ps1
     ```
   *(สคริปต์จะค้นหา `metaeditor64.exe` และโฟลเดอร์ Data ของ MT5 ให้อัตโนมัติ หรือจะเปิดไฟล์ `MQL5/Experts/BXQ_V.2.4.mq5` ใน MetaEditor แล้วกด `F7` เองก็ได้)*
3. **ตั้งค่าสิทธิ์ WebRequest ใน MT5 (ทำครั้งเดียว):**
   ไปที่ **`Tools → Options → Expert Advisors`** → ติ๊ก **`Allow Algorithmic Trading`** และ **`Allow WebRequest for listed URL`** แล้วเพิ่ม:
   - `https://generativelanguage.googleapis.com` *(Gemini API ฟรี)*
   - `https://api.telegram.org` *(Telegram Bot ฟรี — ถ้าเปิดใช้งาน)*
4. **เปิดใช้งานบนกราฟ:**
   ใน MT5 Navigator คลิกขวา **Expert Advisors → Refresh** แล้วลาก **`BXQ_V.2.4`** ลงกราฟ (Timeframe ใดก็ได้) กรอก API Key / Telegram ที่ต้องการแล้วกด **OK**

> **คำเตือนความเสี่ยง:** การเทรดสินทรัพย์ที่มีเลเวอเรจมีความเสี่ยงสูง ควรทดสอบบนบัญชี Demo และตั้งค่าล็อต/ลิมิตขาดทุนรายวันให้เหมาะสมกับขนาดเงินทุนก่อนใช้งานจริงเสมอ
