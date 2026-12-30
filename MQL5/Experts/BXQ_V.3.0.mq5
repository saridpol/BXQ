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
#property description "BXQ V3.0 Standalone Single-File Hybrid Quant + Controlled Smart Recovery EA for XAUUSD"

#include <Trade\Trade.mqh>

//  STANDALONE SINGLE-FILE BUILD (Auto-bundled from BXQ_V3.0/Include/*.mqh)
//  Requires NO external custom .mqh files — only standard <Trade\Trade.mqh>.

//====================================================================
//  INLINED MODULE: BXQ_Types.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                                    BXQ_Types.mqh |
//|     BXQ V3.0 — Shared Types, Enums, Constants & State Structs    |
//|     Hybrid Quant + Controlled Smart Recovery (XAUUSD / MT5)      |
//+------------------------------------------------------------------+


#define BXQ_V3_VERSION       "3.00"
#define BXQ_V3_STATE_VERSION 300
#define BXQ_MAX_POS_SCAN     128
#define BXQ_SEEN_DEALS_CAP   256

//--- Operating modes
enum ENUM_BXQ_OPERATING_MODE
{
   BXQ_MODE_PRECISION_ONLY   = 0, // Precision Quant Only (No Recovery Adds)
   BXQ_MODE_PRECISION_REC    = 1  // Precision + Controlled Smart Recovery (Default)
};

//--- Market regime classification
enum ENUM_BXQ_REGIME
{
   REGIME_UNKNOWN = 0,
   REGIME_STRONG_TREND,
   REGIME_WEAK_TREND,
   REGIME_SIDEWAY,
   REGIME_SQUEEZE_BREAKOUT,
   REGIME_LIQUIDITY_SWEEP,
   REGIME_HIGH_VOLATILITY,
   REGIME_NEWS_WINDOW,
   REGIME_ABNORMAL_SPREAD,
   REGIME_ROLLOVER_BLOCK,
   REGIME_GAP_PROTECTION
};

//--- Strategy identifiers (explicit priority)
enum ENUM_BXQ_STRATEGY
{
   STRAT_DEFENSE = 0,
   STRAT_SMC_SWEEP,
   STRAT_VOL_BREAKOUT,
   STRAT_TREND_PULLBACK,
   STRAT_EMA_MOMENTUM,
   STRAT_BB_REVERSION
};

//--- Signal direction
enum ENUM_BXQ_SIGNAL
{
   SIG_WAIT = 0,
   SIG_BUY  = 1,
   SIG_SELL = -1
};

//--- Equity protection scope
enum ENUM_BXQ_EQ_SCOPE
{
   EQ_SCOPE_BXQ_ONLY      = 0, // Track BXQ-managed exposure relative to equity
   EQ_SCOPE_WHOLE_ACCOUNT = 1  // Track whole-account equity (all EAs + manual)
};

//--- Equity lock reset authorization mode
enum ENUM_BXQ_UNLOCK_MODE
{
   UNLOCK_MANUAL_ONLY     = 0, // Stay locked until authorized manual reset
   UNLOCK_AUTO_NEXT_DAY   = 1  // Daily DD lock resets next server day (HWM still manual)
};

//--- Trade action tag for risk gating
enum ENUM_BXQ_ORDER_ROLE
{
   ROLE_INITIAL = 0,
   ROLE_RECOVERY,
   ROLE_SWING_UNWIND_PEEL,
   ROLE_SWING_UNWIND_RELOCK,
   ROLE_DEBT_AMORT,
   ROLE_SMART_PAIR
};

//--- Dynamic symbol specifications
struct SBXQSymbolSpec
{
   string symbol;
   int    digits;
   double point;
   double tickSize;
   double tickValue;
   double tickValueProfit;
   double tickValueLoss;
   double contractSize;
   double volMin;
   double volMax;
   double volStep;
   int    volDigits;
   long   stopsLevelPts;
   long   freezeLevelPts;
   long   fillingFlags;
   long   tradeMode;
   long   orderMode;
   long   marginMode;
   bool   isHedging;
   bool   isNetting;
   bool   supportsCloseBy;
   bool   valid;
};

//--- Configuration bundle (populated from Inputs in OnInit)
struct SBXQConfig
{
   // General
   ulong                   magicNumber;
   ulong                   amortMagic;
   bool                    manageManualPos;
   bool                    autoTrading;
   ENUM_BXQ_OPERATING_MODE opMode;
   int                     maxSlippagePts;
   bool                    allowOtherSysCloseOnEmerg;

   // Market Analysis
   int                     emaFast;
   int                     emaMid;
   int                     emaSlow;
   int                     adxPeriod;
   int                     atrFastPeriod;
   int                     atrSlowPeriod;
   int                     rsiPeriod;
   int                     stochK;
   int                     stochD;
   int                     stochSlow;
   int                     bbPeriod;
   double                  bbDev;
   int                     cciPeriod;
   int                     kerPeriod;
   int                     zScorePeriod;
   double                  minKER_Trend;
   double                  maxKER_Reversion;
   double                  maxChaseZScore;
   double                  minRevZScore;
   double                  highVolATRRatio;
   double                  highVolBarMult;
   double                  smcMinWickRatio;

   // Entry Settings
   bool                    enableTrendPullback;
   bool                    enableEmaMomentum;
   bool                    enableVolBreakout;
   bool                    enableBbReversion;
   bool                    enableSmcSweep;
   bool                    oneTradePerM5Bar;
   int                     entryCooldownSec;
   int                     maxDailyEntries;
   bool                    skipRollover;
   int                     rolloverStartHr;
   int                     rolloverEndHr;
   bool                    enablePreBreakFlatten;
   int                     preBreakHour;
   int                     preBreakMinute;
   int                     preBreakWindowMin;
   bool                    enableGapProtect;
   double                  maxGapATRRatio;
   int                     gapPauseMin;
   int                     maxConsecLosingCycles;
   int                     consecPauseMin;

   // Risk Management
   double                  initRiskPct;           // Default 0.25%
   double                  recoveryRiskBudgetPct; // Default 0.25%
   double                  maxCycleRiskPct;       // Default 0.75%
   double                  maxTotalLots;
   double                  minMarginLevelPct;
   double                  slippageRiskPts;
   double                  commPerLotRT;          // Optional extra commission estimate (account currency / lot RT)

   // Smart Recovery
   bool                    enableSmartRecovery;
   int                     maxRecoveryAdds;       // Default 1
   double                  maxRecoveryLotRatio;   // Default 0.50 (50% of initial lot)
   double                  recoveryStepATR;       // Default 1.80
   double                  recoveryMinZScore;     // Default 1.60
   double                  recoverySLATR;         // Hard SL for recovery position (never 0!)
   int                     recoveryCooldownSec;
   bool                    enableSmartPairing;
   double                  pairMinNetProfitPct;
   double                  pairMinNetProfitUSD;
   int                     pairCooldownSec;

   // Optional Swing Unwind (OFF by default)
   bool                    enableSwingUnwind;
   double                  unwindSlicePct;
   double                  unwindSLATR;
   double                  unwindTPATR;
   int                     unwindMaxAttempts;
   int                     unwindCooldownSec;

   // Optional Debt Amortization (OFF by default)
   bool                    enableDebtAmort;
   double                  amortRiskPct;
   double                  amortRR;
   double                  amortStartDDPct;
   int                     amortMaxOpen;
   int                     amortCooldownSec;
   double                  amortMinSpendUSD;

   // Position Management
   double                  hardSL_ATR;            // Default 2.0
   double                  initialTP_R;           // Default 2.0
   double                  partialTP_R;           // Default 1.0
   double                  partialTPPct;          // Default 40.0
   double                  beLock_R;              // Default +0.10
   double                  chandelierATR;         // Default 1.8
   int                     chandelierBars;        // Default 12
   int                     maxHoldHours;          // Default 5
   bool                    enableAutoBE;
   bool                    enableAutoTSL;
   double                  basketTPPct;           // Optional basket TP % of cycle start eq (0 = off)
   double                  basketSLPct;           // Hard basket SL % of cycle start eq (clamped <= maxCycleRiskPct if >0)

   // Equity Protection
   double                  dailyDDLimitPct;       // Default 2.00%
   double                  accountDDLimitPct;     // Default 2.00%
   ENUM_BXQ_EQ_SCOPE       eqScope;
   ENUM_BXQ_UNLOCK_MODE    dailyUnlockMode;
   bool                    manualResetDailyLock;  // Require deliberate flip + confirm token
   bool                    manualResetAccountHWM; // Require deliberate flip + confirm token
   string                  resetConfirmToken;     // Must equal "RESET_LOCK_V3"
   int                     emergMaxRetries;

   // News & Spread Filters
   bool                    enableNewsFilter;
   string                  newsCurrencies;
   int                     newsBeforeMin;
   int                     newsAfterMin;
   int                     maxSpreadPts;
   double                  maxSpreadATRRatio;

   // Dashboard & Notifications
   bool                    showDashboard;
   bool                    showChartLines;
   int                     dashRefreshMs;
   bool                    enableTelegram;
   string                  tgBotToken;
   string                  tgChatID;
   int                     tgTimeoutMs;
   bool                    verboseLog;
};

//--- Persistent state (saved atomically, versioned, reconciled on startup)
struct SBXQState
{
   int      schemaVersion;
   long     accountLogin;
   string   symbol;
   ulong    magic;

   // Equity protection
   int      dailyBoundaryDayKey;    // YYYYMMDD server day
   double   dailyStartEquity;
   bool     dailyDDLock;
   double   equityHighWaterMark;
   bool     accountDDLock;
   datetime lastHWMResetTime;
   datetime lastDailyResetTime;

   // Emergency close state machine
   bool     emergencyActive;
   string   emergencyReason;
   int      emergencyRetries;
   datetime emergencyStartedAt;

   // Active cycle tracking
   ulong    cycleID;
   bool     inCycle;
   double   cycleStartEquity;
   datetime cycleStartTime;
   double   cycleInitLot;
   double   cycleInitEntryPx;
   double   cycleInitRPrice;
   double   cycleInitRiskUSD;
   double   cyclePlannedRiskUSD;
   double   cycleRealizedNetPnL;
   bool     cyclePartialDone;
   bool     cycleTimeStopHit;
   bool     cycleBeLocked;
   bool     cycleTslActive;
   int      recoveryCount;
   datetime lastRecoveryTime;
   datetime lastCycleCloseTime;

   // Entry / loss guards
   int      dailyEntriesDayKey;
   int      dailyEntriesCount;
   datetime lastEntryBarM5;
   int      consecLosingCycles;
   datetime lossCooldownUntil;
   datetime gapCooldownUntil;
   datetime lastSeenM5BarTime;
   double   lastSeenM5Close;
   bool     runtimeAutoOn;

   // Swing Unwind state (persisted so restart never strands a peeled position)
   bool     unwindActive;
   bool     unwindPeeledBuy;
   double   unwindLot;
   double   unwindRefPx;
   double   unwindBestPx;
   double   unwindStopPx;
   double   unwindTargetPx;
   int      unwindAttempts;
   int      unwindWins;
   int      unwindStops;
   double   unwindRealizedUSD;
   datetime unwindCooldownUntil;

   // Debt Amortization state
   double   amortBankUSD;
   double   amortGrossProfit;
   double   amortNetProfit;
   double   amortPaidDebt;
   double   amortLotsCleared;
   int      amortWins;
   int      amortLosses;
   datetime amortLastEntryTime;
   datetime amortLastScanTime;
   ulong    amortLastDealTicket;
};

//--- Market analysis snapshot (strictly closed-bar confirmed where applicable)
struct SBXQMarketBrain
{
   bool              dataValid;
   string            invalidReason;
   datetime          barM5Time;

   ENUM_BXQ_REGIME   regime;
   ENUM_BXQ_STRATEGY strategy;
   ENUM_BXQ_SIGNAL   signal;
   string            signalReason;
   string            execTF;

   string            dirM1;
   string            dirM5;
   string            dirM15;
   string            dirH1;

   double            adxM5;
   double            pdiM5;
   double            mdiM5;
   double            adxM15;
   double            atrM5;
   double            atr50M5;
   double            atrRatio;
   double            rsiM1;
   double            rsiM5;
   double            rsiM5Prev;
   double            stochK_M5;
   double            stochD_M5;
   double            cciM5;
   double            bbUpM5;
   double            bbMidM5;
   double            bbLoM5;
   double            bbPosM5;
   double            bbWidthRatio;
   double            ema9_M5;
   double            ema9_M5Prev;
   double            ema21_M5;
   double            ema50_M5;
   double            kerM5;
   double            zScoreM5;
   double            spreadPts;
   double            spreadPrice;
   double            spreadATRRatio;
   double            swingHi5;
   double            swingLo5;
   double            swingHi15;
   double            swingLo15;
   double            m5Open1;
   double            m5High1;
   double            m5Low1;
   double            m5Close1;
   double            m5Open2;
   double            m5High2;
   double            m5Low2;
   double            m5Close2;
   bool              bullPin1;
   bool              bearPin1;
   bool              bullSweep1;
   bool              bearSweep1;
   int               buyScore;
   int               sellScore;
};

//--- Open position record (used by basket inspection, pairing, risk calc)
struct SBXQPositionRec
{
   ulong    ticket;
   ulong    posId;
   ulong    magic;
   bool     isBuy;
   bool     isAmort;
   double   volume;
   double   openPrice;
   double   sl;
   double   tp;
   double   profit;
   double   swap;
   double   entryComm;
   double   netPnL;
   double   pnlPerLot;
   datetime openTime;
   string   comment;
};

//--- Basket summary snapshot
struct SBXQBasketInfo
{
   int      mainCount;
   int      amortCount;
   int      totalCount;
   double   buyLots;
   double   sellLots;
   double   amortLots;
   double   netLots;
   double   totalLots;
   double   avgBuy;
   double   avgSell;
   double   lowestBuy;
   double   highestSell;
   double   floatingNetPnL;
   double   amortFloatingNetPnL;
   bool     allMainHaveSL;
   int      primarySide; // 0 = BUY, 1 = SELL, -1 = NONE
};

//--- Execution result record
struct SBXQExecResult
{
   bool     ok;
   uint     retcode;
   ulong    deal;
   ulong    order;
   double   requestedVol;
   double   executedVol;
   double   remainingVol;
   double   execPrice;
   double   slippagePts;
   int      lastError;
   string   summary;
};

//--- Risk calculation snapshot
struct SBXQRiskSnapshot
{
   double   existingPlannedRiskUSD;
   double   existingAmortRiskUSD;
   double   estimatedCostUSD;
   double   totalExistingRiskUSD;
   double   cycleMaxRiskUSD;
   double   remainingBudgetUSD;
   double   proposedRiskUSD;
   double   dailyDDPct;
   double   accountDDPct;
   double   currentEquity;
   double   currentBalance;
   double   floatingPnL;
   bool     calculationValid;
   string   rejectReason;
};

//--- String helpers for enums
string RegimeToString(ENUM_BXQ_REGIME r)
{
   switch(r)
   {
      case REGIME_STRONG_TREND:     return "STRONG_TREND";
      case REGIME_WEAK_TREND:       return "WEAK_TREND";
      case REGIME_SIDEWAY:          return "SIDEWAY";
      case REGIME_SQUEEZE_BREAKOUT: return "SQUEEZE_BRK";
      case REGIME_LIQUIDITY_SWEEP:  return "LIQ_SWEEP";
      case REGIME_HIGH_VOLATILITY:  return "HIGH_VOL";
      case REGIME_NEWS_WINDOW:      return "NEWS_WINDOW";
      case REGIME_ABNORMAL_SPREAD:  return "HIGH_SPREAD";
      case REGIME_ROLLOVER_BLOCK:   return "ROLLOVER";
      case REGIME_GAP_PROTECTION:   return "GAP_PROTECT";
      default:                      return "UNKNOWN";
   }
}

string StrategyToString(ENUM_BXQ_STRATEGY s)
{
   switch(s)
   {
      case STRAT_SMC_SWEEP:      return "SMC_SWEEP";
      case STRAT_VOL_BREAKOUT:   return "VOL_BREAKOUT";
      case STRAT_TREND_PULLBACK: return "TREND_PULLBACK";
      case STRAT_EMA_MOMENTUM:   return "EMA_MOMENTUM";
      case STRAT_BB_REVERSION:   return "BB_REVERSION";
      default:                   return "DEFENSE";
   }
}

string SignalToString(ENUM_BXQ_SIGNAL s)
{
   if(s == SIG_BUY)  return "BUY";
   if(s == SIG_SELL) return "SELL";
   return "WAIT";
}

string SafeComment(const string txt)
{
   return (StringLen(txt) > 31) ? StringSubstr(txt, 0, 31) : txt;
}

int ServerDayKey(datetime t)
{
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return dt.year * 10000 + dt.mon * 100 + dt.day;
}

//+------------------------------------------------------------------+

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

//====================================================================
//  INLINED MODULE: BXQ_SymbolCompat.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                             BXQ_SymbolCompat.mqh |
//|     BXQ V3.0 — Dynamic XAUUSD / Multi-Broker Compatibility Layer |
//|     Reads contract, volume, tick, stop/freeze, filling & modes   |
//+------------------------------------------------------------------+


//--- Determine decimal digits required for volume normalization
int CalcVolumeDigits(double step)
{
   if(step <= 0.0) return 2;
   int digits = 0;
   double v = step;
   while(digits < 8 && MathAbs(v - MathRound(v)) > 1e-8)
   {
      v *= 10.0;
      digits++;
   }
   return digits;
}

//--- Refresh all dynamic broker symbol specifications
bool RefreshSymbolSpec(const string sym, SBXQSymbolSpec &spec)
{
   spec.symbol          = sym;
   spec.valid           = false;
   spec.digits          = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
   spec.point           = SymbolInfoDouble(sym, SYMBOL_POINT);
   spec.tickSize        = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   spec.tickValue       = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
   spec.tickValueProfit = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   spec.tickValueLoss   = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE_LOSS);
   spec.contractSize    = SymbolInfoDouble(sym, SYMBOL_TRADE_CONTRACT_SIZE);
   spec.volMin          = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   spec.volMax          = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   spec.volStep         = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   spec.volDigits       = CalcVolumeDigits(spec.volStep);
   spec.stopsLevelPts   = (long)SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL);
   spec.freezeLevelPts  = (long)SymbolInfoInteger(sym, SYMBOL_TRADE_FREEZE_LEVEL);
   spec.fillingFlags    = (long)SymbolInfoInteger(sym, SYMBOL_FILLING_MODE);
   spec.tradeMode       = (long)SymbolInfoInteger(sym, SYMBOL_TRADE_MODE);
   spec.orderMode       = (long)SymbolInfoInteger(sym, SYMBOL_ORDER_MODE);
   spec.marginMode      = (long)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   spec.isHedging       = (spec.marginMode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   spec.isNetting       = (spec.marginMode == ACCOUNT_MARGIN_MODE_RETAIL_NETTING ||
                           spec.marginMode == ACCOUNT_MARGIN_MODE_EXCHANGE);
   spec.supportsCloseBy = (spec.isHedging && ((spec.orderMode & SYMBOL_ORDER_CLOSEBY) != 0));

   if(spec.point <= 0.0 || spec.tickSize <= 0.0 || spec.volMin <= 0.0 || spec.volStep <= 0.0 || spec.volMax < spec.volMin)
      return false;

   spec.valid = true;
   return true;
}

//--- Check whether trading is currently permitted on symbol
bool IsSymbolTradable(const SBXQSymbolSpec &spec, bool forCloseOnly = false)
{
   if(!spec.valid) return false;
   if(spec.tradeMode == SYMBOL_TRADE_MODE_DISABLED) return false;
   if(!forCloseOnly && spec.tradeMode == SYMBOL_TRADE_MODE_CLOSEONLY) return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   return true;
}

//--- Floor-normalize lot to broker step/min/max using dynamic digits (NO hardcoded 2!)
double NormalizeLotDynamic(const SBXQSymbolSpec &spec, double vol)
{
   if(!spec.valid || spec.volStep <= 0.0 || vol <= 0.0) return 0.0;
   double out = MathFloor((vol + 1e-10) / spec.volStep) * spec.volStep;
   out = NormalizeDouble(out, spec.volDigits);
   if(out + 1e-10 < spec.volMin) return 0.0;
   if(out > spec.volMax) out = spec.volMax;
   return out;
}

//--- Normalize price to symbol tick size & digits
double NormalizePriceDynamic(const SBXQSymbolSpec &spec, double price)
{
   if(!spec.valid || price <= 0.0) return 0.0;
   double stepped = MathRound(price / spec.tickSize) * spec.tickSize;
   return NormalizeDouble(stepped, spec.digits);
}

