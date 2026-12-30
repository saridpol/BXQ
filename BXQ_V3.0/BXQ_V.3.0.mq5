//+------------------------------------------------------------------+
//|                                                    BXQ_V.3.0.mq5 |
//|     BXQ V3.0 — Hybrid Quant + Controlled Smart Recovery (XAUUSD) |
//|     Priorities: 1) Capital Protection  2) Execution Reliability  |
//|                 3) Controlled Exposure 4) Stable Recovery        |
//|                 5) High-Quality Entries 6) Repeatable Metrics    |
//|                                                                  |
//|     NOTICE: 2.00% Daily / Account DD and 0.75% Cycle Risk are    |
//|     design triggers, NOT guarantees against slippage, market     |
//|     gaps, illiquidity, or broker execution failures.             |
//+------------------------------------------------------------------+
#property copyright "BXQ Quantitative System V3.0"
#property version   "3.00"
#property strict
#property description "BXQ V3.0 Hybrid Quant + Controlled Smart Recovery EA for XAUUSD"

#include "Include\BXQ_Types.mqh"
#include "Include\BXQ_SymbolCompat.mqh"
#include "Include\BXQ_StateStore.mqh"
#include "Include\BXQ_Execution.mqh"
#include "Include\BXQ_EquityProtection.mqh"
#include "Include\BXQ_RiskManager.mqh"
#include "Include\BXQ_MarketAnalysis.mqh"
#include "Include\BXQ_RegimeAndEntry.mqh"
#include "Include\BXQ_PositionManager.mqh"
#include "Include\BXQ_SmartRecovery.mqh"
#include "Include\BXQ_SwingUnwind.mqh"
#include "Include\BXQ_DebtAmort.mqh"
#include "Include\BXQ_Dashboard.mqh"

//==================== 13 INPUT GROUPS ====================//
input group "=== 1. GENERAL SETTINGS ==="
input ulong                   InpMagicNumber             = 880880;                 // EA Magic Number
input bool                    InpManageManualPos         = false;                  // Manage Manual Positions (magic=0) — OFF for safety
input bool                    InpAutoTrading             = true;                   // Enable Automated Trading
input ENUM_BXQ_OPERATING_MODE InpOperatingMode           = BXQ_MODE_PRECISION_REC; // Operating Mode (Precision + Controlled Recovery)
input int                     InpMaxSlippagePts          = 80;                     // Max Allowed Deviation / Slippage (Points)
input bool                    InpAllowCloseOtherOnEmerg  = false;                  // Close non-BXQ positions on Whole-Account Emergency

input group "=== 2. MARKET ANALYSIS ==="
input int                     InpEmaFast                 = 9;                      // Fast EMA Period
input int                     InpEmaMid                  = 21;                     // Medium EMA Period
input int                     InpEmaSlow                 = 50;                     // Slow EMA Period
input int                     InpAdxPeriod               = 14;                     // ADX Period
input int                     InpAtrFastPeriod           = 14;                     // Fast ATR Period (M5)
input int                     InpAtrSlowPeriod           = 50;                     // Slow ATR Period (M5)
input int                     InpRsiPeriod               = 14;                     // RSI Period
input int                     InpBbPeriod                = 20;                     // Bollinger Bands Period
input double                  InpBbDev                   = 2.0;                    // Bollinger Bands Deviation
input int                     InpCciPeriod               = 14;                     // CCI Period
input int                     InpKerPeriod               = 14;                     // Kaufman Efficiency Ratio Period (M5 closed)
input int                     InpZScorePeriod            = 20;                     // Z-Score Period (M5 closed)
input double                  InpMinKER_Trend            = 0.38;                   // Min KER for Strong Trend
input double                  InpMaxKER_Reversion        = 0.28;                   // Max KER for Mean Reversion / Recovery
input double                  InpMaxChaseZScore          = 1.80;                   // Block Trend Chase Beyond |Z-Score|
input double                  InpMinRevZScore            = 1.80;                   // Min |Z-Score| for Mean Reversion
input double                  InpHighVolATRRatio         = 1.75;                   // Block Entries When ATR14/ATR50 >= Value
input double                  InpHighVolBarMult          = 2.50;                   // Block Entries When M5 Bar >= Value x ATR
input double                  InpSmcMinWickRatio         = 0.45;                   // Strict SMC Sweep Min Rejection Wick Ratio

input group "=== 3. ENTRY SETTINGS ==="
input bool                    InpEnableTrendPullback     = true;                   // Enable Strategy: TREND_PULLBACK
input bool                    InpEnableEmaMomentum       = true;                   // Enable Strategy: EMA_MOMENTUM
input bool                    InpEnableVolBreakout       = true;                   // Enable Strategy: VOL_BREAKOUT
input bool                    InpEnableBbReversion       = true;                   // Enable Strategy: BB_REVERSION
input bool                    InpEnableSmcSweep          = true;                   // Enable Strategy: SMC_SWEEP
input bool                    InpOneTradePerM5Bar        = true;                   // Max 1 New Entry per Closed M5 Bar
input int                     InpEntryCooldownSec        = 180;                    // Cooldown After Cycle Close (Seconds)
input int                     InpMaxDailyEntries         = 12;                     // Max New Initial Entries per Server Day
input bool                    InpSkipRollover            = true;                   // Block Rollover Window
input int                     InpRolloverStartHr         = 21;                     // Rollover Start Server Hour (Inclusive)
input int                     InpRolloverEndHr           = 0;                      // Rollover End Server Hour (Inclusive, wraparound-safe)
input bool                    InpEnablePreBreakFlatten   = false;                  // Flatten Managed Positions Before Daily/Weekly Break
input int                     InpPreBreakHour            = 23;                     // Pre-Break Target Hour (Server)
input int                     InpPreBreakMinute          = 55;                     // Pre-Break Target Minute (Server)
input int                     InpPreBreakWindowMin       = 10;                     // Minutes Before Break to Flatten
input bool                    InpEnableGapProtect        = true;                   // Pause Entries After Large Reopen Gap
input double                  InpMaxGapATRRatio          = 1.50;                   // Gap Trigger (x M5 ATR)
input int                     InpGapPauseMin             = 20;                     // Pause Minutes After Gap Event
input int                     InpMaxConsecLosingCycles   = 3;                      // Pause After N Consecutive Losing Cycles
input int                     InpConsecPauseMin          = 30;                     // Pause Minutes After Loss Streak

