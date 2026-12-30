//+------------------------------------------------------------------+
//|                                                    BXQ_Types.mqh |
//|     BXQ V3.0 — Shared Types, Enums, Constants & State Structs    |
//|     Hybrid Quant + Controlled Smart Recovery (XAUUSD / MT5)      |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_TYPES_MQH
#define BXQ_V3_TYPES_MQH

#property strict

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

#endif
//+------------------------------------------------------------------+