//--- Pick best supported filling mode for OrderSend / CTrade
ENUM_ORDER_TYPE_FILLING ResolveFillingMode(const SBXQSymbolSpec &spec)
{
   if((spec.fillingFlags & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   if((spec.fillingFlags & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   return ORDER_FILLING_RETURN;
}

//--- Minimum stop/freeze distance in price units (+ safety buffer points)
double GetMinStopDistancePrice(const SBXQSymbolSpec &spec, int extraPts = 10)
{
   long minPts = MathMax(spec.stopsLevelPts, spec.freezeLevelPts);
   return (double)(minPts + MathMax(0, extraPts)) * spec.point;
}

//--- Validate SL and TP distances against broker StopsLevel / FreezeLevel
bool ValidateSLTPForEntry(const SBXQSymbolSpec &spec, bool isBuy, double entryPrice, double slPrice, double tpPrice, string &errOut)
{
   errOut = "";
   if(!spec.valid || entryPrice <= 0.0) { errOut = "Invalid symbol/entry"; return false; }
   double minDist = GetMinStopDistancePrice(spec, 5);
   if(slPrice > 0.0)
   {
      if(isBuy && slPrice >= entryPrice - minDist)  { errOut = "BUY SL violates StopsLevel"; return false; }
      if(!isBuy && slPrice <= entryPrice + minDist) { errOut = "SELL SL violates StopsLevel"; return false; }
   }
   if(tpPrice > 0.0)
   {
      if(isBuy && tpPrice <= entryPrice + minDist)  { errOut = "BUY TP violates StopsLevel"; return false; }
      if(!isBuy && tpPrice >= entryPrice - minDist) { errOut = "SELL TP violates StopsLevel"; return false; }
   }
   return true;
}

//--- Validate SL modification against current Bid/Ask and StopsLevel/FreezeLevel
bool ValidateSLModify(const SBXQSymbolSpec &spec, bool isBuy, double bid, double ask, double newSL, string &errOut)
{
   errOut = "";
   if(!spec.valid || newSL <= 0.0) { errOut = "Invalid SL"; return false; }
   double minDist = GetMinStopDistancePrice(spec, 10);
   if(isBuy && newSL > bid - minDist)  { errOut = "BUY SL inside stop/freeze zone"; return false; }
   if(!isBuy && newSL < ask + minDist) { errOut = "SELL SL inside stop/freeze zone"; return false; }
   return true;
}

//--- Exact account-currency P/L calculation via MT5 OrderCalcProfit() (NO fallback formulas!)
bool CalcExactProfitUSD(const SBXQSymbolSpec &spec, bool isBuy, double volume, double openPx, double closePx, double &profitOut)
{
   profitOut = 0.0;
   if(!spec.valid || volume <= 0.0 || openPx <= 0.0 || closePx <= 0.0) return false;
   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double calc = 0.0;
   ResetLastError();
   if(!OrderCalcProfit(ot, spec.symbol, volume, openPx, closePx, calc))
      return false;
   if(!MathIsValidNumber(calc))
      return false;
   profitOut = calc;
   return true;
}

//--- Exact account-currency margin requirement via OrderCalcMargin()
bool CalcExactMarginUSD(const SBXQSymbolSpec &spec, bool isBuy, double volume, double price, double &marginOut)
{
   marginOut = 0.0;
   if(!spec.valid || volume <= 0.0 || price <= 0.0) return false;
   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double m = 0.0;
   ResetLastError();
   if(!OrderCalcMargin(ot, spec.symbol, volume, price, m))
      return false;
   if(!MathIsValidNumber(m) || m < 0.0)
      return false;
   marginOut = m;
   return true;
}

//--- Convert price distance to approximate currency cost (used ONLY for slippage allowance buffer)
bool CalcPriceMoveValueUSD(const SBXQSymbolSpec &spec, bool isBuy, double volume, double refPx, double distPx, double &valueOut)
{
   valueOut = 0.0;
   if(distPx <= 0.0) return true;
   double targetPx = isBuy ? (refPx - distPx) : (refPx + distPx);
   if(targetPx <= 0.0) return false;
   double pnl = 0.0;
   if(!CalcExactProfitUSD(spec, isBuy, volume, refPx, targetPx, pnl))
      return false;
   valueOut = MathAbs(pnl);
   return true;
}

//--- Get live spread info
void GetLiveSpread(const SBXQSymbolSpec &spec, double &bid, double &ask, double &spreadPts, double &spreadPrice)
{
   bid = SymbolInfoDouble(spec.symbol, SYMBOL_BID);
   ask = SymbolInfoDouble(spec.symbol, SYMBOL_ASK);
   spreadPrice = (ask > bid && bid > 0.0) ? (ask - bid) : 0.0;
   spreadPts   = (spec.point > 0.0) ? (spreadPrice / spec.point) : 0.0;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_StateStore.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                               BXQ_StateStore.mqh |
//|     BXQ V3.0 — Versioned Atomic Persistent State & Recovery      |
//|     Keyed by AccountLogin + Symbol + MagicNumber (FILE_COMMON)   |
//+------------------------------------------------------------------+


string SanitizeFileToken(string s)
{
   StringReplace(s, ".", "_");
   StringReplace(s, "/", "_");
   StringReplace(s, "\\", "_");
   StringReplace(s, ":", "_");
   StringReplace(s, " ", "_");
   return s;
}

string BuildStateFilePath(long login, const string sym, ulong magic)
{
   return StringFormat("BXQ_V3\\state_%I64d_%s_%I64u.dat", login, SanitizeFileToken(sym), magic);
}

void InitDefaultState(SBXQState &st, const SBXQConfig &cfg, double currentEquity)
{
   ZeroMemory(st);
   st.schemaVersion       = BXQ_V3_STATE_VERSION;
   st.accountLogin        = AccountInfoInteger(ACCOUNT_LOGIN);
   st.symbol              = _Symbol;
   st.magic               = cfg.magicNumber;
   st.dailyBoundaryDayKey = ServerDayKey(TimeTradeServer());
   st.dailyStartEquity    = currentEquity;
   st.dailyDDLock         = false;
   st.equityHighWaterMark = currentEquity;
   st.accountDDLock       = false;
   st.dailyEntriesDayKey  = st.dailyBoundaryDayKey;
   st.dailyEntriesCount   = 0;
   st.runtimeAutoOn       = cfg.autoTrading;
}

//--- Serialize a single key=value line
void WriteKV(int h, const string k, const string v)
{
   FileWriteString(h, k + "=" + v + "\r\n");
}

//--- Atomic write to temp file then swap via FileMove
//--- NOTE: Skip FILE_COMMON inside Strategy Tester so backtests never poison each other or live/demo state!
bool SaveStateAtomic(const SBXQState &st, string &errOut)
{
   errOut = "";
   if((bool)MQLInfoInteger(MQL_TESTER))
      return true;

   string path = BuildStateFilePath(st.accountLogin, st.symbol, st.magic);
   string tmp  = path + ".tmp";

   // Ensure folder exists (FileOpen creates nested folders in FILE_COMMON on MT5)
   ResetLastError();
   int h = FileOpen(tmp, FILE_WRITE | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE)
   {
      errOut = StringFormat("FileOpen write failed (%d): %s", GetLastError(), tmp);
      return false;
   }

   WriteKV(h, "schemaVersion",        IntegerToString(BXQ_V3_STATE_VERSION));
   WriteKV(h, "accountLogin",         IntegerToString(st.accountLogin));
   WriteKV(h, "symbol",               st.symbol);
   WriteKV(h, "magic",                IntegerToString((long)st.magic));

   WriteKV(h, "dailyBoundaryDayKey",  IntegerToString(st.dailyBoundaryDayKey));
   WriteKV(h, "dailyStartEquity",     DoubleToString(st.dailyStartEquity, 6));
   WriteKV(h, "dailyDDLock",          st.dailyDDLock ? "1" : "0");
   WriteKV(h, "equityHighWaterMark",  DoubleToString(st.equityHighWaterMark, 6));
   WriteKV(h, "accountDDLock",        st.accountDDLock ? "1" : "0");
   WriteKV(h, "lastHWMResetTime",     IntegerToString((long)st.lastHWMResetTime));
   WriteKV(h, "lastDailyResetTime",   IntegerToString((long)st.lastDailyResetTime));

   WriteKV(h, "emergencyActive",      st.emergencyActive ? "1" : "0");
   WriteKV(h, "emergencyReason",      st.emergencyReason);
   WriteKV(h, "emergencyRetries",     IntegerToString(st.emergencyRetries));
   WriteKV(h, "emergencyStartedAt",   IntegerToString((long)st.emergencyStartedAt));

   WriteKV(h, "cycleID",              IntegerToString((long)st.cycleID));
   WriteKV(h, "inCycle",              st.inCycle ? "1" : "0");
   WriteKV(h, "cycleStartEquity",     DoubleToString(st.cycleStartEquity, 6));
   WriteKV(h, "cycleStartTime",       IntegerToString((long)st.cycleStartTime));
   WriteKV(h, "cycleInitLot",         DoubleToString(st.cycleInitLot, 8));
   WriteKV(h, "cycleInitEntryPx",     DoubleToString(st.cycleInitEntryPx, 8));
   WriteKV(h, "cycleInitRPrice",      DoubleToString(st.cycleInitRPrice, 8));
   WriteKV(h, "cycleInitRiskUSD",     DoubleToString(st.cycleInitRiskUSD, 6));
   WriteKV(h, "cyclePlannedRiskUSD",  DoubleToString(st.cyclePlannedRiskUSD, 6));
   WriteKV(h, "cycleRealizedNetPnL",  DoubleToString(st.cycleRealizedNetPnL, 6));
   WriteKV(h, "cyclePartialDone",     st.cyclePartialDone ? "1" : "0");
   WriteKV(h, "cycleTimeStopHit",     st.cycleTimeStopHit ? "1" : "0");
   WriteKV(h, "cycleBeLocked",        st.cycleBeLocked ? "1" : "0");
   WriteKV(h, "cycleTslActive",       st.cycleTslActive ? "1" : "0");
   WriteKV(h, "recoveryCount",        IntegerToString(st.recoveryCount));
   WriteKV(h, "lastRecoveryTime",     IntegerToString((long)st.lastRecoveryTime));
   WriteKV(h, "lastCycleCloseTime",   IntegerToString((long)st.lastCycleCloseTime));

   WriteKV(h, "dailyEntriesDayKey",   IntegerToString(st.dailyEntriesDayKey));
   WriteKV(h, "dailyEntriesCount",    IntegerToString(st.dailyEntriesCount));
   WriteKV(h, "lastEntryBarM5",       IntegerToString((long)st.lastEntryBarM5));
   WriteKV(h, "consecLosingCycles",   IntegerToString(st.consecLosingCycles));
   WriteKV(h, "lossCooldownUntil",    IntegerToString((long)st.lossCooldownUntil));
   WriteKV(h, "gapCooldownUntil",     IntegerToString((long)st.gapCooldownUntil));
   WriteKV(h, "lastSeenM5BarTime",    IntegerToString((long)st.lastSeenM5BarTime));
   WriteKV(h, "lastSeenM5Close",      DoubleToString(st.lastSeenM5Close, 8));
   WriteKV(h, "runtimeAutoOn",        st.runtimeAutoOn ? "1" : "0");

   WriteKV(h, "unwindActive",         st.unwindActive ? "1" : "0");
   WriteKV(h, "unwindPeeledBuy",      st.unwindPeeledBuy ? "1" : "0");
   WriteKV(h, "unwindLot",            DoubleToString(st.unwindLot, 8));
   WriteKV(h, "unwindRefPx",          DoubleToString(st.unwindRefPx, 8));
   WriteKV(h, "unwindBestPx",         DoubleToString(st.unwindBestPx, 8));
   WriteKV(h, "unwindStopPx",         DoubleToString(st.unwindStopPx, 8));
   WriteKV(h, "unwindTargetPx",       DoubleToString(st.unwindTargetPx, 8));
   WriteKV(h, "unwindAttempts",       IntegerToString(st.unwindAttempts));
   WriteKV(h, "unwindWins",           IntegerToString(st.unwindWins));
   WriteKV(h, "unwindStops",          IntegerToString(st.unwindStops));
   WriteKV(h, "unwindRealizedUSD",    DoubleToString(st.unwindRealizedUSD, 6));
   WriteKV(h, "unwindCooldownUntil",  IntegerToString((long)st.unwindCooldownUntil));

   WriteKV(h, "amortBankUSD",         DoubleToString(st.amortBankUSD, 6));
   WriteKV(h, "amortGrossProfit",     DoubleToString(st.amortGrossProfit, 6));
   WriteKV(h, "amortNetProfit",       DoubleToString(st.amortNetProfit, 6));
   WriteKV(h, "amortPaidDebt",        DoubleToString(st.amortPaidDebt, 6));
   WriteKV(h, "amortLotsCleared",     DoubleToString(st.amortLotsCleared, 8));
   WriteKV(h, "amortWins",            IntegerToString(st.amortWins));
   WriteKV(h, "amortLosses",          IntegerToString(st.amortLosses));
   WriteKV(h, "amortLastEntryTime",   IntegerToString((long)st.amortLastEntryTime));
   WriteKV(h, "amortLastScanTime",    IntegerToString((long)st.amortLastScanTime));
   WriteKV(h, "amortLastDealTicket",  IntegerToString((long)st.amortLastDealTicket));
   WriteKV(h, "END_MARKER",           "OK");

   FileFlush(h);
   FileClose(h);

   ResetLastError();
   if(!FileMove(tmp, FILE_COMMON, path, FILE_COMMON | FILE_REWRITE))
   {
      errOut = StringFormat("FileMove failed (%d): %s -> %s", GetLastError(), tmp, path);
      return false;
   }
   return true;
}

//--- Load persisted state and verify completeness & identity
bool LoadState(SBXQState &st, const SBXQConfig &cfg, double currentEquity, string &infoOut)
{
   infoOut = "";
   InitDefaultState(st, cfg, currentEquity);

   if((bool)MQLInfoInteger(MQL_TESTER))
   {
      infoOut = "Strategy Tester mode — isolated clean state (FILE_COMMON skipped)";
      return false;
   }

   string path = BuildStateFilePath(st.accountLogin, st.symbol, st.magic);

   if(!FileIsExist(path, FILE_COMMON))
   {
      infoOut = "No prior state file (fresh start)";
      return false;
   }

   int h = FileOpen(path, FILE_READ | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE)
   {
      infoOut = StringFormat("State open error (%d) — starting safely", GetLastError());
      return false;
   }

   bool endMarkerOk = false;
   SBXQState tmp = st;

   while(!FileIsEnding(h))
   {
      string line = FileReadString(h);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(line == "") continue;
      int eq = StringFind(line, "=");
      if(eq <= 0) continue;
      string k = StringSubstr(line, 0, eq);
      string v = StringSubstr(line, eq + 1);

      if(k == "schemaVersion")           tmp.schemaVersion       = (int)StringToInteger(v);
      else if(k == "accountLogin")       tmp.accountLogin        = StringToInteger(v);
      else if(k == "symbol")             tmp.symbol              = v;
      else if(k == "magic")              tmp.magic               = (ulong)StringToInteger(v);
      else if(k == "dailyBoundaryDayKey")tmp.dailyBoundaryDayKey = (int)StringToInteger(v);
      else if(k == "dailyStartEquity")   tmp.dailyStartEquity    = StringToDouble(v);
      else if(k == "dailyDDLock")        tmp.dailyDDLock         = (v == "1");
      else if(k == "equityHighWaterMark")tmp.equityHighWaterMark = StringToDouble(v);
      else if(k == "accountDDLock")      tmp.accountDDLock       = (v == "1");
      else if(k == "lastHWMResetTime")   tmp.lastHWMResetTime    = (datetime)StringToInteger(v);
      else if(k == "lastDailyResetTime") tmp.lastDailyResetTime  = (datetime)StringToInteger(v);
      else if(k == "emergencyActive")    tmp.emergencyActive     = (v == "1");
      else if(k == "emergencyReason")    tmp.emergencyReason     = v;
      else if(k == "emergencyRetries")   tmp.emergencyRetries    = (int)StringToInteger(v);
      else if(k == "emergencyStartedAt") tmp.emergencyStartedAt  = (datetime)StringToInteger(v);
      else if(k == "cycleID")            tmp.cycleID             = (ulong)StringToInteger(v);
      else if(k == "inCycle")            tmp.inCycle             = (v == "1");
      else if(k == "cycleStartEquity")   tmp.cycleStartEquity    = StringToDouble(v);
      else if(k == "cycleStartTime")     tmp.cycleStartTime      = (datetime)StringToInteger(v);
      else if(k == "cycleInitLot")       tmp.cycleInitLot        = StringToDouble(v);
      else if(k == "cycleInitEntryPx")   tmp.cycleInitEntryPx    = StringToDouble(v);
      else if(k == "cycleInitRPrice")    tmp.cycleInitRPrice     = StringToDouble(v);
      else if(k == "cycleInitRiskUSD")   tmp.cycleInitRiskUSD    = StringToDouble(v);
      else if(k == "cyclePlannedRiskUSD")tmp.cyclePlannedRiskUSD = StringToDouble(v);
      else if(k == "cycleRealizedNetPnL")tmp.cycleRealizedNetPnL = StringToDouble(v);
      else if(k == "cyclePartialDone")   tmp.cyclePartialDone    = (v == "1");
      else if(k == "cycleTimeStopHit")   tmp.cycleTimeStopHit    = (v == "1");
      else if(k == "cycleBeLocked")      tmp.cycleBeLocked       = (v == "1");
      else if(k == "cycleTslActive")     tmp.cycleTslActive      = (v == "1");
      else if(k == "recoveryCount")      tmp.recoveryCount       = (int)StringToInteger(v);
      else if(k == "lastRecoveryTime")   tmp.lastRecoveryTime    = (datetime)StringToInteger(v);
      else if(k == "lastCycleCloseTime") tmp.lastCycleCloseTime  = (datetime)StringToInteger(v);
      else if(k == "dailyEntriesDayKey") tmp.dailyEntriesDayKey  = (int)StringToInteger(v);
      else if(k == "dailyEntriesCount")  tmp.dailyEntriesCount   = (int)StringToInteger(v);
      else if(k == "lastEntryBarM5")     tmp.lastEntryBarM5      = (datetime)StringToInteger(v);
      else if(k == "consecLosingCycles") tmp.consecLosingCycles  = (int)StringToInteger(v);
      else if(k == "lossCooldownUntil")  tmp.lossCooldownUntil   = (datetime)StringToInteger(v);
      else if(k == "gapCooldownUntil")   tmp.gapCooldownUntil    = (datetime)StringToInteger(v);
      else if(k == "lastSeenM5BarTime")  tmp.lastSeenM5BarTime   = (datetime)StringToInteger(v);
      else if(k == "lastSeenM5Close")    tmp.lastSeenM5Close     = StringToDouble(v);
      else if(k == "runtimeAutoOn")      tmp.runtimeAutoOn       = (v == "1");
      else if(k == "unwindActive")       tmp.unwindActive        = (v == "1");
      else if(k == "unwindPeeledBuy")    tmp.unwindPeeledBuy     = (v == "1");
      else if(k == "unwindLot")          tmp.unwindLot           = StringToDouble(v);
      else if(k == "unwindRefPx")        tmp.unwindRefPx         = StringToDouble(v);
      else if(k == "unwindBestPx")       tmp.unwindBestPx        = StringToDouble(v);
      else if(k == "unwindStopPx")       tmp.unwindStopPx        = StringToDouble(v);
      else if(k == "unwindTargetPx")     tmp.unwindTargetPx      = StringToDouble(v);
      else if(k == "unwindAttempts")     tmp.unwindAttempts      = (int)StringToInteger(v);
      else if(k == "unwindWins")         tmp.unwindWins          = (int)StringToInteger(v);
      else if(k == "unwindStops")        tmp.unwindStops         = (int)StringToInteger(v);
      else if(k == "unwindRealizedUSD")  tmp.unwindRealizedUSD   = StringToDouble(v);
      else if(k == "unwindCooldownUntil")tmp.unwindCooldownUntil = (datetime)StringToInteger(v);
      else if(k == "amortBankUSD")       tmp.amortBankUSD        = StringToDouble(v);
      else if(k == "amortGrossProfit")   tmp.amortGrossProfit    = StringToDouble(v);
      else if(k == "amortNetProfit")     tmp.amortNetProfit      = StringToDouble(v);
      else if(k == "amortPaidDebt")      tmp.amortPaidDebt       = StringToDouble(v);
      else if(k == "amortLotsCleared")   tmp.amortLotsCleared    = StringToDouble(v);
      else if(k == "amortWins")          tmp.amortWins           = (int)StringToInteger(v);
      else if(k == "amortLosses")        tmp.amortLosses         = (int)StringToInteger(v);
      else if(k == "amortLastEntryTime") tmp.amortLastEntryTime  = (datetime)StringToInteger(v);
      else if(k == "amortLastScanTime")  tmp.amortLastScanTime   = (datetime)StringToInteger(v);
      else if(k == "amortLastDealTicket")tmp.amortLastDealTicket = (ulong)StringToInteger(v);
      else if(k == "END_MARKER" && v == "OK") endMarkerOk        = true;
   }
   FileClose(h);

   if(!endMarkerOk)
   {
      infoOut = "State file truncated (missing END_MARKER) — rejected";
      return false;
   }
   if(tmp.schemaVersion != BXQ_V3_STATE_VERSION ||
      tmp.accountLogin != AccountInfoInteger(ACCOUNT_LOGIN) ||
      tmp.symbol != _Symbol || tmp.magic != cfg.magicNumber)
   {
      infoOut = "State file identity/schema mismatch — rejected";
      return false;
   }

   // Guard against corrupted zero/negative equity anchors
   if(tmp.dailyStartEquity <= 0.0)    tmp.dailyStartEquity = currentEquity;
   if(tmp.equityHighWaterMark <= 0.0) tmp.equityHighWaterMark = currentEquity;
   if(currentEquity > tmp.equityHighWaterMark) tmp.equityHighWaterMark = currentEquity;

   st = tmp;
   infoOut = StringFormat("State loaded v%d (CycleID=%I64u, HWM=%.2f, DailyBase=%.2f, Locks=D%d/A%d/E%d)",
                          st.schemaVersion, st.cycleID, st.equityHighWaterMark, st.dailyStartEquity,
                          st.dailyDDLock ? 1 : 0, st.accountDDLock ? 1 : 0, st.emergencyActive ? 1 : 0);
   return true;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_Execution.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                                BXQ_Execution.mqh |
//|     BXQ V3.0 — Verified Trade Execution, Retries & Position Scan |
//|     Checks CTrade bool, retcode, deal, order, filled & remaining |
//+------------------------------------------------------------------+


//--- Determine if a retcode is transient and safe to retry
bool IsRetryableRetcode(uint rc)
{
   switch(rc)
   {
      case TRADE_RETCODE_REQUOTE:
      case TRADE_RETCODE_PRICE_OFF:
      case TRADE_RETCODE_PRICE_CHANGED:
      case TRADE_RETCODE_CONNECTION:
      case TRADE_RETCODE_TIMEOUT:
      case TRADE_RETCODE_TOO_MANY_REQUESTS:
      case TRADE_RETCODE_LOCKED:
      case TRADE_RETCODE_ERROR:
         return true;
      default:
         return false;
   }
}

//--- Identify whether currently selected position belongs to BXQ main magic (or optional manual)
bool IsMainManagedMagic(ulong magic, const SBXQConfig &cfg)
{
   if(magic == cfg.magicNumber) return true;
   if(cfg.manageManualPos && magic == 0) return true;
   return false;
}

//--- Identify whether a position ticket is managed by BXQ (optionally include amort magic)
bool IsManagedTicket(ulong ticket, const SBXQConfig &cfg, bool includeAmort = false)
{
   if(!PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
   if(IsMainManagedMagic(mg, cfg)) return true;
   if(includeAmort && mg == cfg.amortMagic) return true;
   return false;
}

//--- Exact net P/L of currently selected position (profit + swap + proportional entry comm/fee)
double CalcSelectedPositionNetPnL()
{
   double net    = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   double posVol = PositionGetDouble(POSITION_VOLUME);
   long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
   if(posId <= 0 || posVol <= 0.0) return net;

   if(!HistorySelectByPosition((ulong)posId)) return net;
   double inVol = 0.0, inCosts = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
      {
         inVol   += HistoryDealGetDouble(d, DEAL_VOLUME);
         inCosts += HistoryDealGetDouble(d, DEAL_COMMISSION)
                  + HistoryDealGetDouble(d, DEAL_FEE);
      }
   }
   if(inVol > 0.0)
      net += inCosts * MathMin(1.0, posVol / inVol);
   return net;
}

//--- Collect all managed positions into an array and fill basket summary
int ScanManagedPositions(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                         SBXQPositionRec &recs[], SBXQBasketInfo &basket, bool includeAmort = true)
{
   ArrayResize(recs, 0);
   ZeroMemory(basket);
   basket.primarySide   = -1;
   basket.allMainHaveSL = true;

   double wBuy = 0.0, wSell = 0.0;
   int count = 0;
   int total = PositionsTotal();

   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsManagedTicket(tk, cfg, includeAmort)) continue;

      ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool isAmort = (mg == cfg.amortMagic);
      bool isBuy   = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double vol   = PositionGetDouble(POSITION_VOLUME);
      double op    = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      double netP  = CalcSelectedPositionNetPnL();

      if(count < BXQ_MAX_POS_SCAN)
      {
         ArrayResize(recs, count + 1);
         recs[count].ticket    = tk;
         recs[count].posId     = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
         recs[count].magic     = mg;
         recs[count].isBuy     = isBuy;
         recs[count].isAmort   = isAmort;
         recs[count].volume    = vol;
         recs[count].openPrice = op;
         recs[count].sl        = sl;
         recs[count].tp        = tp;
         recs[count].profit    = PositionGetDouble(POSITION_PROFIT);
         recs[count].swap      = PositionGetDouble(POSITION_SWAP);
         recs[count].netPnL    = netP;
         recs[count].entryComm = netP - (recs[count].profit + recs[count].swap);
         recs[count].pnlPerLot = (vol > 0.0) ? (netP / vol) : 0.0;
         recs[count].openTime  = (datetime)PositionGetInteger(POSITION_TIME);
         recs[count].comment   = PositionGetString(POSITION_COMMENT);
         count++;
      }

      basket.totalCount++;
      if(isAmort)
      {
         basket.amortCount++;
         basket.amortLots           += vol;
         basket.amortFloatingNetPnL += netP;
      }
      else
      {
         basket.mainCount++;
         basket.floatingNetPnL += netP;
         if(sl <= 0.0) basket.allMainHaveSL = false;
         if(isBuy)
         {
            basket.buyLots += vol;
            wBuy += vol * op;
            if(basket.lowestBuy == 0.0 || op < basket.lowestBuy) basket.lowestBuy = op;
         }
         else
         {
            basket.sellLots += vol;
            wSell += vol * op;
            if(basket.highestSell == 0.0 || op > basket.highestSell) basket.highestSell = op;
         }
      }
   }

   int d = spec.valid ? spec.volDigits : 2;
   basket.buyLots   = NormalizeDouble(basket.buyLots, d);
   basket.sellLots  = NormalizeDouble(basket.sellLots, d);
   basket.amortLots = NormalizeDouble(basket.amortLots, d);
   basket.netLots   = NormalizeDouble(basket.buyLots - basket.sellLots, d);
   basket.totalLots = NormalizeDouble(basket.buyLots + basket.sellLots + basket.amortLots, d);
   if(basket.buyLots > 0.0)  basket.avgBuy  = wBuy / basket.buyLots;
   if(basket.sellLots > 0.0) basket.avgSell = wSell / basket.sellLots;
   if(basket.mainCount == 0) basket.allMainHaveSL = false;

   if(basket.netLots > 0.0)      basket.primarySide = 0;
   else if(basket.netLots < 0.0) basket.primarySide = 1;
   else if(basket.buyLots > 0.0) basket.primarySide = 0;
   return count;
}

//--- Count open managed positions (re-enumeration helper for close verification)
int CountRemainingManagedPositions(const SBXQConfig &cfg, bool includeAmort = true, bool includeAllOtherSys = false)
{
   int rem = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(includeAllOtherSys)
      {
         rem++;
         continue;
      }
      if(IsManagedTicket(tk, cfg, includeAmort))
         rem++;
   }
   return rem;
}

//--- Count managed pending orders
int CountRemainingManagedPending(const SBXQConfig &cfg, bool includeAmort = true)
{
   int rem = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      ulong mg = (ulong)OrderGetInteger(ORDER_MAGIC);
      if(IsMainManagedMagic(mg, cfg) || (includeAmort && mg == cfg.amortMagic))
         rem++;
   }
   return rem;
}

//--- Trade Executor class wrapping CTrade with full result verification
class CBXQExecutor
{
private:
   CTrade         m_trade;
   SBXQExecResult m_lastRes;
   string         m_lastCloseVerify;

   void ResetResult(double reqVol)
   {
      ZeroMemory(m_lastRes);
      m_lastRes.requestedVol = reqVol;
      m_lastRes.remainingVol = reqVol;
   }

   void CaptureTradeResult(bool boolOk, double requestedPrice, bool isBuy, const SBXQSymbolSpec &spec, double reqVol)
   {
      m_lastRes.retcode      = m_trade.ResultRetcode();
      m_lastRes.deal         = m_trade.ResultDeal();
      m_lastRes.order        = m_trade.ResultOrder();
      m_lastRes.executedVol  = m_trade.ResultVolume();
      m_lastRes.execPrice    = m_trade.ResultPrice();
      m_lastRes.lastError    = GetLastError();
      m_lastRes.remainingVol = MathMax(0.0, reqVol - m_lastRes.executedVol);
      if(requestedPrice > 0.0 && m_lastRes.execPrice > 0.0 && spec.point > 0.0)
      {
         double diff = isBuy ? (m_lastRes.execPrice - requestedPrice) : (requestedPrice - m_lastRes.execPrice);
         m_lastRes.slippagePts = diff / spec.point;
      }
      bool rcOk = (m_lastRes.retcode == TRADE_RETCODE_DONE ||
                   m_lastRes.retcode == TRADE_RETCODE_DONE_PARTIAL ||
                   m_lastRes.retcode == TRADE_RETCODE_PLACED);
      m_lastRes.ok = (boolOk && rcOk);
      m_lastRes.summary = StringFormat("ok=%s rc=%u deal=%I64u ord=%I64u vol=%.3f/%.3f px=%.3f slip=%.1fpt",
                                       m_lastRes.ok ? "Y" : "N", m_lastRes.retcode,
                                       m_lastRes.deal, m_lastRes.order,
                                       m_lastRes.executedVol, reqVol,
                                       m_lastRes.execPrice, m_lastRes.slippagePts);
   }

public:
   CBXQExecutor() { ZeroMemory(m_lastRes); m_lastCloseVerify = "NONE"; }

   SBXQExecResult LastResult()      const { return m_lastRes; }
   string         LastCloseVerify() const { return m_lastCloseVerify; }

   void Configure(ulong magic, int maxSlippagePts, const SBXQSymbolSpec &spec)
   {
      m_trade.SetExpertMagicNumber(magic);
      m_trade.SetDeviationInPoints(MathMax(1, maxSlippagePts));
      m_trade.SetAsyncMode(false);
      m_trade.SetTypeFilling(ResolveFillingMode(spec));
   }

   //--- Open verified market order with mandatory SL check
   bool OpenMarket(const SBXQSymbolSpec &spec, ulong magic, int maxSlippagePts,
                   bool isBuy, double volume, double slPx, double tpPx,
                   const string comment, int maxRetries = 2)
   {
      double lot = NormalizeLotDynamic(spec, volume);
      ResetResult(lot);
      if(lot <= 0.0)
      {
         m_lastRes.summary = "Rejected: normalized lot <= 0";
         return false;
      }
      if(!IsSymbolTradable(spec, false))
      {
         m_lastRes.summary = "Rejected: symbol not tradable";
         return false;
      }

      Configure(magic, maxSlippagePts, spec);
      string cmt = SafeComment(comment);
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);
      double slN = (slPx > 0.0) ? NormalizePriceDynamic(spec, slPx) : 0.0;
      double tpN = (tpPx > 0.0) ? NormalizePriceDynamic(spec, tpPx) : 0.0;

      for(int attempt = 0; attempt <= maxRetries; attempt++)
      {
         double bid, ask, sprPts, sprPx;
         GetLiveSpread(spec, bid, ask, sprPts, sprPx);
         double entryPx = isBuy ? ask : bid;
         string stopErr = "";
         if(!ValidateSLTPForEntry(spec, isBuy, entryPx, slN, tpN, stopErr))
         {
            m_lastRes.summary = "Rejected: " + stopErr;
            return false;
         }

         double reqMargin = 0.0;
         if(!CalcExactMarginUSD(spec, isBuy, lot, entryPx, reqMargin))
         {
            m_lastRes.summary = "Rejected: OrderCalcMargin failed";
            return false;
         }
         double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
         if(freeMargin < reqMargin)
         {
            m_lastRes.summary = StringFormat("Rejected: free margin %.2f < req %.2f", freeMargin, reqMargin);
            return false;
         }

         ResetLastError();
         bool bOk = isBuy ? m_trade.Buy(lot, spec.symbol, 0.0, slN, tpN, cmt)
                          : m_trade.Sell(lot, spec.symbol, 0.0, slN, tpN, cmt);
         CaptureTradeResult(bOk, entryPx, isBuy, spec, lot);

         if(m_lastRes.ok)
            return true;
         if(!IsRetryableRetcode(m_lastRes.retcode) || attempt == maxRetries)
            return false;
         if(!isTester) Sleep(60);
      }
      return false;
   }

   //--- Modify SL/TP with strict StopsLevel/FreezeLevel validation (never wipes SL to 0.0!)
   bool ModifySLTP(const SBXQSymbolSpec &spec, ulong ticket, double newSL, double newTP, bool allowZeroSL = false)
   {
      ResetResult(0.0);
      if(!PositionSelectByTicket(ticket))
      {
         m_lastRes.summary = "Modify failed: ticket not found";
         return false;
      }
      if(!allowZeroSL && newSL <= 0.0)
      {
         m_lastRes.summary = "Blocked: refusing to clear SL to 0.0";
         return false;
      }

      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      ulong mg   = (ulong)PositionGetInteger(POSITION_MAGIC);
      double bid, ask, sprPts, sprPx;
      GetLiveSpread(spec, bid, ask, sprPts, sprPx);

      double slN = (newSL > 0.0) ? NormalizePriceDynamic(spec, newSL) : 0.0;
      double tpN = (newTP > 0.0) ? NormalizePriceDynamic(spec, newTP) : 0.0;
      if(slN > 0.0)
      {
         string err = "";
         if(!ValidateSLModify(spec, isBuy, bid, ask, slN, err))
         {
            m_lastRes.summary = "Modify blocked: " + err;
            return false;
         }
      }

      m_trade.SetExpertMagicNumber(mg);
      ResetLastError();
      bool bOk = m_trade.PositionModify(ticket, slN, tpN);
      CaptureTradeResult(bOk, isBuy ? bid : ask, isBuy, spec, PositionGetDouble(POSITION_VOLUME));
      return m_lastRes.ok;
   }

   //--- Partial or full close of a specific position ticket with verification & retries
   bool ClosePartial(const SBXQSymbolSpec &spec, int maxSlippagePts, ulong ticket,
                     double closeVol, const string comment, int maxRetries = 3)
   {
      ResetResult(closeVol);
      if(!PositionSelectByTicket(ticket))
      {
         m_lastRes.summary = "ClosePartial: ticket already closed/missing";
         return false;
      }
      if(!IsSymbolTradable(spec, true))
      {
         m_lastRes.summary = "ClosePartial rejected: symbol disabled";
         return false;
      }

      double posVol = PositionGetDouble(POSITION_VOLUME);
      double reqVol = NormalizeLotDynamic(spec, closeVol);
      if(reqVol <= 0.0)
      {
         m_lastRes.summary = "ClosePartial rejected: vol < volMin";
         return false;
      }
      // Prevent leaving unusable residual dust below SYMBOL_VOLUME_MIN
      if(reqVol >= posVol - spec.volMin + 1e-10)
         reqVol = posVol;

      ulong mg   = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      string sym = PositionGetString(POSITION_SYMBOL);
      string cmt = SafeComment(comment);
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);

      for(int attempt = 0; attempt <= maxRetries; attempt++)
      {
         if(!PositionSelectByTicket(ticket))
         {
            m_lastRes.ok           = true;
            m_lastRes.remainingVol = 0.0;
            m_lastRes.summary      = "Position confirmed gone";
            return true;
         }

         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         double refPx = isBuy ? bid : ask;

         MqlTradeRequest req;
         MqlTradeResult  res;
         ZeroMemory(req);
         ZeroMemory(res);
         req.action       = TRADE_ACTION_DEAL;
         req.symbol       = sym;
         req.position     = ticket;
         req.volume       = reqVol;
         req.type         = isBuy ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
         req.price        = refPx;
         req.deviation    = (ulong)MathMax(1, maxSlippagePts);
         req.magic        = mg;
         req.comment      = cmt;
         req.type_time    = ORDER_TIME_GTC;
         req.type_filling = ResolveFillingMode(spec);

         ResetLastError();
         bool sent = OrderSend(req, res);
         m_lastRes.retcode      = res.retcode;
         m_lastRes.deal         = res.deal;
         m_lastRes.order        = res.order;
         m_lastRes.executedVol  = res.volume;
         m_lastRes.execPrice    = res.price;
         m_lastRes.lastError    = GetLastError();
         if(refPx > 0.0 && res.price > 0.0 && spec.point > 0.0)
         {
            double diff = isBuy ? (refPx - res.price) : (res.price - refPx);
            m_lastRes.slippagePts = diff / spec.point;
         }

         double leftVol = 0.0;
         if(PositionSelectByTicket(ticket))
            leftVol = PositionGetDouble(POSITION_VOLUME);
         m_lastRes.remainingVol = leftVol;

         bool rcOk = (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL);
         m_lastRes.ok = (sent && rcOk);
         m_lastRes.summary = StringFormat("ok=%s rc=%u deal=%I64u exec=%.3f rem=%.3f",
                                          m_lastRes.ok ? "Y" : "N", res.retcode, res.deal, res.volume, leftVol);

         if(m_lastRes.ok && (reqVol < posVol - 1e-10 || leftVol <= 1e-10))
            return true;
         if(res.retcode == TRADE_RETCODE_DONE_PARTIAL && leftVol > 0.0)
         {
            // Continue closing remaining requested volume
            reqVol = NormalizeLotDynamic(spec, MathMax(0.0, reqVol - res.volume));
            if(reqVol <= 0.0) return true;
         }
         if(!IsRetryableRetcode(res.retcode) && res.retcode != TRADE_RETCODE_DONE_PARTIAL)
            return false;
         if(attempt < maxRetries && !isTester) Sleep(80);
      }
      return false;
   }

   //--- Close entire ticket and confirm it is gone (or volume == 0)
   bool CloseTicket(const SBXQSymbolSpec &spec, int maxSlippagePts, ulong ticket,
                    const string comment, int maxRetries = 3)
   {
      if(!PositionSelectByTicket(ticket)) return true;
      double posVol = PositionGetDouble(POSITION_VOLUME);
      bool ok = ClosePartial(spec, maxSlippagePts, ticket, posVol, comment, maxRetries);
      return (ok && !PositionSelectByTicket(ticket));
   }

   //--- Verified CloseBy (hedging accounts only, returns false if unsupported or failed)
   bool CloseByPair(const SBXQSymbolSpec &spec, ulong ticketA, ulong ticketB)
   {
      ResetResult(0.0);
      if(!spec.supportsCloseBy)
      {
         m_lastRes.summary = "CloseBy unsupported on this account/symbol";
         return false;
      }
      if(!PositionSelectByTicket(ticketA) || !PositionSelectByTicket(ticketB))
      {
         m_lastRes.summary = "CloseBy failed: ticket missing";
         return false;
      }
      m_trade.SetTypeFilling(ResolveFillingMode(spec));
      ResetLastError();
      bool bOk = m_trade.PositionCloseBy(ticketA, ticketB);
      CaptureTradeResult(bOk, 0.0, true, spec, 0.0);
      return m_lastRes.ok;
   }

   //--- Cancel all managed pending orders and verify 0 remain
   bool CancelManagedPendingOrders(const SBXQConfig &cfg, bool includeAmort = true, int maxPasses = 3)
   {
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);
      for(int pass = 0; pass < maxPasses; pass++)
      {
         int rem = 0;
         for(int i = OrdersTotal() - 1; i >= 0; i--)
         {
            ulong tk = OrderGetTicket(i);
            if(tk == 0) continue;
            if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
            ulong mg = (ulong)OrderGetInteger(ORDER_MAGIC);
            if(!IsMainManagedMagic(mg, cfg) && !(includeAmort && mg == cfg.amortMagic)) continue;
            rem++;
            ResetLastError();
            bool bOk = m_trade.OrderDelete(tk);
            SBXQSymbolSpec emptySpec;
            ZeroMemory(emptySpec);
            CaptureTradeResult(bOk, 0.0, true, emptySpec, 0.0);
         }
         if(CountRemainingManagedPending(cfg, includeAmort) == 0)
            return true;
         if(rem == 0) return true;
         if(!isTester) Sleep(60);
      }
      return (CountRemainingManagedPending(cfg, includeAmort) == 0);
   }

   //--- Verified CloseAllBXQ(): returns TRUE ONLY when EVERY target position is confirmed closed!
   bool CloseAllBXQ(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                    const string comment, bool includeAmort = true,
                    bool includeAllOtherSys = false, int maxPasses = 5)
   {
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);
      int attempts = MathMax(1, maxPasses);

      for(int pass = 0; pass < attempts; pass++)
      {
         int seen = 0;
         for(int i = PositionsTotal() - 1; i >= 0; i--)
         {
            ulong tk = PositionGetTicket(i);
            if(tk == 0 || !PositionSelectByTicket(tk)) continue;
            if(!includeAllOtherSys && !IsManagedTicket(tk, cfg, includeAmort)) continue;

            seen++;
            // For non-chart symbols when includeAllOtherSys=true, refresh spec dynamically
            SBXQSymbolSpec useSpec = spec;
            string pSym = PositionGetString(POSITION_SYMBOL);
            if(pSym != spec.symbol) RefreshSymbolSpec(pSym, useSpec);

            double vol = PositionGetDouble(POSITION_VOLUME);
            ClosePartial(useSpec, cfg.maxSlippagePts, tk, vol, comment, 1);
         }

         int remaining = CountRemainingManagedPositions(cfg, includeAmort, includeAllOtherSys);
         if(remaining == 0)
         {
            m_lastCloseVerify = StringFormat("VERIFIED 0 REM (pass %d)", pass + 1);
            return true;
         }
         if(seen == 0 && remaining == 0)
         {
            m_lastCloseVerify = "VERIFIED 0 REM";
            return true;
         }
         if(!isTester) Sleep(100);
      }

      int finalRem = CountRemainingManagedPositions(cfg, includeAmort, includeAllOtherSys);
      m_lastCloseVerify = StringFormat("FAILED: %d POS STILL OPEN", finalRem);
      return (finalRem == 0);
   }
};

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_EquityProtection.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                         BXQ_EquityProtection.mqh |
//|     BXQ V3.0 — Highest-Priority Dual Equity Protection Engine    |
//|     1) Daily Equity DD (2.00%)  2) Account Peak-to-Valley (2.00%)|
//|     NOTE: Thresholds are triggers, NOT guarantees against gaps,  |
//|     slippage, illiquidity, or broker execution failures.         |
//+------------------------------------------------------------------+