input group "=== 4. RISK MANAGEMENT ==="
input double                  InpInitRiskPct             = 0.25;                   // Initial Trade Risk (% Cycle Start Equity)
input double                  InpRecoveryRiskBudgetPct   = 0.25;                   // Recovery Addition Risk Budget (% Cycle Start Equity)
input double                  InpMaxCycleRiskPct         = 0.75;                   // Max Planned Cycle Risk (% Cycle Start Equity)
input double                  InpMaxTotalLots            = 2.00;                   // Hard Cap Total Open Lots (incl. Recovery & Amort)
input double                  InpMinMarginLevelPct       = 300.0;                  // Min Margin Level % for New Exposure
input double                  InpSlippageRiskPts         = 30.0;                   // Slippage Allowance in Risk Calc (Points)
input double                  InpCommPerLotRT            = 0.0;                    // Extra Round-Trip Commission Estimate (Account Curr/Lot)

input group "=== 5. SMART RECOVERY ==="
input bool                    InpEnableSmartRecovery     = true;                   // Enable Controlled Smart Recovery
input int                     InpMaxRecoveryAdds         = 1;                      // Max Recovery Additions (Design default: 1)
input double                  InpMaxRecoveryLotRatio     = 0.50;                   // Max Recovery Lot vs Initial Lot (0.05-0.50)
input double                  InpRecoveryStepATR         = 1.80;                   // Min Adverse Spacing (x M5 ATR)
input double                  InpRecoveryMinZScore       = 1.60;                   // Min |Z-Score| Against Basket for Recovery
input double                  InpRecoverySLATR           = 1.60;                   // Hard Broker SL for Recovery Order (x M5 ATR)
input int                     InpRecoveryCooldownSec     = 180;                    // Cooldown Between Recovery Evaluations (Seconds)
input bool                    InpEnableSmartPairing      = true;                   // Enable Risk-Checked Smart Pairing
input double                  InpPairMinNetProfitPct     = 0.05;                   // Min Net Profit for Pairing (% Cycle Eq)
input double                  InpPairMinNetProfitUSD     = 0.50;                   // Min Net Profit Floor for Pairing (Account Curr)
input int                     InpPairCooldownSec         = 15;                     // Cooldown Between Pairing Actions (Seconds)

input group "=== 6. SWING UNWIND (EXPERIMENTAL — OFF BY DEFAULT) ==="
input bool                    InpEnableSwingUnwind       = false;                  // Enable Swing-Extreme Unwind (Experimental)
input double                  InpUnwindSlicePct          = 15.0;                   // Peel Slice % (Ref: 15%)
input double                  InpUnwindSLATR             = 1.25;                   // Re-Lock SL Distance (x M5 ATR)
input double                  InpUnwindTPATR             = 2.00;                   // Target Unwind Distance (x M5 ATR)
input int                     InpUnwindMaxAttempts       = 2;                      // Max Unwind Attempts per Cycle
input int                     InpUnwindCooldownSec       = 240;                    // Cooldown Between Attempts (Seconds)

input group "=== 7. DEBT AMORTIZATION (EXPERIMENTAL — OFF BY DEFAULT) ==="
input bool                    InpEnableDebtAmort         = false;                  // Enable Debt Amortization Micro-Scalp (Experimental)
input double                  InpAmortRiskPct            = 0.15;                   // Risk per Amortization Scalp (% Cycle Eq)
input double                  InpAmortRR                 = 1.60;                   // Amortization Reward:Risk Ratio
input double                  InpAmortStartDDPct         = 0.40;                   // Min Main Basket Floating DD % to Activate
input int                     InpAmortMaxOpen            = 1;                      // Max Concurrent Amortization Positions
input int                     InpAmortCooldownSec        = 120;                    // Cooldown Between Amortization Entries (Seconds)

input group "=== 8. POSITION MANAGEMENT ==="
input double                  InpHardSL_ATR              = 2.00;                   // Initial Hard Broker SL (x M5 ATR)
input double                  InpInitialTP_R             = 2.00;                   // Initial Hard Broker TP (R-Multiple)
input double                  InpPartialTP_R             = 1.00;                   // Partial TP Trigger (R-Multiple)
input double                  InpPartialTPPct            = 40.0;                   // Partial TP Close % (0-99)
input double                  InpBELock_R                = 0.10;                   // Breakeven Lock Offset (+R)
input double                  InpChandelierATR           = 1.80;                   // Chandelier Trail Distance (x M5 ATR)
input int                     InpChandelierBars          = 12;                     // Chandelier Lookback (Closed M5 Bars)
input int                     InpMaxHoldHours            = 5;                      // Max Hold Time-Stop (Hours)
input bool                    InpEnableAutoBE            = true;                   // Enable Breakeven Lock
input bool                    InpEnableAutoTSL           = true;                   // Enable Chandelier Trailing Stop
input double                  InpBasketTPPct             = 0.0;                    // Optional Basket TP (% Cycle Eq, 0 = Off)
input double                  InpBasketSLPct             = 0.75;                   // Hard Basket SL (% Cycle Eq, clamped <= MaxCycleRiskPct)

