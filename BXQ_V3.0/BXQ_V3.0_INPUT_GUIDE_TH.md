# คู่มือการตั้งค่า Input — BXQ V3.0 (ภาษาไทย)

> **คำเตือนด้านความเสี่ยง:** ค่า `Daily DD 2.00%`, `Account DD 2.00%` และ `Max Cycle Risk 0.75%` คือ **เกณฑ์สั่งตัด/ควบคุมของระบบ** ไม่ใช่การรับประกันผลขาดทุนสูงสุดจริง ในกรณีเกิด Gap, Slippage, สภาพคล่องต่ำ หรือโบรกเกอร์ปฏิเสธคำสั่ง ผลขาดทุนจริงอาจสูงกว่าเกณฑ์ที่ตั้งไว้ได้

---

## กลุ่มที่ 1: General Settings (การตั้งค่าทั่วไป)
| Input | ค่าเริ่มต้น | คำอธิบาย |
| :--- | :---: | :--- |
| `InpMagicNumber` | `880880` | หมายเลขประจำตัวออร์เดอร์หลักของ EA (ส่วน Debt Amortization จะใช้ `Magic + 1`) |
| `InpManageManualPos` | `false` | อนุญาตให้ EA จัดการออร์เดอร์ที่เปิดมือ (`magic=0`) หรือไม่ — **แนะนำ `false`** เพื่อความปลอดภัย |
| `InpAutoTrading` | `true` | เปิด/ปิดการเข้าเทรดอัตโนมัติ |
| `InpOperatingMode` | `BXQ_MODE_PRECISION_REC` | โหมดทำงาน: `PRECISION_ONLY` (ไม่เพิ่มไม้แก้) หรือ `PRECISION_REC` (Precision + Smart Recovery 1 ไม้) |
| `InpMaxSlippagePts` | `80` | ค่า Slippage สูงสุดที่ยอมรับได้ (Points) |
| `InpAllowCloseOtherOnEmerg` | `false` | ปิดออร์เดอร์ของระบบอื่นด้วยหรือไม่เมื่อเกิด Emergency ในโหมด `WHOLE_ACCOUNT` (**แนะนำ `false`**) |

## กลุ่มที่ 2: Market Analysis (การวิเคราะห์ตลาด)
- `InpEmaFast` (`9`), `InpEmaMid` (`21`), `InpEmaSlow` (`50`) — เส้นค่าเฉลี่ย EMA
- `InpAdxPeriod` (`14`), `InpAtrFastPeriod` (`14`), `InpAtrSlowPeriod` (`50`), `InpRsiPeriod` (`14`)
- `InpBbPeriod` (`20`), `InpBbDev` (`2.0`), `InpCciPeriod` (`14`)
- `InpKerPeriod` (`14`), `InpZScorePeriod` (`20`) — คำนวณจากแท่ง M5 ปิดแล้ว (`shift=1`) เท่านั้น
- `InpMinKER_Trend` (`0.38`) — เกณฑ์แยกเทรนด์ชัดเจน
- `InpMaxKER_Reversion` (`0.28`) — เกณฑ์อนุญาต Mean Reversion และ Smart Recovery
- `InpMaxChaseZScore` (`1.80`) — ห้ามไล่ราคาเมื่อ `|Z-Score|` เกินค่านี้
- `InpMinRevZScore` (`1.80`) — ค่า `|Z-Score|` ขั้นต่ำสำหรับกลับตัวในกรอบ
- `InpHighVolATRRatio` (`1.75`), `InpHighVolBarMult` (`2.50`) — บล็อกการเข้าช่วงผันผวนสูง
- `InpSmcMinWickRatio` (`0.45`) — สัดส่วนไส้เทียนขั้นต่ำสำหรับ `SMC_SWEEP`

## กลุ่มที่ 3: Entry Settings (เงื่อนไขการเข้าเทรด)
- เปิด/ปิดกลยุทธ์ย่อยได้ทั้ง 5 ตัว: `TREND_PULLBACK`, `EMA_MOMENTUM`, `VOL_BREAKOUT`, `BB_REVERSION`, `SMC_SWEEP`
- `InpOneTradePerM5Bar` (`true`) — จำกัดไม่เกิน 1 การเข้าใหม่ต่อแท่ง M5
- `InpEntryCooldownSec` (`180`) — พักหลังปิดรอบ (วินาที)
- `InpMaxDailyEntries` (`12`) — จำกัดจำนวนครั้งเข้าเทรดใหม่ต่อวันเซิร์ฟเวอร์
- `InpSkipRollover` (`true`), `InpRolloverStartHr` (`21`), `InpRolloverEndHr` (`0`) — ข้ามช่วง Rollover (รวมชั่วโมง `21, 22, 23, 0`)
- `InpEnablePreBreakFlatten` (`false`), `InpPreBreakHour` (`23`), `InpPreBreakMinute` (`55`), `InpPreBreakWindowMin` (`10`) — ปิดพอร์ตก่อนตลาดพัก
- `InpEnableGapProtect` (`true`), `InpMaxGapATRRatio` (`1.50`), `InpGapPauseMin` (`20`) — พักเทรดหลังเกิด Gap ใหญ่
- `InpMaxConsecLosingCycles` (`3`), `InpConsecPauseMin` (`30`) — พักเทรดหลังแพ้ติดกันครบกำหนด