//--- Compute effective equity value based on configured protection scope
double GetEffectiveProtectedEquity(const SBXQConfig &cfg, const SBXQBasketInfo &basket)
{
   double accEq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double accBal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT)
      return accEq;

   // BXQ-only scope: balance + managed floating P/L (excludes unrelated EAs/manual floating)
   return accBal + basket.floatingNetPnL + basket.amortFloatingNetPnL;
}

//--- Update daily server-day boundary, HWM, and check authorized manual resets
void UpdateEquityAnchors(SBXQState &st, const SBXQConfig &cfg, const SBXQBasketInfo &basket, bool &stateDirty)
{
   datetime nowSrv = TimeTradeServer();
   int todayKey = ServerDayKey(nowSrv);
   double effEq = GetEffectiveProtectedEquity(cfg, basket);
   double accEq = AccountInfoDouble(ACCOUNT_EQUITY);
   double evalEq = (cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT) ? accEq : effEq;

   // 1) Server trading-day rollover boundary
   if(st.dailyBoundaryDayKey != todayKey)
   {
      st.dailyBoundaryDayKey = todayKey;
      st.dailyStartEquity    = evalEq;
      if(cfg.dailyUnlockMode == UNLOCK_AUTO_NEXT_DAY && !st.accountDDLock && !st.emergencyActive)
      {
         st.dailyDDLock        = false;
         st.lastDailyResetTime = nowSrv;
      }
      stateDirty = true;
   }

   // Guard invalid anchors
   if(st.dailyStartEquity <= 0.0 && evalEq > 0.0)
   {
      st.dailyStartEquity = evalEq;
      stateDirty = true;
   }
   if(st.equityHighWaterMark <= 0.0 && evalEq > 0.0)
   {
      st.equityHighWaterMark = evalEq;
      stateDirty = true;
   }

   // 2) Update persistent High-Water Mark (never auto-lowered on restart!)
   if(evalEq > st.equityHighWaterMark)
   {
      st.equityHighWaterMark = evalEq;
      stateDirty = true;
   }

   // 3) Reset daily entry counter on new broker day
   if(st.dailyEntriesDayKey != todayKey)
   {
      st.dailyEntriesDayKey = todayKey;
      st.dailyEntriesCount  = 0;
      stateDirty = true;
   }

   // 4) Authorized manual resets (require explicit token to prevent accidental unlock)
   bool tokenOk = (cfg.resetConfirmToken == "RESET_LOCK_V3");
   if(tokenOk && cfg.manualResetDailyLock && st.dailyDDLock && !st.emergencyActive)
   {
      st.dailyDDLock        = false;
      st.dailyStartEquity   = evalEq;
      st.lastDailyResetTime = nowSrv;
      stateDirty = true;
      Print("BXQ V3.0 [PROTECTION] Authorized manual Daily DD Lock reset completed. New base=", DoubleToString(evalEq, 2));
   }
   if(tokenOk && cfg.manualResetAccountHWM && (st.accountDDLock || st.lastHWMResetTime == 0))
   {
      // Prevent repeated reset on every tick by checking if locked or significantly newer session
      if(st.accountDDLock)
      {
         st.accountDDLock       = false;
         st.equityHighWaterMark = evalEq;
         st.lastHWMResetTime    = nowSrv;
         stateDirty = true;
         Print("BXQ V3.0 [PROTECTION] Authorized manual Account HWM reset completed. New HWM=", DoubleToString(evalEq, 2));
      }
   }
}