input group "=== 9. EQUITY PROTECTION (HIGHEST PRIORITY) ==="
input double                  InpDailyDDLimitPct         = 2.00;                   // Daily Equity DD Hard Limit (%)
input double                  InpAccountDDLimitPct       = 2.00;                   // Account Peak-to-Valley DD Hard Limit (%)
input ENUM_BXQ_EQ_SCOPE       InpEqProtectionScope       = EQ_SCOPE_BXQ_ONLY;      // Protection Scope (BXQ-Only vs Whole Account)
input ENUM_BXQ_UNLOCK_MODE    InpDailyUnlockMode         = UNLOCK_MANUAL_ONLY;     // Daily Lock Unlock Policy (HWM Always Manual)
input bool                    InpManualResetDailyLock    = false;                  // Authorized Manual Reset: Daily DD Lock
input bool                    InpManualResetAccountHWM   = false;                  // Authorized Manual Reset: Account HWM Lock
input string                  InpResetConfirmToken       = "";                     // Must Equal "RESET_LOCK_V3" for Manual Reset
input int                     InpEmergMaxRetries         = 10;                     // Emergency Close Retry Log Interval

input group "=== 10. NEWS FILTER ==="
input bool                    InpEnableNewsFilter        = true;                   // Pause Entries on High-Impact MT5 News
input string                  InpNewsCurrencies          = "USD";                  // News Currencies (Comma-Separated)
input int                     InpNewsBeforeMin           = 30;                     // Pause Minutes Before News
input int                     InpNewsAfterMin            = 30;                     // Pause Minutes After News

input group "=== 11. SPREAD FILTER ==="
input int                     InpMaxSpreadPts            = 350;                    // Max Allowed Spread (Points)
input double                  InpMaxSpreadATRRatio       = 0.14;                   // Max Allowed Spread / M5 ATR Ratio

input group "=== 12. DASHBOARD ==="
input bool                    InpShowDashboard           = true;                   // Show Upper-Right Dashboard
input bool                    InpShowChartLines          = false;                  // Reserved: Show Chart Lines
input int                     InpDashRefreshMs           = 500;                    // Dashboard Refresh Throttle (ms)

input group "=== 13. NOTIFICATIONS ==="
input bool                    InpEnableTelegram          = false;                  // Enable Telegram Notifications
input string                  InpTgBotToken              = "";                     // Telegram Bot Token
input string                  InpTgChatID                = "";                     // Telegram Chat ID
input int                     InpTgTimeoutMs             = 2500;                   // Telegram Timeout (ms, kept short!)
input bool                    InpVerboseLog              = true;                   // Verbose Journal Logging

//==================== GLOBAL RUNTIME OBJECTS ====================//
SBXQConfig          g_cfg;
SBXQSymbolSpec      g_spec;
SBXQState           g_state;
SBXQMarketBrain     g_brain;
CBXQExecutor        g_exec;
CBXQMarketAnalysis  g_analysis;
CBXQNewsFilter      g_news;
CBXQDashboard       g_dash;

datetime            g_lastBrainTs = 0;
string              g_lastLog     = "BXQ V3.0 Ready";