## กลุ่มที่ 4: Risk Management (บริหารความเสี่ยง — Unified Risk Manager)
| Input | ค่าเริ่มต้น | คำอธิบาย |
| :--- | :---: | :--- |
| `InpInitRiskPct` | `0.25%` | ความเสี่ยงสูงสุดต่อไม้แรก (คำนวณด้วย `OrderCalcProfit()`) |
| `InpRecoveryRiskBudgetPct` | `0.25%` | งบความเสี่ยงสำหรับไม้แก้ Smart Recovery |
| `InpMaxCycleRiskPct` | `0.75%` | เพดานความเสี่ยงรวมสูงสุดทั้งรอบ (Main + Recovery + Unwind + Amort) |
| `InpMaxTotalLots` | `2.00` | เพดานล็อตเปิดรวมทั้งหมด |
| `InpMinMarginLevelPct` | `300.0%` | ระดับ Margin Level ขั้นต่ำก่อนอนุญาตเพิ่มความเสี่ยง |
| `InpSlippageRiskPts` | `30` | เผื่อ Slippage ในสูตรคำนวณความเสี่ยง (Points) |
| `InpCommPerLotRT` | `0.0` | ค่าคอมมิชชันเพิ่มเติมต่อ 1.0 Lot ไป-กลับ (สกุลเงินบัญชี) |

## กลุ่มที่ 5: Smart Recovery (ระบบแก้พอร์ตแบบควบคุม)
- `InpEnableSmartRecovery` (`true`), `InpMaxRecoveryAdds` (`1`), `InpMaxRecoveryLotRatio` (`0.50`) — เพิ่มได้สูงสุด **1 ไม้** ไม่เกิน **50%** ของล็อตเริ่มต้น และ **คง Broker Hard SL ไว้เสมอ**
- `InpRecoveryStepATR` (`1.80`), `InpRecoveryMinZScore` (`1.60`), `InpRecoverySLATR` (`1.60`), `InpRecoveryCooldownSec` (`180`)
- `InpEnableSmartPairing` (`true`), `InpPairMinNetProfitPct` (`0.05%`), `InpPairMinNetProfitUSD` (`0.50`), `InpPairCooldownSec` (`15`)

## กลุ่มที่ 6: Swing Unwind (ทดลอง — ปิดเป็นค่าเริ่มต้น)
- `InpEnableSwingUnwind` (`false`) — ปิดเป็นค่าเริ่มต้นจนกว่าจะทดสอบแยกผ่านเกณฑ์
- ค่าอ้างอิง: `InpUnwindSlicePct` (`15%`), `InpUnwindSLATR` (`1.25`), `InpUnwindTPATR` (`2.00`), `InpUnwindMaxAttempts` (`2`), `InpUnwindCooldownSec` (`240`)

## กลุ่มที่ 7: Debt Amortization (ทดลอง — ปิดเป็นค่าเริ่มต้น)
- `InpEnableDebtAmort` (`false`) — ปิดเป็นค่าเริ่มต้น **หมายเหตุ:** การเปิด Micro-Scalp เพิ่มความเสี่ยงจริง ไม่ใช่การการันตีลบหนี้
- ค่าอ้างอิง: `InpAmortRiskPct` (`0.15%`), `InpAmortRR` (`1.60`), `InpAmortStartDDPct` (`0.40%`), `InpAmortMaxOpen` (`1`), `InpAmortCooldownSec` (`120`)

## กลุ่มที่ 8: Position Management (จัดการตำแหน่ง)
- `InpHardSL_ATR` (`2.00`), `InpInitialTP_R` (`2.00`)
- `InpPartialTP_R` (`1.00`), `InpPartialTPPct` (`40.0%`), `InpBELock_R` (`+0.10R`)
- `InpChandelierATR` (`1.80`), `InpChandelierBars` (`12`), `InpMaxHoldHours` (`5`)
- `InpEnableAutoBE` (`true`), `InpEnableAutoTSL` (`true`)
- `InpBasketTPPct` (`0.0` = ปิด), `InpBasketSLPct` (`0.75%`, ถูกล็อคไม่ให้เกิน `InpMaxCycleRiskPct`)

## กลุ่มที่ 9: Equity Protection (สำคัญสูงสุด)
- `InpDailyDDLimitPct` (`2.00%`), `InpAccountDDLimitPct` (`2.00%`) — ปิดด้วยการใส่ `0` ไม่ได้
- `InpEqProtectionScope`: `EQ_SCOPE_BXQ_ONLY` (ค่าเริ่มต้น) หรือ `EQ_SCOPE_WHOLE_ACCOUNT`
- `InpDailyUnlockMode`: `UNLOCK_MANUAL_ONLY` (ค่าเริ่มต้น) หรือ `UNLOCK_AUTO_NEXT_DAY` (HWM Lock ต้องปลดมือเสมอ)
- **วิธีปลดล็อคฉุกเฉิน:** ตรวจสอบสาเหตุให้เรียบร้อย → ใส่ `InpResetConfirmToken = "RESET_LOCK_V3"` → ปรับ `InpManualResetDailyLock` / `InpManualResetAccountHWM` เป็น `true` → หลังปลดสำเร็จให้ปรับกลับเป็น `false` และลบ Token ออกทันที

## กลุ่มที่ 10–13: News, Spread, Dashboard & Notifications
- **News Filter:** `InpEnableNewsFilter` (`true`), `InpNewsCurrencies` (`"USD"`), `InpNewsBeforeMin` (`30`), `InpNewsAfterMin` (`30`)
- **Spread Filter:** `InpMaxSpreadPts` (`350`), `InpMaxSpreadATRRatio` (`0.14`)
- **Dashboard:** `InpShowDashboard` (`true`), `InpDashRefreshMs` (`500`) — แสดงผลมุมขวาบน
- **Notifications:** `InpEnableTelegram` (`false`), `InpTgBotToken`, `InpTgChatID`, `InpTgTimeoutMs` (`2500`), `InpVerboseLog` (`true`)