//--- Calculate current Daily DD % and Account Peak-to-Valley DD %
void CalcDrawdowns(const SBXQState &st, const SBXQConfig &cfg, const SBXQBasketInfo &basket,
                   double &dailyDDPct, double &accountDDPct, double &evalEquity)
{
   evalEquity   = GetEffectiveProtectedEquity(cfg, basket);
   dailyDDPct   = 0.0;
   accountDDPct = 0.0;

   if(st.dailyStartEquity > 0.0)
      dailyDDPct = ((st.dailyStartEquity - evalEquity) / st.dailyStartEquity) * 100.0;
   if(st.equityHighWaterMark > 0.0)
      accountDDPct = ((st.equityHighWaterMark - evalEquity) / st.equityHighWaterMark) * 100.0;

   if(dailyDDPct < 0.0)   dailyDDPct = 0.0;
   if(accountDDPct < 0.0) accountDDPct = 0.0;
}

//--- Check hard triggers and run Emergency Close FSM if triggered or already active.
//--- Returns TRUE when emergency/lock is active (caller must block ALL entries & recovery).
bool EvaluateEquityProtection(SBXQState &st, const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                              CBXQExecutor &exec, const SBXQBasketInfo &basket,
                              double &dailyDDPct, double &accountDDPct, bool &stateDirty)
{
   double evalEq = 0.0;
   CalcDrawdowns(st, cfg, basket, dailyDDPct, accountDDPct, evalEq);

   bool dailyTrigger   = (cfg.dailyDDLimitPct > 0.0   && dailyDDPct   >= cfg.dailyDDLimitPct);
   bool accountTrigger = (cfg.accountDDLimitPct > 0.0 && accountDDPct >= cfg.accountDDLimitPct);

   // Latch locks persistently on trigger
   if(dailyTrigger && !st.dailyDDLock)
   {
      st.dailyDDLock = true;
      stateDirty = true;
      Print(StringFormat("BXQ V3.0 [HARD LOCK] DAILY EQUITY DD HIT: %.2f%% >= %.2f%% (Base=%.2f, Eq=%.2f)",
                         dailyDDPct, cfg.dailyDDLimitPct, st.dailyStartEquity, evalEq));
   }
   if(accountTrigger && !st.accountDDLock)
   {
      st.accountDDLock = true;
      stateDirty = true;
      Print(StringFormat("BXQ V3.0 [HARD LOCK] ACCOUNT PEAK-TO-VALLEY DD HIT: %.2f%% >= %.2f%% (HWM=%.2f, Eq=%.2f)",
                         accountDDPct, cfg.accountDDLimitPct, st.equityHighWaterMark, evalEq));
   }

   // Enter emergency-close state whenever a hard lock triggers
   if((dailyTrigger || accountTrigger || st.dailyDDLock || st.accountDDLock) && !st.emergencyActive)
   {
      bool hasAnyManaged = (CountRemainingManagedPositions(cfg, true, false) > 0 ||
                            CountRemainingManagedPending(cfg, true) > 0);
      bool closeOthers   = (cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT && cfg.allowOtherSysCloseOnEmerg);
      bool hasAnyOther   = closeOthers && (CountRemainingManagedPositions(cfg, true, true) > 0);

      if(hasAnyManaged || hasAnyOther)
      {
         st.emergencyActive    = true;
         st.emergencyStartedAt = TimeCurrent();
         st.emergencyRetries   = 0;
         st.emergencyReason    = accountTrigger ? "ACCOUNT_DD_2PCT" : (dailyTrigger ? "DAILY_DD_2PCT" : "LOCK_CLEANUP");
         stateDirty = true;
      }
   }

   // Execute emergency-close state machine with bounded retry tracking
   if(st.emergencyActive)
   {
      bool closeOthers = (cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT && cfg.allowOtherSysCloseOnEmerg);
      bool pendOk = exec.CancelManagedPendingOrders(cfg, true, 3);
      bool posOk  = exec.CloseAllBXQ(cfg, spec, "BXQ3|EMERG_CLOSE", true, closeOthers, 5);
      st.emergencyRetries++;
      stateDirty = true;

      if(posOk && pendOk)
      {
         // Verified zero managed positions & pending orders remain!
         st.emergencyActive = false;
         st.inCycle         = false;
         st.unwindActive    = false;
         st.recoveryCount   = 0;
         st.cyclePartialDone= false;
         st.cycleTimeStopHit= false;
         st.cycleBeLocked   = false;
         st.cycleTslActive  = false;
         st.cyclePlannedRiskUSD = 0.0;
         st.lastCycleCloseTime  = TimeCurrent();
         Print(StringFormat("BXQ V3.0 [EMERGENCY DONE] All target exposure verified closed (reason=%s, tries=%d). Locks remain active.",
                            st.emergencyReason, st.emergencyRetries));
      }
      else
      {
         int rem = CountRemainingManagedPositions(cfg, true, closeOthers);
         Print(StringFormat("BXQ V3.0 [EMERGENCY RETRY] Still %d position(s) open (reason=%s, attempt=%d/%d) — keeping cycle locked!",
                            rem, st.emergencyReason, st.emergencyRetries, cfg.emergMaxRetries));
      }
      return true;
   }

   return (st.dailyDDLock || st.accountDDLock);
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_RiskManager.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                              BXQ_RiskManager.mqh |
//|     BXQ V3.0 — Single-Authority Unified Risk Manager             |
//|     Exclusively uses OrderCalcProfit() — ZERO fallback lots!     |
//|     Every trade/recovery/unwind/amort must pass ApproveExposure. |
//+------------------------------------------------------------------+


//--- Estimate round-trip commission + slippage allowance in account currency for a volume
bool EstimateFrictionCostUSD(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                             bool isBuy, double volume, double entryPx, double &costOut)
{
   costOut = 0.0;
   if(volume <= 0.0) return true;
   double slipPx = MathMax(0.0, cfg.slippageRiskPts) * spec.point;
   double slipUSD = 0.0;
   if(slipPx > 0.0)
   {
      if(!CalcPriceMoveValueUSD(spec, isBuy, volume, entryPx, slipPx, slipUSD))
         return false;
   }
   double commUSD = MathMax(0.0, cfg.commPerLotRT) * volume;
   costOut = slipUSD + commUSD;
   return true;
}

//--- Compute exact planned loss at SL for an open position (returns false if SL missing or calc fails)
bool CalcPositionPlannedRiskUSD(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                                const SBXQPositionRec &pos, double &riskOut)
{
   riskOut = 0.0;
   if(pos.sl <= 0.0)
   {
      // Without a broker SL, planned worst-case risk cannot be bounded!
      return false;
   }
   double pnlAtSL = 0.0;
   if(!CalcExactProfitUSD(spec, pos.isBuy, pos.volume, pos.openPrice, pos.sl, pnlAtSL))
      return false;

   double friction = 0.0;
   EstimateFrictionCostUSD(cfg, spec, pos.isBuy, pos.volume, pos.openPrice, friction);

   // Include negative accrued swap/commission already on the position
   double accruedDrag = MathMax(0.0, -(pos.swap + pos.entryComm));
   // Only positive loss risk counts (if SL is already in profit / BE+, risk is 0 + friction buffer)
   double slLoss = MathMax(0.0, -pnlAtSL);
   riskOut = slLoss + accruedDrag + friction;
   return true;
}

//--- Build full risk snapshot across ALL existing managed positions (main + recovery + unwind + amort)
void BuildRiskSnapshot(const SBXQConfig &cfg, const SBXQSymbolSpec &spec, const SBXQState &st,
                       const SBXQPositionRec &recs[], int posCount,
                       double dailyDDPct, double accountDDPct, SBXQRiskSnapshot &snap)
{
   ZeroMemory(snap);
   snap.currentBalance   = AccountInfoDouble(ACCOUNT_BALANCE);
   snap.currentEquity    = AccountInfoDouble(ACCOUNT_EQUITY);
   snap.dailyDDPct       = dailyDDPct;
   snap.accountDDPct     = accountDDPct;
   snap.calculationValid = true;

   double baseEq = (st.inCycle && st.cycleStartEquity > 0.0) ? st.cycleStartEquity : snap.currentEquity;
   if(baseEq <= 0.0)
   {
      snap.calculationValid = false;
      snap.rejectReason     = "Invalid account equity";
      return;
   }

   snap.cycleMaxRiskUSD = baseEq * (MathMax(0.0, cfg.maxCycleRiskPct) / 100.0);

   for(int i = 0; i < posCount; i++)
   {
      snap.floatingPnL += recs[i].netPnL;
      double r = 0.0;
      if(!CalcPositionPlannedRiskUSD(cfg, spec, recs[i], r))
      {
         snap.calculationValid = false;
         snap.rejectReason     = StringFormat("Ticket %I64u lacks SL or OrderCalcProfit failed", recs[i].ticket);
         return;
      }
      if(recs[i].isAmort)
         snap.existingAmortRiskUSD += r;
      else
         snap.existingPlannedRiskUSD += r;
   }

   snap.totalExistingRiskUSD = snap.existingPlannedRiskUSD + snap.existingAmortRiskUSD;
   // Also include already-realized cycle losses toward the 0.75% cycle risk cap!
   double realizedLossDrag = MathMax(0.0, -st.cycleRealizedNetPnL);
   snap.remainingBudgetUSD = MathMax(0.0, snap.cycleMaxRiskUSD - snap.totalExistingRiskUSD - realizedLossDrag);
}

//--- Compute exact max lot whose loss at SL + costs <= targetRiskUSD using OrderCalcProfit().
//--- Returns 0.0 if calculation fails (NEVER uses an arbitrary fixed fallback lot!).
double ComputeSafeLotByRisk(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                            bool isBuy, double entryPx, double slPx,
                            double targetRiskUSD, double maxLotCap, string &errOut)
{
   errOut = "";
   if(!spec.valid) { errOut = "Invalid symbol spec"; return 0.0; }
   if(targetRiskUSD <= 0.0) { errOut = "Risk budget <= 0"; return 0.0; }
   if(entryPx <= 0.0 || slPx <= 0.0) { errOut = "Invalid entry/SL price"; return 0.0; }
   if(isBuy && slPx >= entryPx) { errOut = "BUY SL must be below entry"; return 0.0; }
   if(!isBuy && slPx <= entryPx) { errOut = "SELL SL must be above entry"; return 0.0; }

   // Calculate exact loss for 1.0 lot via OrderCalcProfit() (or volMin if broker min > 1)
   double unitVol = (spec.volMin > 1.0) ? spec.volMin : 1.0;
   double pnlUnit = 0.0;
   if(!CalcExactProfitUSD(spec, isBuy, unitVol, entryPx, slPx, pnlUnit))
   {
      errOut = "OrderCalcProfit failed — rejecting trade";
      return 0.0;
   }
   double lossPerUnit = MathAbs(pnlUnit);
   if(lossPerUnit <= 1e-9)
   {
      errOut = "Loss per lot <= 0 — rejecting trade";
      return 0.0;
   }

   double frictionUnit = 0.0;
   if(!EstimateFrictionCostUSD(cfg, spec, isBuy, unitVol, entryPx, frictionUnit))
   {
      errOut = "Friction calc failed — rejecting trade";
      return 0.0;
   }

   double spreadPx = MathMax(0.0, SymbolInfoDouble(spec.symbol, SYMBOL_ASK) - SymbolInfoDouble(spec.symbol, SYMBOL_BID));
   double spreadUnit = 0.0;
   CalcPriceMoveValueUSD(spec, isBuy, unitVol, entryPx, spreadPx, spreadUnit);

   double totalLossPerLot = (lossPerUnit + frictionUnit + spreadUnit) / unitVol;
   if(totalLossPerLot <= 1e-9)
   {
      errOut = "Total risk per lot <= 0";
      return 0.0;
   }

   double rawLot = targetRiskUSD / totalLossPerLot;
   if(maxLotCap > 0.0 && rawLot > maxLotCap) rawLot = maxLotCap;

   double normLot = NormalizeLotDynamic(spec, rawLot);
   if(normLot <= 0.0)
   {
      errOut = StringFormat("Safe lot below broker min (raw=%.4f < min=%.4f)", rawLot, spec.volMin);
      return 0.0;
   }

   // Double-check normalized lot does not exceed targetRiskUSD
   double checkPnl = 0.0, checkFric = 0.0;
   if(!CalcExactProfitUSD(spec, isBuy, normLot, entryPx, slPx, checkPnl) ||
      !EstimateFrictionCostUSD(cfg, spec, isBuy, normLot, entryPx, checkFric))
   {
      errOut = "Verification OrderCalcProfit failed";
      return 0.0;
   }
   double actualRisk = MathAbs(checkPnl) + checkFric;
   if(actualRisk > targetRiskUSD * 1.02) // allow 2% tiny spread drift only
   {
      errOut = StringFormat("Min lot risk %.2f > budget %.2f", actualRisk, targetRiskUSD);
      return 0.0;
   }
   return normLot;
}

//--- Single-authority gate approving ANY increase in trading exposure
bool ApproveExposureIncrease(const SBXQConfig &cfg, const SBXQSymbolSpec &spec, const SBXQState &st,
                             const SBXQPositionRec &recs[], int posCount, const SBXQBasketInfo &basket,
                             ENUM_BXQ_ORDER_ROLE role, bool isBuy, double volume, double entryPx, double slPx,
                             double dailyDDPct, double accountDDPct, SBXQRiskSnapshot &snapOut, string &rejectReason)
{
   rejectReason = "";
   BuildRiskSnapshot(cfg, spec, st, recs, posCount, dailyDDPct, accountDDPct, snapOut);

   // 1) Hard protection locks (NEVER bypassable!)
   if(st.emergencyActive)   { rejectReason = "Emergency close active"; return false; }
   if(st.dailyDDLock)       { rejectReason = "Daily Equity DD lock active"; return false; }
   if(st.accountDDLock)     { rejectReason = "Account HWM DD lock active"; return false; }
   if(cfg.dailyDDLimitPct > 0.0 && dailyDDPct >= cfg.dailyDDLimitPct)
                            { rejectReason = "Daily DD threshold reached"; return false; }
   if(cfg.accountDDLimitPct > 0.0 && accountDDPct >= cfg.accountDDLimitPct)
                            { rejectReason = "Account HWM DD threshold reached"; return false; }

   // 2) Symbol/volume/SL validation
   if(!spec.valid)          { rejectReason = "Symbol spec invalid"; return false; }
   double normVol = NormalizeLotDynamic(spec, volume);
   if(normVol <= 0.0)       { rejectReason = "Volume below broker min"; return false; }
   if(slPx <= 0.0)          { rejectReason = "Mandatory broker SL missing"; return false; }
   if(!snapOut.calculationValid)
                            { rejectReason = snapOut.rejectReason; return false; }

   // 3) Total lot cap (includes main + recovery + amort!)
   if(cfg.maxTotalLots > 0.0 && (basket.totalLots + normVol) > cfg.maxTotalLots + 1e-8)
   {
      rejectReason = StringFormat("Exceeds MaxTotalLots (%.2f + %.2f > %.2f)", basket.totalLots, normVol, cfg.maxTotalLots);
      return false;
   }

   // 4) Margin level check
   double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(ml > 0.0 && cfg.minMarginLevelPct > 0.0 && ml < cfg.minMarginLevelPct)
   {
      rejectReason = StringFormat("Margin level %.1f%% < min %.1f%%", ml, cfg.minMarginLevelPct);
      return false;
   }
   double reqMargin = 0.0;
   if(!CalcExactMarginUSD(spec, isBuy, normVol, entryPx, reqMargin))
   {
      rejectReason = "OrderCalcMargin failed";
      return false;
   }
   if(AccountInfoDouble(ACCOUNT_MARGIN_FREE) < reqMargin * 1.10)
   {
      rejectReason = "Insufficient free margin (incl. 10% buffer)";
      return false;
   }

   // 5) Proposed position planned risk via OrderCalcProfit()
   double pnlAtSL = 0.0, fric = 0.0;
   if(!CalcExactProfitUSD(spec, isBuy, normVol, entryPx, slPx, pnlAtSL) ||
      !EstimateFrictionCostUSD(cfg, spec, isBuy, normVol, entryPx, fric))
   {
      rejectReason = "OrderCalcProfit failed for proposed order";
      return false;
   }
   snapOut.proposedRiskUSD = MathMax(0.0, -pnlAtSL) + fric;

   // 6) Role-specific cap + Unified 0.75% cycle risk cap
   double baseEq = (st.inCycle && st.cycleStartEquity > 0.0) ? st.cycleStartEquity : snapOut.currentEquity;
   if(role == ROLE_INITIAL)
   {
      double initCap = baseEq * (cfg.initRiskPct / 100.0);
      if(snapOut.proposedRiskUSD > initCap * 1.03)
      {
         rejectReason = StringFormat("Initial risk %.2f > cap %.2f", snapOut.proposedRiskUSD, initCap);
         return false;
      }
   }
   else if(role == ROLE_RECOVERY)
   {
      double recCap = baseEq * (cfg.recoveryRiskBudgetPct / 100.0);
      if(snapOut.proposedRiskUSD > recCap * 1.03)
      {
         rejectReason = StringFormat("Recovery risk %.2f > budget %.2f", snapOut.proposedRiskUSD, recCap);
         return false;
      }
   }
   else if(role == ROLE_DEBT_AMORT)
   {
      double amortCap = baseEq * (cfg.amortRiskPct / 100.0);
      if(snapOut.proposedRiskUSD > amortCap * 1.03)
      {
         rejectReason = StringFormat("Amort risk %.2f > cap %.2f", snapOut.proposedRiskUSD, amortCap);
         return false;
      }
   }

   if(snapOut.proposedRiskUSD > snapOut.remainingBudgetUSD + 0.01)
   {
      rejectReason = StringFormat("Exceeds cycle risk budget (prop %.2f > rem %.2f)",
                                  snapOut.proposedRiskUSD, snapOut.remainingBudgetUSD);
      return false;
   }

   // 7) Also verify daily remaining DD headroom >= proposed risk
   if(st.dailyStartEquity > 0.0 && cfg.dailyDDLimitPct > 0.0)
   {
      double dailyMaxLossUSD = st.dailyStartEquity * (cfg.dailyDDLimitPct / 100.0);
      double currentLossUSD  = MathMax(0.0, st.dailyStartEquity - snapOut.currentEquity);
      if((currentLossUSD + snapOut.totalExistingRiskUSD + snapOut.proposedRiskUSD) > dailyMaxLossUSD * 1.02)
      {
         rejectReason = "Exceeds remaining Daily 2% DD headroom";
         return false;
      }
   }

   return true;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_MarketAnalysis.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                           BXQ_MarketAnalysis.mqh |
//|     BXQ V3.0 — Validated Quant Market Analysis Engine            |
//|     Closed-M5 (Shift 1) base, validated handles & CopyBuffer()   |
//|     Indicators: EMA 9/21/50, ADX+DI, ATR 14/50, RSI, Stoch, BB,  |
//|                 CCI, Kaufman Efficiency Ratio (KER), Z-Score     |
//+------------------------------------------------------------------+


class CBXQMarketAnalysis
{
private:
   // M1 timing handles
   int m_hEma9_M1;
   int m_hEma21_M1;
   int m_hRsi_M1;

   // M5 signal generation handles (closed shift=1!)
   int m_hEma9_M5;
   int m_hEma21_M5;
   int m_hEma50_M5;
   int m_hAdx_M5;
   int m_hAtr14_M5;
   int m_hAtr50_M5;
   int m_hRsi_M5;
   int m_hStoch_M5;
   int m_hBb_M5;
   int m_hCci_M5;

   // M15 trend confirmation handles
   int m_hEma9_M15;
   int m_hEma21_M15;
   int m_hAdx_M15;

   // H1 main trend handles
   int m_hEma21_H1;
   int m_hEma50_H1;

   bool m_initialized;

   bool ReadBuf(int handle, int bufferIdx, int shift, double &valOut)
   {
      valOut = 0.0;
      if(handle == INVALID_HANDLE) return false;
      double buf[1];
      ResetLastError();
      if(CopyBuffer(handle, bufferIdx, shift, 1, buf) != 1) return false;
      if(!MathIsValidNumber(buf[0]) || buf[0] == EMPTY_VALUE) return false;
      valOut = buf[0];
      return true;
   }

   bool CalcKER_M5(int period, double &kerOut)
   {
      kerOut = 0.0;
      if(period < 2) return false;
      double cNew = iClose(_Symbol, PERIOD_M5, 1);
      double cOld = iClose(_Symbol, PERIOD_M5, 1 + period);
      if(cNew <= 0.0 || cOld <= 0.0) return false;
      double direction = MathAbs(cNew - cOld);
      double volatility = 0.0;
      for(int i = 1; i <= period; i++)
      {
         double a = iClose(_Symbol, PERIOD_M5, i);
         double b = iClose(_Symbol, PERIOD_M5, i + 1);
         if(a <= 0.0 || b <= 0.0) return false;
         volatility += MathAbs(a - b);
      }
      if(volatility <= 1e-9) { kerOut = 0.0; return true; }
      kerOut = MathMax(0.0, MathMin(1.0, direction / volatility));
      return true;
   }

   bool CalcZScore_M5(int period, double &zOut)
   {
      zOut = 0.0;
      if(period < 5) return false;
      double sum = 0.0;
      for(int i = 1; i <= period; i++)
      {
         double c = iClose(_Symbol, PERIOD_M5, i);
         if(c <= 0.0) return false;
         sum += c;
      }
      double mean = sum / period;
      double varSum = 0.0;
      for(int i = 1; i <= period; i++)
      {
         double c = iClose(_Symbol, PERIOD_M5, i);
         double d = c - mean;
         varSum += d * d;
      }
      double stdev = MathSqrt(varSum / period);
      if(stdev <= 1e-9) { zOut = 0.0; return true; }
      zOut = (iClose(_Symbol, PERIOD_M5, 1) - mean) / stdev;
      return true;
   }

   void SafeRelease(int &h)
   {
      if(h != INVALID_HANDLE)
      {
         IndicatorRelease(h);
         h = INVALID_HANDLE;
      }
   }

public:
   CBXQMarketAnalysis()
   {
      m_hEma9_M1 = m_hEma21_M1 = m_hRsi_M1 = INVALID_HANDLE;
      m_hEma9_M5 = m_hEma21_M5 = m_hEma50_M5 = INVALID_HANDLE;
      m_hAdx_M5 = m_hAtr14_M5 = m_hAtr50_M5 = m_hRsi_M5 = INVALID_HANDLE;
      m_hStoch_M5 = m_hBb_M5 = m_hCci_M5 = INVALID_HANDLE;
      m_hEma9_M15 = m_hEma21_M15 = m_hAdx_M15 = INVALID_HANDLE;
      m_hEma21_H1 = m_hEma50_H1 = INVALID_HANDLE;
      m_initialized = false;
   }

   void Deinit()
   {
      SafeRelease(m_hEma9_M1);  SafeRelease(m_hEma21_M1); SafeRelease(m_hRsi_M1);
      SafeRelease(m_hEma9_M5);  SafeRelease(m_hEma21_M5); SafeRelease(m_hEma50_M5);
      SafeRelease(m_hAdx_M5);   SafeRelease(m_hAtr14_M5); SafeRelease(m_hAtr50_M5);
      SafeRelease(m_hRsi_M5);   SafeRelease(m_hStoch_M5); SafeRelease(m_hBb_M5);
      SafeRelease(m_hCci_M5);
      SafeRelease(m_hEma9_M15); SafeRelease(m_hEma21_M15); SafeRelease(m_hAdx_M15);
      SafeRelease(m_hEma21_H1); SafeRelease(m_hEma50_H1);
      m_initialized = false;
   }

   bool Init(const SBXQConfig &cfg, string &errOut)
   {
      errOut = "";
      Deinit();

      m_hEma9_M1   = iMA(_Symbol, PERIOD_M1,  cfg.emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma21_M1  = iMA(_Symbol, PERIOD_M1,  cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hRsi_M1    = iRSI(_Symbol, PERIOD_M1, cfg.rsiPeriod, PRICE_CLOSE);

      m_hEma9_M5   = iMA(_Symbol, PERIOD_M5,  cfg.emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma21_M5  = iMA(_Symbol, PERIOD_M5,  cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hEma50_M5  = iMA(_Symbol, PERIOD_M5,  cfg.emaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hAdx_M5    = iADX(_Symbol, PERIOD_M5, cfg.adxPeriod);
      m_hAtr14_M5  = iATR(_Symbol, PERIOD_M5, cfg.atrFastPeriod);
      m_hAtr50_M5  = iATR(_Symbol, PERIOD_M5, cfg.atrSlowPeriod);
      m_hRsi_M5    = iRSI(_Symbol, PERIOD_M5, cfg.rsiPeriod, PRICE_CLOSE);
      m_hStoch_M5  = iStochastic(_Symbol, PERIOD_M5, cfg.stochK, cfg.stochD, cfg.stochSlow, MODE_SMA, STO_LOWHIGH);
      m_hBb_M5     = iBands(_Symbol, PERIOD_M5, cfg.bbPeriod, 0, cfg.bbDev, PRICE_CLOSE);
      m_hCci_M5    = iCCI(_Symbol, PERIOD_M5, cfg.cciPeriod, PRICE_TYPICAL);

      m_hEma9_M15  = iMA(_Symbol, PERIOD_M15, cfg.emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma21_M15 = iMA(_Symbol, PERIOD_M15, cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hAdx_M15   = iADX(_Symbol, PERIOD_M15, cfg.adxPeriod);

      m_hEma21_H1  = iMA(_Symbol, PERIOD_H1,  cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hEma50_H1  = iMA(_Symbol, PERIOD_H1,  cfg.emaSlow, 0, MODE_EMA, PRICE_CLOSE);

      if(m_hEma9_M1 == INVALID_HANDLE || m_hEma21_M1 == INVALID_HANDLE || m_hRsi_M1 == INVALID_HANDLE ||
         m_hEma9_M5 == INVALID_HANDLE || m_hEma21_M5 == INVALID_HANDLE || m_hEma50_M5 == INVALID_HANDLE ||
         m_hAdx_M5 == INVALID_HANDLE  || m_hAtr14_M5 == INVALID_HANDLE || m_hAtr50_M5 == INVALID_HANDLE ||
         m_hRsi_M5 == INVALID_HANDLE  || m_hStoch_M5 == INVALID_HANDLE || m_hBb_M5 == INVALID_HANDLE ||
         m_hCci_M5 == INVALID_HANDLE  || m_hEma9_M15 == INVALID_HANDLE || m_hEma21_M15 == INVALID_HANDLE ||
         m_hAdx_M15 == INVALID_HANDLE || m_hEma21_H1 == INVALID_HANDLE || m_hEma50_H1 == INVALID_HANDLE)
      {
         errOut = StringFormat("Indicator handle creation failed (err=%d)", GetLastError());
         Deinit();
         return false;
      }

      m_initialized = true;
      return true;
   }

   //--- Update market snapshot using strictly closed bars (Shift >= 1)
   bool Update(const SBXQConfig &cfg, const SBXQSymbolSpec &spec, SBXQMarketBrain &b)
   {
      ZeroMemory(b);
      b.dataValid = false;
      b.regime    = REGIME_UNKNOWN;
      b.strategy  = STRAT_DEFENSE;
      b.signal    = SIG_WAIT;
      b.execTF    = "M5";
      b.dirM1     = "--";
      b.dirM5     = "--";
      b.dirM15    = "--";
      b.dirH1     = "--";

      if(!m_initialized) { b.invalidReason = "Indicators not initialized"; return false; }

      double e9_1, e21_1, rsi1;
      double e9_5, e9_5p, e21_5, e50_5, adx5, pdi5, mdi5, atr14, atr50, rsi5, rsi5p;
      double stK5, stD5, bbUp, bbMid, bbLo, cci5;
      double e9_15, e21_15, adx15, e21_h, e50_h;

      bool ok = true;
      ok = ok && ReadBuf(m_hEma9_M1,   0, 1, e9_1);
      ok = ok && ReadBuf(m_hEma21_M1,  0, 1, e21_1);
      ok = ok && ReadBuf(m_hRsi_M1,    0, 1, rsi1);

      ok = ok && ReadBuf(m_hEma9_M5,   0, 1, e9_5);
      ok = ok && ReadBuf(m_hEma9_M5,   0, 3, e9_5p);
      ok = ok && ReadBuf(m_hEma21_M5,  0, 1, e21_5);
      ok = ok && ReadBuf(m_hEma50_M5,  0, 1, e50_5);
      ok = ok && ReadBuf(m_hAdx_M5,    0, 1, adx5);
      ok = ok && ReadBuf(m_hAdx_M5,    1, 1, pdi5);
      ok = ok && ReadBuf(m_hAdx_M5,    2, 1, mdi5);
      ok = ok && ReadBuf(m_hAtr14_M5,  0, 1, atr14);
      ok = ok && ReadBuf(m_hAtr50_M5,  0, 1, atr50);
      ok = ok && ReadBuf(m_hRsi_M5,    0, 1, rsi5);
      ok = ok && ReadBuf(m_hRsi_M5,    0, 2, rsi5p);
      ok = ok && ReadBuf(m_hStoch_M5,  0, 1, stK5);
      ok = ok && ReadBuf(m_hStoch_M5,  1, 1, stD5);
      ok = ok && ReadBuf(m_hBb_M5,     0, 1, bbMid);
      ok = ok && ReadBuf(m_hBb_M5,     1, 1, bbUp);
      ok = ok && ReadBuf(m_hBb_M5,     2, 1, bbLo);
      ok = ok && ReadBuf(m_hCci_M5,    0, 1, cci5);

      ok = ok && ReadBuf(m_hEma9_M15,  0, 1, e9_15);
      ok = ok && ReadBuf(m_hEma21_M15, 0, 1, e21_15);
      ok = ok && ReadBuf(m_hAdx_M15,   0, 1, adx15);
      ok = ok && ReadBuf(m_hEma21_H1,  0, 1, e21_h);
      ok = ok && ReadBuf(m_hEma50_H1,  0, 1, e50_h);

      if(!ok || atr14 <= 0.0 || atr50 <= 0.0)
      {
         b.invalidReason = "CopyBuffer incomplete or ATR invalid";
         return false;
      }

      double ker = 0.0, z = 0.0;
      if(!CalcKER_M5(cfg.kerPeriod, ker) || !CalcZScore_M5(cfg.zScorePeriod, z))
      {
         b.invalidReason = "Insufficient M5 history for KER/Z-Score";
         return false;
      }

      b.m5Open1  = iOpen(_Symbol, PERIOD_M5, 1);
      b.m5High1  = iHigh(_Symbol, PERIOD_M5, 1);
      b.m5Low1   = iLow(_Symbol, PERIOD_M5, 1);
      b.m5Close1 = iClose(_Symbol, PERIOD_M5, 1);
      b.m5Open2  = iOpen(_Symbol, PERIOD_M5, 2);
      b.m5High2  = iHigh(_Symbol, PERIOD_M5, 2);
      b.m5Low2   = iLow(_Symbol, PERIOD_M5, 2);
      b.m5Close2 = iClose(_Symbol, PERIOD_M5, 2);
      b.barM5Time= iTime(_Symbol, PERIOD_M5, 1);

      if(b.m5Close1 <= 0.0 || b.m5Close2 <= 0.0 || b.barM5Time <= 0)
      {
         b.invalidReason = "M5 closed bar OHLC unavailable";
         return false;
      }

      // M5 Swing High/Low (bars 2..14)
      double sHi5 = iHigh(_Symbol, PERIOD_M5, 2);
      double sLo5 = iLow(_Symbol, PERIOD_M5, 2);
      for(int i = 3; i <= 14; i++)
      {
         double hi = iHigh(_Symbol, PERIOD_M5, i);
         double lo = iLow(_Symbol, PERIOD_M5, i);
         if(hi > sHi5) sHi5 = hi;
         if(lo < sLo5 && lo > 0.0) sLo5 = lo;
      }

      // M15 Swing High/Low (bars 1..20)
      double sHi15 = iHigh(_Symbol, PERIOD_M15, 1);
      double sLo15 = iLow(_Symbol, PERIOD_M15, 1);
      for(int i = 2; i <= 20; i++)
      {
         double hi = iHigh(_Symbol, PERIOD_M15, i);
         double lo = iLow(_Symbol, PERIOD_M15, i);
         if(hi > sHi15) sHi15 = hi;
         if(lo < sLo15 && lo > 0.0) sLo15 = lo;
      }

      double bid, ask, sprPts, sprPx;
      GetLiveSpread(spec, bid, ask, sprPts, sprPx);

      b.dirM1  = (e9_1  > e21_1)  ? "UP" : ((e9_1  < e21_1)  ? "DN" : "FL");
      b.dirM5  = (e9_5  > e21_5)  ? "UP" : ((e9_5  < e21_5)  ? "DN" : "FL");
      b.dirM15 = (e9_15 > e21_15) ? "UP" : ((e9_15 < e21_15) ? "DN" : "FL");
      b.dirH1  = (e21_h > e50_h)  ? "UP" : ((e21_h < e50_h)  ? "DN" : "FL");

      b.adxM5          = adx5;
      b.pdiM5          = pdi5;
      b.mdiM5          = mdi5;
      b.adxM15         = adx15;
      b.atrM5          = atr14;
      b.atr50M5        = atr50;
      b.atrRatio       = atr14 / atr50;
      b.rsiM1          = rsi1;
      b.rsiM5          = rsi5;
      b.rsiM5Prev      = rsi5p;
      b.stochK_M5      = stK5;
      b.stochD_M5      = stD5;
      b.cciM5          = cci5;
      b.bbUpM5         = bbUp;
      b.bbMidM5        = bbMid;
      b.bbLoM5         = bbLo;
      double bbSpan    = MathMax(spec.point, bbUp - bbLo);
      b.bbPosM5        = (b.m5Close1 - bbLo) / bbSpan;
      b.bbWidthRatio   = bbSpan / atr14;
      b.ema9_M5        = e9_5;
      b.ema9_M5Prev    = e9_5p;
      b.ema21_M5       = e21_5;
      b.ema50_M5       = e50_5;
      b.kerM5          = ker;
      b.zScoreM5       = z;
      b.spreadPts      = sprPts;
      b.spreadPrice    = sprPx;
      b.spreadATRRatio = sprPx / atr14;
      b.swingHi5       = sHi5;
      b.swingLo5       = sLo5;
      b.swingHi15      = sHi15;
      b.swingLo15      = sLo15;

      // Pinbar & strict wick-rejected SMC sweep (closed bar 1!)
      double range1    = MathMax(spec.point, b.m5High1 - b.m5Low1);
      double lowerWick = MathMin(b.m5Open1, b.m5Close1) - b.m5Low1;
      double upperWick = b.m5High1 - MathMax(b.m5Open1, b.m5Close1);
      double minWick   = MathMax(0.25, MathMin(0.80, cfg.smcMinWickRatio));

      b.bullPin1   = (lowerWick >= minWick * range1 && b.m5Close1 >= b.m5Open1);
      b.bearPin1   = (upperWick >= minWick * range1 && b.m5Close1 <= b.m5Open1);
      b.bullSweep1 = (b.m5Low1 < sLo5 && b.m5Close1 > sLo5 && b.m5Close1 > b.m5Open1 &&
                      lowerWick >= minWick * range1);
      b.bearSweep1 = (b.m5High1 > sHi5 && b.m5Close1 < sHi5 && b.m5Close1 < b.m5Open1 &&
                      upperWick >= minWick * range1);

      // Composite bias score (for dashboard)
      int bs = 50, ss = 50;
      if(b.dirM1  == "UP") { bs += 6;  ss -= 6;  } else if(b.dirM1  == "DN") { bs -= 6;  ss += 6;  }
      if(b.dirM5  == "UP") { bs += 12; ss -= 12; } else if(b.dirM5  == "DN") { bs -= 12; ss += 12; }
      if(b.dirM15 == "UP") { bs += 12; ss -= 12; } else if(b.dirM15 == "DN") { bs -= 12; ss += 12; }
      if(b.dirH1  == "UP") { bs += 8;  ss -= 8;  } else if(b.dirH1  == "DN") { bs -= 8;  ss += 8;  }
      if(b.zScoreM5 <= -cfg.minRevZScore) { bs += 10; ss -= 8; }
      else if(b.zScoreM5 >= cfg.minRevZScore) { ss += 10; bs -= 8; }
      b.buyScore  = (int)MathMax(0, MathMin(100, bs));
      b.sellScore = (int)MathMax(0, MathMin(100, ss));

      b.dataValid = true;
      return true;
   }
};

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_RegimeAndEntry.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                           BXQ_RegimeAndEntry.mqh |
//|     BXQ V3.0 — Regime Classifier, News/Gap/Session Filters       |
//|     & 6-Strategy Hybrid Closed-M5 Entry Engine                   |
//+------------------------------------------------------------------+


class CBXQNewsFilter
{
private:
   datetime m_lastCheck;
   bool     m_inWindow;
   string   m_title;
   string   m_curr;
   int      m_mins;

   bool MatchCurrency(const string curr, const string listRaw)
   {
      string u = curr;
      StringToUpper(u);
      string list = listRaw;
      StringToUpper(list);
      string parts[];
      int n = StringSplit(list, ',', parts);
      for(int i = 0; i < n; i++)
      {
         StringTrimLeft(parts[i]);
         StringTrimRight(parts[i]);
         if(parts[i] == u) return true;
      }
      return false;
   }

public:
   CBXQNewsFilter()
   {
      m_lastCheck = 0;
      m_inWindow  = false;
      m_title     = "INIT";
      m_curr      = "-";
      m_mins      = 99999;
   }

   bool   InWindow()  const { return m_inWindow; }
   string Title()     const { return m_title; }
   string Currency()  const { return m_curr; }
   int    MinsAway()  const { return m_mins; }

   void Update(const SBXQConfig &cfg)
   {
      datetime now = TimeCurrent();
      if(m_lastCheck > 0 && (now - m_lastCheck) < 60) return;
      m_lastCheck = now;

      if((bool)MQLInfoInteger(MQL_TESTER) || !cfg.enableNewsFilter)
      {
         m_inWindow = false;
         m_title    = (bool)MQLInfoInteger(MQL_TESTER) ? "TESTER (N/A)" : "OFF";
         m_curr     = "-";
         m_mins     = 99999;
         return;
      }

      datetime nowSrv = TimeTradeServer();
      MqlCalendarValue vals[];
      ResetLastError();
      int total = CalendarValueHistory(vals, nowSrv - cfg.newsAfterMin * 60, nowSrv + 12 * 3600);
      if(total < 0)
      {
         m_title = StringFormat("CAL ERR (%d)", GetLastError());
         return;
      }

      bool inWin = false;
      int bestDiff = 99999;
      string bestT = "Clear (12h)", bestC = "-";

      for(int i = 0; i < total; i++)
      {
         MqlCalendarEvent ev;
         if(!CalendarEventById(vals[i].event_id, ev)) continue;
         if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
         MqlCalendarCountry ctry;
         if(!CalendarCountryById(ev.country_id, ctry)) continue;
         if(!MatchCurrency(ctry.currency, cfg.newsCurrencies)) continue;

         int dm = (int)MathRound((double)(vals[i].time - nowSrv) / 60.0);
         if(dm >= -cfg.newsAfterMin && dm <= cfg.newsBeforeMin)
         {
            inWin = true;
            if(MathAbs(dm) < MathAbs(bestDiff)) { bestDiff = dm; bestT = ev.name; bestC = ctry.currency; }
         }
         else if(!inWin && dm > cfg.newsBeforeMin && dm < bestDiff)
         {
            bestDiff = dm; bestT = ev.name; bestC = ctry.currency;
         }
      }
      m_inWindow = inWin;
      m_title    = bestT;
      m_curr     = bestC;
      m_mins     = bestDiff;
   }
};

//--- Fixed rollover check supporting proper wraparound (fixes V2.8 skipping hour 23!)
bool IsInRolloverWindow(const SBXQConfig &cfg, datetime srvTime)
{
   if(!cfg.skipRollover) return false;
   MqlDateTime dt;
   TimeToStruct(srvTime, dt);
   int h = dt.hour;
   int s = cfg.rolloverStartHr;
   int e = cfg.rolloverEndHr;
   if(s == e) return (h == s);
   if(s < e)  return (h >= s && h <= e);
   // Wraparound across midnight (e.g. 21 -> 0 blocks 21, 22, 23, 0)
   return (h >= s || h <= e);
}

//--- Pre-break flatten window check (e.g. before Friday close / daily market break)
bool IsInPreBreakWindow(const SBXQConfig &cfg, datetime srvTime)
{
   if(!cfg.enablePreBreakFlatten) return false;
   MqlDateTime dt;
   TimeToStruct(srvTime, dt);
   int nowMin   = dt.hour * 60 + dt.min;
   int breakMin = cfg.preBreakHour * 60 + cfg.preBreakMinute;
   int startMin = breakMin - MathMax(1, cfg.preBreakWindowMin);
   return (nowMin >= startMin && nowMin < breakMin);
}

//--- Reopen gap detection: compares new closed M5 open against prior seen M5 close
void CheckReopenGapProtection(const SBXQConfig &cfg, SBXQState &st, const SBXQMarketBrain &b, bool &stateDirty)
{
   if(!cfg.enableGapProtect || !b.dataValid || b.barM5Time <= 0) return;

   if(st.lastSeenM5BarTime > 0 && b.barM5Time > st.lastSeenM5BarTime && st.lastSeenM5Close > 0.0)
   {
      long dtSec = (long)(b.barM5Time - st.lastSeenM5BarTime);
      double gapPx = MathAbs(b.m5Open1 - st.lastSeenM5Close);
      bool largeGap = (b.atrM5 > 0.0 && gapPx >= b.atrM5 * cfg.maxGapATRRatio);
      bool reopenPause = (dtSec >= 1800 && largeGap);
      if(reopenPause || (largeGap && dtSec >= 300))
      {
         st.gapCooldownUntil = TimeCurrent() + MathMax(1, cfg.gapPauseMin) * 60;
         Print(StringFormat("BXQ V3.0 [GAP PROTECT] Gap %.3f (%.2fx ATR) after %I64ds — pausing entries %dm",
                            gapPx, gapPx / MathMax(1e-9, b.atrM5), dtSec, cfg.gapPauseMin));
         stateDirty = true;
      }
   }

   if(b.barM5Time != st.lastSeenM5BarTime)
   {
      st.lastSeenM5BarTime = b.barM5Time;
      st.lastSeenM5Close   = b.m5Close1;
      stateDirty = true;
   }
}

//--- Classify Market Regime and run 6-Strategy Hybrid Entry Engine (explicit priority)
void EvaluateRegimeAndSignal(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                             const SBXQState &st, const CBXQNewsFilter &news,
                             SBXQMarketBrain &b)
{
   b.strategy     = STRAT_DEFENSE;
   b.signal       = SIG_WAIT;
   b.signalReason = "Scanning closed-M5 setup";

   if(!b.dataValid)
   {
      b.regime       = REGIME_UNKNOWN;
      b.signalReason = b.invalidReason;
      return;
   }

   datetime now    = TimeCurrent();
   datetime nowSrv = TimeTradeServer();
   double barRange = MathMax(spec.point, b.m5High1 - b.m5Low1);

   //--- Hard environmental regime filters (Priority 0: DEFENSE)
   if(news.InWindow())
   {
      b.regime = REGIME_NEWS_WINDOW;
      b.signalReason = "High-impact news window";
      return;
   }
   if(cfg.enableGapProtect && now < st.gapCooldownUntil)
   {
      b.regime = REGIME_GAP_PROTECTION;
      b.signalReason = "Reopen gap protection cooldown";
      return;
   }
   if(IsInRolloverWindow(cfg, nowSrv))
   {
      b.regime = REGIME_ROLLOVER_BLOCK;
      b.signalReason = "Rollover session blocked";
      return;
   }
   if(b.spreadPts > cfg.maxSpreadPts || b.spreadATRRatio > cfg.maxSpreadATRRatio)
   {
      b.regime = REGIME_ABNORMAL_SPREAD;
      b.signalReason = StringFormat("Spread %.0fpt / %.1f%% ATR", b.spreadPts, b.spreadATRRatio * 100.0);
      return;
   }
   if(b.atrRatio >= cfg.highVolATRRatio || barRange >= cfg.highVolBarMult * b.atrM5)
   {
      b.regime = REGIME_HIGH_VOLATILITY;
      b.signalReason = StringFormat("High volatility (ATR ratio %.2f)", b.atrRatio);
      return;
   }

   double slope5 = b.ema9_M5 - b.ema9_M5Prev;
   bool htfBull  = (b.dirM15 == "UP" && b.dirH1 == "UP");
   bool htfBear  = (b.dirM15 == "DN" && b.dirH1 == "DN");
   bool bbSqueeze= (b.bbWidthRatio < 2.2);
   bool brkUp    = (bbSqueeze && b.m5Close1 > b.bbUpM5 && (b.m5Close1 - b.m5Open1) > 0.40 * b.atrM5 && b.kerM5 >= 0.35);
   bool brkDn    = (bbSqueeze && b.m5Close1 < b.bbLoM5 && (b.m5Open1 - b.m5Close1) > 0.40 * b.atrM5 && b.kerM5 >= 0.35);

   //--- Classify structural regime
   if(b.bullSweep1 || b.bearSweep1)
      b.regime = REGIME_LIQUIDITY_SWEEP;
   else if(brkUp || brkDn)
      b.regime = REGIME_SQUEEZE_BREAKOUT;
   else if(b.kerM5 >= cfg.minKER_Trend && b.adxM5 >= 22.0 && b.dirM5 == b.dirM15)
      b.regime = REGIME_STRONG_TREND;
   else if(b.kerM5 <= cfg.maxKER_Reversion)
      b.regime = REGIME_SIDEWAY;
   else
      b.regime = REGIME_WEAK_TREND;

   //--- Priority 1: SMC_SWEEP (strict wick-rejected stop-hunt reclaim, sideway/low-KER favored)
   if(cfg.enableSmcSweep && b.regime == REGIME_LIQUIDITY_SWEEP && b.kerM5 <= MathMax(cfg.maxKER_Reversion + 0.08, 0.36))
   {
      b.strategy = STRAT_SMC_SWEEP;
      b.execTF   = "M5";
      if(b.bullSweep1 && b.rsiM5 <= 46.0 && b.zScoreM5 <= -1.20 && !htfBear)
      {
         b.signal = SIG_BUY;
         b.signalReason = "Strict wick SMC Sweep LOW";
      }
      else if(b.bearSweep1 && b.rsiM5 >= 54.0 && b.zScoreM5 >= 1.20 && !htfBull)
      {
         b.signal = SIG_SELL;
         b.signalReason = "Strict wick SMC Sweep HIGH";
      }
   }
   //--- Priority 2: VOL_BREAKOUT (squeeze expansion aligned with M15+H1 trend)
   else if(cfg.enableVolBreakout && b.regime == REGIME_SQUEEZE_BREAKOUT)
   {
      b.strategy = STRAT_VOL_BREAKOUT;
      b.execTF   = "M5";
      if(brkUp && htfBull && b.zScoreM5 <= cfg.maxChaseZScore)
      {
         b.signal = SIG_BUY;
         b.signalReason = "BB Squeeze Breakout UP (HTF)";
      }
      else if(brkDn && htfBear && b.zScoreM5 >= -cfg.maxChaseZScore)
      {
         b.signal = SIG_SELL;
         b.signalReason = "BB Squeeze Breakout DN (HTF)";
      }
   }
   //--- Priority 3: TREND_PULLBACK (clean strong trend pullback to EMA9/21)
   else if(cfg.enableTrendPullback && b.regime == REGIME_STRONG_TREND)
   {
      b.strategy = STRAT_TREND_PULLBACK;
      b.execTF   = "M5";
      if(b.dirM5 == "UP" && htfBull && b.pdiM5 > b.mdiM5 && slope5 > 0.0 &&
         b.m5Close1 >= b.ema50_M5 && b.m5Low1 <= b.ema9_M5 + 0.15 * b.atrM5 &&
         b.m5Close1 > b.ema9_M5 && b.m5Close1 > b.m5Open1 &&
         b.rsiM5 >= 42.0 && b.rsiM5 <= 66.0 && b.zScoreM5 <= cfg.maxChaseZScore)
      {
         b.signal = SIG_BUY;
         b.signalReason = "Strong Trend EMA Pullback UP";
      }
      else if(b.dirM5 == "DN" && htfBear && b.mdiM5 > b.pdiM5 && slope5 < 0.0 &&
              b.m5Close1 <= b.ema50_M5 && b.m5High1 >= b.ema9_M5 - 0.15 * b.atrM5 &&
              b.m5Close1 < b.ema9_M5 && b.m5Close1 < b.m5Open1 &&
              b.rsiM5 >= 34.0 && b.rsiM5 <= 58.0 && b.zScoreM5 >= -cfg.maxChaseZScore)
      {
         b.signal = SIG_SELL;
         b.signalReason = "Strong Trend EMA Pullback DN";
      }
   }
   //--- Priority 4: EMA_MOMENTUM (only full M5+M15+H1 alignment in weak trend)
   else if(cfg.enableEmaMomentum && b.regime == REGIME_WEAK_TREND)
   {
      b.strategy = STRAT_EMA_MOMENTUM;
      b.execTF   = "M5";
      if(b.dirM5 == "UP" && htfBull && slope5 > 0.0 && b.m5Close1 > b.ema9_M5 &&
         b.m5Close1 > b.m5Open1 && b.cciM5 > 25.0 &&
         b.rsiM5 >= 48.0 && b.rsiM5 <= 64.0 && b.zScoreM5 <= 1.50)
      {
         b.signal = SIG_BUY;
         b.signalReason = "HTF-Aligned EMA Momentum UP";
      }
      else if(b.dirM5 == "DN" && htfBear && slope5 < 0.0 && b.m5Close1 < b.ema9_M5 &&
              b.m5Close1 < b.m5Open1 && b.cciM5 < -25.0 &&
              b.rsiM5 >= 36.0 && b.rsiM5 <= 52.0 && b.zScoreM5 >= -1.50)
      {
         b.signal = SIG_SELL;
         b.signalReason = "HTF-Aligned EMA Momentum DN";
      }
   }
   //--- Priority 5: BB_REVERSION (sideway Z-Score extreme + BB + rejection/turn)
   else if(cfg.enableBbReversion && b.regime == REGIME_SIDEWAY)
   {
      b.strategy = STRAT_BB_REVERSION;
      b.execTF   = "M5";
      if(b.zScoreM5 <= -cfg.minRevZScore && b.bbPosM5 <= 0.18 && b.rsiM5 <= 36.0 &&
         (b.bullPin1 || (b.m5Close1 > b.m5Open1 && b.rsiM5 > b.rsiM5Prev)))
      {
         b.signal = SIG_BUY;
         b.signalReason = "Sideway Z-Score/BB Reversion UP";
      }
      else if(b.zScoreM5 >= cfg.minRevZScore && b.bbPosM5 >= 0.82 && b.rsiM5 >= 64.0 &&
              (b.bearPin1 || (b.m5Close1 < b.m5Open1 && b.rsiM5 < b.rsiM5Prev)))
      {
         b.signal = SIG_SELL;
         b.signalReason = "Sideway Z-Score/BB Reversion DN";
      }
   }

   //--- M15 Structural S/R proximity guard (block buying into ceiling / selling into floor)
   if(b.signal == SIG_BUY && b.strategy != STRAT_VOL_BREAKOUT &&
      b.swingHi15 > b.m5Close1 && (b.swingHi15 - b.m5Close1) < 0.25 * b.atrM5)
   {
      b.signal = SIG_WAIT;
      b.signalReason = "Blocked near M15 resistance";
   }
   else if(b.signal == SIG_SELL && b.strategy != STRAT_VOL_BREAKOUT &&
           b.m5Close1 > b.swingLo15 && (b.m5Close1 - b.swingLo15) < 0.25 * b.atrM5)
   {
      b.signal = SIG_WAIT;
      b.signalReason = "Blocked near M15 support";
   }

   //--- Add final score boost for confirmed signal
   if(b.signal == SIG_BUY)  b.buyScore  = (int)MathMin(100, b.buyScore + 14);
   if(b.signal == SIG_SELL) b.sellScore = (int)MathMin(100, b.sellScore + 14);
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_PositionManager.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                          BXQ_PositionManager.mqh |
//|     BXQ V3.0 — Precision Position Management Engine              |
//|     Single coherent decision per event with strict precedence:   |
//|     1) Hard Basket SL  2) Basket TP  3) Pre-Break Flatten        |
//|     4) Time-Stop       5) Partial TP 6) BE Lock  7) Chandelier   |
//+------------------------------------------------------------------+


//--- Compute Chandelier Exit stop from closed M5 bars (1..lookback)
double CalcChandelierStop(const SBXQSymbolSpec &spec, bool isBuy, double atrM5, double multATR, int lookbackBars)
{
   int bars = MathMax(3, lookbackBars);
   if(atrM5 <= 0.0) return 0.0;

   if(isBuy)
   {
      double hi = iHigh(spec.symbol, PERIOD_M5, 1);
      for(int i = 2; i <= bars; i++)
      {
         double h = iHigh(spec.symbol, PERIOD_M5, i);
         if(h > hi) hi = h;
      }
      if(hi <= 0.0) return 0.0;
      return NormalizePriceDynamic(spec, hi - multATR * atrM5);
   }
   else
   {
      double lo = iLow(spec.symbol, PERIOD_M5, 1);
      for(int i = 2; i <= bars; i++)
      {
         double l = iLow(spec.symbol, PERIOD_M5, i);
         if(l > 0.0 && (lo <= 0.0 || l < lo)) lo = l;
      }
      if(lo <= 0.0) return 0.0;
      return NormalizePriceDynamic(spec, lo + multATR * atrM5);
   }
}

//--- Close entire main cycle cleanly and return true ONLY when verified 0 main positions remain
bool CloseMainCycleVerified(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                            CBXQExecutor &exec, SBXQState &st,
                            const string comment, const string reasonLabel,
                            bool &stateDirty, string &lastLogOut)
{
   double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
   bool ok = exec.CloseAllBXQ(cfg, spec, comment, true, false, 5);
   double balAfter = AccountInfoDouble(ACCOUNT_BALANCE);

   if(ok && CountRemainingManagedPositions(cfg, true, false) == 0)
   {
      double cycleNet = balAfter - st.cycleStartEquity;
      double legDelta = balAfter - balBefore;
      st.cycleRealizedNetPnL += legDelta;

      // Update consecutive losing-cycle guard
      if(cycleNet < -1e-6)
      {
         st.consecLosingCycles++;
         if(cfg.maxConsecLosingCycles > 0 && st.consecLosingCycles >= cfg.maxConsecLosingCycles)
         {
            st.lossCooldownUntil = TimeCurrent() + MathMax(1, cfg.consecPauseMin) * 60;
            Print(StringFormat("BXQ V3.0 [STREAK GUARD] %d consecutive losing cycles — pausing %dm",
                               st.consecLosingCycles, cfg.consecPauseMin));
         }
      }
      else if(cycleNet > 1e-6)
      {
         st.consecLosingCycles = 0;
      }

      st.inCycle             = false;
      st.cyclePartialDone    = false;
      st.cycleTimeStopHit    = false;
      st.cycleBeLocked       = false;
      st.cycleTslActive      = false;
      st.recoveryCount       = 0;
      st.unwindActive        = false;
      st.cyclePlannedRiskUSD = 0.0;
      st.lastCycleCloseTime  = TimeCurrent();
      stateDirty = true;

      lastLogOut = StringFormat("%s VERIFIED %+.2f", reasonLabel, cycleNet);
      return true;
   }

   lastLogOut = StringFormat("%s CLOSE INCOMPLETE: %s", reasonLabel, exec.LastCloseVerify());
   Print("BXQ V3.0 [WARN] ", lastLogOut, " — cycle state NOT reset!");
   return false;
}

//--- Main Position Manager. Returns TRUE if a close/action consumed this event.
bool ManagePrecisionPositions(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                              CBXQExecutor &exec, SBXQState &st,
                              const SBXQMarketBrain &brain, const SBXQBasketInfo &basket,
                              bool &stateDirty, string &lastLogOut)
{
   if(basket.mainCount == 0 || st.emergencyActive) return false;

   datetime now    = TimeCurrent();
   datetime nowSrv = TimeTradeServer();
   double baseEq   = (st.cycleStartEquity > 0.0) ? st.cycleStartEquity : AccountInfoDouble(ACCOUNT_EQUITY);
   double curCycleNet = basket.floatingNetPnL + basket.amortFloatingNetPnL + st.cycleRealizedNetPnL;

   //--- Precedence 1: Hard Basket SL (clamped <= maxCycleRiskPct if enabled)
   double effBasketSLPct = cfg.basketSLPct;
   if(effBasketSLPct <= 0.0 || effBasketSLPct > cfg.maxCycleRiskPct)
      effBasketSLPct = cfg.maxCycleRiskPct;
   double hardBasketSLUSD = -(baseEq * (effBasketSLPct / 100.0));
   if(effBasketSLPct > 0.0 && curCycleNet <= hardBasketSLUSD)
   {
      return CloseMainCycleVerified(cfg, spec, exec, st, "BXQ3|BASKET_SL", "BASKET SL", stateDirty, lastLogOut);
   }

   //--- Precedence 2: Optional Basket TP
   if(cfg.basketTPPct > 0.0)
   {
      double basketTPUSD = baseEq * (cfg.basketTPPct / 100.0);
      if(curCycleNet >= basketTPUSD)
         return CloseMainCycleVerified(cfg, spec, exec, st, "BXQ3|BASKET_TP", "BASKET TP", stateDirty, lastLogOut);
   }

   //--- Precedence 3: Pre-Break Flatten
   if(IsInPreBreakWindow(cfg, nowSrv))
   {
      return CloseMainCycleVerified(cfg, spec, exec, st, "BXQ3|PREBREAK", "PRE-BREAK FLATTEN", stateDirty, lastLogOut);
   }

   //--- Precedence 4: Max Hold Time-Stop (default 5 hours)
   bool hitTimeStop = (cfg.maxHoldHours > 0 && st.cycleStartTime > 0 &&
                       (now - st.cycleStartTime) >= (cfg.maxHoldHours * 3600));
   if(hitTimeStop)
   {
      if(basket.floatingNetPnL >= -0.25 * MathMax(1.0, st.cycleInitRiskUSD))
      {
         return CloseMainCycleVerified(cfg, spec, exec, st, "BXQ3|TIME_STOP", "TIME STOP", stateDirty, lastLogOut);
      }
      if(!st.cycleTimeStopHit)
      {
         st.cycleTimeStopHit = true;
         stateDirty = true;
         lastLogOut = StringFormat("TIME STOP TIGHTEN (%dh)", cfg.maxHoldHours);
      }
   }

   // Only apply single-direction R-multiple Partial TP / BE / Chandelier
   bool allBuy  = (basket.buyLots > 0.0 && basket.sellLots == 0.0);
   bool allSell = (basket.sellLots > 0.0 && basket.buyLots == 0.0);
   if(!allBuy && !allSell) return false;
   if(st.cycleInitRPrice <= 0.0) return false;

   double bid, ask, sprPts, sprPx;
   GetLiveSpread(spec, bid, ask, sprPts, sprPx);
   double refPx  = allBuy ? basket.avgBuy : basket.avgSell;
   double movePx = allBuy ? (bid - refPx) : (refPx - ask);
   double rMult  = movePx / st.cycleInitRPrice;

   //--- Precedence 5: Partial Take-Profit (default 40% @ 1.0R) — persisted flag prevents duplicate!
   if(!st.cyclePartialDone && cfg.partialTP_R > 0.0 && cfg.partialTPPct > 0.0 && cfg.partialTPPct < 100.0 &&
      rMult >= cfg.partialTP_R)
   {
      // Close partial on the largest main position
      ulong bestTk = 0;
      double bestVol = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong tk = PositionGetTicket(i);
         if(!IsManagedTicket(tk, cfg, false)) continue;
         double v = PositionGetDouble(POSITION_VOLUME);
         if(v > bestVol) { bestVol = v; bestTk = tk; }
      }
      if(bestTk > 0)
      {
         double cutVol = NormalizeLotDynamic(spec, bestVol * (cfg.partialTPPct / 100.0));
         if(cutVol >= spec.volMin && (bestVol - cutVol) >= spec.volMin)
         {
            double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
            if(exec.ClosePartial(spec, cfg.maxSlippagePts, bestTk, cutVol, "BXQ3|PARTIAL_TP", 2))
            {
               st.cycleRealizedNetPnL += (AccountInfoDouble(ACCOUNT_BALANCE) - balBefore);
               st.cyclePartialDone = true;
               stateDirty = true;
               lastLogOut = StringFormat("PARTIAL TP %.3fL @ +%.2fR", cutVol, rMult);
               return true;
            }
            else
            {
               lastLogOut = "PARTIAL TP FAIL: " + exec.LastResult().summary;
               return false;
            }
         }
         else
         {
            // Volume too small to split safely — proceed directly to BE + Chandelier lock
            st.cyclePartialDone = true;
            stateDirty = true;
         }
      }
   }

   //--- Precedence 6 & 7: Single Coherent SL Decision (Breakeven +0.10R OR Chandelier 1.8x12)
   if(!cfg.enableAutoBE && !cfg.enableAutoTSL) return false;
   bool armed = (st.cyclePartialDone || st.cycleTimeStopHit ||
                 (cfg.partialTP_R > 0.0 && rMult >= cfg.partialTP_R));
   if(!armed) return false;

   double beLockPx = allBuy ? (refPx + sprPx + cfg.beLock_R * st.cycleInitRPrice)
                            : (refPx - sprPx - cfg.beLock_R * st.cycleInitRPrice);
   double desiredSL = NormalizePriceDynamic(spec, beLockPx);

   if(cfg.enableAutoTSL && brain.dataValid && brain.atrM5 > 0.0)
   {
      double chMult = st.cycleTimeStopHit ? MathMin(cfg.chandelierATR, 0.70) : cfg.chandelierATR;
      double chSL   = CalcChandelierStop(spec, allBuy, brain.atrM5, chMult, cfg.chandelierBars);
      if(chSL > 0.0)
      {
         if(allBuy)
            desiredSL = st.cycleTimeStopHit ? chSL : MathMax(desiredSL, chSL);
         else
            desiredSL = st.cycleTimeStopHit ? chSL : MathMin(desiredSL, chSL);
      }
   }

   double minDist = GetMinStopDistancePrice(spec, 10);
   if(allBuy && desiredSL > bid - minDist)  desiredSL = NormalizePriceDynamic(spec, bid - minDist);
   if(!allBuy && desiredSL < ask + minDist) desiredSL = NormalizePriceDynamic(spec, ask + minDist);
   if(desiredSL <= 0.0) return false;

   double stepMin = MathMax(spec.point * 10.0, (brain.dataValid ? brain.atrM5 * 0.06 : spec.point * 10.0));
   int modified = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedTicket(tk, cfg, false)) continue;
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);

      // Strictly one-way ratchet — NEVER widen SL or wipe to 0.0!
      bool improve = allBuy ? (curSL <= 0.0 || desiredSL >= curSL + stepMin)
                            : (curSL <= 0.0 || desiredSL <= curSL - stepMin);
      if(!improve) continue;

      if(exec.ModifySLTP(spec, tk, desiredSL, curTP, false))
         modified++;
   }

   if(modified > 0)
   {
      st.cycleBeLocked  = true;
      st.cycleTslActive = cfg.enableAutoTSL;
      stateDirty = true;
      lastLogOut = StringFormat("SL LOCK -> %s (+%.2fR)", DoubleToString(desiredSL, spec.digits), rMult);
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_SmartRecovery.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                            BXQ_SmartRecovery.mqh |
//|     BXQ V3.0 — Controlled Smart Recovery & Smart Pairing Engine  |
//|     Max 1 Recovery Add, <=50% initial lot, 1.8xATR, KER/Z-Score  |
//|     NEVER removes broker Hard SL. Always Risk-Manager gated.     |
//|     Legacy progressive grid, martingale & hedge EXCLUDED.        |
//+------------------------------------------------------------------+


//--- Evaluate & execute Controlled Smart Recovery (max 1 add, keeps Hard SL active!)
bool ManageControlledSmartRecovery(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                                   CBXQExecutor &exec, SBXQState &st,
                                   const SBXQMarketBrain &brain, const CBXQNewsFilter &news,
                                   const SBXQPositionRec &recs[], int posCount,
                                   const SBXQBasketInfo &basket,
                                   double dailyDDPct, double accountDDPct,
                                   bool &stateDirty, string &lastLogOut)
{
   if(cfg.opMode != BXQ_MODE_PRECISION_REC || !cfg.enableSmartRecovery) return false;
   if(st.emergencyActive || st.dailyDDLock || st.accountDDLock) return false;
   if(basket.mainCount == 0) return false;
   if(st.recoveryCount >= cfg.maxRecoveryAdds) return false;
   if(!brain.dataValid || news.InWindow()) return false;
   if(brain.regime == REGIME_NEWS_WINDOW || brain.regime == REGIME_ABNORMAL_SPREAD ||
      brain.regime == REGIME_HIGH_VOLATILITY || brain.regime == REGIME_ROLLOVER_BLOCK ||
      brain.regime == REGIME_GAP_PROTECTION)
      return false;

   datetime now = TimeCurrent();
   if(st.lastRecoveryTime > 0 && (now - st.lastRecoveryTime) < cfg.recoveryCooldownSec) return false;

   // Only allow single-sided recovery
   bool isBuySide  = (basket.buyLots > 0.0 && basket.sellLots == 0.0);
   bool isSellSide = (basket.sellLots > 0.0 && basket.buyLots == 0.0);
   if(!isBuySide && !isSellSide) return false;

   // Never activate mean-reversion recovery during a strong directional trend against the basket!
   bool strongAgainst = (isBuySide  && (brain.regime == REGIME_STRONG_TREND && brain.dirM5 == "DN")) ||
                        (isSellSide && (brain.regime == REGIME_STRONG_TREND && brain.dirM5 == "UP"));
   if(strongAgainst) return false;
   if(brain.dirM15 == (isBuySide ? "DN" : "UP") && brain.adxM15 >= 26.0) return false;

   // Strict KER & Z-Score & closed-M5 reversal confirmation
   if(brain.kerM5 > cfg.maxKER_Reversion) return false;

   double bid, ask, sprPts, sprPx;
   GetLiveSpread(spec, bid, ask, sprPts, sprPx);
   double minStep = MathMax(spec.point * 10.0, brain.atrM5 * cfg.recoveryStepATR);

   bool buyAddCond  = (isBuySide  && basket.lowestBuy > 0.0 && ask <= (basket.lowestBuy - minStep) &&
                       brain.zScoreM5 <= -cfg.recoveryMinZScore &&
                       (brain.bullPin1 || brain.m5Close1 > brain.m5Open1));
   bool sellAddCond = (isSellSide && basket.highestSell > 0.0 && bid >= (basket.highestSell + minStep) &&
                       brain.zScoreM5 >= cfg.recoveryMinZScore &&
                       (brain.bearPin1 || brain.m5Close1 < brain.m5Open1));
   if(!buyAddCond && !sellAddCond) return false;

   bool isBuy = buyAddCond;
   double entryPx = isBuy ? ask : bid;
   double slDist  = MathMax(GetMinStopDistancePrice(spec, 15), brain.atrM5 * cfg.recoverySLATR);
   double slPx    = NormalizePriceDynamic(spec, isBuy ? (entryPx - slDist) : (entryPx + slDist));
   // Set recovery TP modestly back toward weighted average + spread
   double tpPx    = 0.0;
   if(isBuy && basket.avgBuy > entryPx)
      tpPx = NormalizePriceDynamic(spec, MathMax(entryPx + 0.8 * brain.atrM5, basket.avgBuy + sprPx));
   else if(!isBuy && basket.avgSell < entryPx)
      tpPx = NormalizePriceDynamic(spec, MathMin(entryPx - 0.8 * brain.atrM5, basket.avgSell - sprPx));

   double baseEq = (st.cycleStartEquity > 0.0) ? st.cycleStartEquity : AccountInfoDouble(ACCOUNT_EQUITY);
   double recBudgetUSD = baseEq * (cfg.recoveryRiskBudgetPct / 100.0);
   double maxRecLotCap = st.cycleInitLot * MathMax(0.05, MathMin(0.50, cfg.maxRecoveryLotRatio));

   string err = "";
   double lot = ComputeSafeLotByRisk(cfg, spec, isBuy, entryPx, slPx, recBudgetUSD, maxRecLotCap, err);
   if(lot <= 0.0)
   {
      lastLogOut = "REC REJECT: " + err;
      return false;
   }

   SBXQRiskSnapshot snap;
   string rej = "";
   if(!ApproveExposureIncrease(cfg, spec, st, recs, posCount, basket, ROLE_RECOVERY,
                               isBuy, lot, entryPx, slPx, dailyDDPct, accountDDPct, snap, rej))
   {
      lastLogOut = "REC BLOCKED: " + rej;
      return false;
   }

   string cmt = SafeComment(StringFormat("BXQ3|REC_%s#%d", isBuy ? "B" : "S", st.recoveryCount + 1));
   if(exec.OpenMarket(spec, cfg.magicNumber, cfg.maxSlippagePts, isBuy, lot, slPx, tpPx, cmt, 2))
   {
      st.recoveryCount++;
      st.lastRecoveryTime    = now;
      st.cyclePlannedRiskUSD = snap.totalExistingRiskUSD + snap.proposedRiskUSD;
      stateDirty = true;
      lastLogOut = StringFormat("REC %s %.3fL SL=%s", isBuy ? "BUY" : "SELL",
                                exec.LastResult().executedVol, DoubleToString(slPx, spec.digits));
      return true;
   }
   lastLogOut = "REC EXEC FAIL: " + exec.LastResult().summary;
   return false;
}

//--- Check if removing winner & shaving loser improves same-side weighted average price (dynamic tol!)
bool SameSideTrimImprovesWeightedAvg(const SBXQSymbolSpec &spec, const SBXQPositionRec &recs[], int cnt,
                                     bool isBuySide, ulong winTk, ulong loseTk, double shaveVol)
{
   double oldW = 0.0, oldL = 0.0, newW = 0.0, newL = 0.0;
   for(int i = 0; i < cnt; i++)
   {
      if(recs[i].isAmort || recs[i].isBuy != isBuySide) continue;
      oldL += recs[i].volume;
      oldW += recs[i].volume * recs[i].openPrice;

      double rem = recs[i].volume;
      if(recs[i].ticket == winTk) rem = 0.0;
      else if(recs[i].ticket == loseTk) rem = MathMax(0.0, rem - shaveVol);

      if(rem > 1e-10)
      {
         newL += rem;
         newW += rem * recs[i].openPrice;
      }
   }
   if(oldL <= 1e-10) return false;
   if(newL <= 1e-10) return true;
   double oldAvg = oldW / oldL;
   double newAvg = newW / newL;
   double tol = spec.tickSize * 2.0;
   return isBuySide ? (newAvg <= oldAvg + tol) : (newAvg >= oldAvg - tol);
}

//--- Selective Smart Pairing (V2.5/V2.6 concepts):
//--- Priority 1: Opposite-side offset (uses CloseBy only when supported & verified)
//--- Priority 2: Same-side worst-loser trim ONLY when risk & avg price genuinely improve
bool ManageSmartPairing(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                        CBXQExecutor &exec, SBXQState &st,
                        const SBXQPositionRec &recs[], int posCount,
                        const SBXQBasketInfo &basket,
                        double dailyDDPct, double accountDDPct,
                        bool &stateDirty, string &lastLogOut)
{
   if(!cfg.enableSmartPairing || basket.mainCount < 2) return false;
   if(st.emergencyActive || st.dailyDDLock || st.accountDDLock) return false;

   datetime now = TimeCurrent();
   static datetime s_lastPairTs = 0;
   if(s_lastPairTs > 0 && (now - s_lastPairTs) < cfg.pairCooldownSec) return false;

   // Build winners & losers (main magic only)
   int winIdx[BXQ_MAX_POS_SCAN], lossIdx[BXQ_MAX_POS_SCAN];
   int wCnt = 0, lCnt = 0;
   for(int i = 0; i < posCount; i++)
   {
      if(recs[i].isAmort) continue;
      if(recs[i].netPnL > 0.0 && wCnt < BXQ_MAX_POS_SCAN) winIdx[wCnt++] = i;
      else if(recs[i].netPnL < 0.0 && lCnt < BXQ_MAX_POS_SCAN) lossIdx[lCnt++] = i;
   }
   if(wCnt == 0 || lCnt == 0) return false;

   // Sort winners largest net profit first; losers worst pnlPerLot first
   for(int i = 0; i < wCnt - 1; i++)
      for(int j = i + 1; j < wCnt; j++)
         if(recs[winIdx[j]].netPnL > recs[winIdx[i]].netPnL)
         { int t = winIdx[i]; winIdx[i] = winIdx[j]; winIdx[j] = t; }

   for(int i = 0; i < lCnt - 1; i++)
      for(int j = i + 1; j < lCnt; j++)
         if(recs[lossIdx[j]].pnlPerLot < recs[lossIdx[i]].pnlPerLot)
         { int t = lossIdx[i]; lossIdx[i] = lossIdx[j]; lossIdx[j] = t; }

   double baseEq = (st.cycleStartEquity > 0.0) ? st.cycleStartEquity : AccountInfoDouble(ACCOUNT_EQUITY);
   double minNet = MathMax(cfg.pairMinNetProfitUSD, baseEq * (cfg.pairMinNetProfitPct / 100.0));

   SBXQRiskSnapshot preSnap;
   BuildRiskSnapshot(cfg, spec, st, recs, posCount, dailyDDPct, accountDDPct, preSnap);
   if(!preSnap.calculationValid) return false;

   for(int pass = 0; pass < 2; pass++)
   {
      bool needOpp = (pass == 0);
      for(int w = 0; w < wCnt; w++)
      {
         int wi = winIdx[w];
         double winBudget = recs[wi].netPnL - minNet;
         if(winBudget <= 0.01) continue;

         for(int l = 0; l < lCnt; l++)
         {
            int li = lossIdx[l];
            bool isOpp = (recs[wi].isBuy != recs[li].isBuy);
            if(needOpp && !isOpp) continue;
            if(!needOpp && isOpp) continue;

            double lossPerLot = MathAbs(recs[li].pnlPerLot);
            if(lossPerLot <= 1e-6) continue;

            double shaveVol = NormalizeLotDynamic(spec, MathMin(recs[li].volume, winBudget / lossPerLot));
            if(shaveVol < spec.volMin) continue;

            // Avoid rounding up to full loser close when net profit would drop below minNet
            if(shaveVol >= recs[li].volume - spec.volMin + 1e-10 && MathAbs(recs[li].netPnL) > winBudget)
            {
               shaveVol = NormalizeLotDynamic(spec, recs[li].volume - spec.volMin);
               if(shaveVol < spec.volMin) continue;
            }

            if(!isOpp && !SameSideTrimImprovesWeightedAvg(spec, recs, posCount, recs[wi].isBuy,
                                                          recs[wi].ticket, recs[li].ticket, shaveVol))
               continue;

            // Verify risk improvement: pairing must reduce SL-risk exposure of losing leg
            double winRisk = 0.0, loseRisk = 0.0;
            CalcPositionPlannedRiskUSD(cfg, spec, recs[wi], winRisk);
            CalcPositionPlannedRiskUSD(cfg, spec, recs[li], loseRisk);
            double shavedRisk = loseRisk * (shaveVol / MathMax(1e-9, recs[li].volume));
            if(shavedRisk <= 0.0) continue;

            double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
            bool usedCloseBy = false;
            bool ok = false;

            // Use CloseBy only when opposite, hedging supports CloseBy, and full smaller leg matches
            if(isOpp && spec.supportsCloseBy &&
               MathAbs(recs[wi].volume - recs[li].volume) <= spec.volMin * 0.5 &&
               shaveVol >= recs[li].volume - spec.volMin * 0.5)
            {
               if(exec.CloseByPair(spec, recs[wi].ticket, recs[li].ticket))
               {
                  usedCloseBy = true;
                  ok = true;
               }
            }

            if(!ok)
            {
               // Close LOSER slice FIRST so if execution fails, the profitable winner is NEVER sacrificed alone!
               if(!exec.ClosePartial(spec, cfg.maxSlippagePts, recs[li].ticket, shaveVol, "BXQ3|PAIR_LOSE", 2))
                  continue;
               bool winClosed = exec.CloseTicket(spec, cfg.maxSlippagePts, recs[wi].ticket, "BXQ3|PAIR_WIN", 3);
               ok = winClosed;
               if(!winClosed)
               {
                  Print("BXQ V3.0 [WARN] Pairing closed loser slice but winner close failed: ", exec.LastResult().summary);
               }
            }

            double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
            st.cycleRealizedNetPnL += realized;
            s_lastPairTs = now;
            stateDirty = true;
            lastLogOut = StringFormat("PAIR %s %s %.3fL (%+.2f)",
                                      usedCloseBy ? "CLOSEBY" : (isOpp ? "OPP" : "SAME"),
                                      ok ? "OK" : "PARTIAL", shaveVol, realized);
            return true;
         }
      }
   }
   return false;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_SwingUnwind.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                              BXQ_SwingUnwind.mqh |
//|     BXQ V3.0 — Optional Experimental Swing-Extreme Unwind        |
//|     DISABLED BY DEFAULT. Strictly Risk-Manager gated, persisted, |
//|     bounded attempts, cooldown, verified re-lock & emergency     |
//|     abort support. Derived from audited V2.6/V2.7 concepts.      |
//+------------------------------------------------------------------+


//--- Emergency-abort active unwind state cleanly
void AbortSwingUnwindState(SBXQState &st, bool &stateDirty)
{
   if(!st.unwindActive) return;
   st.unwindActive    = false;
   st.unwindPeeledBuy = false;
   st.unwindLot       = 0.0;
   st.unwindRefPx     = 0.0;
   st.unwindBestPx    = 0.0;
   st.unwindStopPx    = 0.0;
   st.unwindTargetPx  = 0.0;
   stateDirty = true;
}

//--- Optional Swing-Extreme Unwind (OFF by default)
bool ManageSwingExtremeUnwind(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                              CBXQExecutor &exec, SBXQState &st,
                              const SBXQMarketBrain &brain,
                              const SBXQPositionRec &recs[], int posCount,
                              const SBXQBasketInfo &basket,
                              double dailyDDPct, double accountDDPct,
                              bool &stateDirty, string &lastLogOut)
{
   if(!cfg.enableSwingUnwind) return false;
   if(st.emergencyActive || st.dailyDDLock || st.accountDDLock)
   {
      AbortSwingUnwindState(st, stateDirty);
      return false;
   }
   if(basket.mainCount == 0 || !brain.dataValid) return false;

   datetime now = TimeCurrent();
   double bid, ask, sprPts, sprPx;
   GetLiveSpread(spec, bid, ask, sprPts, sprPx);
   double atr = MathMax(spec.point * 10.0, brain.atrM5);

   //--- A) Manage active unwind wave (persisted across restart!)
   if(st.unwindActive)
   {
      bool peeledBuy = st.unwindPeeledBuy;
      double curPx   = peeledBuy ? ask : bid;

      if(peeledBuy)
      {
         if(st.unwindBestPx <= 0.0 || curPx < st.unwindBestPx) { st.unwindBestPx = curPx; stateDirty = true; }
      }
      else
      {
         if(st.unwindBestPx <= 0.0 || curPx > st.unwindBestPx) { st.unwindBestPx = curPx; stateDirty = true; }
      }

      // 1) Breakout re-lock stop (MUST pass Risk Manager & attach hard SL!)
      bool hitStop = peeledBuy ? (curPx >= st.unwindStopPx) : (curPx <= st.unwindStopPx);
      if(hitStop)
      {
         double entryPx = peeledBuy ? ask : bid;
         double relockSL = NormalizePriceDynamic(spec, peeledBuy ? (entryPx - atr * cfg.unwindSLATR)
                                                                 : (entryPx + atr * cfg.unwindSLATR));
         SBXQRiskSnapshot snap;
         string rej = "";
         if(!ApproveExposureIncrease(cfg, spec, st, recs, posCount, basket, ROLE_SWING_UNWIND_RELOCK,
                                     peeledBuy, st.unwindLot, entryPx, relockSL,
                                     dailyDDPct, accountDDPct, snap, rej))
         {
            lastLogOut = "UNW RELOCK BLOCKED: " + rej;
            return false;
         }

         string cmt = peeledBuy ? "BXQ3|UNW_RLK_B" : "BXQ3|UNW_RLK_S";
         if(exec.OpenMarket(spec, cfg.magicNumber, cfg.maxSlippagePts, peeledBuy, st.unwindLot, relockSL, 0.0, cmt, 3))
         {
            st.unwindStops++;
            st.unwindCooldownUntil = now + MathMax(60, cfg.unwindCooldownSec);
            AbortSwingUnwindState(st, stateDirty);
            lastLogOut = StringFormat("UNW RELOCK %s %.3fL OK", peeledBuy ? "B" : "S", exec.LastResult().executedVol);
            return true;
         }
         lastLogOut = "UNW RELOCK FAIL: " + exec.LastResult().summary;
         return false;
      }

      // 2) Mean-reversion target -> reduce matching slice on opposite worst loser
      bool hitTP = peeledBuy ? (curPx <= st.unwindTargetPx) : (curPx >= st.unwindTargetPx);
      if(hitTP)
      {
         double rem = st.unwindLot;
         double closedVol = 0.0;
         double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
         bool targetIsBuy = !peeledBuy;

         for(int k = 0; k < 4 && rem >= spec.volMin; k++)
         {
            ulong worstTk = 0;
            double worstPPL = 1e18;
            for(int i = 0; i < posCount; i++)
            {
               if(recs[i].isAmort || recs[i].isBuy != targetIsBuy) continue;
               if(recs[i].pnlPerLot < worstPPL) { worstPPL = recs[i].pnlPerLot; worstTk = recs[i].ticket; }
            }
            if(worstTk == 0 || !PositionSelectByTicket(worstTk)) break;
            double cv = NormalizeLotDynamic(spec, MathMin(rem, PositionGetDouble(POSITION_VOLUME)));
            if(cv < spec.volMin) break;
            if(!exec.ClosePartial(spec, cfg.maxSlippagePts, worstTk, cv, "BXQ3|UNW_ERASE", 2)) break;
            closedVol += exec.LastResult().executedVol;
            rem = NormalizeLotDynamic(spec, MathMax(0.0, rem - exec.LastResult().executedVol));
         }

         if(closedVol >= spec.volMin)
         {
            double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
            st.unwindRealizedUSD   += realized;
            st.cycleRealizedNetPnL += realized;
            st.unwindWins++;
            st.unwindCooldownUntil = now + MathMax(60, cfg.unwindCooldownSec);
            AbortSwingUnwindState(st, stateDirty);
            lastLogOut = StringFormat("UNW ERASE %.3fL (%+.2f)", closedVol, realized);
            return true;
         }
      }
      return false;
   }

   //--- B) Entry check (only on hedged net~0 basket, capped attempts, closed-M5 extreme)
   if(cfg.unwindMaxAttempts > 0 && st.unwindAttempts >= cfg.unwindMaxAttempts) return false;
   if(now < st.unwindCooldownUntil) return false;
   bool isLocked = (basket.buyLots > 0.0 && basket.sellLots > 0.0 &&
                    MathAbs(basket.netLots) <= MathMax(spec.volMin * 2.0, basket.totalLots * 0.08));
   if(!isLocked) return false;
   if(brain.regime == REGIME_NEWS_WINDOW || brain.regime == REGIME_HIGH_VOLATILITY ||
      brain.regime == REGIME_ABNORMAL_SPREAD) return false;
   if(brain.kerM5 > cfg.maxKER_Reversion) return false;

   bool topExt = (brain.rsiM5 >= 68.0 && brain.bbPosM5 >= 0.78 && brain.zScoreM5 >= cfg.minRevZScore &&
                  (brain.bearPin1 || brain.m5Close1 < brain.m5Open1));
   bool botExt = (brain.rsiM5 <= 32.0 && brain.bbPosM5 <= 0.22 && brain.zScoreM5 <= -cfg.minRevZScore &&
                  (brain.bullPin1 || brain.m5Close1 > brain.m5Open1));
   if(!topExt && !botExt) return false;

   bool peelBuy = topExt;
   double sideLots = peelBuy ? basket.buyLots : basket.sellLots;
   double pct = MathMax(5.0, MathMin(30.0, cfg.unwindSlicePct)) / 100.0;
   double slice = NormalizeLotDynamic(spec, MathMin(sideLots, basket.totalLots * pct * 0.5));
   if(slice < spec.volMin) return false;

   // Check that worst-case peel re-lock risk fits inside remaining Unified Risk Budget!
   double stopDist = MathMax(GetMinStopDistancePrice(spec, 15), atr * cfg.unwindSLATR);
   double estRelockRisk = 0.0;
   if(!CalcPriceMoveValueUSD(spec, !peelBuy, slice, peelBuy ? bid : ask, stopDist, estRelockRisk))
      return false;

   SBXQRiskSnapshot snap;
   BuildRiskSnapshot(cfg, spec, st, recs, posCount, dailyDDPct, accountDDPct, snap);
   if(!snap.calculationValid || estRelockRisk > snap.remainingBudgetUSD)
   {
      lastLogOut = "UNW PEEL BLOCKED: exceeds risk budget";
      return false;
   }

   // Pick highest-profit ticket on the peeled side
   ulong bestTk = 0;
   double bestPPL = -1e18;
   for(int i = 0; i < posCount; i++)
   {
      if(recs[i].isAmort || recs[i].isBuy != peelBuy) continue;
      if(recs[i].pnlPerLot > bestPPL) { bestPPL = recs[i].pnlPerLot; bestTk = recs[i].ticket; }
   }
   if(bestTk == 0 || !PositionSelectByTicket(bestTk)) return false;

   double execVol = NormalizeLotDynamic(spec, MathMin(slice, PositionGetDouble(POSITION_VOLUME)));
   if(execVol < spec.volMin) return false;

   double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
   string cmt = peelBuy ? "BXQ3|UNW_PEEL_B" : "BXQ3|UNW_PEEL_S";
   if(exec.ClosePartial(spec, cfg.maxSlippagePts, bestTk, execVol, cmt, 2))
   {
      double actualVol = exec.LastResult().executedVol;
      if(actualVol < spec.volMin) actualVol = execVol;
      st.cycleRealizedNetPnL += (AccountInfoDouble(ACCOUNT_BALANCE) - balBefore);
      st.unwindActive         = true;
      st.unwindPeeledBuy      = peelBuy;
      st.unwindLot            = actualVol;
      st.unwindRefPx          = peelBuy ? bid : ask;
      st.unwindBestPx         = st.unwindRefPx;
      st.unwindStopPx         = NormalizePriceDynamic(spec, peelBuy ? (ask + stopDist) : (bid - stopDist));
      st.unwindTargetPx       = NormalizePriceDynamic(spec, peelBuy ? (bid - atr * cfg.unwindTPATR)
                                                                    : (ask + atr * cfg.unwindTPATR));
      st.unwindAttempts++;
      stateDirty = true;
      lastLogOut = StringFormat("UNW PEEL %s %.3fL (#%d)", peelBuy ? "B" : "S", actualVol, st.unwindAttempts);
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_DebtAmort.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                                BXQ_DebtAmort.mqh |
//|     BXQ V3.0 — Optional Experimental Debt Amortization Engine    |
//|     DISABLED BY DEFAULT. Separate Magic, max 1 open, mandatory   |
//|     SL/TP, OrderCalcProfit() sizing (ZERO fallback lot!),        |
//|     persisted watermark (no double-count), Unified Risk Budget!  |
//|     NOTE: Additional micro-scalp trading carries real risk;      |
//|     it is NOT guaranteed debt repayment.                         |
//+------------------------------------------------------------------+


//--- Harvest realized amortization deals using persisted ticket watermark (restart-safe!)
void HarvestAmortDeals(const SBXQConfig &cfg, SBXQState &st, bool &stateDirty)
{
   datetime now = TimeCurrent();
   datetime from = (st.amortLastScanTime > 0) ? (st.amortLastScanTime - 120) : (now - 86400);
   if(!HistorySelect(from, now + 60)) return;

   int total = HistoryDealsTotal();
   ulong maxSeen = st.amortLastDealTicket;
   for(int i = 0; i < total; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || d <= st.amortLastDealTicket) continue;
      if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != cfg.amortMagic) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) continue;

      double gross = HistoryDealGetDouble(d, DEAL_PROFIT);
      double net   = gross + HistoryDealGetDouble(d, DEAL_SWAP)
                           + HistoryDealGetDouble(d, DEAL_COMMISSION)
                           + HistoryDealGetDouble(d, DEAL_FEE);

      st.amortGrossProfit += gross;
      st.amortNetProfit   += net;
      st.amortBankUSD      = MathMax(0.0, st.amortBankUSD + net);
      if(net >= 0.0) st.amortWins++;
      else           st.amortLosses++;
      if(d > maxSeen) maxSeen = d;
      stateDirty = true;
   }
   st.amortLastDealTicket = maxSeen;
   st.amortLastScanTime   = now;
}

//--- Optional Debt Amortization Engine (OFF by default)
bool ManageDebtAmortization(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                            CBXQExecutor &exec, SBXQState &st,
                            const SBXQMarketBrain &brain, const CBXQNewsFilter &news,
                            const SBXQPositionRec &recs[], int posCount,
                            const SBXQBasketInfo &basket,
                            double dailyDDPct, double accountDDPct,
                            bool &stateDirty, string &lastLogOut)
{
   // Always harvest finished deals so gross/net accounting stays accurate
   HarvestAmortDeals(cfg, st, stateDirty);

   if(!cfg.enableDebtAmort) return false;

   // Hard locks MUST stop any new amortization immediately
   if(st.emergencyActive || st.dailyDDLock || st.accountDDLock) return false;
   if(basket.mainCount == 0) return false; // Never open amort while flat
   if(basket.amortCount >= MathMax(1, cfg.amortMaxOpen)) return false;

   datetime now = TimeCurrent();
   if(st.amortLastEntryTime > 0 && (now - st.amortLastEntryTime) < cfg.amortCooldownSec) return false;
   if(!brain.dataValid || news.InWindow() || brain.signal == SIG_WAIT || brain.strategy == STRAT_DEFENSE) return false;

   double baseEq = (st.cycleStartEquity > 0.0) ? st.cycleStartEquity : AccountInfoDouble(ACCOUNT_EQUITY);
   double ddTrig = baseEq * (MathMax(0.10, cfg.amortStartDDPct) / 100.0);
   if(basket.floatingNetPnL > -ddTrig) return false;

   double bid, ask, sprPts, sprPx;
   GetLiveSpread(spec, bid, ask, sprPts, sprPx);
   bool isBuy = (brain.signal == SIG_BUY);
   double entryPx = isBuy ? ask : bid;
   double slDist  = MathMax(GetMinStopDistancePrice(spec, 15), brain.atrM5 * cfg.hardSL_ATR);
   double tpDist  = slDist * MathMax(1.10, cfg.amortRR);
   double slPx    = NormalizePriceDynamic(spec, isBuy ? (entryPx - slDist) : (entryPx + slDist));
   double tpPx    = NormalizePriceDynamic(spec, isBuy ? (entryPx + tpDist) : (entryPx - tpDist));

   double targetRiskUSD = baseEq * (MathMax(0.05, cfg.amortRiskPct) / 100.0);
   string err = "";
   // Strict OrderCalcProfit() sizing — NO 0.05 fallback lot!
   double lot = ComputeSafeLotByRisk(cfg, spec, isBuy, entryPx, slPx, targetRiskUSD,
                                     MathMax(spec.volMin, cfg.maxTotalLots * 0.20), err);
   if(lot <= 0.0)
   {
      lastLogOut = "AMORT REJECT: " + err;
      return false;
   }

   SBXQRiskSnapshot snap;
   string rej = "";
   if(!ApproveExposureIncrease(cfg, spec, st, recs, posCount, basket, ROLE_DEBT_AMORT,
                               isBuy, lot, entryPx, slPx, dailyDDPct, accountDDPct, snap, rej))
   {
      lastLogOut = "AMORT BLOCKED: " + rej;
      return false;
   }

   string cmt = SafeComment("BXQ3|AMORT|" + StrategyToString(brain.strategy));
   if(exec.OpenMarket(spec, cfg.amortMagic, cfg.maxSlippagePts, isBuy, lot, slPx, tpPx, cmt, 2))
   {
      st.amortLastEntryTime  = now;
      st.cyclePlannedRiskUSD = snap.totalExistingRiskUSD + snap.proposedRiskUSD;
      stateDirty = true;
      lastLogOut = StringFormat("AMORT %s %.3fL SL=%s TP=%s",
                                isBuy ? "BUY" : "SELL", exec.LastResult().executedVol,
                                DoubleToString(slPx, spec.digits), DoubleToString(tpPx, spec.digits));
      return true;
   }
   lastLogOut = "AMORT EXEC FAIL: " + exec.LastResult().summary;
   return false;
}

//+------------------------------------------------------------------+

//====================================================================
//  INLINED MODULE: BXQ_Dashboard.mqh
//====================================================================

//+------------------------------------------------------------------+
//|                                                BXQ_Dashboard.mqh |
//|     BXQ V3.0 — Throttled Upper-Right Professional Dashboard      |
//|     Updates chart objects in-place (minimal churn & overhead).   |
//+------------------------------------------------------------------+


#define BXQ3_PFX "BXQ3_UI_"

class CBXQDashboard
{
private:
   ulong m_lastDrawMs;
   bool  m_created;

   void EnsureRect(const string name, int xDist, int yDist, int w, int h, color bg, color brd)
   {
      string obj = BXQ3_PFX + name;
      if(ObjectFind(0, obj) < 0)
      {
         ObjectCreate(0, obj, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
      }
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
      ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, obj, OBJPROP_COLOR, brd);
   }

   void SetLabel(const string name, int xDist, int yDist, const string txt, color clr, int fontSize = 8, bool bold = false)
   {
      string obj = BXQ3_PFX + name;
      if(ObjectFind(0, obj) < 0)
      {
         ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
      }
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
      ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
      ObjectSetString(0, obj, OBJPROP_FONT, bold ? "Consolas Bold" : "Consolas");
      ObjectSetInteger(0, obj, OBJPROP_COLOR, clr);
      ObjectSetString(0, obj, OBJPROP_TEXT, txt);
   }

   void SetButton(const string name, int xDist, int yDist, int w, int h, const string txt, color bg, color fg)
   {
      string obj = BXQ3_PFX + name;
      if(ObjectFind(0, obj) < 0)
      {
         ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
         ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
         ObjectSetString(0, obj, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
      }
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
      ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, obj, OBJPROP_COLOR, fg);
      ObjectSetString(0, obj, OBJPROP_TEXT, txt);
      ObjectSetInteger(0, obj, OBJPROP_STATE, false);
   }

public:
   CBXQDashboard() { m_lastDrawMs = 0; m_created = false; }

   void Clear()
   {
      ObjectsDeleteAll(0, BXQ3_PFX);
      m_created = false;
      ChartRedraw(0);
   }

   void Update(const SBXQConfig &cfg, const SBXQSymbolSpec &spec, const SBXQState &st,
               const SBXQMarketBrain &brain, const SBXQBasketInfo &basket,
               const SBXQRiskSnapshot &risk, const CBXQNewsFilter &news,
               const CBXQExecutor &exec, const string lastLog, bool force = false)
   {
      if(!cfg.showDashboard) return;
      if((bool)MQLInfoInteger(MQL_TESTER) && !(bool)MQLInfoInteger(MQL_VISUAL_MODE)) return;

      ulong nowMs = GetTickCount64();
      if(!force && m_created && (nowMs - m_lastDrawMs) < (ulong)MathMax(250, cfg.dashRefreshMs))
         return;
      m_lastDrawMs = nowMs;

      const int W = 420;
      const int H = 415;
      const int X0 = 432; // panel X distance from right edge
      const int RX = 24;  // right-aligned text padding

      color cBg     = C'18,22,30';
      color cBorder = (st.emergencyActive || st.dailyDDLock || st.accountDDLock) ? C'220,60,60' : C'55,70,95';
      color cHdr    = C'100,190,255';
      color cSec    = C'245,195,95';
      color cTxt    = C'215,222,232';
      color cOk     = C'80,220,130';
      color cWarn   = C'250,185,65';
      color cBad    = C'245,85,85';

      EnsureRect("BG", X0, 14, W, H, cBg, cBorder);
      m_created = true;

      int y = 22;
      SetLabel("TITLE", RX, y, StringFormat("BXQ V%s | %s (%s)", BXQ_V3_VERSION, spec.symbol, spec.isHedging ? "HEDG" : "NETT"), cHdr, 9, true);
      y += 20;

      //--- ACCOUNT
      SetLabel("S_ACC", RX, y, "── ACCOUNT ────────────────────────────────", cSec); y += 14;
      double fl = basket.floatingNetPnL + basket.amortFloatingNetPnL;
      SetLabel("ACC1", RX, y, StringFormat("Bal: $%.2f | Eq: $%.2f", risk.currentBalance, risk.currentEquity), cTxt); y += 14;
      SetLabel("ACC2", RX, y, StringFormat("Floating P/L: %+.2f USD", fl), fl >= 0.0 ? cOk : cBad); y += 18;

      //--- RISK
      SetLabel("S_RSK", RX, y, "── RISK ───────────────────────────────────", cSec); y += 14;
      SetLabel("RSK1", RX, y, StringFormat("Daily DD: %.2f%% / %.2f%% | HWM DD: %.2f%% / %.2f%%",
                                           risk.dailyDDPct, cfg.dailyDDLimitPct, risk.accountDDPct, cfg.accountDDLimitPct),
               (risk.dailyDDPct >= cfg.dailyDDLimitPct * 0.75 || risk.accountDDPct >= cfg.accountDDLimitPct * 0.75) ? cBad : cTxt); y += 14;
      SetLabel("RSK2", RX, y, StringFormat("Cycle Risk: $%.2f / $%.2f | Rem: $%.2f",
                                           risk.totalExistingRiskUSD, risk.cycleMaxRiskUSD, risk.remainingBudgetUSD), cTxt); y += 18;

      //--- TRADING
      SetLabel("S_TRD", RX, y, "── TRADING ────────────────────────────────", cSec); y += 14;
      SetLabel("TRD1", RX, y, StringFormat("Regime: %s | Strat: %s", RegimeToString(brain.regime), StrategyToString(brain.strategy)), cTxt); y += 14;
      string d1 = (StringLen(brain.dirM1)  > 0) ? brain.dirM1  : "--";
      string d5 = (StringLen(brain.dirM5)  > 0) ? brain.dirM5  : "--";
      string d15= (StringLen(brain.dirM15) > 0) ? brain.dirM15 : "--";
      string dh = (StringLen(brain.dirH1)  > 0) ? brain.dirH1  : "--";
      SetLabel("TRD2", RX, y, StringFormat("TF M1/5/15/H1: %s/%s/%s/%s | KER:%.2f Z:%+.2f",
                                           d1, d5, d15, dh, brain.kerM5, brain.zScoreM5), cTxt); y += 14;
      SetLabel("TRD3", RX, y, StringFormat("Pos: %dM+%dA (%.2fL) | Entries: %d/%d",
                                           basket.mainCount, basket.amortCount, basket.totalLots,
                                           st.dailyEntriesCount, cfg.maxDailyEntries), cTxt); y += 18;

      //--- RECOVERY
      SetLabel("S_REC", RX, y, "── RECOVERY ───────────────────────────────", cSec); y += 14;
      SetLabel("REC1", RX, y, StringFormat("Rec Count: %d/%d | Unwind: %s",
                                           st.recoveryCount, cfg.maxRecoveryAdds,
                                           cfg.enableSwingUnwind ? (st.unwindActive ? "ACTIVE" : "ARMED") : "OFF"), cTxt); y += 14;
      SetLabel("REC2", RX, y, StringFormat("Amort: %s (Bank:$%.2f Net:$%+.2f)",
                                           cfg.enableDebtAmort ? "ON" : "OFF", st.amortBankUSD, st.amortNetProfit), cTxt); y += 14;
      double bNet = basket.floatingNetPnL + basket.amortFloatingNetPnL + st.cycleRealizedNetPnL;
      SetLabel("REC3", RX, y, StringFormat("Basket Net P/L: %+.2f USD | ConsecLoss: %d", bNet, st.consecLosingCycles),
               bNet >= 0.0 ? cOk : cWarn); y += 18;

      //--- PROTECTION
      SetLabel("S_PRT", RX, y, "── PROTECTION ─────────────────────────────", cSec); y += 14;
      SetLabel("PRT1", RX, y, StringFormat("DailyLock: %s | AcctLock: %s | Emerg: %s",
                                           st.dailyDDLock ? "LOCK" : "OK",
                                           st.accountDDLock ? "LOCK" : "OK",
                                           st.emergencyActive ? "ACTIVE" : "OFF"),
               (st.dailyDDLock || st.accountDDLock || st.emergencyActive) ? cBad : cOk); y += 14;
      bool sprOk = (brain.dataValid && brain.spreadPts <= cfg.maxSpreadPts && brain.spreadATRRatio <= cfg.maxSpreadATRRatio);
      SetLabel("PRT2", RX, y, StringFormat("Spread: %s (%.0fpt/%.1f%%) | News: %s",
                                           sprOk ? "OK" : "BLOCK", brain.spreadPts, brain.spreadATRRatio * 100.0,
                                           news.InWindow() ? "PAUSE" : "CLEAR"),
               (!sprOk || news.InWindow()) ? cWarn : cOk); y += 18;

      //--- EXECUTION
      SetLabel("S_EXE", RX, y, "── EXECUTION ──────────────────────────────", cSec); y += 14;
      SBXQExecResult lr = exec.LastResult();
      SetLabel("EXE1", RX, y, StringFormat("Last RC: %u | Err: %d", lr.retcode, lr.lastError), cTxt); y += 14;
      SetLabel("EXE2", RX, y, StringFormat("CloseVerify: %s", exec.LastCloseVerify()), cTxt); y += 14;
      SetLabel("EXE3", RX, y, StringFormat("Log: %s", StringSubstr(lastLog, 0, 44)), cHdr); y += 22;

      //--- BUTTONS
      SetButton("BTN_AUTO", 418, y, 192, 24,
                st.runtimeAutoOn ? "AUTO: ON (PAUSE)" : "AUTO: PAUSED (RUN)",
                st.runtimeAutoOn ? C'35,120,75' : C'150,95,30', clrWhite);
      SetButton("BTN_CLOSE", 216, y, 192, 24,
                "CLOSE ALL BXQ", C'165,45,45', clrWhite);

      ChartRedraw(0);
   }
};

//+------------------------------------------------------------------+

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