//--- Populate config struct with hard safety sanity bounds
void BuildConfig()
{
   g_cfg.magicNumber              = InpMagicNumber;
   g_cfg.amortMagic               = InpMagicNumber + 1;
   g_cfg.manageManualPos          = InpManageManualPos;
   g_cfg.autoTrading              = InpAutoTrading;
   g_cfg.opMode                   = InpOperatingMode;
   g_cfg.maxSlippagePts           = MathMax(1, InpMaxSlippagePts);
   g_cfg.allowOtherSysCloseOnEmerg= InpAllowCloseOtherOnEmerg;

   g_cfg.emaFast                  = MathMax(2, InpEmaFast);
   g_cfg.emaMid                   = MathMax(3, InpEmaMid);
   g_cfg.emaSlow                  = MathMax(5, InpEmaSlow);
   g_cfg.adxPeriod                = MathMax(5, InpAdxPeriod);
   g_cfg.atrFastPeriod            = MathMax(5, InpAtrFastPeriod);
   g_cfg.atrSlowPeriod            = MathMax(10, InpAtrSlowPeriod);
   g_cfg.rsiPeriod                = MathMax(5, InpRsiPeriod);
   g_cfg.stochK                   = 5;
   g_cfg.stochD                   = 3;
   g_cfg.stochSlow                = 3;
   g_cfg.bbPeriod                 = MathMax(5, InpBbPeriod);
   g_cfg.bbDev                    = MathMax(0.5, InpBbDev);
   g_cfg.cciPeriod                = MathMax(5, InpCciPeriod);
   g_cfg.kerPeriod                = MathMax(5, InpKerPeriod);
   g_cfg.zScorePeriod             = MathMax(5, InpZScorePeriod);
   g_cfg.minKER_Trend             = MathMax(0.10, MathMin(0.90, InpMinKER_Trend));
   g_cfg.maxKER_Reversion         = MathMax(0.05, MathMin(0.60, InpMaxKER_Reversion));
   g_cfg.maxChaseZScore           = MathMax(0.50, InpMaxChaseZScore);
   g_cfg.minRevZScore             = MathMax(0.50, InpMinRevZScore);
   g_cfg.highVolATRRatio          = MathMax(1.10, InpHighVolATRRatio);
   g_cfg.highVolBarMult           = MathMax(1.20, InpHighVolBarMult);
   g_cfg.smcMinWickRatio          = MathMax(0.25, MathMin(0.80, InpSmcMinWickRatio));

   g_cfg.enableTrendPullback      = InpEnableTrendPullback;
   g_cfg.enableEmaMomentum        = InpEnableEmaMomentum;
   g_cfg.enableVolBreakout        = InpEnableVolBreakout;
   g_cfg.enableBbReversion        = InpEnableBbReversion;
   g_cfg.enableSmcSweep           = InpEnableSmcSweep;
   g_cfg.oneTradePerM5Bar         = InpOneTradePerM5Bar;
   g_cfg.entryCooldownSec         = MathMax(0, InpEntryCooldownSec);
   g_cfg.maxDailyEntries          = MathMax(1, InpMaxDailyEntries);
   g_cfg.skipRollover             = InpSkipRollover;
   g_cfg.rolloverStartHr          = MathMax(0, MathMin(23, InpRolloverStartHr));
   g_cfg.rolloverEndHr            = MathMax(0, MathMin(23, InpRolloverEndHr));
   g_cfg.enablePreBreakFlatten    = InpEnablePreBreakFlatten;
   g_cfg.preBreakHour             = MathMax(0, MathMin(23, InpPreBreakHour));
   g_cfg.preBreakMinute           = MathMax(0, MathMin(59, InpPreBreakMinute));
   g_cfg.preBreakWindowMin        = MathMax(1, InpPreBreakWindowMin);
   g_cfg.enableGapProtect         = InpEnableGapProtect;
   g_cfg.maxGapATRRatio           = MathMax(0.50, InpMaxGapATRRatio);
   g_cfg.gapPauseMin              = MathMax(1, InpGapPauseMin);
   g_cfg.maxConsecLosingCycles    = MathMax(1, InpMaxConsecLosingCycles);
   g_cfg.consecPauseMin           = MathMax(1, InpConsecPauseMin);

   g_cfg.initRiskPct              = MathMax(0.05, MathMin(2.00, InpInitRiskPct));
   g_cfg.recoveryRiskBudgetPct    = MathMax(0.05, MathMin(1.00, InpRecoveryRiskBudgetPct));
   g_cfg.maxCycleRiskPct          = MathMax(0.10, MathMin(2.00, InpMaxCycleRiskPct));
   g_cfg.maxTotalLots             = MathMax(0.01, InpMaxTotalLots);
   g_cfg.minMarginLevelPct        = MathMax(100.0, InpMinMarginLevelPct);
   g_cfg.slippageRiskPts          = MathMax(0.0, InpSlippageRiskPts);
   g_cfg.commPerLotRT             = MathMax(0.0, InpCommPerLotRT);

   g_cfg.enableSmartRecovery      = InpEnableSmartRecovery;
   g_cfg.maxRecoveryAdds          = MathMax(0, MathMin(3, InpMaxRecoveryAdds));
   g_cfg.maxRecoveryLotRatio      = MathMax(0.05, MathMin(0.50, InpMaxRecoveryLotRatio));
   g_cfg.recoveryStepATR          = MathMax(0.50, InpRecoveryStepATR);
   g_cfg.recoveryMinZScore        = MathMax(0.50, InpRecoveryMinZScore);
   g_cfg.recoverySLATR            = MathMax(0.50, InpRecoverySLATR);
   g_cfg.recoveryCooldownSec      = MathMax(10, InpRecoveryCooldownSec);
   g_cfg.enableSmartPairing       = InpEnableSmartPairing;
   g_cfg.pairMinNetProfitPct      = MathMax(0.0, InpPairMinNetProfitPct);
   g_cfg.pairMinNetProfitUSD      = MathMax(0.0, InpPairMinNetProfitUSD);
   g_cfg.pairCooldownSec          = MathMax(5, InpPairCooldownSec);

   g_cfg.enableSwingUnwind        = InpEnableSwingUnwind;
   g_cfg.unwindSlicePct           = MathMax(5.0, MathMin(30.0, InpUnwindSlicePct));
   g_cfg.unwindSLATR              = MathMax(0.50, InpUnwindSLATR);
   g_cfg.unwindTPATR              = MathMax(0.50, InpUnwindTPATR);
   g_cfg.unwindMaxAttempts        = MathMax(1, InpUnwindMaxAttempts);
   g_cfg.unwindCooldownSec        = MathMax(60, InpUnwindCooldownSec);

   g_cfg.enableDebtAmort          = InpEnableDebtAmort;
   g_cfg.amortRiskPct             = MathMax(0.05, MathMin(0.50, InpAmortRiskPct));
   g_cfg.amortRR                  = MathMax(1.00, InpAmortRR);
   g_cfg.amortStartDDPct          = MathMax(0.10, InpAmortStartDDPct);
   g_cfg.amortMaxOpen             = MathMax(1, MathMin(2, InpAmortMaxOpen));
   g_cfg.amortCooldownSec         = MathMax(30, InpAmortCooldownSec);
   g_cfg.amortMinSpendUSD         = 1.0;

   g_cfg.hardSL_ATR               = MathMax(0.50, InpHardSL_ATR);
   g_cfg.initialTP_R              = MathMax(0.50, InpInitialTP_R);
   g_cfg.partialTP_R              = MathMax(0.0, InpPartialTP_R);
   g_cfg.partialTPPct             = MathMax(0.0, MathMin(99.0, InpPartialTPPct));
   g_cfg.beLock_R                 = MathMax(0.0, InpBELock_R);
   g_cfg.chandelierATR            = MathMax(0.50, InpChandelierATR);
   g_cfg.chandelierBars           = MathMax(3, InpChandelierBars);
   g_cfg.maxHoldHours             = MathMax(0, InpMaxHoldHours);
   g_cfg.enableAutoBE             = InpEnableAutoBE;
   g_cfg.enableAutoTSL            = InpEnableAutoTSL;
   g_cfg.basketTPPct              = MathMax(0.0, InpBasketTPPct);
   g_cfg.basketSLPct              = MathMax(0.0, MathMin(g_cfg.maxCycleRiskPct, InpBasketSLPct));

   // Hard equity protection checks cannot be disabled via ordinary inputs
   g_cfg.dailyDDLimitPct          = (InpDailyDDLimitPct > 0.0)   ? MathMin(20.0, InpDailyDDLimitPct)   : 2.00;
   g_cfg.accountDDLimitPct        = (InpAccountDDLimitPct > 0.0) ? MathMin(20.0, InpAccountDDLimitPct) : 2.00;
   g_cfg.eqScope                  = InpEqProtectionScope;
   g_cfg.dailyUnlockMode          = InpDailyUnlockMode;
   g_cfg.manualResetDailyLock     = InpManualResetDailyLock;
   g_cfg.manualResetAccountHWM    = InpManualResetAccountHWM;
   g_cfg.resetConfirmToken        = InpResetConfirmToken;
   g_cfg.emergMaxRetries          = MathMax(1, InpEmergMaxRetries);

   g_cfg.enableNewsFilter         = InpEnableNewsFilter;
   g_cfg.newsCurrencies           = InpNewsCurrencies;
   g_cfg.newsBeforeMin            = MathMax(1, InpNewsBeforeMin);
   g_cfg.newsAfterMin             = MathMax(1, InpNewsAfterMin);
   g_cfg.maxSpreadPts             = MathMax(1, InpMaxSpreadPts);
   g_cfg.maxSpreadATRRatio        = MathMax(0.02, MathMin(0.50, InpMaxSpreadATRRatio));

   g_cfg.showDashboard            = InpShowDashboard;
   g_cfg.showChartLines           = InpShowChartLines;
   g_cfg.dashRefreshMs            = MathMax(250, InpDashRefreshMs);
   g_cfg.enableTelegram           = InpEnableTelegram;
   g_cfg.tgBotToken               = InpTgBotToken;
   g_cfg.tgChatID                 = InpTgChatID;
   g_cfg.tgTimeoutMs              = MathMax(500, MathMin(5000, InpTgTimeoutMs));
   g_cfg.verboseLog               = InpVerboseLog;
}

//--- Optional short-timeout Telegram alert (never called inside emergency close retry loops!)
void NotifyTelegram(const string msg)
{
   if(!g_cfg.enableTelegram || (bool)MQLInfoInteger(MQL_TESTER)) return;
   if(StringLen(g_cfg.tgBotToken) < 10 || StringLen(g_cfg.tgChatID) < 2) return;

   string url  = "https://api.telegram.org/bot" + g_cfg.tgBotToken + "/sendMessage";
   string esc  = msg;
   StringReplace(esc, "\\", "\\\\");
   StringReplace(esc, "\"", "\\\"");
   StringReplace(esc, "\n", "\\n");
   string body = "{\"chat_id\":\"" + g_cfg.tgChatID + "\",\"text\":\"" + esc + "\"}";
   char post[], res[];
   StringToCharArray(body, post, 0, StringLen(body), CP_UTF8);
   string hdrs = "Content-Type: application/json\r\n";
   string resHdr = "";
   WebRequest("POST", url, hdrs, g_cfg.tgTimeoutMs, post, res, resHdr);
}

void PersistIfDirty(bool &dirty)
{
   if(!dirty) return;
   string err = "";
   if(!SaveStateAtomic(g_state, err))
      Print("BXQ V3.0 [STATE ERROR] ", err);
   dirty = false;
}

//--- Reconcile persisted state against actual live broker positions after startup/restart
void ReconcileStateWithBroker(const SBXQBasketInfo &basket, const SBXQPositionRec &recs[], int posCount)
{
   bool dirty = false;
   if(basket.mainCount == 0 && g_state.inCycle)
   {
      // Broker confirms no managed positions remain — close stale cycle cleanly
      g_state.inCycle             = false;
      g_state.unwindActive        = false;
      g_state.recoveryCount       = 0;
      g_state.cyclePartialDone    = false;
      g_state.cycleTimeStopHit    = false;
      g_state.cycleBeLocked       = false;
      g_state.cycleTslActive      = false;
      g_state.cyclePlannedRiskUSD = 0.0;
      dirty = true;
      Print("BXQ V3.0 [RECONCILE] Broker flat — cleared stale inCycle flag.");
   }
   else if(basket.mainCount > 0)
   {
      // Positions exist on broker — ensure inCycle is active and reconstruct missing metadata safely
      if(!g_state.inCycle)
      {
         g_state.inCycle          = true;
         g_state.cycleID++;
         g_state.cycleStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
         g_state.cycleStartTime   = TimeCurrent();
         g_state.cycleInitLot     = basket.totalLots;
         dirty = true;
         Print("BXQ V3.0 [RECONCILE] Found live managed position(s) without persisted cycle — reconstructed.");
      }

      datetime earliest = TimeCurrent();
      int recFound = 0;
      for(int i = 0; i < posCount; i++)
      {
         if(recs[i].isAmort) continue;
         if(recs[i].openTime > 0 && recs[i].openTime < earliest) earliest = recs[i].openTime;
         if(StringFind(recs[i].comment, "REC_") >= 0) recFound++;
         if(g_state.cycleInitEntryPx <= 0.0) g_state.cycleInitEntryPx = recs[i].openPrice;
         if(g_state.cycleInitRPrice <= 0.0 && recs[i].sl > 0.0)
            g_state.cycleInitRPrice = MathAbs(recs[i].openPrice - recs[i].sl);
      }
      if(g_state.cycleStartTime <= 0 || earliest < g_state.cycleStartTime)
      {
         g_state.cycleStartTime = earliest;
         dirty = true;
      }
      if(recFound > g_state.recoveryCount)
      {
         g_state.recoveryCount = recFound;
         dirty = true;
      }
   }
   PersistIfDirty(dirty);
}

//--- Main autonomous tick/timer cycle
void ProcessCycle()
{
   bool dirty = false;
   datetime now = TimeCurrent();

   RefreshSymbolSpec(_Symbol, g_spec);
   g_news.Update(g_cfg);

   SBXQPositionRec recs[];
   SBXQBasketInfo  basket;
   int posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);

   // 1) HIGHEST PRIORITY: Update Equity Anchors & Evaluate Dual Hard Equity Protection
   UpdateEquityAnchors(g_state, g_cfg, basket, dirty);
   double dailyDDPct = 0.0, accountDDPct = 0.0;
   bool lockedOrEmerg = EvaluateEquityProtection(g_state, g_cfg, g_spec, g_exec, basket,
                                                 dailyDDPct, accountDDPct, dirty);
   if(lockedOrEmerg)
   {
      g_lastLog = g_state.emergencyActive ? ("EMERGENCY: " + g_state.emergencyReason)
                                          : "HARD EQUITY LOCK ACTIVE";
      PersistIfDirty(dirty);
      SBXQRiskSnapshot lockSnap;
      posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
      BuildRiskSnapshot(g_cfg, g_spec, g_state, recs, posCount, dailyDDPct, accountDDPct, lockSnap);
      g_dash.Update(g_cfg, g_spec, g_state, g_brain, basket, lockSnap, g_news, g_exec, g_lastLog);
      return;
   }

   // 2) Update closed-M5 Market Analysis & Regime/Signal (throttled every 2s or on new M5 bar)
   datetime curM5 = iTime(_Symbol, PERIOD_M5, 1);
   if(g_lastBrainTs == 0 || (now - g_lastBrainTs) >= 2 || curM5 != g_brain.barM5Time)
   {
      g_analysis.Update(g_cfg, g_spec, g_brain);
      CheckReopenGapProtection(g_cfg, g_state, g_brain, dirty);
      EvaluateRegimeAndSignal(g_cfg, g_spec, g_state, g_news, g_brain);
      g_lastBrainTs = now;
   }

   // Always keep amort deal accounting reconciled even when main basket is flat
   HarvestAmortDeals(g_cfg, g_state, dirty);

   // Build live risk snapshot for dashboard & gating
   SBXQRiskSnapshot riskSnap;
   BuildRiskSnapshot(g_cfg, g_spec, g_state, recs, posCount, dailyDDPct, accountDDPct, riskSnap);

   // 3) FLAT STATE — evaluate new high-quality entry
   if(basket.mainCount == 0)
   {
      if(g_state.inCycle)
      {
         g_state.inCycle             = false;
         g_state.cyclePartialDone    = false;
         g_state.cycleTimeStopHit    = false;
         g_state.cycleBeLocked       = false;
         g_state.cycleTslActive      = false;
         g_state.recoveryCount       = 0;
         g_state.unwindActive        = false;
         g_state.cyclePlannedRiskUSD = 0.0;
         g_state.lastCycleCloseTime  = now;
         dirty = true;
         g_lastLog = "CYCLE CONFIRMED FLAT";
      }

      // Apply all entry gates
      bool canEnter = (g_state.runtimeAutoOn && g_cfg.autoTrading &&
                       g_brain.dataValid && g_brain.signal != SIG_WAIT &&
                       g_brain.strategy != STRAT_DEFENSE &&
                       basket.amortCount == 0 &&
                       !IsInPreBreakWindow(g_cfg, TimeTradeServer()) &&
                       now >= g_state.lossCooldownUntil &&
                       now >= g_state.gapCooldownUntil &&
                       (g_state.lastCycleCloseTime == 0 || (now - g_state.lastCycleCloseTime) >= g_cfg.entryCooldownSec) &&
                       g_state.dailyEntriesCount < g_cfg.maxDailyEntries &&
                       (!g_cfg.oneTradePerM5Bar || g_brain.barM5Time != g_state.lastEntryBarM5));

      if(canEnter)
      {
         double bid, ask, sprPts, sprPx;
         GetLiveSpread(g_spec, bid, ask, sprPts, sprPx);
         bool isBuy = (g_brain.signal == SIG_BUY);
         double entryPx = isBuy ? ask : bid;
         double slDist  = MathMax(GetMinStopDistancePrice(g_spec, 15), g_brain.atrM5 * g_cfg.hardSL_ATR);
         double tpDist  = slDist * g_cfg.initialTP_R;
         double slPx    = NormalizePriceDynamic(g_spec, isBuy ? (entryPx - slDist) : (entryPx + slDist));
         double tpPx    = NormalizePriceDynamic(g_spec, isBuy ? (entryPx + tpDist) : (entryPx - tpDist));

         double targetRiskUSD = riskSnap.currentEquity * (g_cfg.initRiskPct / 100.0);
         string lotErr = "";
         double lot = ComputeSafeLotByRisk(g_cfg, g_spec, isBuy, entryPx, slPx, targetRiskUSD, g_cfg.maxTotalLots, lotErr);

         if(lot <= 0.0)
         {
            g_lastLog = "ENTRY REJECT: " + lotErr;
            if(g_cfg.verboseLog) Print("BXQ V3.0 [RISK] ", g_lastLog);
         }
         else
         {
            string rej = "";
            if(ApproveExposureIncrease(g_cfg, g_spec, g_state, recs, posCount, basket, ROLE_INITIAL,
                                       isBuy, lot, entryPx, slPx, dailyDDPct, accountDDPct, riskSnap, rej))
            {
               string cmt = SafeComment("BXQ3|" + StrategyToString(g_brain.strategy) + "|M5");
               if(g_exec.OpenMarket(g_spec, g_cfg.magicNumber, g_cfg.maxSlippagePts, isBuy, lot, slPx, tpPx, cmt, 2))
               {
                  double filled = g_exec.LastResult().executedVol;
                  double execPx = (g_exec.LastResult().execPrice > 0.0) ? g_exec.LastResult().execPrice : entryPx;
                  g_state.cycleID++;
                  g_state.inCycle             = true;
                  g_state.cycleStartEquity    = riskSnap.currentEquity;
                  g_state.cycleStartTime      = now;
                  g_state.cycleInitLot        = (filled > 0.0) ? filled : lot;
                  g_state.cycleInitEntryPx    = execPx;
                  g_state.cycleInitRPrice     = MathAbs(execPx - slPx);
                  g_state.cycleInitRiskUSD    = riskSnap.proposedRiskUSD;
                  g_state.cyclePlannedRiskUSD = riskSnap.proposedRiskUSD;
                  g_state.cycleRealizedNetPnL = 0.0;
                  g_state.cyclePartialDone    = false;
                  g_state.cycleTimeStopHit    = false;
                  g_state.cycleBeLocked       = false;
                  g_state.cycleTslActive      = false;
                  g_state.recoveryCount       = 0;
                  g_state.unwindAttempts      = 0;
                  g_state.lastEntryBarM5      = g_brain.barM5Time;
                  g_state.dailyEntriesCount++;
                  dirty = true;

                  g_lastLog = StringFormat("OPEN %s %.3fL %s", isBuy ? "BUY" : "SELL",
                                           g_state.cycleInitLot, StrategyToString(g_brain.strategy));
                  NotifyTelegram(StringFormat("BXQ V3.0 %s %.3f %s | %s | SL:%s TP:%s | Risk:$%.2f",
                                              isBuy ? "BUY" : "SELL", g_state.cycleInitLot, g_spec.symbol,
                                              StrategyToString(g_brain.strategy),
                                              DoubleToString(slPx, g_spec.digits),
                                              DoubleToString(tpPx, g_spec.digits),
                                              riskSnap.proposedRiskUSD));
               }
               else
               {
                  g_lastLog = "OPEN FAIL: " + g_exec.LastResult().summary;
                  Print("BXQ V3.0 [EXEC] ", g_lastLog);
               }
            }
            else
            {
               g_lastLog = "ENTRY BLOCKED: " + rej;
               if(g_cfg.verboseLog) Print("BXQ V3.0 [RISK] ", g_lastLog);
            }
         }
      }

      PersistIfDirty(dirty);
      g_dash.Update(g_cfg, g_spec, g_state, g_brain, basket, riskSnap, g_news, g_exec, g_lastLog);
      return;
   }

   // 4) ACTIVE CYCLE — coherent execution priority:
   //    4a. Precision Position Management (Basket SL/TP, Pre-Break, Time-Stop, Partial TP, BE/Chandelier)
   if(ManagePrecisionPositions(g_cfg, g_spec, g_exec, g_state, g_brain, basket, dirty, g_lastLog))
   {
      posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
      BuildRiskSnapshot(g_cfg, g_spec, g_state, recs, posCount, dailyDDPct, accountDDPct, riskSnap);
      PersistIfDirty(dirty);
      g_dash.Update(g_cfg, g_spec, g_state, g_brain, basket, riskSnap, g_news, g_exec, g_lastLog);
      return;
   }

   //    4b. Selective Smart Pairing (risk-checked)
   if(ManageSmartPairing(g_cfg, g_spec, g_exec, g_state, recs, posCount, basket,
                         dailyDDPct, accountDDPct, dirty, g_lastLog))
   {
      posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
   }
   //    4c. Controlled Smart Recovery (max 1 add, keeps Hard SL, Risk-Manager gated)
   else if(ManageControlledSmartRecovery(g_cfg, g_spec, g_exec, g_state, g_brain, g_news,
                                         recs, posCount, basket, dailyDDPct, accountDDPct, dirty, g_lastLog))
   {
      posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
   }
   //    4d. Optional Swing-Extreme Unwind (OFF by default)
   else if(ManageSwingExtremeUnwind(g_cfg, g_spec, g_exec, g_state, g_brain,
                                    recs, posCount, basket, dailyDDPct, accountDDPct, dirty, g_lastLog))
   {
      posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
   }
   //    4e. Optional Debt Amortization (OFF by default)
   else if(ManageDebtAmortization(g_cfg, g_spec, g_exec, g_state, g_brain, g_news,
                                  recs, posCount, basket, dailyDDPct, accountDDPct, dirty, g_lastLog))
   {
      posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
   }

   BuildRiskSnapshot(g_cfg, g_spec, g_state, recs, posCount, dailyDDPct, accountDDPct, riskSnap);
   PersistIfDirty(dirty);
   g_dash.Update(g_cfg, g_spec, g_state, g_brain, basket, riskSnap, g_news, g_exec, g_lastLog);
}

//==================== EXPERT LIFECYCLE ====================//
int OnInit()
{
   BuildConfig();

   if(!RefreshSymbolSpec(_Symbol, g_spec))
   {
      Print("BXQ V3.0 [FATAL] Invalid symbol specifications for ", _Symbol);
      return INIT_FAILED;
   }

   string indErr = "";
   if(!g_analysis.Init(g_cfg, indErr))
   {
      Print("BXQ V3.0 [FATAL] ", indErr);
      return INIT_FAILED;
   }

   g_exec.Configure(g_cfg.magicNumber, g_cfg.maxSlippagePts, g_spec);

   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   string loadInfo = "";
   LoadState(g_state, g_cfg, eq, loadInfo);
   Print("BXQ V3.0 [INIT] ", loadInfo);

   if(g_spec.isNetting)
      Print("BXQ V3.0 [NOTE] Account is NETTING mode. Opposite-side CloseBy & multi-ticket hedging are disabled; avoid manual/mixed EA trades on this symbol.");

   SBXQPositionRec recs[];
   SBXQBasketInfo  basket;
   int posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
   ReconcileStateWithBroker(basket, recs, posCount);

   g_news.Update(g_cfg);
   g_analysis.Update(g_cfg, g_spec, g_brain);
   EvaluateRegimeAndSignal(g_cfg, g_spec, g_state, g_news, g_brain);

   if(!(bool)MQLInfoInteger(MQL_TESTER))
      EventSetMillisecondTimer(1000);

   double dDD = 0.0, aDD = 0.0, evalEq = 0.0;
   CalcDrawdowns(g_state, g_cfg, basket, dDD, aDD, evalEq);
   SBXQRiskSnapshot snap;
   BuildRiskSnapshot(g_cfg, g_spec, g_state, recs, posCount, dDD, aDD, snap);
   g_dash.Update(g_cfg, g_spec, g_state, g_brain, basket, snap, g_news, g_exec, g_lastLog, true);

   Print(StringFormat("BXQ V3.0 Started | Symbol=%s | Mode=%s | Margin=%s | InitRisk=%.2f%% | MaxCycle=%.2f%% | DailyDD=%.2f%% | AcctDD=%.2f%%",
                      g_spec.symbol,
                      g_cfg.opMode == BXQ_MODE_PRECISION_REC ? "PRECISION+SMART_REC" : "PRECISION_ONLY",
                      g_spec.isHedging ? "HEDGING" : "NETTING",
                      g_cfg.initRiskPct, g_cfg.maxCycleRiskPct,
                      g_cfg.dailyDDLimitPct, g_cfg.accountDDLimitPct));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   bool dirty = true;
   PersistIfDirty(dirty);
   g_analysis.Deinit();
   g_dash.Clear();
}

void OnTick()
{
   ProcessCycle();
}

void OnTimer()
{
   ProcessCycle();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(sparam == BXQ3_PFX + "BTN_AUTO")
   {
      g_state.runtimeAutoOn = !g_state.runtimeAutoOn;
      bool dirty = true;
      PersistIfDirty(dirty);
      g_lastLog = g_state.runtimeAutoOn ? "AUTO RESUMED BY USER" : "AUTO PAUSED BY USER";
   }
   else if(sparam == BXQ3_PFX + "BTN_CLOSE")
   {
      bool dirty = false;
      bool closed = CloseMainCycleVerified(g_cfg, g_spec, g_exec, g_state,
                                           "BXQ3|MANUAL_CLOSE", "MANUAL CLOSE", dirty, g_lastLog);
      g_exec.CancelManagedPendingOrders(g_cfg, true, 3);
      if(!closed) Print("BXQ V3.0 [WARN] Manual close incomplete: ", g_exec.LastCloseVerify());
      PersistIfDirty(dirty);
   }

   SBXQPositionRec recs[];
   SBXQBasketInfo  basket;
   int posCount = ScanManagedPositions(g_cfg, g_spec, recs, basket, true);
   double dDD = 0.0, aDD = 0.0, evalEq = 0.0;
   CalcDrawdowns(g_state, g_cfg, basket, dDD, aDD, evalEq);
   SBXQRiskSnapshot snap;
   BuildRiskSnapshot(g_cfg, g_spec, g_state, recs, posCount, dDD, aDD, snap);
   g_dash.Update(g_cfg, g_spec, g_state, g_brain, basket, snap, g_news, g_exec, g_lastLog, true);
}
//+------------------------------------------------------------------+
