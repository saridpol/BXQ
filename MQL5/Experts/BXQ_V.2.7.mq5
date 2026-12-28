//+------------------------------------------------------------------+
//|                                                    BXQ_V.2.7.mq5 |
//|     BXQ v2.7 — Zero-Loss Velocity Recovery & Cashflow Engine     |
//|     + Sniper Risk (0.25%) + M15/H1 Trend-Alignment Entry Guard     |
//|     + Early Continuous Amort BE/TSL Scalp-Offset (Starts @ -0.8%)|
//|     + Zero Blind Losing Cuts (Hedge Cuts Funded by Profit Bank)  |
//|     + CloseBy Spread-Saver + Instant Zero-Greed Recovery Exit    |
//|     + Multi-TF Scalping + Auto BE/TSL + Multi-AI + News Filter   |
//+------------------------------------------------------------------+
#property copyright "BXQ Quantitative Cashflow System v2.7"
#property version   "2.70"
#property strict

#include <Trade\Trade.mqh>

enum ENUM_AI_MODE
{
   AI_ADVISORY_FREE = 0, // Advisory (Quant + AI Bias, never blocks if idle)
   AI_STRICT_GATE   = 1  // Strict Gate (Require AI agreement before entry)
};

enum ENUM_RECOVERY_MODE
{
   REC_PARTIAL_TRIM = 0, // Smart Grid + Partial Trim + Auto-Unwind (Recommended)
   REC_HEDGE_UNWIND = 1, // Active Hedge + Profit Harvest + Lock-Breaker
   REC_CLEAN_SL     = 2  // Strict Clean SL (No Grid / No Hedge)
};

//==================== INPUT PARAMETERS ====================//
input group "=== 1. CORE & CASHFLOW SETTINGS ==="
input ulong        InpMagicNumber      = 880880;       // EA Magic Number (880880)
input bool         InpManageManualPos  = true;         // Manage Manual Trades on This Symbol
input bool         InpAutoTrading      = true;         // Enable Auto Scalping Entries
input int          InpMaxSpreadPts     = 350;          // Max Allowed Spread (Points)
input int          InpEntryCooldownSec = 20;           // Cooldown Between New Cycles (Seconds)

input group "=== 2. RISK MANAGEMENT (% OF BALANCE) ==="
input double       InpRiskLotPct       = 0.25;         // Risk per Trade (% of Balance, 0 = Fixed Lot)
input bool         InpEntryTrendGuard  = true;         // Align Momentum/Breakout Entries w/ M15+H1 Trend
input double       InpFixedLot         = 0.10;         // Fixed Lot Size (Used when Risk % = 0)
input double       InpCycleTargetPct   = 0.40;         // Cashflow Target per Cycle (% of Balance)
input double       InpCycleTrailPct    = 0.15;         // Basket Profit Trail (% of Balance, 0 = Instant TP)
input double       InpDailyGoalPct     = 5.00;         // Daily Profit Goal (% of Balance)
input bool         InpStopAtDailyGoal  = false;        // Pause New Entries After Daily Goal
input double       InpMaxDailyLossPct  = 15.0;         // Daily Loss Stop / Circuit Breaker (% of Balance)
input double       InpMaxTotalLots     = 4.00;         // Hard Cap on Total Open Lots
input double       InpMinMarginLevel   = 300.0;        // Min Margin Level % to Add Recovery Orders

input group "=== 3. ANTI-DEADLOCK RECOVERY, TRIM & BE/TSL ==="
input ENUM_RECOVERY_MODE InpRecoveryMode   = REC_PARTIAL_TRIM; // Recovery Engine Mode
input bool         InpEnableSmartPair  = true;         // Smart Partial Trim (Shave Worst Loser w/ Profit)
input int          InpPairMinOrders    = 2;            // Min Open Orders to Activate Smart Trim
input double       InpPairMinProfitPct = 0.08;         // Min Net Profit per Trim/Harvest (% of Balance)
input bool         InpEnableAutoBE     = true;         // Auto Breakeven Stop Loss (Broker SL)
input bool         InpEnableAutoTSL    = true;         // Auto ATR Trailing Stop (Broker SL)
input bool         InpLetTSLRideSingle = true;         // Let Trailing SL Ride Single Winner Past Target
input bool         InpEnableGrid       = true;         // Enable Smart Progressive ATR Grid
input double       InpGridStepATR      = 1.00;         // Grid Base Step Multiplier (x M5 ATR)
input double       InpGridStepMult     = 1.25;         // Grid Progressive Distance Expansion per Level
input double       InpGridLotMult      = 1.12;         // Grid Lot Multiplier per Level (Gentle)
input int          InpGridMaxOrders    = 3;            // Max Grid Recovery Orders
input bool         InpGridRequireTurn  = true;         // Wait for M1 Turn/Exhaustion (No Falling Knife)
input bool         InpEnableHedge      = true;         // Enable Partial Protective Hedge (Non-Locking)
input double       InpHedgeDDPct       = 4.5;          // Drawdown % to Trigger Protective Hedge
input double       InpHedgeRatio       = 0.80;         // Max Hedge Lot Ratio vs Net Exposure (0.10-1.00)
input double       InpRecoveryExitPct  = 0.01;         // Fast Exit Target When In Recovery (% of Balance)
input int          InpMaxCycleHours    = 6;            // Max Hours Before Near-BE Escape (0 = Off)
input bool         InpEnableLockBreaker = true;        // Auto-Unwind Net=0 Deadlock (Even Old Locked)
input bool         InpEnableSwingUnwind = true;        // Layer 3: Swing-Extreme Asymmetric Unwind
input double       InpSwingUnwindPct    = 15.0;        // Slice % to Peel at RSI/BB Extreme (5-30%)
input double       InpSwingUnwindSLATR  = 1.25;        // Max Breakout Re-Lock Stop (x M5 ATR)
input double       InpSwingUnwindTPATR  = 2.00;        // Mean-Reversion Unwind Target (x M5 ATR)
input bool         InpEnableDebtAmort   = true;        // Layer 4: Early Cashflow-Offset Engine (BE/TSL)
input double       InpAmortRiskPct      = 0.40;        // Risk per Offset Scalp (% of Equity)
input double       InpAmortRR           = 1.80;        // Reward:Risk Ratio for Offset Scalp
input double       InpAmortStartDDPct   = 0.80;        // Start Offset Scalps Early at DD % (0.5-3.0)
input double       InpCycleStopLossPct  = 0.0;         // Hard Cycle Stop Loss % (0 = Zero-Cut Mode)
input int          InpSLCooldownMin     = 15;          // Pause New Entries After Cycle SL (Minutes)

input group "=== 4. MULTI-AI FREE POOL (AUTO-SELECT & FAILOVER) ==="
input bool         InpEnableAI         = true;         // Enable AI Market Brain
input ENUM_AI_MODE InpAIMode           = AI_ADVISORY_FREE; // AI Integration Mode
input string       InpAIModel          = "";           // AI Model Override (Blank = Auto-Select Best Free)
input string       InpAPIKey1          = "";           // AI Key #1 (Gemini AIza / Groq gsk_ / OpenRouter sk-or-)
input string       InpAPIKey2          = "";           // AI Key #2 Failover (Any Provider)
input string       InpAPIKey3          = "";           // AI Key #3 Failover (Any Provider)
input string       InpAPIKey4          = "";           // AI Key #4 Failover (Any Provider)
input int          InpDailyQuotaPerKey = 500;          // Daily Request Limit per Key (RPD)
input int          InpAIIntervalSec    = 300;          // Seconds Between AI Scans (300s <= 288/day)
input int          InpAIMinConfidence  = 68;           // Min AI Confidence % (Strict Gate Only)

input group "=== 5. NEWS FILTER, TELEGRAM & CHART UI ==="
input bool         InpEnableNewsFilter = true;         // Pause Entries on High-Impact MT5 News
input string       InpNewsCurrencies   = "USD";        // News Currencies (Comma-separated)
input int          InpNewsBeforeMin    = 30;           // Pause Minutes BEFORE High-Impact News
input int          InpNewsAfterMin     = 30;           // Pause Minutes AFTER High-Impact News
input bool         InpEnableTelegram   = false;        // Enable Telegram Trade Alerts
input string       InpTgBotToken       = "";           // Telegram Bot Token (@BotFather)
input string       InpTgChatID         = "";           // Telegram Chat ID (@userinfobot)
input bool         InpShowLines        = true;         // Show Target / Hedge / SL Lines on Chart

//==================== INTERNAL DEFAULTS & CONSTANTS ====================//
const double DEF_GRID_STEP_MIN  = 3.00;
const double DEF_HEDGE_ZONE_MIN = 3.00;
const int    DEF_RPM_PER_KEY    = 10;
const int    UI_CORNER_X        = 12;
const int    UI_CORNER_Y        = 20;
const int    UI_FONT_SIZE       = 8;

//==================== CONSTANTS & GLOBALS ====================//
const string PFX        = "BXQ2_";
const string QUOTA_FILE = "bxq_ai_quota_v1.txt";

CTrade g_trade;
CTrade g_amortTrade;
bool   g_runtimeAutoOn  = true;

// Multi-Timeframe Indicator Handles (Timeframe-Agnostic Engine)
int g_hEma9_M1,  g_hEma21_M1, g_hRsi_M1,  g_hStoch_M1, g_hBb_M1;
int g_hEma9_M5,  g_hEma21_M5, g_hEma50_M5, g_hAdx_M5, g_hAtr14_M5, g_hAtr50_M5, g_hRsi_M5, g_hStoch_M5, g_hBb_M5, g_hCci_M5;
int g_hEma9_M15, g_hEma21_M15, g_hEma50_M15, g_hAdx_M15, g_hRsi_M15;
int g_hEma21_H1, g_hEma50_H1, g_hEma200_H1;

// Multi-TF Analysis Snapshot
struct MarketBrain
{
   string dirM1;
   string dirM5;
   string dirM15;
   string dirH1;
   string execTF;       // M1 | M5 | M15
   string regime;       // STRONG_TREND | MODERATE_TREND | SQUEEZE_BREAKOUT | CLEAN_RANGE | LIQUIDITY_SWEEP | HIGH_VOLATILITY | NEWS_WINDOW
   string strategy;     // TREND_PULLBACK | EMA_MOMENTUM | VOL_BREAKOUT | BB_REVERSION | SMC_SWEEP | DEFENSE
   double adxM5;
   double adxM15;
   double atrM5;
   double atrRatio;
   double rsiM1;
   double rsiM5;
   double stochK_M5;
   double stochD_M5;
   double cciM5;
   double bbPosM5;
   double bbWidthRatio;
   int    buyScore;
   int    sellScore;
   string signalDir;    // BUY | SELL | WAIT
   string signalReason;
};
MarketBrain g_brain;

// Adaptive Breakeven & Trailing Stop Profile
struct AdaptiveSLProfile
{
   string profileName;  // TIGHT | BALANCED | RUNNER | NEWS_SHIELD
   double beTrigMult;
   double beLockMult;
   double tslStartMult;
   double tslDistMult;
   double tslStepMult;
   double beTrigDist;   // in price units
   double beLockDist;   // in price units (includes spread)
   double tslStartDist; // in price units
   double tslTrailDist; // in price units
   double tslStepDist;  // in price units
};
AdaptiveSLProfile g_slProf;

// Basket Snapshot
struct BasketInfo
{
   int    count;
   double buyLots;
   double sellLots;
   double netLots;
   double totalLots;
   double avgBuy;
   double avgSell;
   double lowestBuy;
   double highestSell;
   double floatingPnL;
   double activeSL;      // Representative active SL price (0 if none)
   double lockedProfit;  // Estimated guaranteed USD profit locked by current SL
   int    primarySide;   // 0=BUY, 1=SELL, -1=NONE
};

// Daily Cashflow Metrics
struct CashflowStats
{
   double todayPnL;
   int    todayTrades;
   int    todayWins;
   int    todayLosses;
   double grossProfit;
   double grossLoss;
   double winRate;
   double profitFactor;
};
CashflowStats g_cf;
datetime      g_lastCfRefresh = 0;

// 4-Key Free API Pool State
string   g_apiKeys[4];
int      g_keyUsedToday[4];
int      g_keyMinCount[4];
datetime g_keyMinStart[4];
datetime g_keyCooldown[4];
string   g_keyStatus[4];
int      g_activeKeyIdx    = -1;
string   g_quotaDateUTC    = "";
string   g_apiConnText     = "QUANT FREE (0 KEYS)";
string   g_discoveredModel = "";
string   g_discoveredGroqModel = "";
string   g_discoveredORModel = "";
int      g_lastLatencyMs   = 0;
datetime g_lastPairClose   = 0;
bool     g_isTester        = false;
bool     g_isVisual        = true;
datetime g_lastDashDraw    = 0;

// AI Thinking State
string   g_aiThinkState    = "STANDBY (QUANT FREE)";
string   g_aiBias          = "NEUTRAL";
int      g_aiConf          = 0;
string   g_aiReason        = "Multi-Strategy Quant Active";
datetime g_lastAICall      = 0;

// News Filter State
bool     g_inNewsWindow    = false;
bool     g_prevNewsWindow  = false;
string   g_newsTitle       = "-";
string   g_newsCurr        = "-";
int      g_newsMins        = 99999;
datetime g_lastNewsCheck   = 0;

// Active Cycle & Recovery State (Anti-Deadlock Engine v2.5)
bool     g_inCycle          = false;
datetime g_cycleOpenTime    = 0;
double   g_cycleBaseBal     = 0.0;
double   g_cycleTargetEq    = 0.0;
double   g_cycleStopEq      = 0.0;
double   g_cycleHedgeEq     = 0.0;
double   g_cycleInitLot     = 0.10;
double   g_cycleRealizedPnL = 0.0;
double   g_effGridStep      = 3.00;
double   g_effGridLot       = 0.10;
double   g_effTrailEq       = 7.0;
bool     g_effGridOn        = true;
int      g_gridOpened       = 0;
int      g_trimCount        = 0;
int      g_hedgeHarvestCnt  = 0;
int      g_hedgeCutCnt      = 0;
bool     g_hedgeActive      = false;
int      g_hedgeSide        = -1;   // 0=BUY hedge, 1=SELL hedge, -1=NONE
double   g_hedgeOpenPx      = 0.0;
double   g_hedgeBestPx      = 0.0;
double   g_hedgeBestPnL     = 0.0;
datetime g_hedgeCooldown    = 0;
bool     g_lockedNeutral    = false;
bool     g_lockBreakActive  = false;
int      g_lockBreakTries   = 0;
datetime g_lastLockBreakTs  = 0;
bool     g_trailingActive   = false;
bool     g_beTriggered      = false;
bool     g_tslTriggered     = false;
double   g_peakEquity       = 0.0;
datetime g_lastCycleClose   = 0;
datetime g_slCooldownUntil  = 0;
datetime g_lastRecAction    = 0;
datetime g_lastBrainTick    = 0;
datetime g_lastSLModifyTs   = 0;
datetime g_lastAmortSLTs    = 0;
string   g_lastActionLog    = "BXQ v2.7 Engine Ready";

// Layer 3: Swing-Extreme Asymmetric Unwind State
bool     g_unwindActive     = false;
bool     g_unwindPeeledBuy  = false;
double   g_unwindLot        = 0.0;
double   g_unwindRefPx      = 0.0;
double   g_unwindBestPx     = 0.0;
double   g_unwindStopPx     = 0.0;
double   g_unwindTargetPx   = 0.0;
int      g_unwindWins       = 0;
int      g_unwindStops      = 0;
double   g_unwindErasedUSD  = 0.0;
datetime g_unwindCooldown   = 0;

// Layer 4: Debt-Amortization Micro-Scalp Bank State (Magic = InpMagicNumber + 1)
double   g_amortBankUSD     = 0.0;
double   g_amortNetEarned   = 0.0;
double   g_amortPaidDebt    = 0.0;
double   g_amortLotsCleared = 0.0;
int      g_amortWins        = 0;
int      g_amortLosses      = 0;
datetime g_amortLastEntry   = 0;
datetime g_amortLastCheck   = 0;
ulong    g_seenAmortDeals[64];
int      g_seenAmortIdx     = 0;

//+------------------------------------------------------------------+
//| Utility Helpers                                                  |
//+------------------------------------------------------------------+
string SafeComment(string txt)
{
   return (StringLen(txt) > 31) ? StringSubstr(txt, 0, 31) : txt;
}

double NormalizeLot(double vol)
{
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vstep <= 0.0) vstep = 0.01;
   double out = MathFloor((vol + 1e-9) / vstep) * vstep;
   out = NormalizeDouble(out, 2);
   if(out < vmin) return 0.0;
   if(out > vmax) out = vmax;
   return out;
}

double ComputeCycleTargetUSD()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   return NormalizeDouble(MathMax(1.0, bal * (InpCycleTargetPct / 100.0)), 2);
}

double ComputeRecoveryExitUSD()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   return NormalizeDouble(MathMax(1.0, bal * (InpRecoveryExitPct / 100.0)), 2);
}

double ComputeEffectiveCycleTargetUSD()
{
   if(g_hedgeActive || g_lockBreakActive || g_lockedNeutral || g_gridOpened >= 3 || g_trimCount > 0 || g_hedgeCutCnt > 0)
      return ComputeRecoveryExitUSD();
   if(g_gridOpened >= 1)
      return NormalizeDouble(MathMax(ComputeRecoveryExitUSD(), ComputeCycleTargetUSD() * 0.50), 2);
   return ComputeCycleTargetUSD();
}

double ComputeProgressiveGridStep(int level)
{
   double atr = (g_brain.atrM5 > 0.0) ? g_brain.atrM5 : DEF_GRID_STEP_MIN;
   double mult = (g_brain.regime == "STRONG_TREND") ? MathMax(InpGridStepATR, 1.45) : InpGridStepATR;
   double baseStep = MathMax(DEF_GRID_STEP_MIN, atr * mult);
   double expMult = MathPow(MathMax(1.0, InpGridStepMult), MathMax(0, level));
   return NormalizeDouble(baseStep * expMult, 2);
}

bool IsHedgeComment(string cmt)
{
   return (StringFind(cmt, "HEDGE_") >= 0 || StringFind(cmt, "LOCK_") >= 0 || StringFind(cmt, "FLIP_") >= 0 || StringFind(cmt, "EMERG_") >= 0);
}

void ResetCycleState()
{
   g_inCycle          = false;
   g_cycleOpenTime    = 0;
   g_cycleRealizedPnL = 0.0;
   g_gridOpened       = 0;
   g_trimCount        = 0;
   g_hedgeHarvestCnt  = 0;
   g_hedgeCutCnt      = 0;
   g_hedgeActive      = false;
   g_hedgeSide        = -1;
   g_hedgeOpenPx      = 0.0;
   g_hedgeBestPx      = 0.0;
   g_hedgeBestPnL     = 0.0;
   g_hedgeCooldown    = 0;
   g_lockedNeutral    = false;
   g_lockBreakActive  = false;
   g_lockBreakTries   = 0;
   g_lastLockBreakTs  = 0;
   g_trailingActive   = false;
   g_beTriggered      = false;
   g_tslTriggered     = false;
   g_peakEquity       = 0.0;
   g_unwindActive     = false;
   g_unwindPeeledBuy  = false;
   g_unwindLot        = 0.0;
   g_unwindRefPx      = 0.0;
   g_unwindBestPx     = 0.0;
   g_unwindStopPx     = 0.0;
   g_unwindTargetPx   = 0.0;
}

ulong AmortMagic()
{
   return InpMagicNumber + 1;
}

bool IsAmortPos(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   return ((ulong)PositionGetInteger(POSITION_MAGIC) == AmortMagic());
}

bool SupportsCloseBy()
{
   long om = SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE);
   return ((om & SYMBOL_ORDER_CLOSEBY) != 0);
}

int CountOpenAmortPositions()
{
   int cnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(IsAmortPos(tk)) cnt++;
   }
   return cnt;
}

bool HasSeenAmortDeal(ulong dealTk)
{
   for(int i = 0; i < 64; i++)
      if(g_seenAmortDeals[i] == dealTk) return true;
   return false;
}

void MarkSeenAmortDeal(ulong dealTk)
{
   g_seenAmortDeals[g_seenAmortIdx] = dealTk;
   g_seenAmortIdx = (g_seenAmortIdx + 1) % 64;
}

double ComputeCycleTrailUSD()
{
   if(InpCycleTrailPct <= 0.0) return 0.0;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   return NormalizeDouble(MathMax(0.5, bal * (InpCycleTrailPct / 100.0)), 2);
}

double ComputeDailyGoalUSD()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   return NormalizeDouble(MathMax(5.0, bal * (InpDailyGoalPct / 100.0)), 2);
}

double ComputeEntryLot()
{
   double lot = InpFixedLot;
   if(InpRiskLotPct > 0.0)
   {
      double bal     = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskUSD = bal * (InpRiskLotPct / 100.0);
      double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSz  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double atr     = (g_brain.atrM5 > 0.0) ? g_brain.atrM5 : DEF_GRID_STEP_MIN;
      double slDist  = MathMax(atr * 1.5, DEF_GRID_STEP_MIN);
      if(tickVal > 0.0 && tickSz > 0.0)
         lot = riskUSD / ((slDist / tickSz) * tickVal);
      else
         lot = (bal / 1000.0) * 0.01 * InpRiskLotPct * 2.0;
   }
   return NormalizeLot(MathMin(lot, InpMaxTotalLots));
}

double Buf(int handle, int idx, int shift)
{
   double a[1];
   if(handle == INVALID_HANDLE || CopyBuffer(handle, idx, shift, 1, a) != 1)
      return 0.0;
   return a[0];
}

string GetMarketSession()
{
   MqlDateTime dt;
   TimeToStruct(TimeGMT(), dt);
   int h = dt.hour;
   bool ldn = (h >= 7 && h < 16);
   bool ny  = (h >= 12 && h < 21);
   if(ldn && ny) return "LDN+NY PEAK";
   if(ldn)       return "LONDON";
   if(ny)        return "NEW YORK";
   if(h >= 0 && h < 7) return "ASIAN";
   return "ROLLOVER";
}

string MakeBar(double pct, int width = 12)
{
   double p = MathMax(0.0, MathMin(100.0, pct));
   int filled = (int)MathRound((p / 100.0) * width);
   string s = "[";
   for(int i = 0; i < width; i++) s += (i < filled) ? "#" : "-";
   s += "]";
   return s;
}

//+------------------------------------------------------------------+
//| Position & Cashflow History Inspectors                           |
//+------------------------------------------------------------------+
bool IsManagedPos(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
   return (mg == InpMagicNumber || (InpManageManualPos && mg == 0));
}

double EstimateProfitAtPrice(bool isBuy, double lots, double openPx, double targetPx)
{
   double tickSize  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickValue <= 0.0) return 0.0;
   double diff = isBuy ? (targetPx - openPx) : (openPx - targetPx);
   return (diff / tickSize) * tickValue * lots;
}

BasketInfo InspectBasket()
{
   BasketInfo b;
   b.count = 0; b.buyLots = 0; b.sellLots = 0; b.netLots = 0; b.totalLots = 0;
   b.avgBuy = 0; b.avgSell = 0; b.lowestBuy = 0; b.highestSell = 0;
   b.floatingPnL = 0; b.activeSL = 0; b.lockedProfit = 0; b.primarySide = -1;

   double wBuy = 0.0, wSell = 0.0;
   double bestSL = 0.0;
   double lockedSum = 0.0;
   bool allHaveSL = true;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      b.count++;
      double v  = PositionGetDouble(POSITION_VOLUME);
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      b.floatingPnL += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(isBuy)
      {
         b.buyLots += v; wBuy += v * op;
         if(b.lowestBuy == 0.0 || op < b.lowestBuy) b.lowestBuy = op;
      }
      else
      {
         b.sellLots += v; wSell += v * op;
         if(b.highestSell == 0.0 || op > b.highestSell) b.highestSell = op;
      }
      if(sl > 0.0)
      {
         bestSL = sl;
         lockedSum += EstimateProfitAtPrice(isBuy, v, op, sl);
      }
      else
      {
         allHaveSL = false;
      }
   }
   b.buyLots   = NormalizeDouble(b.buyLots, 2);
   b.sellLots  = NormalizeDouble(b.sellLots, 2);
   b.netLots   = NormalizeDouble(b.buyLots - b.sellLots, 2);
   b.totalLots = NormalizeDouble(b.buyLots + b.sellLots, 2);
   if(b.buyLots  > 0) b.avgBuy  = wBuy  / b.buyLots;
   if(b.sellLots > 0) b.avgSell = wSell / b.sellLots;
   if(b.count > 0 && bestSL > 0.0) b.activeSL = bestSL;
   if(b.count > 0 && allHaveSL)    b.lockedProfit = lockedSum;

   if(b.netLots > 0)      b.primarySide = 0;
   else if(b.netLots < 0) b.primarySide = 1;
   else if(b.buyLots > 0) b.primarySide = 0;
   return b;
}

void RefreshCashflowStats()
{
   g_cf.todayPnL = 0; g_cf.todayTrades = 0; g_cf.todayWins = 0; g_cf.todayLosses = 0;
   g_cf.grossProfit = 0; g_cf.grossLoss = 0; g_cf.winRate = 0; g_cf.profitFactor = 0;

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime dayStart = StructToTime(dt);

   if(!HistorySelect(dayStart, TimeCurrent() + 60)) return;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0) continue;
      if(HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol) continue;
      long entry = HistoryDealGetInteger(deal, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) continue;

      double p = HistoryDealGetDouble(deal, DEAL_PROFIT)
               + HistoryDealGetDouble(deal, DEAL_SWAP)
               + HistoryDealGetDouble(deal, DEAL_COMMISSION);
      g_cf.todayPnL += p;
      g_cf.todayTrades++;
      if(p >= 0.0) { g_cf.todayWins++;   g_cf.grossProfit += p; }
      else         { g_cf.todayLosses++; g_cf.grossLoss   += MathAbs(p); }
   }
   if(g_cf.todayTrades > 0)
      g_cf.winRate = 100.0 * (double)g_cf.todayWins / (double)g_cf.todayTrades;
   if(g_cf.grossLoss > 0.0)
      g_cf.profitFactor = g_cf.grossProfit / g_cf.grossLoss;
   else if(g_cf.grossProfit > 0.0)
      g_cf.profitFactor = 9.99;
}

//+------------------------------------------------------------------+
//| AUTO-ADAPTIVE BREAKEVEN & TRAILING STOP ENGINE                   |
//+------------------------------------------------------------------+
void ComputeAdaptiveSLProfile()
{
   double atr    = MathMax(0.50, g_brain.atrM5);
   double spread = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(spread < 0.0) spread = 0.0;

   if(g_inNewsWindow || g_brain.regime == "HIGH_VOLATILITY")
   {
      // Ultra-fast protection during spikes or news
      g_slProf.profileName  = "NEWS_SHIELD";
      g_slProf.beTrigMult   = 0.30;
      g_slProf.beLockMult   = 0.12;
      g_slProf.tslStartMult = 0.45;
      g_slProf.tslDistMult  = 0.35;
      g_slProf.tslStepMult  = 0.08;
   }
   else if(g_brain.regime == "STRONG_TREND")
   {
      // Wider breathing room so trend runners build huge cashflow
      g_slProf.profileName  = "TREND_RUNNER";
      g_slProf.beTrigMult   = 0.50;
      g_slProf.beLockMult   = 0.10;
      g_slProf.tslStartMult = 0.80;
      g_slProf.tslDistMult  = 0.72;
      g_slProf.tslStepMult  = 0.14;
   }
   else if(g_brain.regime == "CLEAN_RANGE" || g_brain.regime == "LIQUIDITY_SWEEP")
   {
      // Tight profit capture before range/sweep mean-reverts back
      g_slProf.profileName  = "TIGHT_SCALP";
      g_slProf.beTrigMult   = 0.35;
      g_slProf.beLockMult   = 0.08;
      g_slProf.tslStartMult = 0.52;
      g_slProf.tslDistMult  = 0.38;
      g_slProf.tslStepMult  = 0.09;
   }
   else
   {
      // MODERATE_TREND / SQUEEZE_BREAKOUT -> balanced adaptive lock
      g_slProf.profileName  = "BALANCED";
      g_slProf.beTrigMult   = 0.42;
      g_slProf.beLockMult   = 0.10;
      g_slProf.tslStartMult = 0.65;
      g_slProf.tslDistMult  = 0.52;
      g_slProf.tslStepMult  = 0.11;
   }

   double minStopDist = (SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 25) * _Point;
   g_slProf.beTrigDist   = NormalizeDouble(MathMax(spread * 2.5, atr * g_slProf.beTrigMult), _Digits);
   g_slProf.beLockDist   = NormalizeDouble(spread + atr * g_slProf.beLockMult, _Digits);
   g_slProf.tslStartDist = NormalizeDouble(MathMax(g_slProf.beTrigDist * 1.25, atr * g_slProf.tslStartMult), _Digits);
   g_slProf.tslTrailDist = NormalizeDouble(MathMax(minStopDist, atr * g_slProf.tslDistMult), _Digits);
   g_slProf.tslStepDist  = NormalizeDouble(MathMax(15 * _Point, atr * g_slProf.tslStepMult), _Digits);
}

void ManageBreakevenAndTrailing(const BasketInfo &b)
{
   if(!InpEnableAutoBE && !InpEnableAutoTSL) return;
   if(b.count == 0 || g_hedgeActive || g_lockedNeutral) return;

   // Only apply broker SL on clean single-direction baskets (all BUY or all SELL)
   bool allBuy  = (b.buyLots  > 0.0 && b.sellLots == 0.0);
   bool allSell = (b.sellLots > 0.0 && b.buyLots  == 0.0);
   if(!allBuy && !allSell)
   {
      g_beTriggered  = false;
      g_tslTriggered = false;
      return;
   }
   if(b.activeSL <= 0.0 || b.lockedProfit < 0.0)
   {
      g_beTriggered  = false;
      g_tslTriggered = false;
   }

   datetime now = TimeCurrent();
   if((now - g_lastSLModifyTs) < 1) return; // throttle server modifies to <= 1/sec

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopsMin = (MathMax((long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                              (long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) + 20) * _Point;

   double refOpen = allBuy ? b.avgBuy : b.avgSell;
   double gainPx  = allBuy ? (bid - refOpen) : (refOpen - ask);
   if(gainPx <= 0.0) return;

   double desiredSL = 0.0;
   bool isTSLMove = false;
   bool isBEMove  = false;

   // 1) Adaptive Trailing Stop (higher priority once profit exceeds tslStartDist)
   if(InpEnableAutoTSL && gainPx >= g_slProf.tslStartDist)
   {
      if(allBuy)
      {
         double trailSL = NormalizeDouble(bid - g_slProf.tslTrailDist, _Digits);
         double minBE   = NormalizeDouble(refOpen + g_slProf.beLockDist, _Digits);
         desiredSL = MathMax(trailSL, minBE);
         if(desiredSL > bid - stopsMin) desiredSL = NormalizeDouble(bid - stopsMin, _Digits);
      }
      else
      {
         double trailSL = NormalizeDouble(ask + g_slProf.tslTrailDist, _Digits);
         double minBE   = NormalizeDouble(refOpen - g_slProf.beLockDist, _Digits);
         desiredSL = MathMin(trailSL, minBE);
         if(desiredSL < ask + stopsMin) desiredSL = NormalizeDouble(ask + stopsMin, _Digits);
      }
      isTSLMove = true;
   }
   // 2) Adaptive Breakeven Lock (once profit exceeds beTrigDist)
   else if(InpEnableAutoBE && gainPx >= g_slProf.beTrigDist)
   {
      if(allBuy)
      {
         desiredSL = NormalizeDouble(refOpen + g_slProf.beLockDist, _Digits);
         if(desiredSL > bid - stopsMin) return; // too close to current bid
      }
      else
      {
         desiredSL = NormalizeDouble(refOpen - g_slProf.beLockDist, _Digits);
         if(desiredSL < ask + stopsMin) return; // too close to current ask
      }
      isBEMove = true;
   }

   if(desiredSL <= 0.0) return;

   // Apply one-way ratcheting SL update to all managed positions in the basket
   int modifiedCount = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;

      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      bool shouldUpdate = false;

      if(allBuy)
      {
         if(curSL == 0.0)                                   shouldUpdate = true;
         else if(desiredSL >= curSL + g_slProf.tslStepDist) shouldUpdate = true;
      }
      else
      {
         if(curSL == 0.0)                                   shouldUpdate = true;
         else if(desiredSL <= curSL - g_slProf.tslStepDist) shouldUpdate = true;
      }

      if(!shouldUpdate) continue;

      if(g_trade.PositionModify(tk, desiredSL, curTP))
         modifiedCount++;
   }

   if(modifiedCount > 0)
   {
      g_lastSLModifyTs = now;
      double estLock = EstimateProfitAtPrice(allBuy, allBuy ? b.buyLots : b.sellLots, refOpen, desiredSL);
      if(isTSLMove)
      {
         bool firstTSL = !g_tslTriggered;
         g_tslTriggered = true;
         g_beTriggered  = true;
         g_lastActionLog = StringFormat("TSL [%s] -> %s (+$%.2f)", g_slProf.profileName, DoubleToString(desiredSL, _Digits), estLock);
         if(firstTSL)
            SendTelegram(StringFormat("🔒 <b>BXQ v2.7 AUTO TRAILING SL</b>\nProfile: <code>%s</code> | SL: <code>%s</code>\nLocked Profit: <b>+$%.2f</b>",
                                      g_slProf.profileName, DoubleToString(desiredSL, _Digits), estLock));
      }
      else if(isBEMove && !g_beTriggered)
      {
         g_beTriggered   = true;
         g_lastActionLog = StringFormat("BREAKEVEN [%s] -> %s (+$%.2f)", g_slProf.profileName, DoubleToString(desiredSL, _Digits), estLock);
         SendTelegram(StringFormat("🛡️ <b>BXQ v2.7 BREAKEVEN LOCKED</b>\nProfile: <code>%s</code> | SL: <code>%s</code>\nGuaranteed: <b>+$%.2f</b>",
                                   g_slProf.profileName, DoubleToString(desiredSL, _Digits), estLock));
      }
   }
}

//+------------------------------------------------------------------+
//| 4-Key Free Gemini API Pool + Persistent Quota                    |
//+------------------------------------------------------------------+
string UTCDateStr()
{
   MqlDateTime dt;
   TimeToStruct(TimeGMT(), dt);
   return StringFormat("%04d-%02d-%02d", dt.year, dt.mon, dt.day);
}

void SaveQuota()
{
   if(g_isTester) return;
   int h = FileOpen(QUOTA_FILE, FILE_WRITE | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE) return;
   FileWriteString(h, "date=" + g_quotaDateUTC + "\n");
   for(int i = 0; i < 4; i++)
      FileWriteString(h, StringFormat("k%d=%d\n", i, g_keyUsedToday[i]));
   FileClose(h);
}

void LoadQuota()
{
   if(g_isTester) return;
   g_quotaDateUTC = UTCDateStr();
   for(int i = 0; i < 4; i++) g_keyUsedToday[i] = 0;
   int h = FileOpen(QUOTA_FILE, FILE_READ | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE) return;
   string fDate = "";
   int vals[4] = {0, 0, 0, 0};
   while(!FileIsEnding(h))
   {
      string ln = FileReadString(h);
      int p = StringFind(ln, "=");
      if(p <= 0) continue;
      string k = StringSubstr(ln, 0, p), v = StringSubstr(ln, p + 1);
      if(k == "date") fDate = v;
      else if(k == "k0") vals[0] = (int)StringToInteger(v);
      else if(k == "k1") vals[1] = (int)StringToInteger(v);
      else if(k == "k2") vals[2] = (int)StringToInteger(v);
      else if(k == "k3") vals[3] = (int)StringToInteger(v);
   }
   FileClose(h);
   if(fDate == g_quotaDateUTC)
   {
      for(int i = 0; i < 4; i++) g_keyUsedToday[i] = MathMax(0, vals[i]);
   }
   else SaveQuota();
}

void CheckDailyQuotaReset()
{
   string d = UTCDateStr();
   if(d != g_quotaDateUTC)
   {
      g_quotaDateUTC = d;
      for(int i = 0; i < 4; i++)
      {
         g_keyUsedToday[i] = 0;
         if(g_apiKeys[i] != "") g_keyStatus[i] = "READY";
      }
      SaveQuota();
   }
}

int CountKeys()
{
   int c = 0;
   for(int i = 0; i < 4; i++) if(g_apiKeys[i] != "") c++;
   return c;
}

void GetQuotaTotals(int &used, int &cap, int &rem)
{
   used = 0; cap = 0;
   for(int i = 0; i < 4; i++)
   {
      if(g_apiKeys[i] == "") continue;
      used += g_keyUsedToday[i];
      cap  += InpDailyQuotaPerKey;
   }
   rem = MathMax(0, cap - used);
}

int PickAvailableKey(int startIdx)
{
   CheckDailyQuotaReset();
   datetime now = TimeCurrent();
   for(int off = 0; off < 4; off++)
   {
      int idx = (startIdx + off) % 4;
      if(g_apiKeys[idx] == "") { g_keyStatus[idx] = "EMPTY"; continue; }
      if(g_keyUsedToday[idx] >= InpDailyQuotaPerKey) { g_keyStatus[idx] = "FULL"; continue; }
      if(g_keyCooldown[idx] > now) continue;
      if(g_keyMinStart[idx] == 0 || (now - g_keyMinStart[idx]) >= 60)
      {
         g_keyMinStart[idx] = now;
         g_keyMinCount[idx] = 0;
      }
      if(g_keyMinCount[idx] >= DEF_RPM_PER_KEY) { g_keyStatus[idx] = "RPM"; continue; }
      if(g_keyStatus[idx] != "ACTIVE") g_keyStatus[idx] = "READY";
      return idx;
   }
   return -1;
}

void ResetKeyCooldowns()
{
   for(int i = 0; i < 4; i++)
   {
      g_keyCooldown[i] = 0;
      if(g_apiKeys[i] != "" && g_keyUsedToday[i] < InpDailyQuotaPerKey)
         g_keyStatus[i] = "READY";
   }
}

void InitAPIPool()
{
   g_apiKeys[0] = InpAPIKey1; g_apiKeys[1] = InpAPIKey2;
   g_apiKeys[2] = InpAPIKey3; g_apiKeys[3] = InpAPIKey4;
   for(int i = 0; i < 4; i++)
   {
      StringTrimLeft(g_apiKeys[i]); StringTrimRight(g_apiKeys[i]);
      g_keyMinCount[i] = 0; g_keyMinStart[i] = 0; g_keyCooldown[i] = 0;
      g_keyStatus[i]   = (g_apiKeys[i] != "") ? "READY" : "EMPTY";
   }
   if(g_isTester)
   {
      g_activeKeyIdx = -1;
      g_apiConnText  = "BACKTEST (QUANT ONLY)";
      g_aiThinkState = "TESTER QUANT MODE";
      return;
   }
   LoadQuota();
   int cnt = CountKeys();
   if(!InpEnableAI || cnt == 0)
   {
      g_activeKeyIdx = -1;
      g_apiConnText  = "QUANT FREE (0 KEYS)";
      g_aiThinkState = "QUANT ENGINE ONLY";
   }
   else
   {
      g_activeKeyIdx = PickAvailableKey(0);
      g_apiConnText  = StringFormat("POOL READY (%d/4 KEYS)", cnt);
      g_aiThinkState = "READY TO ANALYZE";
   }
}

//+------------------------------------------------------------------+
//| Telegram Free Bot Notifier                                       |
//+------------------------------------------------------------------+
string EscapeJson(string s)
{
   StringReplace(s, "\\", "\\\\");
   StringReplace(s, "\"", "\\\"");
   StringReplace(s, "\r", "");
   StringReplace(s, "\n", "\\n");
   return s;
}

bool SendTelegram(string msg)
{
   if(g_isTester || !InpEnableTelegram || InpTgBotToken == "" || InpTgChatID == "") return false;
   string url = "https://api.telegram.org/bot" + InpTgBotToken + "/sendMessage";
   string payload = "{\"chat_id\":\"" + EscapeJson(InpTgChatID) +
                    "\",\"text\":\"" + EscapeJson(msg) +
                    "\",\"parse_mode\":\"HTML\"}";
   char post[], res[];
   int len = StringToCharArray(payload, post, 0, WHOLE_ARRAY, CP_UTF8);
   if(len > 0) ArrayResize(post, len - 1);
   string hdrs = "Content-Type: application/json\r\n", resHdr = "";
   ResetLastError();
   return (WebRequest("POST", url, hdrs, 6000, post, res, resHdr) == 200);
}

string ExtractJsonStr(string json, string key)
{
   int p = StringFind(json, "\"" + key + "\"");
   if(p < 0) return "";
   int col = StringFind(json, ":", p + StringLen(key) + 2);
   if(col < 0) return "";
   int q1 = StringFind(json, "\"", col + 1);
   if(q1 < 0) return "";
   int q2 = StringFind(json, "\"", q1 + 1);
   if(q2 < 0) return "";
   return StringSubstr(json, q1 + 1, q2 - q1 - 1);
}

int ExtractJsonInt(string json, string key, int def = 0)
{
   int p = StringFind(json, "\"" + key + "\"");
   if(p < 0) return def;
   int col = StringFind(json, ":", p + StringLen(key) + 2);
   if(col < 0) return def;
   string tail = StringSubstr(json, col + 1, 14);
   StringTrimLeft(tail);
   string d = "";
   for(int i = 0; i < StringLen(tail); i++)
   {
      ushort ch = StringGetCharacter(tail, i);
      if((ch >= '0' && ch <= '9') || (i == 0 && ch == '-')) d += ShortToString(ch);
      else if(StringLen(d) > 0) break;
   }
   return (d == "") ? def : (int)StringToInteger(d);
}

//+------------------------------------------------------------------+
//| Multi-Provider AI Request + Gemini Auto-Discovery                |
//+------------------------------------------------------------------+
int SendProviderAIRequest(string apiKey, string modelName, string prompt,
                          string &rawResp, int &outErr, int &outLatencyMs)
{
   string url = "";
   string hdrs = "Content-Type: application/json\r\n"
                 "Accept: application/json\r\n"
                 "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36\r\n";
   string body = "";
   string safePrompt = EscapeJson(prompt);

   if(StringFind(apiKey, "gsk_") == 0)
   {
      string groqModel = (modelName != "") ? modelName : "openai/gpt-oss-20b";
      url  = "https://api.groq.com/openai/v1/chat/completions";
      hdrs += "Authorization: Bearer " + apiKey + "\r\n";
      body = "{\"model\":\"" + EscapeJson(groqModel) + "\",\"temperature\":0.1,\"max_tokens\":256,"
             "\"messages\":[{\"role\":\"user\",\"content\":\"" + safePrompt + "\"}]}";
   }
   else if(StringFind(apiKey, "sk-or-") == 0)
   {
      string orModel = (modelName != "") ? modelName : "openrouter/free";
      url  = "https://openrouter.ai/api/v1/chat/completions";
      hdrs += "Authorization: Bearer " + apiKey + "\r\n";
      body = "{\"model\":\"" + EscapeJson(orModel) + "\",\"temperature\":0.1,\"max_tokens\":256,"
             "\"messages\":[{\"role\":\"user\",\"content\":\"" + safePrompt + "\"}]}";
   }
   else if(StringFind(apiKey, "sk-") == 0)
   {
      string oaiModel = (modelName != "") ? modelName : "gpt-4o-mini";
      url  = "https://api.openai.com/v1/chat/completions";
      hdrs += "Authorization: Bearer " + apiKey + "\r\n";
      body = "{\"model\":\"" + EscapeJson(oaiModel) + "\",\"temperature\":0.1,\"max_tokens\":256,"
             "\"messages\":[{\"role\":\"user\",\"content\":\"" + safePrompt + "\"}]}";
   }
   else
   {
      // Google Gemini API (clean universal payload accepted by all Gemini Flash models)
      url  = "https://generativelanguage.googleapis.com/v1beta/models/" +
             modelName + ":generateContent?key=" + apiKey;
      body = "{\"contents\":[{\"parts\":[{\"text\":\"" + safePrompt + "\"}]}],"
             "\"generationConfig\":{\"temperature\":0.1,\"maxOutputTokens\":512}}";
   }

   char post[], res[];
   int len = StringToCharArray(body, post, 0, WHOLE_ARRAY, CP_UTF8);
   if(len > 0) ArrayResize(post, len - 1);
   string resHdr = "";

   uint t0 = GetTickCount();
   ResetLastError();
   int code = WebRequest("POST", url, hdrs, 25000, post, res, resHdr);
   outLatencyMs = (int)(GetTickCount() - t0);
   outErr = GetLastError();
   rawResp = (ArraySize(res) > 0) ? CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8) : "";
   return code;
}

string DiscoverGeminiModel(string apiKey)
{
   string url = "https://generativelanguage.googleapis.com/v1beta/models?key=" + apiKey;
   char post[], res[];
   string resHdr = "";
   ResetLastError();
   int code = WebRequest("GET", url, "", 8000, post, res, resHdr);
   if(code != 200 || ArraySize(res) <= 0) return "";

   string body = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   int pos = 0;
   string fallbackAny = "";
   while(true)
   {
      int p = StringFind(body, "\"models/gemini-", pos);
      if(p < 0) break;
      int q2 = StringFind(body, "\"", p + 1);
      if(q2 < 0) break;
      string fullName = StringSubstr(body, p + 8, q2 - (p + 8));
      pos = q2 + 1;
      string snippet = StringSubstr(body, q2, 900);
      if(StringFind(snippet, "generateContent") < 0) continue;
      string low = fullName; StringToLower(low);
      if(StringFind(low, "tts") >= 0 || StringFind(low, "audio") >= 0 ||
         StringFind(low, "image") >= 0 || StringFind(low, "imagen") >= 0 ||
         StringFind(low, "embedding") >= 0 || StringFind(low, "veo") >= 0 ||
         StringFind(low, "lyria") >= 0 || StringFind(low, "robotics") >= 0 ||
         StringFind(low, "computer") >= 0 || StringFind(low, "live") >= 0 ||
         StringFind(low, "aqa") >= 0 || StringFind(low, "dialog") >= 0)
         continue;
      if(StringFind(low, "flash") >= 0) return fullName;
      if(fallbackAny == "") fallbackAny = fullName;
   }
   return fallbackAny;
}

string DiscoverGroqModel(string apiKey)
{
   string url = "https://api.groq.com/openai/v1/models";
   string hdrs = "Accept: application/json\r\n"
                 "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36\r\n"
                 "Authorization: Bearer " + apiKey + "\r\n";
   char post[], res[];
   string resHdr = "";
   ResetLastError();
   int code = WebRequest("GET", url, hdrs, 8000, post, res, resHdr);
   if(code != 200 || ArraySize(res) <= 0) return "";

   string body = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   int pos = 0;
   string bestModel = "";
   int bestRank = 999;

   while(true)
   {
      int p = StringFind(body, "\"id\":\"", pos);
      if(p < 0) break;
      int idStart = p + 6;
      int q2 = StringFind(body, "\"", idStart);
      if(q2 < 0) break;
      string modelId = StringSubstr(body, idStart, q2 - idStart);
      pos = q2 + 1;

      string snippet = StringSubstr(body, q2, 300);
      if(StringFind(snippet, "\"active\":false") >= 0) continue;

      string low = modelId;
      StringToLower(low);
      if(StringFind(low, "whisper") >= 0 || StringFind(low, "tts") >= 0 ||
         StringFind(low, "playai") >= 0 || StringFind(low, "guard") >= 0 ||
         StringFind(low, "safeguard") >= 0 || StringFind(low, "embed") >= 0 ||
         StringFind(low, "vision") >= 0 || StringFind(low, "llava") >= 0 ||
         StringFind(low, "compound") >= 0)
         continue;

      int rank = 50;
      if(low == "openai/gpt-oss-20b")           rank = 1;
      else if(low == "llama-3.1-8b-instant")    rank = 2;
      else if(StringFind(low, "qwen3-32b") >= 0) rank = 3;
      else if(StringFind(low, "qwen") >= 0)     rank = 4;
      else if(low == "openai/gpt-oss-120b")     rank = 5;
      else if(low == "llama-3.3-70b-versatile") rank = 6;
      else if(StringFind(low, "8b") >= 0 || StringFind(low, "20b") >= 0) rank = 7;

      if(rank < bestRank)
      {
         bestRank = rank;
         bestModel = modelId;
         if(bestRank == 1) break;
      }
   }
   return bestModel;
}

string DiscoverOpenRouterModel(string apiKey)
{
   string url = "https://openrouter.ai/api/v1/models";
   string hdrs = "Accept: application/json\r\n"
                 "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36\r\n"
                 "Authorization: Bearer " + apiKey + "\r\n";
   char post[], res[];
   string resHdr = "";
   ResetLastError();
   int code = WebRequest("GET", url, hdrs, 8000, post, res, resHdr);
   if(code != 200 || ArraySize(res) <= 0) return "";

   string body = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
   int pos = 0;
   while(true)
   {
      int p = StringFind(body, "\"id\":\"", pos);
      if(p < 0) break;
      int idStart = p + 6;
      int q2 = StringFind(body, "\"", idStart);
      if(q2 < 0) break;
      string modelId = StringSubstr(body, idStart, q2 - idStart);
      pos = q2 + 1;

      string low = modelId;
      StringToLower(low);
      if(StringFind(low, ":free") < 0 && low != "openrouter/free") continue;
      if(StringFind(low, "vision") >= 0 || StringFind(low, "vl") >= 0) continue;
      return modelId;
   }
   return "openrouter/free";
}

bool QueryGeminiBrain(string trigger, const BasketInfo &b)
{
   if(g_isTester || !InpEnableAI || CountKeys() == 0)
   {
      g_apiConnText  = g_isTester ? "BACKTEST (QUANT ONLY)" : "QUANT FREE (NO KEYS)";
      g_aiThinkState = g_isTester ? "TESTER QUANT MODE" : "QUANT ENGINE ONLY";
      return false;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   string prompt = StringFormat(
      "BXQ v2.7 scalping strategist for %s (%s). Trigger=%s Bid=%.3f Ask=%.3f "
      "MTF=%s/%s/%s/%s Regime=%s Strat=%s ADX=%.1f ATR=%.2f RSI=%.1f Stoch=%.1f BB=%.2f "
      "ScoreB=%d ScoreS=%d QuantSig=%s News=%s Lots=%.2f. "
      "Return ONLY raw JSON object with keys: action (BUY or SELL or HOLD), confidence (0-100 integer), reason (max 5 words). No markdown.",
      _Symbol, GetMarketSession(), trigger, bid, ask,
      g_brain.dirM1, g_brain.dirM5, g_brain.dirM15, g_brain.dirH1,
      g_brain.regime, g_brain.strategy, g_brain.adxM5, g_brain.atrM5,
      g_brain.rsiM5, g_brain.stochK_M5, g_brain.bbPosM5,
      g_brain.buyScore, g_brain.sellScore, g_brain.signalDir,
      g_inNewsWindow ? "YES" : "NO", b.totalLots
   );

   string lastErrSummary = "All keys unavailable";
   int startSlot = (g_activeKeyIdx >= 0) ? g_activeKeyIdx : 0;

   for(int attempt = 0; attempt < 4; attempt++)
   {
      int idx = PickAvailableKey((startSlot + attempt) % 4);
      if(idx < 0) break;

      g_activeKeyIdx   = idx;
      g_keyStatus[idx] = "ACTIVE";
      g_aiThinkState   = StringFormat("THINKING... (Key #%d)", idx + 1);
      g_apiConnText    = StringFormat("CALLING Key #%d...", idx + 1);
      UpdateDashboard(b);

      bool isGroq       = (StringFind(g_apiKeys[idx], "gsk_") == 0);
      bool isOpenRouter = (StringFind(g_apiKeys[idx], "sk-or-") == 0);
      bool isOpenAI     = (!isOpenRouter && StringFind(g_apiKeys[idx], "sk-") == 0);
      bool isGemini     = (!isGroq && !isOpenRouter && !isOpenAI);
      string provTag    = isGroq ? "Groq" : (isOpenRouter ? "OR" : (isOpenAI ? "OAI" : "Gem"));

      string customModel = InpAIModel;
      StringTrimLeft(customModel); StringTrimRight(customModel);
      string customLow = customModel; StringToLower(customLow);
      if(customLow == "auto") customModel = "";

      string models[6];
      int uniqueModels = 0;
      string rawList[6];
      for(int z = 0; z < 6; z++) rawList[z] = "";

      if(isGroq)
      {
         rawList[0] = g_discoveredGroqModel;
         rawList[1] = (StringFind(customLow, "gemini-") != 0) ? customModel : "";
         rawList[2] = "openai/gpt-oss-20b";
         rawList[3] = "llama-3.1-8b-instant";
         rawList[4] = "qwen/qwen3-32b";
         rawList[5] = "llama-3.3-70b-versatile";
      }
      else if(isOpenRouter)
      {
         rawList[0] = g_discoveredORModel;
         rawList[1] = customModel;
         rawList[2] = "openrouter/free";
         rawList[3] = "google/gemma-3-27b-it:free";
         rawList[4] = "meta-llama/llama-3.3-70b-instruct:free";
      }
      else if(isOpenAI)
      {
         rawList[0] = customModel;
         rawList[1] = "gpt-4o-mini";
         rawList[2] = "gpt-4.1-mini";
         rawList[3] = "gpt-4.1-nano";
      }
      else
      {
         rawList[0] = (g_discoveredModel != "") ? g_discoveredModel : customModel;
         rawList[1] = "gemini-flash-lite-latest";
         rawList[2] = "gemini-flash-latest";
         rawList[3] = "gemini-3.8-flash";
      }

      for(int u = 0; u < 6; u++)
      {
         if(rawList[u] == "") continue;
         bool dup = false;
         for(int k = 0; k < uniqueModels; k++) if(models[k] == rawList[u]) { dup = true; break; }
         if(!dup) models[uniqueModels++] = rawList[u];
      }

      int maxModels = uniqueModels;
      bool triedDiscovery = false;

      for(int m = 0; m < maxModels; m++)
      {
         string rawResp = "";
         int err = 0, latMs = 0;
         int code = SendProviderAIRequest(g_apiKeys[idx], models[m], prompt, rawResp, err, latMs);
         g_lastLatencyMs = latMs;

         if(code == 200)
         {
            if(isGemini)          g_discoveredModel     = models[m];
            else if(isGroq)       g_discoveredGroqModel = models[m];
            else if(isOpenRouter) g_discoveredORModel   = models[m];
            g_keyUsedToday[idx]++;
            g_keyMinCount[idx]++;
            SaveQuota();

            string cleaned = rawResp;
            StringReplace(cleaned, "\\\"", "\"");
            StringReplace(cleaned, "\\n", " ");
            StringReplace(cleaned, "```json", "");
            StringReplace(cleaned, "```", "");

            string act = ExtractJsonStr(cleaned, "action");
            StringToUpper(act);
            if(act != "BUY" && act != "SELL" && act != "HOLD") act = "HOLD";
            int conf   = ExtractJsonInt(cleaned, "confidence", 50);
            string rsn = ExtractJsonStr(cleaned, "reason");
            if(rsn == "") rsn = "Signal OK";

            g_aiBias       = act;
            g_aiConf       = conf;
            g_aiReason     = rsn;
            g_lastAICall   = TimeCurrent();
            g_apiConnText  = StringFormat("OK K%d %s:%s %dms", idx + 1, provTag, models[m], latMs);
            g_aiThinkState = StringFormat("DECIDED: %s (%d%%)", act, conf);
            Print("BXQ v2.7 AI OK [Key #", idx + 1, " ", provTag, ":", models[m], " ", latMs, "ms] -> ", act, " (", conf, "%) : ", rsn);
            return true;
         }
         else if(err == 4014)
         {
            g_keyStatus[idx] = "URL!";
            g_apiConnText    = "ERR 4014: ALLOW URL IN MT5";
            g_aiThinkState   = "BLOCKED (WebRequest URL)";
            g_aiReason       = "Tools->Options->Allow URL";
            return false;
         }
         else if(code == 401)
         {
            g_keyStatus[idx]   = "KEY!";
            g_keyCooldown[idx] = TimeCurrent() + 180;
            lastErrSummary     = StringFormat("K%d: Invalid API Key", idx + 1);
            break;
         }
         else if(code == 429)
         {
            g_keyStatus[idx]   = "429";
            g_keyCooldown[idx] = TimeCurrent() + 900;
            lastErrSummary     = StringFormat("Key#%d 429 Quota Limit", idx + 1);
            SendTelegram(StringFormat("⚠️ <b>BXQ v2 API Failover</b>\nKey #%d hit HTTP 429 -> switching key.", idx + 1));
            break;
         }
         else if(code == 403 && isGroq)
         {
            string bodySnip = StringSubstr(rawResp, 0, 160);
            StringReplace(bodySnip, "\r", " ");
            StringReplace(bodySnip, "\n", " ");
            Print("BXQ v2.7 AI HTTP 403 [Key #", idx + 1, " ", models[m], "] body=", bodySnip);
            if(m + 1 < maxModels) continue;
            if(!triedDiscovery)
            {
               triedDiscovery = true;
               string found = DiscoverGroqModel(g_apiKeys[idx]);
               if(found != "" && found != models[m]) { models[m] = found; m--; continue; }
            }
            string em403 = ExtractJsonStr(rawResp, "message");
            g_keyStatus[idx]   = "403";
            g_keyCooldown[idx] = TimeCurrent() + 180;
            lastErrSummary     = StringFormat("K%d[403]: %s", idx + 1, em403 != "" ? em403 : "Forbidden");
            break;
         }
         else if((code == 404 || code == 503 || code == 1003 || err == 5203) && (isGemini || isGroq || isOpenRouter || isOpenAI))
         {
            if(m + 1 < maxModels) continue;
            if(!triedDiscovery && (isGemini || isGroq || isOpenRouter))
            {
               triedDiscovery = true;
               string found = isGroq ? DiscoverGroqModel(g_apiKeys[idx])
                            : (isOpenRouter ? DiscoverOpenRouterModel(g_apiKeys[idx]) : DiscoverGeminiModel(g_apiKeys[idx]));
               if(found != "" && found != models[m]) { models[m] = found; m--; continue; }
            }
            string em = ExtractJsonStr(rawResp, "message");
            g_keyStatus[idx]   = (code == 1003 || err == 5203) ? "TMO" : IntegerToString(code);
            g_keyCooldown[idx] = TimeCurrent() + 120;
            lastErrSummary     = StringFormat("K%d[%d]: %s", idx + 1, code, em != "" ? em : "Timeout/Busy");
            break;
         }
         else if(code == 400 && (isGemini || isGroq || isOpenRouter || isOpenAI))
         {
            string em400 = ExtractJsonStr(rawResp, "message");
            string low400 = em400; StringToLower(low400);
            Print("BXQ v2.7 AI HTTP 400 [Key #", idx + 1, " ", models[m], "] msg=", em400);
            bool isKeyErr = (StringFind(low400, "api key") >= 0 || StringFind(low400, "invalid_api_key") >= 0);
            if(!isKeyErr)
            {
               if(m + 1 < maxModels) continue;
               if(!triedDiscovery && (isGemini || isGroq || isOpenRouter))
               {
                  triedDiscovery = true;
                  string found = isGroq ? DiscoverGroqModel(g_apiKeys[idx])
                               : (isOpenRouter ? DiscoverOpenRouterModel(g_apiKeys[idx]) : DiscoverGeminiModel(g_apiKeys[idx]));
                  if(found != "" && found != models[m]) { models[m] = found; m--; continue; }
               }
            }
            g_keyStatus[idx]   = isKeyErr ? "KEY!" : "400";
            g_keyCooldown[idx] = TimeCurrent() + 180;
            lastErrSummary     = isKeyErr
                                 ? StringFormat("K%d: Invalid API Key", idx + 1)
                                 : StringFormat("K%d[400]: %s", idx + 1, em400 != "" ? em400 : "Bad Request");
            break;
         }
         else
         {
            string em = ExtractJsonStr(rawResp, "message");
            if(em == "") em = StringFormat("HTTP %d (err %d)", code, err);
            Print("BXQ v2 AI FAIL [Key #", idx + 1, " ", models[m], "] HTTP=", code, " err=", err, " msg=", em);
            g_keyStatus[idx]   = (code > 0) ? IntegerToString(code) : "NET";
            g_keyCooldown[idx] = TimeCurrent() + 180;
            lastErrSummary     = StringFormat("K%d[%d]: %s", idx + 1, code, em);
            break;
         }
      }
   }

   g_apiConnText  = "FAIL -> " + StringSubstr(lastErrSummary, 0, 19);
   g_aiThinkState = "FALLBACK -> QUANT FREE";
   g_aiReason     = StringSubstr(lastErrSummary, 0, 34);
   return false;
}

//+------------------------------------------------------------------+
//| Native MT5 Economic Calendar News Filter (100% Free)             |
//+------------------------------------------------------------------+
bool MatchNewsCurrency(string curr)
{
   string u = curr; StringToUpper(u);
   string list = InpNewsCurrencies; StringToUpper(list);
   string parts[];
   int n = StringSplit(list, ',', parts);
   for(int i = 0; i < n; i++)
   {
      StringTrimLeft(parts[i]); StringTrimRight(parts[i]);
      if(parts[i] == u) return true;
   }
   return false;
}

void UpdateNewsFilter()
{
   if(g_isTester || !InpEnableNewsFilter)
   {
      g_inNewsWindow = false;
      g_newsTitle    = g_isTester ? "TESTER (SKIP)" : "OFF";
      g_newsCurr     = "-";
      g_newsMins     = 99999;
      return;
   }
   datetime nowSrv = TimeTradeServer();
   MqlCalendarValue vals[];
   int total = CalendarValueHistory(vals, nowSrv - InpNewsAfterMin * 60, nowSrv + 12 * 3600);

   bool inWin = false;
   int bestDiff = 99999;
   string bestT = "Clear (Next 12h)", bestC = "-";

   for(int i = 0; i < total; i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(vals[i].event_id, ev)) continue;
      if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
      MqlCalendarCountry ctry;
      if(!CalendarCountryById(ev.country_id, ctry)) continue;
      if(!MatchNewsCurrency(ctry.currency)) continue;

      int dm = (int)MathRound((double)(vals[i].time - nowSrv) / 60.0);
      if(dm >= -InpNewsAfterMin && dm <= InpNewsBeforeMin)
      {
         inWin = true;
         if(MathAbs(dm) < MathAbs(bestDiff)) { bestDiff = dm; bestT = ev.name; bestC = ctry.currency; }
      }
      else if(!inWin && dm > InpNewsBeforeMin && dm < bestDiff)
      {
         bestDiff = dm; bestT = ev.name; bestC = ctry.currency;
      }
   }
   g_inNewsWindow = inWin; g_newsTitle = bestT; g_newsCurr = bestC; g_newsMins = bestDiff;

   if(g_inNewsWindow != g_prevNewsWindow)
   {
      g_prevNewsWindow = g_inNewsWindow;
      if(g_inNewsWindow)
      {
         g_lastActionLog = "NEWS DEFENSE: " + g_newsCurr + " " + g_newsTitle;
         SendTelegram(StringFormat("⚠️ <b>BXQ v2 NEWS DEFENSE</b>\n%s: %s (%dm)\nTight BE/TSL active; entries paused.", g_newsCurr, g_newsTitle, g_newsMins));
      }
      else
      {
         g_lastActionLog = "NEWS CLEAR -> SCALPING RESUMED";
         SendTelegram("✅ <b>BXQ v2 NEWS CLEARED</b> — Normal scalping resumed.");
      }
   }
}

//+------------------------------------------------------------------+
//| BXQ MULTI-TF MARKET BRAIN & 6-STRATEGY SELECTOR                  |
//+------------------------------------------------------------------+
void AnalyzeMarketBrain()
{
   double e9_1 = Buf(g_hEma9_M1, 0, 0), e21_1 = Buf(g_hEma21_M1, 0, 0);
   double rsi1 = Buf(g_hRsi_M1, 0, 0);
   double stK1 = Buf(g_hStoch_M1, 0, 0), stD1 = Buf(g_hStoch_M1, 1, 0);

   double e9_5  = Buf(g_hEma9_M5, 0, 0),  e9_5p = Buf(g_hEma9_M5, 0, 2);
   double e21_5 = Buf(g_hEma21_M5, 0, 0), e50_5 = Buf(g_hEma50_M5, 0, 0);
   double adx5  = Buf(g_hAdx_M5, 0, 0),   pdi5  = Buf(g_hAdx_M5, 1, 0), mdi5 = Buf(g_hAdx_M5, 2, 0);
   double atr14 = Buf(g_hAtr14_M5, 0, 0), atr50 = Buf(g_hAtr50_M5, 0, 0);
   double rsi5  = Buf(g_hRsi_M5, 0, 0);
   double stK5  = Buf(g_hStoch_M5, 0, 0), stD5  = Buf(g_hStoch_M5, 1, 0);
   double bbUp  = Buf(g_hBb_M5, 1, 0),    bbLo  = Buf(g_hBb_M5, 2, 0);
   double cci5  = Buf(g_hCci_M5, 0, 0);

   double e9_15 = Buf(g_hEma9_M15, 0, 0), e21_15 = Buf(g_hEma21_M15, 0, 0);
   double adx15 = Buf(g_hAdx_M15, 0, 0);
   double e21_h = Buf(g_hEma21_H1, 0, 0), e50_h  = Buf(g_hEma50_H1, 0, 0);

   if(atr14 <= 0.0) atr14 = DEF_GRID_STEP_MIN;
   if(atr50 <= 0.0) atr50 = atr14;

   double close5  = iClose(_Symbol, PERIOD_M5, 0), open5 = iOpen(_Symbol, PERIOD_M5, 0);
   double high5   = iHigh(_Symbol, PERIOD_M5, 0),  low5  = iLow(_Symbol, PERIOD_M5, 0);
   double prevHi5 = iHigh(_Symbol, PERIOD_M5, 1),  prevLo5 = iLow(_Symbol, PERIOD_M5, 1), prevCl5 = iClose(_Symbol, PERIOD_M5, 1);

   double swingHi = iHigh(_Symbol, PERIOD_M5, 2), swingLo = iLow(_Symbol, PERIOD_M5, 2);
   for(int i = 3; i <= 12; i++)
   {
      double hi = iHigh(_Symbol, PERIOD_M5, i), lo = iLow(_Symbol, PERIOD_M5, i);
      if(hi > swingHi) swingHi = hi;
      if(lo < swingLo) swingLo = lo;
   }

   g_brain.dirM1  = (e9_1  > e21_1)  ? "UP" : ((e9_1  < e21_1)  ? "DN" : "FL");
   g_brain.dirM5  = (e9_5  > e21_5)  ? "UP" : ((e9_5  < e21_5)  ? "DN" : "FL");
   g_brain.dirM15 = (e9_15 > e21_15) ? "UP" : ((e9_15 < e21_15) ? "DN" : "FL");
   g_brain.dirH1  = (e21_h > e50_h)  ? "UP" : ((e21_h < e50_h)  ? "DN" : "FL");

   g_brain.adxM5        = adx5;
   g_brain.adxM15       = adx15;
   g_brain.atrM5        = atr14;
   g_brain.atrRatio     = atr14 / atr50;
   g_brain.rsiM1        = rsi1;
   g_brain.rsiM5        = rsi5;
   g_brain.stochK_M5    = stK5;
   g_brain.stochD_M5    = stD5;
   g_brain.cciM5        = cci5;
   double bbSpan        = MathMax(0.0001, bbUp - bbLo);
   g_brain.bbPosM5      = (close5 - bbLo) / bbSpan;
   g_brain.bbWidthRatio = bbSpan / MathMax(0.0001, atr14);

   bool bullSweep = (prevLo5 < swingLo && prevCl5 > swingLo && close5 > open5) ||
                    (low5 < swingLo && close5 > swingLo + 0.15 * atr14);
   bool bearSweep = (prevHi5 > swingHi && prevCl5 < swingHi && close5 < open5) ||
                    (high5 > swingHi && close5 < swingHi - 0.15 * atr14);
   bool bbSqueeze = (g_brain.bbWidthRatio < 2.2);
   bool brkUp     = (bbSqueeze && close5 > bbUp && (close5 - open5) > 0.35 * atr14);
   bool brkDn     = (bbSqueeze && close5 < bbLo && (open5 - close5) > 0.35 * atr14);

   g_brain.signalDir    = "WAIT";
   g_brain.signalReason = "Scanning optimal setup";

   if(g_inNewsWindow || g_brain.atrRatio >= 1.75 || (high5 - low5) >= 2.4 * atr14)
   {
      g_brain.regime   = g_inNewsWindow ? "NEWS_WINDOW" : "HIGH_VOLATILITY";
      g_brain.strategy = "DEFENSE";
      g_brain.execTF   = "M15";
      g_brain.signalReason = g_inNewsWindow ? "High-Impact News Stand-down" : "Extreme Volatility Spike";
   }
   else if(bullSweep || bearSweep)
   {
      g_brain.regime   = "LIQUIDITY_SWEEP";
      g_brain.strategy = "SMC_SWEEP";
      g_brain.execTF   = "M1";
      if(bullSweep && rsi5 < 55.0)      { g_brain.signalDir = "BUY";  g_brain.signalReason = "SMC Bull Liquidity Sweep"; }
      else if(bearSweep && rsi5 > 45.0) { g_brain.signalDir = "SELL"; g_brain.signalReason = "SMC Bear Liquidity Sweep"; }
   }
   else if(brkUp || brkDn)
   {
      g_brain.regime   = "SQUEEZE_BREAKOUT";
      g_brain.strategy = "VOL_BREAKOUT";
      g_brain.execTF   = "M5";
      if(brkUp) { g_brain.signalDir = "BUY";  g_brain.signalReason = "BB Squeeze Breakout UP"; }
      else      { g_brain.signalDir = "SELL"; g_brain.signalReason = "BB Squeeze Breakout DN"; }
   }
   else if(adx5 >= 26.0 && g_brain.dirM5 == g_brain.dirM15)
   {
      g_brain.regime   = "STRONG_TREND";
      g_brain.strategy = "TREND_PULLBACK";
      g_brain.execTF   = "M5";
      if(g_brain.dirM5 == "UP" && pdi5 > mdi5 && close5 >= e50_5 &&
         (low5 <= e9_5 * 1.0005 || rsi1 < 48.0) && stK1 > stD1 && rsi5 >= 42.0 && rsi5 <= 70.0)
      { g_brain.signalDir = "BUY"; g_brain.signalReason = "Strong Uptrend EMA Pullback"; }
      else if(g_brain.dirM5 == "DN" && mdi5 > pdi5 && close5 <= e50_5 &&
              (high5 >= e9_5 * 0.9995 || rsi1 > 52.0) && stK1 < stD1 && rsi5 >= 30.0 && rsi5 <= 58.0)
      { g_brain.signalDir = "SELL"; g_brain.signalReason = "Strong Downtrend EMA Pullback"; }
   }
   else if(adx5 >= 20.0 && g_brain.dirM5 == g_brain.dirM1)
   {
      g_brain.regime   = "MODERATE_TREND";
      g_brain.strategy = "EMA_MOMENTUM";
      g_brain.execTF   = "M1";
      double slope5 = e9_5 - e9_5p;
      if(g_brain.dirM5 == "UP" && slope5 > 0 && close5 > e9_5 && rsi5 >= 48.0 && rsi5 <= 68.0 && cci5 > 30.0)
      { g_brain.signalDir = "BUY"; g_brain.signalReason = "M1/M5 EMA Momentum Push UP"; }
      else if(g_brain.dirM5 == "DN" && slope5 < 0 && close5 < e9_5 && rsi5 >= 32.0 && rsi5 <= 52.0 && cci5 < -30.0)
      { g_brain.signalDir = "SELL"; g_brain.signalReason = "M1/M5 EMA Momentum Push DN"; }
   }
   else
   {
      g_brain.regime   = "CLEAN_RANGE";
      g_brain.strategy = "BB_REVERSION";
      g_brain.execTF   = "M1";
      if(g_brain.bbPosM5 <= 0.22 && rsi5 <= 38.0 && stK5 <= 32.0 && (stK1 > stD1 || close5 > open5))
      { g_brain.signalDir = "BUY"; g_brain.signalReason = "Range Lower-BB + RSI Rebound"; }
      else if(g_brain.bbPosM5 >= 0.78 && rsi5 >= 62.0 && stK5 >= 68.0 && (stK1 < stD1 || close5 < open5))
      { g_brain.signalDir = "SELL"; g_brain.signalReason = "Range Upper-BB + RSI Reject"; }
   }

   // Sniper M15+H1 Trend-Alignment Filter (prevents counter-trend entries from getting trapped)
   if(InpEntryTrendGuard && g_brain.signalDir != "WAIT" &&
      (g_brain.strategy == "EMA_MOMENTUM" || g_brain.strategy == "VOL_BREAKOUT" || g_brain.strategy == "TREND_PULLBACK"))
   {
      bool htfBull = (g_brain.dirM15 == "UP" && g_brain.dirH1 == "UP");
      bool htfBear = (g_brain.dirM15 == "DN" && g_brain.dirH1 == "DN");
      bool m15StrongOpposite = (g_brain.adxM15 >= 22.0 &&
         ((g_brain.signalDir == "BUY" && g_brain.dirM15 == "DN") ||
          (g_brain.signalDir == "SELL" && g_brain.dirM15 == "UP")));
      if((g_brain.signalDir == "BUY" && htfBear) || (g_brain.signalDir == "SELL" && htfBull) || m15StrongOpposite)
      {
         g_brain.signalDir    = "WAIT";
         g_brain.signalReason = "Blocked counter-HTF entry";
      }
   }

   int bScore = 50, sScore = 50;
   if(g_brain.dirM1  == "UP") { bScore += 8;  sScore -= 8;  } else { bScore -= 8;  sScore += 8;  }
   if(g_brain.dirM5  == "UP") { bScore += 12; sScore -= 12; } else { bScore -= 12; sScore += 12; }
   if(g_brain.dirM15 == "UP") { bScore += 10; sScore -= 10; } else { bScore -= 10; sScore += 10; }
   if(g_brain.dirH1  == "UP") { bScore += 6;  sScore -= 6;  } else { bScore -= 6;  sScore += 6;  }
   if(rsi5 < 35.0) { bScore += 10; sScore -= 6; } else if(rsi5 > 65.0) { sScore += 10; bScore -= 6; }
   if(g_brain.signalDir == "BUY")  bScore += 14;
   if(g_brain.signalDir == "SELL") sScore += 14;
   if(g_aiBias == "BUY"  && g_aiConf >= 65) bScore += 8;
   if(g_aiBias == "SELL" && g_aiConf >= 65) sScore += 8;

   g_brain.buyScore  = (int)MathMax(0, MathMin(100, bScore));
   g_brain.sellScore = (int)MathMax(0, MathMin(100, sScore));

   // Recompute adaptive BE / Trailing Stop parameters for current regime
   ComputeAdaptiveSLProfile();
}

//+------------------------------------------------------------------+
//| Trade Execution Helpers (Standardized BXQ2 Comments)             |
//+------------------------------------------------------------------+
bool OpenBXQOrder(bool isBuy, double vol, string comment)
{
   double lot = NormalizeLot(vol);
   if(lot <= 0.0) return false;
   string cmt = SafeComment(comment);
   bool ok = isBuy ? g_trade.Buy(lot, _Symbol, 0.0, 0.0, 0.0, cmt)
                   : g_trade.Sell(lot, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(ok)
   {
      g_lastActionLog = StringFormat("%s %.2f [%s]", isBuy ? "BUY" : "SELL", lot, cmt);
      return true;
   }
   return false;
}

bool ClosePartialTicketBXQ(ulong tk, double closeVol, string comment)
{
   if(!PositionSelectByTicket(tk)) return false;
   double posVol = PositionGetDouble(POSITION_VOLUME);
   double vmin   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vstep  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vmin <= 0.0) vmin = 0.01;
   if(vstep <= 0.0) vstep = 0.01;

   double vol = NormalizeLot(closeVol);
   if(vol < vmin) return false;
   // Avoid leaving unusable residual dust below SYMBOL_VOLUME_MIN
   if(vol >= posVol - vmin + 1e-9) vol = posVol;

   string cmt = SafeComment(comment);
   MqlTradeRequest req; MqlTradeResult res;
   ZeroMemory(req); ZeroMemory(res);
   long pt = PositionGetInteger(POSITION_TYPE);
   req.action    = TRADE_ACTION_DEAL;
   req.symbol    = _Symbol;
   req.position  = tk;
   req.volume    = vol;
   req.type      = (pt == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   req.price     = (pt == POSITION_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   req.deviation = 80;
   req.magic     = (ulong)PositionGetInteger(POSITION_MAGIC);
   req.comment   = cmt;
   req.type_time = ORDER_TIME_GTC;
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_IOC) != 0)      req.type_filling = ORDER_FILLING_IOC;
   else if((fm & SYMBOL_FILLING_FOK) != 0) req.type_filling = ORDER_FILLING_FOK;
   else                                    req.type_filling = ORDER_FILLING_RETURN;
   return (OrderSend(req, res) && (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL));
}

bool CloseTicketBXQ(ulong tk, string comment)
{
   if(!PositionSelectByTicket(tk)) return false;
   return ClosePartialTicketBXQ(tk, PositionGetDouble(POSITION_VOLUME), comment);
}

bool CloseAllAmortPositions(string comment)
{
   bool allOk = true;
   for(int pass = 0; pass < 3; pass++)
   {
      int rem = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong tk = PositionGetTicket(i);
         if(!IsAmortPos(tk)) continue;
         rem++;
         if(!CloseTicketBXQ(tk, comment)) allOk = false;
      }
      if(rem == 0) return true;
      Sleep(150);
   }
   return allOk;
}

//+------------------------------------------------------------------+
//| Layer 3: Swing-Extreme Asymmetric Unwind (Prop-Desk Theory)      |
//| Peels a bounded slice at RSI/BB extremes with strict 1:1.6+ R:R  |
//| re-lock stop so locked debt shrinks on normal pullbacks!         |
//+------------------------------------------------------------------+
bool ManageSwingExtremeUnwind(const BasketInfo &b)
{
   if(!InpEnableSwingUnwind) return false;
   datetime now = TimeCurrent();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr = MathMax(1.0, g_brain.atrM5);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(vmin <= 0.0) vmin = 0.01;

   // A) Manage active Swing-Unwind wave (capped breakout re-lock OR mean-reversion debt erase)
   if(g_unwindActive)
   {
      if(g_unwindPeeledBuy)
      {
         // We peeled BUY -> net SHORT; want price to DROP!
         if(ask < g_unwindBestPx || g_unwindBestPx <= 0.0) g_unwindBestPx = ask;

         // 1) Breakout Re-Lock Stop (strictly caps worst-case loss!)
         if(ask >= g_unwindStopPx)
         {
            if(OpenBXQOrder(true, g_unwindLot, "BXQ2|UNW_RELOCK_B"))
            {
               double estLoss = (ask - g_unwindRefPx) * g_unwindLot * (SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE) / MathMax(1e-9, SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE)));
               g_unwindStops++;
               g_unwindActive   = false;
               g_unwindCooldown = now + 240;
               g_lastRecAction  = now;
               g_lastActionLog  = StringFormat("UNW STOP B %.2fL (%.0f)", g_unwindLot, -estLoss);
               SendTelegram(StringFormat("🔒 <b>BXQ v2.7 UNWIND RELOCK</b>\nRe-bought <code>%.2fL</code> @ %.3f (capped risk ~-$%.0f)",
                                         g_unwindLot, ask, MathAbs(estLoss)));
               return true;
            }
            return false;
         }

         // 2) Profitable Mean-Reversion Target OR pullback trail after >= 1.0*ATR favor move
         double moved = g_unwindRefPx - ask;
         double trailBounce = ask - g_unwindBestPx;
         bool hitTP    = (ask <= g_unwindTargetPx);
         bool hitTrail = (moved >= atr * 0.90 && trailBounce >= MathMax(0.80, atr * 0.55));
         if(hitTP || hitTrail)
         {
            // Close matching slice from WORST losing SELL ticket(s) to lock in erased debt!
            double remVol = g_unwindLot;
            double closedTotal = 0.0;
            for(int k = 0; k < 8 && remVol >= vmin; k++)
            {
               ulong worstTk = 0; double worstPPL = 1e18;
               for(int i = PositionsTotal() - 1; i >= 0; i--)
               {
                  ulong tk = PositionGetTicket(i);
                  if(!IsManagedPos(tk) || PositionGetInteger(POSITION_TYPE) != POSITION_TYPE_SELL) continue;
                  double vol = PositionGetDouble(POSITION_VOLUME);
                  double np  = GetSelectedPositionNetPnL();
                  double ppl = (vol > 0.0) ? (np / vol) : 1e18;
                  if(ppl < worstPPL) { worstPPL = ppl; worstTk = tk; }
               }
               if(worstTk == 0 || !PositionSelectByTicket(worstTk)) break;
               double closeVol = NormalizeLot(MathMin(remVol, PositionGetDouble(POSITION_VOLUME)));
               if(closeVol < vmin || !ClosePartialTicketBXQ(worstTk, closeVol, "BXQ2|UNW_ERASE_S")) break;
               closedTotal += closeVol;
               remVol = NormalizeLot(remVol - closeVol);
            }
            if(closedTotal >= vmin)
            {
               double erased = MathMax(0.0, moved * closedTotal * (SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE) / MathMax(1e-9, SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE))));
               g_unwindErasedUSD += erased;
               g_unwindWins++;
               g_unwindActive   = false;
               g_unwindCooldown = now + 60;
               g_lastRecAction  = now;
               g_lastActionLog  = StringFormat("UNW ERASE S %.2fL (+$%.0f)", closedTotal, erased);
               SendTelegram(StringFormat("✨ <b>BXQ v2.7 SWING UNWIND WIN</b>\nClosed SELL <code>%.2fL</code> | Debt Erased: <b>+$%.0f</b>",
                                         closedTotal, erased));
               RefreshCashflowStats();
               return true;
            }
         }
      }
      else
      {
         // We peeled SELL -> net LONG; want price to RISE!
         if(bid > g_unwindBestPx || g_unwindBestPx <= 0.0) g_unwindBestPx = bid;

         if(bid <= g_unwindStopPx)
         {
            if(OpenBXQOrder(false, g_unwindLot, "BXQ2|UNW_RELOCK_S"))
            {
               double estLoss = (g_unwindRefPx - bid) * g_unwindLot * (SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE) / MathMax(1e-9, SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE)));
               g_unwindStops++;
               g_unwindActive   = false;
               g_unwindCooldown = now + 240;
               g_lastRecAction  = now;
               g_lastActionLog  = StringFormat("UNW STOP S %.2fL (%.0f)", g_unwindLot, -estLoss);
               SendTelegram(StringFormat("🔒 <b>BXQ v2.7 UNWIND RELOCK</b>\nRe-sold <code>%.2fL</code> @ %.3f (capped risk ~-$%.0f)",
                                         g_unwindLot, bid, MathAbs(estLoss)));
               return true;
            }
            return false;
         }

         double moved = bid - g_unwindRefPx;
         double trailBounce = g_unwindBestPx - bid;
         bool hitTP    = (bid >= g_unwindTargetPx);
         bool hitTrail = (moved >= atr * 0.90 && trailBounce >= MathMax(0.80, atr * 0.55));
         if(hitTP || hitTrail)
         {
            double remVol = g_unwindLot;
            double closedTotal = 0.0;
            for(int k = 0; k < 8 && remVol >= vmin; k++)
            {
               ulong worstTk = 0; double worstPPL = 1e18;
               for(int i = PositionsTotal() - 1; i >= 0; i--)
               {
                  ulong tk = PositionGetTicket(i);
                  if(!IsManagedPos(tk) || PositionGetInteger(POSITION_TYPE) != POSITION_TYPE_BUY) continue;
                  double vol = PositionGetDouble(POSITION_VOLUME);
                  double np  = GetSelectedPositionNetPnL();
                  double ppl = (vol > 0.0) ? (np / vol) : 1e18;
                  if(ppl < worstPPL) { worstPPL = ppl; worstTk = tk; }
               }
               if(worstTk == 0 || !PositionSelectByTicket(worstTk)) break;
               double closeVol = NormalizeLot(MathMin(remVol, PositionGetDouble(POSITION_VOLUME)));
               if(closeVol < vmin || !ClosePartialTicketBXQ(worstTk, closeVol, "BXQ2|UNW_ERASE_B")) break;
               closedTotal += closeVol;
               remVol = NormalizeLot(remVol - closeVol);
            }
            if(closedTotal >= vmin)
            {
               double erased = MathMax(0.0, moved * closedTotal * (SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE) / MathMax(1e-9, SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE))));
               g_unwindErasedUSD += erased;
               g_unwindWins++;
               g_unwindActive   = false;
               g_unwindCooldown = now + 60;
               g_lastRecAction  = now;
               g_lastActionLog  = StringFormat("UNW ERASE B %.2fL (+$%.0f)", closedTotal, erased);
               SendTelegram(StringFormat("✨ <b>BXQ v2.7 SWING UNWIND WIN</b>\nClosed BUY <code>%.2fL</code> | Debt Erased: <b>+$%.0f</b>",
                                         closedTotal, erased));
               RefreshCashflowStats();
               return true;
            }
         }
      }
      return false;
   }

   // B) Enter a new Swing-Extreme Asymmetric Unwind when basket is locked (Net ≈ 0)
   bool isLocked = (b.buyLots > 0.0 && b.sellLots > 0.0 && MathAbs(b.netLots) <= MathMax(0.02, b.totalLots * 0.08));
   if(!isLocked || g_inNewsWindow || now < g_unwindCooldown) return false;

   double rsi1_0 = Buf(g_hRsi_M1, 0, 0), rsi1_1 = Buf(g_hRsi_M1, 0, 1);
   double c1_0 = iClose(_Symbol, PERIOD_M1, 0), o1_0 = iOpen(_Symbol, PERIOD_M1, 0);
   double c1_1 = iClose(_Symbol, PERIOD_M1, 1), o1_1 = iOpen(_Symbol, PERIOD_M1, 1);

   bool bearRev = (c1_0 < o1_0 || c1_1 < o1_1 || rsi1_0 < rsi1_1);
   bool bullRev = (c1_0 > o1_0 || c1_1 > o1_1 || rsi1_0 > rsi1_1);

   bool topExtreme = (g_brain.rsiM5 >= 68.0 && g_brain.bbPosM5 >= 0.78 && bearRev);
   bool botExtreme = (g_brain.rsiM5 <= 32.0 && g_brain.bbPosM5 <= 0.22 && bullRev);
   if(!topExtreme && !botExtreme) return false;

   bool peelBuy = topExtreme;
   double sideLots = peelBuy ? b.buyLots : b.sellLots;
   double pct = MathMax(5.0, MathMin(30.0, InpSwingUnwindPct)) / 100.0;
   double slice = NormalizeLot(MathMax(vmin, MathMin(sideLots, MathMin(0.35, b.totalLots * pct * 0.5))));
   if(slice < vmin) return false;

   // Peel from the MOST PROFITABLE ticket on the winning extreme side
   ulong bestTk = 0; double bestPPL = -1e18;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      bool isB = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(isB != peelBuy) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      double np  = GetSelectedPositionNetPnL();
      double ppl = (vol > 0.0) ? (np / vol) : -1e18;
      if(ppl > bestPPL) { bestPPL = ppl; bestTk = tk; }
   }
   if(bestTk == 0 || !PositionSelectByTicket(bestTk)) return false;

   double execVol = NormalizeLot(MathMin(slice, PositionGetDouble(POSITION_VOLUME)));
   if(execVol < vmin) return false;

   string cmt = peelBuy ? "BXQ2|UNW_PEEL_B" : "BXQ2|UNW_PEEL_S";
   if(ClosePartialTicketBXQ(bestTk, execVol, cmt))
   {
      g_unwindActive    = true;
      g_unwindPeeledBuy = peelBuy;
      g_unwindLot       = execVol;
      g_unwindRefPx     = peelBuy ? bid : ask;
      g_unwindBestPx    = g_unwindRefPx;
      g_unwindStopPx    = peelBuy ? (ask + MathMax(3.0, atr * InpSwingUnwindSLATR))
                                  : (bid - MathMax(3.0, atr * InpSwingUnwindSLATR));
      g_unwindTargetPx  = peelBuy ? (bid - MathMax(4.0, atr * InpSwingUnwindTPATR))
                                  : (ask + MathMax(4.0, atr * InpSwingUnwindTPATR));
      g_lastRecAction   = now;
      g_lastActionLog   = StringFormat("UNW PEEL %s %.2fL @ %.1f", peelBuy ? "B" : "S", execVol, g_unwindRefPx);
      SendTelegram(StringFormat("🎯 <b>BXQ v2.7 SWING UNWIND START</b>\nPeeled %s <code>%.2fL</code> @ %.3f\nSL Relock: <code>%.3f</code> | TP Erase: <code>%.3f</code>",
                                peelBuy ? "BUY" : "SELL", execVol, g_unwindRefPx, g_unwindStopPx, g_unwindTargetPx));
      RefreshCashflowStats();
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Layer 4: Early Cashflow-Offset Engine (BE/TSL + Profit Bank)     |
//| Runs early at -0.8% DD or 2+ grids using free margin to shave    |
//| worst losers OR cancel opposing pairs via CloseBy!               |
//+------------------------------------------------------------------+
void ManageAmortBreakevenAndTrailing()
{
   if(!InpEnableAutoBE && !InpEnableAutoTSL) return;
   datetime now = TimeCurrent();
   if((now - g_lastAmortSLTs) < 1) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopsMin = (MathMax((long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                              (long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) + 20) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsAmortPos(tk)) continue;
      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      double gainPx = isBuy ? (bid - op) : (op - ask);
      if(gainPx <= 0.0) continue;

      double desiredSL = 0.0;
      if(InpEnableAutoTSL && gainPx >= g_slProf.tslStartDist)
      {
         if(isBuy)
         {
            double tr = NormalizeDouble(bid - g_slProf.tslTrailDist, _Digits);
            double be = NormalizeDouble(op + g_slProf.beLockDist, _Digits);
            desiredSL = MathMax(tr, be);
            if(desiredSL > bid - stopsMin) desiredSL = NormalizeDouble(bid - stopsMin, _Digits);
         }
         else
         {
            double tr = NormalizeDouble(ask + g_slProf.tslTrailDist, _Digits);
            double be = NormalizeDouble(op - g_slProf.beLockDist, _Digits);
            desiredSL = MathMin(tr, be);
            if(desiredSL < ask + stopsMin) desiredSL = NormalizeDouble(ask + stopsMin, _Digits);
         }
      }
      else if(InpEnableAutoBE && gainPx >= g_slProf.beTrigDist)
      {
         if(isBuy)
         {
            desiredSL = NormalizeDouble(op + g_slProf.beLockDist, _Digits);
            if(desiredSL > bid - stopsMin) continue;
         }
         else
         {
            desiredSL = NormalizeDouble(op - g_slProf.beLockDist, _Digits);
            if(desiredSL < ask + stopsMin) continue;
         }
      }

      if(desiredSL <= 0.0) continue;
      bool shouldUpdate = isBuy
         ? (curSL == 0.0 || desiredSL >= curSL + g_slProf.tslStepDist)
         : (curSL == 0.0 || desiredSL <= curSL - g_slProf.tslStepDist);
      if(!shouldUpdate) continue;

      if(g_amortTrade.PositionModify(tk, desiredSL, curTP))
         g_lastAmortSLTs = now;
   }
}

void HarvestAmortDealsAndRetireDebt(const BasketInfo &b)
{
   datetime now = TimeCurrent();
   if(g_amortLastCheck == 0) g_amortLastCheck = now;

   if(HistorySelect(g_amortLastCheck - 300, now + 60))
   {
      ulong mAmort = AmortMagic();
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0 || HasSeenAmortDeal(d)) continue;
         if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != mAmort) continue;
         if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
         long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
         if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) continue;

         MarkSeenAmortDeal(d);
         double p = HistoryDealGetDouble(d, DEAL_PROFIT)
                  + HistoryDealGetDouble(d, DEAL_SWAP)
                  + HistoryDealGetDouble(d, DEAL_COMMISSION);
         g_amortNetEarned += p;
         g_amortBankUSD = MathMax(0.0, g_amortBankUSD + p);
         if(p >= 0.0) g_amortWins++;
         else         g_amortLosses++;
      }
   }
   g_amortLastCheck = now;

   if(b.count == 0) return;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double minSpend = MathMax(3.0, eq * 0.0001);
   if(g_amortBankUSD < minSpend) return;

   // Case A: One-sided stuck grid -> directly shave worst far-away loser to drop Avg Price fast!
   if(b.buyLots == 0.0 || b.sellLots == 0.0)
   {
      double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
      double shaved = ShaveWorstLoserWithBudget(g_amortBankUSD * 0.90, b.buyLots > 0.0, "AMR");
      if(shaved > 0.0)
      {
         double spent = MathMax(0.0, balBefore - AccountInfoDouble(ACCOUNT_BALANCE));
         g_amortBankUSD = MathMax(0.0, g_amortBankUSD - spent);
         g_amortPaidDebt += spent;
         g_amortLotsCleared += shaved;
         g_lastActionLog = StringFormat("AMR SHAVE %.2fL ($%.0f)", shaved, spent);
         RefreshCashflowStats();
      }
      return;
   }

   // Case B: Two-sided hedged/locked -> cancel opposing pair via CloseBy (1 spread) or Partial!
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(vmin <= 0.0) vmin = 0.01;

   ulong tkB = 0, tkS = 0;
   double pplB = -1e18, pplS = -1e18;
   double volB = 0.0, volS = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      double np = GetSelectedPositionNetPnL();
      double ppl = (v > 0.0) ? (np / v) : -1e18;
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      {
         if(ppl > pplB) { pplB = ppl; tkB = tk; volB = v; }
      }
      else
      {
         if(ppl > pplS) { pplS = ppl; tkS = tk; volS = v; }
      }
   }
   if(tkB == 0 || tkS == 0) return;

   double pairCostPerLot = -(pplB + pplS);
   double maxPairVol = MathMin(volB, volS);
   if(maxPairVol < vmin) return;

   double closeVol = (pairCostPerLot <= 0.01)
                   ? maxPairVol
                   : NormalizeLot(MathMin(maxPairVol, g_amortBankUSD / pairCostPerLot));
   if(closeVol < vmin) return;

   double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
   bool ok = false;
   if(SupportsCloseBy() && maxPairVol <= closeVol + 1e-9)
   {
      if(g_trade.PositionCloseBy(tkB, tkS)) ok = true;
   }
   if(!ok)
   {
      bool okB = ClosePartialTicketBXQ(tkB, closeVol, "BXQ2|AMORT_PAY");
      bool okS = ClosePartialTicketBXQ(tkS, closeVol, "BXQ2|AMORT_PAY");
      ok = (okB || okS);
   }
   if(ok)
   {
      double paid = MathMax(0.0, balBefore - AccountInfoDouble(ACCOUNT_BALANCE));
      g_amortBankUSD = MathMax(0.0, g_amortBankUSD - paid);
      g_amortPaidDebt += paid;
      g_amortLotsCleared += closeVol;
      g_lastActionLog = StringFormat("AMORT PAY %.2fL ($%.0f)", closeVol, paid);
      SendTelegram(StringFormat("💸 <b>BXQ v2.7 DEBT AMORTIZED</b>\nCancelled pair: <code>%.2fL</code> (B+S)\nPaid from profit bank: <code>$%.2f</code> | Rem Bank: <code>$%.2f</code>",
                                closeVol, paid, g_amortBankUSD));
      RefreshCashflowStats();
   }
}

void ManageDebtAmortization(const BasketInfo &b)
{
   if(!InpEnableDebtAmort) return;
   ManageAmortBreakevenAndTrailing();
   HarvestAmortDealsAndRetireDebt(b);

   if(b.count == 0) return;
   datetime now = TimeCurrent();
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double ddTrigger = bal * (MathMax(0.20, InpAmortStartDDPct) / 100.0);
   bool needOffset = (b.count >= 2) || (b.floatingPnL <= -ddTrigger);
   if(!needOffset) return;
   if(g_inNewsWindow || g_brain.strategy == "DEFENSE" || g_brain.signalDir == "WAIT") return;
   if((now - g_amortLastEntry) < MathMax(15, InpEntryCooldownSec)) return;
   if(CountOpenAmortPositions() >= 1) return;

   int spr = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spr > InpMaxSpreadPts) return;

   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double fm = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(fm < eq * 0.25) return;

   double atr = MathMax(1.0, g_brain.atrM5);
   double slDist = MathMax(2.50, atr * 1.45);
   double tpDist = slDist * MathMax(1.10, InpAmortRR);

   double riskUSD = eq * (MathMax(0.05, InpAmortRiskPct) / 100.0);
   double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSz  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double lot = (tickVal > 0.0 && tickSz > 0.0) ? (riskUSD / ((slDist / tickSz) * tickVal)) : 0.05;
   lot = NormalizeLot(MathMin(lot, MathMax(0.05, InpMaxTotalLots * 0.20)));
   if(lot <= 0.0) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool isBuy = (g_brain.signalDir == "BUY");
   double sl  = NormalizeDouble(isBuy ? (ask - slDist) : (bid + slDist), _Digits);
   double tp  = NormalizeDouble(isBuy ? (ask + tpDist) : (bid - tpDist), _Digits);
   string cmt = SafeComment("BXQ2|AMORT|" + StringSubstr(g_brain.strategy, 0, 8));

   bool ok = isBuy ? g_amortTrade.Buy(lot, _Symbol, 0.0, sl, tp, cmt)
                   : g_amortTrade.Sell(lot, _Symbol, 0.0, sl, tp, cmt);
   if(ok)
   {
      g_amortLastEntry = now;
      g_lastActionLog = StringFormat("AMORT %s %.2fL BE/TSL", isBuy ? "B" : "S", lot);
      SendTelegram(StringFormat("⚙️ <b>BXQ v2.7 OFFSET SCALP %s</b> %.2fL\nSL: <code>%s</code> | TP: <code>%s</code> (Bank: $%.0f)",
                                isBuy ? "BUY" : "SELL", lot, DoubleToString(sl, _Digits), DoubleToString(tp, _Digits), g_amortBankUSD));
   }
}

bool CloseAllBXQ(string comment)
{
   bool allOk = true;
   for(int pass = 0; pass < 4; pass++)
   {
      int rem = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong tk = PositionGetTicket(i);
         if(!IsManagedPos(tk)) continue;
         rem++;
         if(!CloseTicketBXQ(tk, comment)) allOk = false;
      }
      if(rem == 0) return true;
      Sleep(200);
   }
   return allOk;
}

//+------------------------------------------------------------------+
//| Smart Partial Trim & Anti-Deadlock Drawdown Reducer (v2.5)       |
//+------------------------------------------------------------------+
struct PairOrder
{
   ulong  ticket;
   bool   isBuy;
   double openPx;
   double profit;      // net USD (profit + swap + comm)
   double lossPerLot;  // USD per 1.00 lot (negative for losers)
   double lots;
};

// Compute exact net PnL of the currently selected position without deprecated POSITION_COMMISSION
double GetSelectedPositionNetPnL()
{
   double net    = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   double posVol = PositionGetDouble(POSITION_VOLUME);
   long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
   if(posId <= 0 || posVol <= 0.0) return net;
   if(!HistorySelectByPosition((ulong)posId)) return net;

   double inVol = 0.0, inComm = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dealTk = HistoryDealGetTicket(i);
      if(dealTk == 0) continue;
      if(HistoryDealGetInteger(dealTk, DEAL_ENTRY) == DEAL_ENTRY_IN)
      {
         inVol  += HistoryDealGetDouble(dealTk, DEAL_VOLUME);
         inComm += HistoryDealGetDouble(dealTk, DEAL_COMMISSION);
      }
   }
   if(inVol > 0.0)
      net += inComm * MathMin(1.0, posVol / inVol);
   return net;
}

// Shave worst losing ticket(s) using a realized profit budget (e.g. from Hedge Harvest)
double ShaveWorstLoserWithBudget(double budgetUSD, bool targetIsBuy, string tag)
{
   if(budgetUSD <= 0.50) return 0.0;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(vmin <= 0.0) vmin = 0.01;

   PairOrder losers[64];
   int lCnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      bool isB = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(isB != targetIsBuy) continue;
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double netP = GetSelectedPositionNetPnL();
      if(vol < vmin || netP >= 0.0 || lCnt >= 64) continue;
      losers[lCnt].ticket     = tk;
      losers[lCnt].isBuy      = isB;
      losers[lCnt].openPx     = PositionGetDouble(POSITION_PRICE_OPEN);
      losers[lCnt].profit     = netP;
      losers[lCnt].lots       = vol;
      losers[lCnt].lossPerLot = netP / vol;
      lCnt++;
   }
   if(lCnt == 0) return 0.0;

   // Sort worst price distance first (most negative lossPerLot first)
   for(int i = 0; i < lCnt - 1; i++)
      for(int j = i + 1; j < lCnt; j++)
         if(losers[j].lossPerLot < losers[i].lossPerLot)
         { PairOrder tmp = losers[i]; losers[i] = losers[j]; losers[j] = tmp; }

   double remBudget = budgetUSD;
   double shavedLots = 0.0;
   string cmt = SafeComment("BXQ2|TRIM|" + tag);

   for(int i = 0; i < lCnt && remBudget > 0.50; i++)
   {
      double lossAbs = MathAbs(losers[i].profit);
      double lossPerL = MathAbs(losers[i].lossPerLot);
      if(lossPerL <= 0.01) continue;

      double canCloseLot = NormalizeLot(MathMin(losers[i].lots, remBudget / lossPerL));
      if(canCloseLot < vmin) continue;
      if(canCloseLot >= losers[i].lots - vmin + 1e-9 && lossAbs > remBudget)
      {
         canCloseLot = NormalizeLot(losers[i].lots - vmin);
         if(canCloseLot < vmin) continue;
      }

      double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
      if(ClosePartialTicketBXQ(losers[i].ticket, canCloseLot, cmt))
      {
         double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
         g_cycleRealizedPnL += realized;
         remBudget -= MathAbs(realized);
         shavedLots += canCloseLot;
         g_trimCount++;
      }
   }
   return NormalizeDouble(shavedLots, 2);
}

// Check if removing winIdx and shaving shaveVol off loseIdx worsens same-side avg price
bool SameSideTrimImprovesAvg(const PairOrder &allOrd[], int totalCnt, bool isBuySide,
                             ulong winTk, ulong loseTk, double loseShaveVol)
{
   double oldW = 0.0, oldL = 0.0;
   double newW = 0.0, newL = 0.0;
   for(int i = 0; i < totalCnt; i++)
   {
      if(allOrd[i].isBuy != isBuySide) continue;
      oldL += allOrd[i].lots;
      oldW += allOrd[i].lots * allOrd[i].openPx;

      double rem = allOrd[i].lots;
      if(allOrd[i].ticket == winTk) rem = 0.0;
      else if(allOrd[i].ticket == loseTk) rem = MathMax(0.0, rem - loseShaveVol);

      if(rem > 1e-6)
      {
         newL += rem;
         newW += rem * allOrd[i].openPx;
      }
   }
   if(oldL <= 1e-6) return false;
   if(newL <= 1e-6) return true; // cleared entire side!
   double oldAvg = oldW / oldL;
   double newAvg = newW / newL;
   return isBuySide ? (newAvg <= oldAvg + 0.05) : (newAvg >= oldAvg - 0.05);
}

bool ManageSmartOrderPairing(const BasketInfo &b)
{
   if(!InpEnableSmartPair) return false;
   if(b.count < MathMax(2, InpPairMinOrders)) return false;
   datetime now = TimeCurrent();
   if((now - g_lastPairClose) < 8) return false;

   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(vmin <= 0.0) vmin = 0.01;

   PairOrder allOrd[64], wins[64], losses[64];
   int aCount = 0, wCount = 0, lCount = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      double netP = GetSelectedPositionNetPnL();
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double op   = PositionGetDouble(POSITION_PRICE_OPEN);
      bool   isB  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);

      if(aCount < 64)
      {
         allOrd[aCount].ticket     = tk;
         allOrd[aCount].isBuy      = isB;
         allOrd[aCount].openPx     = op;
         allOrd[aCount].profit     = netP;
         allOrd[aCount].lots       = vol;
         allOrd[aCount].lossPerLot = (vol > 0.0) ? (netP / vol) : 0.0;
         aCount++;
      }

      if(netP > 0.0 && wCount < 64)
      {
         wins[wCount].ticket     = tk;
         wins[wCount].isBuy      = isB;
         wins[wCount].openPx     = op;
         wins[wCount].profit     = netP;
         wins[wCount].lots       = vol;
         wins[wCount].lossPerLot = (vol > 0.0) ? (netP / vol) : 0.0;
         wCount++;
      }
      else if(netP < 0.0 && lCount < 64)
      {
         losses[lCount].ticket     = tk;
         losses[lCount].isBuy      = isB;
         losses[lCount].openPx     = op;
         losses[lCount].profit     = netP;
         losses[lCount].lots       = vol;
         losses[lCount].lossPerLot = (vol > 0.0) ? (netP / vol) : 0.0;
         lCount++;
      }
   }
   if(wCount == 0 || lCount == 0) return false;

   // Sort Winners descending (largest profit first)
   for(int i = 0; i < wCount - 1; i++)
      for(int j = i + 1; j < wCount; j++)
         if(wins[j].profit > wins[i].profit) { PairOrder tmp = wins[i]; wins[i] = wins[j]; wins[j] = tmp; }

   // Sort Losers by WORST price distance / largest negative loss per lot first!
   for(int i = 0; i < lCount - 1; i++)
      for(int j = i + 1; j < lCount; j++)
         if(losses[j].lossPerLot < losses[i].lossPerLot) { PairOrder tmp = losses[i]; losses[i] = losses[j]; losses[j] = tmp; }

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double minNetProfit = MathMax(0.50, bal * (InpPairMinProfitPct / 100.0));

   // Priority 1: OPPOSITE-SIDE offset (hedged/locked) -> ALWAYS reduces totalLots & deadlock!
   // Priority 2: SAME-SIDE partial trim -> ONLY if remaining weighted average price does NOT worsen!
   for(int pass = 0; pass < 2; pass++)
   {
      bool needOpposite = (pass == 0);
      for(int w = 0; w < wCount; w++)
      {
         double winBudget = wins[w].profit - minNetProfit;
         if(winBudget <= 0.50) continue;

         for(int l = 0; l < lCount; l++)
         {
            bool isOpp = (wins[w].isBuy != losses[l].isBuy);
            if(needOpposite && !isOpp) continue;
            if(!needOpposite && isOpp) continue;

            double lossPerLotAbs = MathAbs(losses[l].lossPerLot);
            if(lossPerLotAbs <= 0.01) continue;

            double shaveVol = NormalizeLot(MathMin(losses[l].lots, winBudget / lossPerLotAbs));
            if(shaveVol < vmin) continue;
            // Don't accidentally trigger a full close that exceeds winBudget via dust rounding
            if(shaveVol >= losses[l].lots - vmin + 1e-9 && MathAbs(losses[l].profit) > winBudget)
            {
               shaveVol = NormalizeLot(losses[l].lots - vmin);
               if(shaveVol < vmin) continue;
            }

            if(!isOpp && !SameSideTrimImprovesAvg(allOrd, aCount, wins[w].isBuy, wins[w].ticket, losses[l].ticket, shaveVol))
               continue;

            double estNet = wins[w].profit - (lossPerLotAbs * shaveVol);
            if(estNet < minNetProfit) continue;

            string cmt = SafeComment(StringFormat("BXQ2|TRIM|%s|+%.1f", isOpp ? "OPP" : "SAME", estNet));
            double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
            bool okW = ClosePartialTicketBXQ(wins[w].ticket, wins[w].lots, cmt);
            if(!okW) continue;
            bool okL = ClosePartialTicketBXQ(losses[l].ticket, shaveVol, cmt);
            double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
            g_cycleRealizedPnL += realized;

            if(okL)
            {
               g_trimCount++;
               g_lastPairClose = now;
               g_lastActionLog = StringFormat("TRIM %s %.2fL (%+.2f)", isOpp ? "OPP" : "AVG", shaveVol, realized);
               SendTelegram(StringFormat("✂️ <b>BXQ v2.7 SMART TRIM (%s)</b>\nShaved: <code>%.2f lots</code> worst loser\nRealized Net: <b>%+.2f USD</b>",
                                         isOpp ? "HEDGE OFFSET" : "AVG IMPROVE", shaveVol, realized));
               Print("BXQ v2.7 SMART TRIM [", isOpp ? "OPP" : "SAME", "] shaved ", DoubleToString(shaveVol, 2), "L | Net=", DoubleToString(realized, 2));
               RefreshCashflowStats();
               return true;
            }
            else
            {
               // Winner closed cleanly; bank profit and refresh
               g_lastPairClose = now;
               g_lastActionLog = StringFormat("TRIM WIN (%+.2f)", realized);
               RefreshCashflowStats();
               return true;
            }
         }
      }
   }
   return false;
}

void StartNewCycle(const BasketInfo &b)
{
   ResetCycleState();
   g_inCycle       = true;
   g_cycleBaseBal  = AccountInfoDouble(ACCOUNT_BALANCE);
   g_cycleInitLot  = MathMax(0.01, b.totalLots);
   g_cycleStopEq   = (InpCycleStopLossPct > 0.0)
                   ? NormalizeDouble(g_cycleBaseBal * (1.0 - InpCycleStopLossPct / 100.0), 2)
                   : 0.0;
   double hDD      = g_inNewsWindow ? MathMin(InpHedgeDDPct, 5.0) : InpHedgeDDPct;
   g_cycleHedgeEq  = NormalizeDouble(g_cycleBaseBal * (1.0 - hDD / 100.0), 2);
   g_peakEquity    = AccountInfoDouble(ACCOUNT_EQUITY);

   // Reconstruct recovery state cleanly from live positions (restart / v2.4 migration safe!)
   int gridCnt = 0;
   bool hasHedge = false;
   datetime earliest = TimeCurrent();
   double hBuyLots = 0.0, hSellLots = 0.0, hBuyW = 0.0, hSellW = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      string cmt = PositionGetString(POSITION_COMMENT);
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
      if(ot > 0 && ot < earliest) earliest = ot;

      if(StringFind(cmt, "GRID_") >= 0) gridCnt++;
      if(IsHedgeComment(cmt))
      {
         hasHedge = true;
         double vol = PositionGetDouble(POSITION_VOLUME);
         double op  = PositionGetDouble(POSITION_PRICE_OPEN);
         if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         { hBuyLots += vol; hBuyW += vol * op; }
         else
         { hSellLots += vol; hSellW += vol * op; }
      }
   }

   g_cycleOpenTime = earliest;
   g_gridOpened    = MathMin(gridCnt, MathMax(1, InpGridMaxOrders));
   g_effGridLot    = NormalizeDouble(MathMax(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
                                     MathMin(0.50, (b.count == 1 ? b.totalLots : MathMax(0.01, b.totalLots / MathMax(1, b.count))))), 2);
   g_effGridStep   = ComputeProgressiveGridStep(g_gridOpened);
   g_effTrailEq    = ComputeCycleTrailUSD();

   bool isTwoSided = (b.buyLots > 0.0 && b.sellLots > 0.0);
   if(hasHedge || isTwoSided)
   {
      g_hedgeActive = true;
      if(hSellLots > hBuyLots && hSellLots > 0.0)
      {
         g_hedgeSide   = 1;
         g_hedgeOpenPx = hSellW / hSellLots;
         g_hedgeBestPx = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      }
      else if(hBuyLots > 0.0)
      {
         g_hedgeSide   = 0;
         g_hedgeOpenPx = hBuyW / hBuyLots;
         g_hedgeBestPx = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      }
      if(MathAbs(b.netLots) < MathMax(0.02, b.totalLots * 0.08))
      {
         g_lockedNeutral = true;
         g_lastActionLog = "DETECTED LOCK -> UNWIND ON";
      }
   }

   g_beTriggered   = (!isTwoSided && b.activeSL > 0.0 && b.lockedProfit >= 0.0);
   g_cycleTargetEq = NormalizeDouble(g_cycleBaseBal + ComputeEffectiveCycleTargetUSD(), 2);
}

// Track hedge leg PnL, harvest profit to shave worst loser, or cut on confirmed reversal
bool ManageHedgeUnwind(const BasketInfo &b)
{
   if(!g_hedgeActive || b.count == 0) return false;
   datetime now = TimeCurrent();

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);

   ulong  hTks[64];
   int    hCnt = 0;
   double hBuyLots = 0.0, hSellLots = 0.0;
   double hBuyW = 0.0, hSellW = 0.0;
   double hPnL = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      string cmt = PositionGetString(POSITION_COMMENT);
      if(!IsHedgeComment(cmt)) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double np  = GetSelectedPositionNetPnL();
      if(hCnt < 64) hTks[hCnt++] = tk;
      hPnL += np;
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      { hBuyLots += vol; hBuyW += vol * op; }
      else
      { hSellLots += vol; hSellW += vol * op; }
   }

   if(hCnt == 0)
   {
      g_hedgeActive = false;
      g_hedgeSide   = -1;
      g_hedgeOpenPx = 0.0;
      g_hedgeBestPx = 0.0;
      g_hedgeBestPnL = 0.0;
      return false;
   }

   // Don't dump entire hedge side if basket is currently Net≈0 locked (Lock-Breaker handles it!)
   bool isLocked = (b.buyLots > 0.0 && b.sellLots > 0.0 && MathAbs(b.netLots) < MathMax(0.02, b.totalLots * 0.08));
   if(isLocked)
   {
      g_lockedNeutral = true;
      return false;
   }

   bool hedgeIsSell = (hSellLots > hBuyLots);
   g_hedgeSide = hedgeIsSell ? 1 : 0;
   g_hedgeOpenPx = hedgeIsSell ? (hSellW / MathMax(0.01, hSellLots)) : (hBuyW / MathMax(0.01, hBuyLots));

   if(g_hedgeBestPx <= 0.0) g_hedgeBestPx = hedgeIsSell ? bid : ask;
   if(hedgeIsSell && bid < g_hedgeBestPx) g_hedgeBestPx = bid;
   if(!hedgeIsSell && ask > g_hedgeBestPx) g_hedgeBestPx = ask;
   if(hPnL > g_hedgeBestPnL) g_hedgeBestPnL = hPnL;

   double minHarvest = MathMax(2.0, bal * (InpPairMinProfitPct / 100.0));
   double pullbackTrig = MathMax(0.80, g_brain.atrM5 * 0.65);

   // A) HEDGE PROFIT HARVEST + PARTIAL SHAVE OF WORST MAIN-BASKET LOSER
   bool trailHarvest = (g_hedgeBestPnL >= MathMax(10.0, bal * 0.0020)) &&
                       ((hedgeIsSell && (ask - g_hedgeBestPx) >= pullbackTrig) ||
                        (!hedgeIsSell && (g_hedgeBestPx - bid) >= pullbackTrig));
   bool momHarvest   = (hPnL >= minHarvest) &&
                       ((hedgeIsSell && g_brain.dirM1 == "UP" && g_brain.rsiM1 >= 46.0) ||
                        (!hedgeIsSell && g_brain.dirM1 == "DN" && g_brain.rsiM1 <= 54.0));

   if(hPnL >= minHarvest && (trailHarvest || momHarvest))
   {
      double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
      int closed = 0;
      for(int i = 0; i < hCnt; i++)
         if(CloseTicketBXQ(hTks[i], "BXQ2|HDG_HARVEST")) closed++;
      if(closed > 0)
      {
         double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
         g_cycleRealizedPnL += realized;
         g_hedgeHarvestCnt++;
         g_hedgeActive  = false;
         g_hedgeSide    = -1;
         g_hedgeOpenPx  = 0.0;
         g_hedgeBestPx  = 0.0;
         g_hedgeBestPnL = 0.0;
         g_hedgeCooldown = now + 90;
         g_lastRecAction = now;

         // Use 85% of realized hedge profit to permanently shave worst losing main leg!
         double shaved = 0.0;
         if(realized > 1.0)
            shaved = ShaveWorstLoserWithBudget(realized * 0.85, hedgeIsSell, "HDG");

         g_lastActionLog = StringFormat("HDG HARVEST %+.2f | -%.2fL", realized, shaved);
         SendTelegram(StringFormat("🌾 <b>BXQ v2.7 HEDGE HARVEST</b>\nClosed Hedge: <b>%+.2f USD</b>\nShaved Worst Loser: <code>%.2f lots</code>",
                                   realized, shaved));
         RefreshCashflowStats();
         return true;
      }
   }

   // B) PROFIT-FUNDED HEDGE REVERSAL CUT (Zero blind whipsaw losses!)
   // Only cut a losing hedge if our realized Offset Profit Bank covers the cut
   if(g_lockBreakActive)
      return false;

   double adverseMove = hedgeIsSell ? (ask - g_hedgeOpenPx) : (g_hedgeOpenPx - bid);
   double cutDist     = MathMax(DEF_GRID_STEP_MIN, g_brain.atrM5 * 1.50);
   bool trendBackMain = hedgeIsSell
      ? (g_brain.dirM5 == "UP" && g_brain.dirM15 == "UP" && g_brain.rsiM5 >= 54.0)
      : (g_brain.dirM5 == "DN" && g_brain.dirM15 == "DN" && g_brain.rsiM5 <= 46.0);
   bool fundedByBank  = (hPnL < 0.0 && g_amortBankUSD >= MathAbs(hPnL) + 2.0);

   if(fundedByBank && adverseMove >= cutDist && trendBackMain && (now - g_lastRecAction) >= 20)
   {
      double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
      int closed = 0;
      for(int i = 0; i < hCnt; i++)
         if(CloseTicketBXQ(hTks[i], "BXQ2|HDG_BANKCUT")) closed++;
      if(closed > 0)
      {
         double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
         double cost = MathMax(0.0, -realized);
         g_amortBankUSD = MathMax(0.0, g_amortBankUSD - cost);
         g_amortPaidDebt += cost;
         g_cycleRealizedPnL += realized;
         g_hedgeCutCnt++;
         g_hedgeActive   = false;
         g_hedgeSide     = -1;
         g_hedgeOpenPx   = 0.0;
         g_hedgeBestPx   = 0.0;
         g_hedgeBestPnL  = 0.0;
         g_hedgeCooldown = now + 180;
         g_cycleHedgeEq  = NormalizeDouble(g_cycleHedgeEq - g_cycleBaseBal * 0.015, 2);
         g_lastRecAction = now;
         g_lastActionLog = StringFormat("BANK CUT HDG %.2f (0 LOSS)", realized);
         SendTelegram(StringFormat("🔄 <b>BXQ v2.7 PROFIT-FUNDED HEDGE CUT</b>\nCut Hedge: <code>%+.2f USD</code> (100%% paid by Offset Bank)\nMain basket freed!",
                                   realized));
         RefreshCashflowStats();
         return true;
      }
   }

   return false;
}

// Active Lock-Breaker: escapes ANY Net=0 deadlock (including legacy v2.4 locked positions!)
bool ManageLockBreaker(const BasketInfo &b)
{
   if(!InpEnableLockBreaker) return false;
   bool isLocked = (b.buyLots > 0.0 && b.sellLots > 0.0 && MathAbs(b.netLots) < MathMax(0.02, b.totalLots * 0.08));
   if(!isLocked)
   {
      g_lockedNeutral = false;
      return false;
   }

   g_lockedNeutral = true;
   datetime now = TimeCurrent();
   if(g_inNewsWindow) return false;
   if((now - g_lastLockBreakTs) < 120) return false;

   // Step 1: Wait for a clean M5/M15 directional wave (not dead chop!)
   if(g_brain.adxM5 < 20.0 || g_brain.dirM5 != g_brain.dirM15) return false;

   // If UP trend -> release small slice of SELL so BUY rides the wave up (and vice-versa)
   bool releaseSell = (g_brain.dirM5 == "UP" && g_brain.dirM1 == "UP");
   bool releaseBuy  = (g_brain.dirM5 == "DN" && g_brain.dirM1 == "DN");
   if(!releaseSell && !releaseBuy) return false;

   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(vmin <= 0.0) vmin = 0.01;
   double sideLots = releaseSell ? b.sellLots : b.buyLots;
   double unlockLot = NormalizeLot(MathMax(vmin, MathMin(sideLots, b.totalLots * 0.12)));
   if(unlockLot < vmin) return false;

   // Pick the SMALLEST-loss (or highest-profit) order on the side we are releasing!
   ulong  bestTk = 0;
   double bestPnLPerLot = -1e18;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      bool isB = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(releaseSell && isB) continue;
      if(releaseBuy && !isB) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      double np  = GetSelectedPositionNetPnL();
      double ppl = (vol > 0.0) ? (np / vol) : -1e18;
      if(ppl > bestPnLPerLot) { bestPnLPerLot = ppl; bestTk = tk; }
   }
   if(bestTk == 0 || !PositionSelectByTicket(bestTk)) return false;

   double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
   string cmt = SafeComment(StringFormat("BXQ2|UNLK_%s#%d", releaseSell ? "S" : "B", g_lockBreakTries + 1));
   if(ClosePartialTicketBXQ(bestTk, unlockLot, cmt))
   {
      double realized = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;
      g_cycleRealizedPnL += realized;
      g_lockBreakActive = true;
      g_lockedNeutral   = false;
      g_lockBreakTries++;
      g_lastLockBreakTs = now;
      g_lastRecAction   = now;
      g_lastActionLog   = StringFormat("LOCK-BRK %s %.2fL (%+.1f)", releaseSell ? "S" : "B", unlockLot, realized);
      SendTelegram(StringFormat("🔓 <b>BXQ v2.7 LOCK-BREAKER #%d</b>\nReleased %s <code>%.2f lots</code> (%+.2f USD)\nTrend: <code>%s</code> ADX %.1f",
                                g_lockBreakTries, releaseSell ? "SELL" : "BUY", unlockLot, realized, g_brain.dirM5, g_brain.adxM5));
      RefreshCashflowStats();
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Main Autonomous Scalping + BE/TSL + Anti-Deadlock Recovery (v2.5)|
//+------------------------------------------------------------------+
void ProcessBXQ()
{
   datetime now = TimeCurrent();
   CheckDailyQuotaReset();

   if((now - g_lastNewsCheck) >= 60)  { UpdateNewsFilter();     g_lastNewsCheck = now; }
   if((now - g_lastCfRefresh) >= 10)  { RefreshCashflowStats(); g_lastCfRefresh = now; }
   if((now - g_lastBrainTick) >= 2)   { AnalyzeMarketBrain();   g_lastBrainTick = now; }

   BasketInfo b = InspectBasket();
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double ml  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   int    spr = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

   double maxLossUSD   = bal * (InpMaxDailyLossPct / 100.0);
   double dailyGoalUSD = ComputeDailyGoalUSD();
   bool dailyLossHit   = (g_cf.todayPnL <= -maxLossUSD && maxLossUSD > 0);
   bool dailyGoalHit   = (InpStopAtDailyGoal && dailyGoalUSD > 0 && g_cf.todayPnL >= dailyGoalUSD);

   if(!g_isTester && InpEnableAI && CountKeys() > 0 && (now - g_lastAICall) >= InpAIIntervalSec && !g_inNewsWindow)
      QueryGeminiBrain(b.count == 0 ? "SCAN_ENTRY" : "MONITOR_CYCLE", b);

   //=== CASE 1: FLAT — HUNT NEXT CASHFLOW SCALP ===
   if(b.count == 0)
   {
      ManageDebtAmortization(b); // keep trailing/harvesting any open offset scalp even after main closes
      if(g_inCycle)
      {
         double closedNet = bal - g_cycleBaseBal;
         g_lastActionLog = StringFormat("CYCLE CLOSED %+.2f USD", closedNet);
         ResetCycleState();
         g_lastCycleClose = now;
         RefreshCashflowStats();
      }

      if(!g_runtimeAutoOn || !InpAutoTrading || g_inNewsWindow || dailyLossHit || dailyGoalHit) return;
      if(now < g_slCooldownUntil) return;
      if((now - g_lastCycleClose) < InpEntryCooldownSec) return;
      if(spr > InpMaxSpreadPts) return;
      if(g_brain.strategy == "DEFENSE" || g_brain.signalDir == "WAIT") return;

      if(!g_isTester && InpAIMode == AI_STRICT_GATE && InpEnableAI && CountKeys() > 0)
      {
         if(g_aiBias != g_brain.signalDir || g_aiConf < InpAIMinConfidence) return;
      }
      if(!g_isTester && InpAIMode == AI_ADVISORY_FREE && g_aiConf >= 80 &&
         ((g_brain.signalDir == "BUY" && g_aiBias == "SELL") || (g_brain.signalDir == "SELL" && g_aiBias == "BUY")))
         return;

      double entryLot = ComputeEntryLot();
      bool isBuy = (g_brain.signalDir == "BUY");
      string cmt = SafeComment("BXQ2|" + g_brain.strategy + "|" + g_brain.execTF);
      if(OpenBXQOrder(isBuy, entryLot, cmt))
      {
         SendTelegram(StringFormat("⚡ <b>BXQ v2.7 SCALP %s</b> %.2f <code>%s</code> @ %.3f\nStrategy: <code>%s</code> (%s)\nSL Profile: <code>%s</code>",
                                   isBuy ? "BUY" : "SELL", entryLot, _Symbol, isBuy ? ask : bid,
                                   g_brain.strategy, g_brain.execTF, g_slProf.profileName));
      }
      return;
   }

   //=== CASE 2: ACTIVE CYCLE DETECTED ===
   if(!g_inCycle)
      StartNewCycle(b);

   // Keep dynamic recovery target & grid step up-to-date every tick
   bool allowGridMode = (InpRecoveryMode != REC_CLEAN_SL);
   g_effGridOn     = allowGridMode && InpEnableGrid && !g_inNewsWindow && (g_brain.strategy != "DEFENSE");
   g_effGridStep   = ComputeProgressiveGridStep(g_gridOpened);
   g_cycleTargetEq = NormalizeDouble(g_cycleBaseBal + ComputeEffectiveCycleTargetUSD(), 2);
   double baseTrail = ComputeCycleTrailUSD();
   bool inRecoveryState = (g_gridOpened >= 2 || g_hedgeActive || g_lockedNeutral || g_lockBreakActive || g_trimCount > 0);
   g_effTrailEq    = inRecoveryState ? 0.0 : ((g_brain.regime == "STRONG_TREND" && baseTrail > 0.0) ? MathMax(baseTrail, 12.0) : baseTrail);

   //=== CASE 2A: HARD CYCLE STOP-LOSS (GUARANTEED FINITE WORST-CASE, NO DEADLOCK!) ===
   if(g_cycleStopEq > 0.0 && eq <= g_cycleStopEq)
   {
      double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
      CloseAllBXQ("BXQ2|CYCLE_SL");
      CloseAllAmortPositions("BXQ2|CYCLE_SL");
      double finalBal = AccountInfoDouble(ACCOUNT_BALANCE);
      double net = finalBal - g_cycleBaseBal;
      double legLoss = finalBal - balBefore;
      g_slCooldownUntil = now + MathMax(0, InpSLCooldownMin) * 60;
      g_lastActionLog = StringFormat("CYCLE SL %+.2f (CD %dm)", net, InpSLCooldownMin);
      SendTelegram(StringFormat("🛑 <b>BXQ v2.7 HARD CYCLE SL</b>\nCycle Net: <b>%+.2f USD</b> (Cut: %+.2f)\nBalance: <code>$%.2f</code> | Pause: <code>%dm</code>",
                                net, legLoss, finalBal, InpSLCooldownMin));
      Print("BXQ v2.7 HARD CYCLE SL net=", DoubleToString(net, 2), " cooldown=", InpSLCooldownMin, "m");
      ResetCycleState();
      g_lastCycleClose = now;
      RefreshCashflowStats();
      return;
   }

   //=== CASE 2B: LAYER 4 DEBT-AMORTIZATION MICRO-SCALP & PAIR CANCELLATION ===
   ManageDebtAmortization(b);
   b = InspectBasket();
   if(b.count == 0) { ResetCycleState(); g_lastCycleClose = now; return; }

   //=== CASE 2C: LAYER 3 SWING-EXTREME ASYMMETRIC UNWIND ===
   if(ManageSwingExtremeUnwind(b))
   {
      b = InspectBasket();
      if(b.count == 0) { ResetCycleState(); g_lastCycleClose = now; return; }
   }

   // Skip aggressive Lock-Breaker / Hedge-Cut while a Swing-Unwind wave is active
   if(!g_unwindActive)
   {
      //=== CASE 2D: ACTIVE LOCK-BREAKER (FALLBACK WHEN SWING UNWIND OFF) ===
      if(!InpEnableSwingUnwind && ManageLockBreaker(b))
      {
         b = InspectBasket();
         if(b.count == 0) { ResetCycleState(); g_lastCycleClose = now; return; }
      }

      //=== CASE 2E: SMART PARTIAL TRIM (OPPOSITE OFFSET + AVG-SAFE SAME-SIDE) ===
      if(ManageSmartOrderPairing(b))
      {
         b = InspectBasket();
         if(b.count == 0) { ResetCycleState(); g_lastCycleClose = now; return; }
      }

      //=== CASE 2F: HEDGE PROFIT HARVEST & REVERSAL CUT ===
      if(ManageHedgeUnwind(b))
      {
         b = InspectBasket();
         if(b.count == 0) { ResetCycleState(); g_lastCycleClose = now; return; }
      }
   }

   //=== CASE 2E: AUTO-ADAPTIVE BREAKEVEN & BROKER TRAILING STOP ===
   ManageBreakevenAndTrailing(b);
   b = InspectBasket();

   //=== CASE 2F: TIME-BASED NEAR-BE ESCAPE (PREVENTS STAGNANT OVERNIGHT BASKETS) ===
   if(InpMaxCycleHours > 0 && g_cycleOpenTime > 0 && b.count > 1 &&
      (now - g_cycleOpenTime) >= (InpMaxCycleHours * 3600) &&
      eq >= g_cycleBaseBal * (1.0 - 0.002))
   {
      CloseAllBXQ("BXQ2|TIME_ESCAPE");
      double finalBal = AccountInfoDouble(ACCOUNT_BALANCE);
      double net = finalBal - g_cycleBaseBal;
      g_lastActionLog = StringFormat("TIME ESCAPE %+.2f USD", net);
      SendTelegram(StringFormat("⏱️ <b>BXQ v2.7 TIME ESCAPE</b>\nCycle Net: <b>%+.2f USD</b> after %dh\nBalance: <code>$%.2f</code>",
                                net, InpMaxCycleHours, finalBal));
      ResetCycleState();
      g_lastCycleClose = now;
      RefreshCashflowStats();
      return;
   }

   //=== CASE 3: CASHFLOW TAKE PROFIT + FAST RECOVERY ESCAPE ===
   bool tslRidingSingle = (InpLetTSLRideSingle && InpEnableAutoTSL && b.count == 1 && g_tslTriggered && b.lockedProfit > 0.0);

   if(!tslRidingSingle && eq >= g_cycleTargetEq)
   {
      if(g_effTrailEq <= 0.0)
      {
         string tag = inRecoveryState ? "REC_EXIT" : "CASHFLOW";
         string cmt = SafeComment(StringFormat("BXQ2|%s|+%.0f", tag, ComputeEffectiveCycleTargetUSD()));
         CloseAllBXQ(cmt);
         double finalBal = AccountInfoDouble(ACCOUNT_BALANCE);
         double net = finalBal - g_cycleBaseBal;
         g_lastActionLog = StringFormat("%s %+.2f USD", tag, net);
         SendTelegram(StringFormat("💰 <b>BXQ v2.7 %s</b>\nCycle: <b>%+.2f USD</b>\nBalance: <code>$%.2f</code>", tag, net, finalBal));
         ResetCycleState();
         g_lastCycleClose = now;
         RefreshCashflowStats();
         return;
      }
      else
      {
         if(!g_trailingActive)
         {
            g_trailingActive = true;
            g_peakEquity     = eq;
            g_lastActionLog  = StringFormat("EQ TRAIL ARMED @ $%.2f", eq);
         }
         else if(eq > g_peakEquity)
         {
            g_peakEquity = eq;
         }
      }
   }

   if(!tslRidingSingle && g_trailingActive)
   {
      double stopEq = MathMax(g_cycleTargetEq, g_peakEquity - g_effTrailEq);
      if(eq <= stopEq)
      {
         CloseAllBXQ("BXQ2|TRAIL_CF_CLOSE");
         double finalBal = AccountInfoDouble(ACCOUNT_BALANCE);
         double net = finalBal - g_cycleBaseBal;
         g_lastActionLog = StringFormat("TRAIL CASHFLOW %+.2f USD", net);
         SendTelegram(StringFormat("💰 <b>BXQ v2.7 TRAIL CASHFLOW</b>\nCycle: <b>%+.2f USD</b> (Peak $%.2f)\nBalance: <code>$%.2f</code>",
                                   net, g_peakEquity, finalBal));
         ResetCycleState();
         g_lastCycleClose = now;
         RefreshCashflowStats();
         return;
      }
   }

   //=== CASE 4: ANTI-DEADLOCK RECOVERY ACTIONS ===
   if(g_lockedNeutral || g_lockBreakActive || g_unwindActive || g_trailingActive || g_beTriggered || (now - g_lastRecAction) < 12)
      return;
   if(InpRecoveryMode == REC_CLEAN_SL)
      return;

   // 4A) PARTIAL PROTECTIVE HEDGE (NON-LOCKING, CAPPED RATIO, HEADROOM-SAFE)
   if(InpEnableHedge && !g_hedgeActive && now >= g_hedgeCooldown &&
      eq <= g_cycleHedgeEq && MathAbs(b.netLots) >= 0.01 &&
      (ml == 0.0 || ml >= InpMinMarginLevel))
   {
      double ratioCap = (InpRecoveryMode == REC_HEDGE_UNWIND) ? 1.00 : 0.70;
      double hRatio   = MathMax(0.10, MathMin(ratioCap, InpHedgeRatio));
      double avail    = MathMax(0.0, InpMaxTotalLots - b.totalLots);
      double hVol     = NormalizeLot(MathMin(MathAbs(b.netLots) * hRatio, avail));

      bool openSell   = (b.netLots > 0);
      // Confirm adverse momentum OR emergency DD (+2% beyond trigger) so we don't hedge exact bottom wick!
      double emergencyHedgeEq = g_cycleHedgeEq - g_cycleBaseBal * 0.02;
      bool momConfirm = openSell
         ? ((g_brain.dirM1 == "DN" || g_brain.dirM5 == "DN") && g_brain.rsiM1 > 22.0)
         : ((g_brain.dirM1 == "UP" || g_brain.dirM5 == "UP") && g_brain.rsiM1 < 78.0);

      if(hVol >= 0.01 && (momConfirm || eq <= emergencyHedgeEq))
      {
         string cmt = SafeComment((openSell ? "BXQ2|HEDGE_S|" : "BXQ2|HEDGE_B|") + StringSubstr(g_brain.regime, 0, 7));
         if(OpenBXQOrder(!openSell, hVol, cmt))
         {
            g_hedgeActive  = true;
            g_hedgeSide    = openSell ? 1 : 0;
            g_hedgeOpenPx  = openSell ? bid : ask;
            g_hedgeBestPx  = g_hedgeOpenPx;
            g_hedgeBestPnL = 0.0;
            g_lastRecAction = now;
            SendTelegram(StringFormat("🛡️ <b>BXQ v2.7 PARTIAL HEDGE %s</b> %.2f (%.0f%%) @ %.3f\nEq: $%.2f",
                                      openSell ? "SELL" : "BUY", hVol, hRatio * 100.0, g_hedgeOpenPx, eq));
            return;
         }
      }
   }

   // 4B) SMART PROGRESSIVE ATR GRID + ANTI-KNIFE M1 TURN CONFIRMATION
   double maxGridTotal = (InpEnableHedge && InpRecoveryMode != REC_CLEAN_SL)
                       ? NormalizeDouble(InpMaxTotalLots * 0.65, 2)
                       : InpMaxTotalLots;
   if(g_effGridOn && !g_hedgeActive && g_gridOpened < InpGridMaxOrders &&
      b.totalLots < maxGridTotal && (ml == 0.0 || ml >= InpMinMarginLevel))
   {
      // Skip extreme spike candle to avoid catching a crash
      double m5Range = iHigh(_Symbol, PERIOD_M5, 0) - iLow(_Symbol, PERIOD_M5, 0);
      if(g_brain.atrM5 > 0.0 && m5Range >= 2.2 * g_brain.atrM5)
         return;

      double rsi1_0 = Buf(g_hRsi_M1, 0, 0), rsi1_1 = Buf(g_hRsi_M1, 0, 1);
      double stK1   = Buf(g_hStoch_M1, 0, 0), stD1 = Buf(g_hStoch_M1, 1, 0);
      double c1_0   = iClose(_Symbol, PERIOD_M1, 0), o1_0 = iOpen(_Symbol, PERIOD_M1, 0);
      double c1_1   = iClose(_Symbol, PERIOD_M1, 1), o1_1 = iOpen(_Symbol, PERIOD_M1, 1);

      bool bullTurn = !InpGridRequireTurn || (c1_0 > o1_0) || (c1_1 > o1_1) ||
                      (rsi1_0 > rsi1_1 && rsi1_1 <= 36.0) || (stK1 > stD1 && stK1 <= 35.0);
      bool bearTurn = !InpGridRequireTurn || (c1_0 < o1_0) || (c1_1 < o1_1) ||
                      (rsi1_0 < rsi1_1 && rsi1_1 >= 64.0) || (stK1 < stD1 && stK1 >= 65.0);

      double nextLot = NormalizeLot(MathMin(g_effGridLot * MathPow(MathMax(1.0, InpGridLotMult), g_gridOpened),
                                            maxGridTotal - b.totalLots));
      if(nextLot >= 0.01)
      {
         if(b.netLots > 0 && b.lowestBuy > 0 && ask <= (b.lowestBuy - g_effGridStep) && bullTurn)
         {
            string cmt = SafeComment(StringFormat("BXQ2|GRID_B#%d|%s", g_gridOpened + 1, StringSubstr(g_brain.strategy, 0, 6)));
            if(OpenBXQOrder(true, nextLot, cmt))
            {
               g_gridOpened++;
               g_effGridStep = ComputeProgressiveGridStep(g_gridOpened);
               g_lastRecAction = now;
               SendTelegram(StringFormat("➕ <b>BXQ v2.7 GRID BUY #%d</b> %.2f @ %.3f (next step %.2f)",
                                         g_gridOpened, nextLot, ask, g_effGridStep));
               return;
            }
         }
         else if(b.netLots < 0 && b.highestSell > 0 && bid >= (b.highestSell + g_effGridStep) && bearTurn)
         {
            string cmt = SafeComment(StringFormat("BXQ2|GRID_S#%d|%s", g_gridOpened + 1, StringSubstr(g_brain.strategy, 0, 6)));
            if(OpenBXQOrder(false, nextLot, cmt))
            {
               g_gridOpened++;
               g_effGridStep = ComputeProgressiveGridStep(g_gridOpened);
               g_lastRecAction = now;
               SendTelegram(StringFormat("➕ <b>BXQ v2.7 GRID SELL #%d</b> %.2f @ %.3f (next step %.2f)",
                                         g_gridOpened, nextLot, bid, g_effGridStep));
               return;
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| PRO DASHBOARD UI HELPERS                                         |
//+------------------------------------------------------------------+
void Rect(string name, int x, int y, int w, int h, color bg, color bdr)
{
   string o = PFX + name;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, o, OBJPROP_COLOR, bdr);
   ObjectSetInteger(0, o, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
}

void Lbl(string name, int x, int y, string txt, color clr, int fs = 0)
{
   string o = PFX + name;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, fs > 0 ? fs : UI_FONT_SIZE);
   ObjectSetInteger(0, o, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
}

void Btn(string name, int x, int y, int w, int h, string txt, color bg, color fg)
{
   string o = PFX + name;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, h);
   ObjectSetString(0, o, OBJPROP_TEXT, txt);
   ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, o, OBJPROP_FONTSIZE, UI_FONT_SIZE);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, o, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, o, OBJPROP_BORDER_COLOR, C'70,85,110');
   ObjectSetInteger(0, o, OBJPROP_STATE, false);
}

void HLine(string name, double px, color clr, ENUM_LINE_STYLE st, string tip)
{
   string o = PFX + "LN_" + name;
   if(!InpShowLines || px <= 0.0) { if(ObjectFind(0, o) >= 0) ObjectDelete(0, o); return; }
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_HLINE, 0, 0, px);
   ObjectSetDouble(0, o, OBJPROP_PRICE, px);
   ObjectSetInteger(0, o, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, o, OBJPROP_STYLE, st);
   ObjectSetString(0, o, OBJPROP_TOOLTIP, tip);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| RENDER PRO 2-COLUMN DASHBOARD ("BXQ_V.2.6")                      |
//+------------------------------------------------------------------+
void UpdateDashboard(const BasketInfo &b)
{
   if(!g_isVisual) return;
   if(g_isTester)
   {
      datetime nowSim = TimeCurrent();
      if((nowSim - g_lastDashDraw) < 2) return;
      g_lastDashDraw = nowSim;
   }
   color cBg     = C'13,17,24';
   color cCard   = C'19,25,36';
   color cHdr    = C'22,34,54';
   color cBorder = C'46,60,84';
   color cText   = C'230,236,245';
   color cMuted  = C'136,152,176';
   color cCyan   = C'72,196,255';
   color cGold   = C'245,196,60';
   color cGreen  = C'46,204,113';
   color cRed    = C'235,87,87';

   int x = UI_CORNER_X, y = UI_CORNER_Y;
   int totalW = 690, totalH = 462;
   int colW = 331, col1X = x + 10, col2X = x + 349;
   int rh = 16;

   Rect("MAIN_BG", x, y, totalW, totalH, cBg, cBorder);
   Rect("HDR_BG",  x, y, totalW, 32, cHdr, cBorder);
   Lbl("BRAND", x + 12, y + 6, "BXQ v2.7 // ZERO-LOSS VELOCITY RECOVERY & AI", cGold, UI_FONT_SIZE + 1);

   string modeState = !g_runtimeAutoOn ? "PAUSED"
                    : (TimeCurrent() < g_slCooldownUntil ? "SL COOLDOWN"
                    : (g_unwindActive ? "SWING UNWIND"
                    : (g_lockedNeutral ? "LOCK-AMORT"
                    : (g_lockBreakActive ? "UNWINDING"
                    : (g_hedgeActive ? "HEDGE UNWIND"
                    : (g_tslTriggered ? "TSL RIDING"
                    : (g_beTriggered ? "BE LOCKED"
                    : (g_trailingActive ? "EQ TRAIL"
                    : (g_inCycle ? "IN CYCLE"
                    : (g_inNewsWindow ? "NEWS WAIT" : "SCANNING"))))))))));
   color stClr = (!g_runtimeAutoOn || TimeCurrent() < g_slCooldownUntil) ? cRed
               : ((g_unwindActive || g_lockedNeutral || g_lockBreakActive || g_hedgeActive) ? cGold
               : ((g_tslTriggered || g_beTriggered) ? cGreen : (g_inCycle ? cGold : (g_inNewsWindow ? cRed : cGreen))));
   Lbl("SESS_ST", x + totalW - 220, y + 8, StringFormat("%s | [%s]", GetMarketSession(), modeState), stClr, UI_FONT_SIZE);

   //================== LEFT COLUMN ==================//
   int ly = y + 40;
   Rect("CARD_L1", col1X, ly, colW, 118, cCard, cBorder);
   int lx = col1X + 8, lv = col1X + 122;
   Lbl("H_ACC", lx, ly + 5, "ACCOUNT STATUS (" + _Symbol + ")", cCyan);
   int cy = ly + 23;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double pnl = AccountInfoDouble(ACCOUNT_PROFIT);
   double ml  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   double fm  = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   int    spr = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

   Lbl("L_BE", lx, cy, "Balance / Eq:", cMuted);
   Lbl("V_BE", lv, cy, StringFormat("$%.2f / $%.2f", bal, eq), cText); cy += rh;

   Lbl("L_PL", lx, cy, "Float PnL:", cMuted);
   Lbl("V_PL", lv, cy, StringFormat("%+.2f USD (ML %.0f%%)", pnl, ml), pnl >= 0 ? cGreen : cRed); cy += rh;

   Lbl("L_FM", lx, cy, "Free Margin:", cMuted);
   Lbl("V_FM", lv, cy, StringFormat("$%.2f | Spr: %d pts", fm, spr), spr <= InpMaxSpreadPts ? cText : cRed); cy += rh;

   Lbl("L_LT", lx, cy, "BUY/SELL/NET:", cMuted);
   Lbl("V_LT", lv, cy, StringFormat("%.2f / %.2f / %+.2f (%d)", b.buyLots, b.sellLots, b.netLots, b.count), cText); cy += rh;

   Lbl("L_AV", lx, cy, "Avg Price:", cMuted);
   Lbl("V_AV", lv, cy, StringFormat("B:%s  S:%s",
      b.avgBuy > 0 ? DoubleToString(b.avgBuy, _Digits) : "-",
      b.avgSell > 0 ? DoubleToString(b.avgSell, _Digits) : "-"), cText);

   // Card L2: Daily Cashflow
   ly += 124;
   Rect("CARD_L2", col1X, ly, colW, 92, cCard, cBorder);
   Lbl("H_CF", lx, ly + 5, "DAILY CASHFLOW ENGINE", cGold);
   cy = ly + 23;

   double dailyGoalUSD = ComputeDailyGoalUSD();
   double cfPct = (dailyGoalUSD > 0) ? (100.0 * g_cf.todayPnL / dailyGoalUSD) : 0.0;
   Lbl("L_CF1", lx, cy, "Today Cashflow:", cMuted);
   Lbl("V_CF1", lv, cy, StringFormat("%+.2f / $%.0f (%.0f%%)", g_cf.todayPnL, dailyGoalUSD, cfPct), g_cf.todayPnL >= 0 ? cGreen : cRed); cy += rh;

   Lbl("L_CF2", lx, cy, "Goal Progress:", cMuted);
   Lbl("V_CF2", lv, cy, MakeBar(cfPct, 16) + StringFormat(" %.0f%%", MathMax(0.0, MathMin(100.0, cfPct))), cfPct >= 100.0 ? cGold : cGreen); cy += rh;

   Lbl("L_CF3", lx, cy, "WinRate / PF:", cMuted);
   Lbl("V_CF3", lv, cy, StringFormat("%.1f%% (%dW/%dL) | PF %.2f", g_cf.winRate, g_cf.todayWins, g_cf.todayLosses, g_cf.profitFactor), cText); cy += rh;

   Lbl("L_CF4", lx, cy, "Cycle Target:", cMuted);
   Lbl("V_CF4", lv, cy, StringFormat("+$%.0f (%.2f%%) | EqTrl $%.0f | Lot %.2f", ComputeCycleTargetUSD(), InpCycleTargetPct, g_effTrailEq, ComputeEntryLot()), cMuted);

   // Card L3: Auto Breakeven, Trailing Stop & Recovery Net
   ly += 98;
   Rect("CARD_L3", col1X, ly, colW, 152, cCard, cBorder);
   Lbl("H_RC", lx, ly + 5, "AUTO BREAKEVEN / TRAILING STOP & NET", cCyan);
   cy = ly + 23;

   Lbl("L_SL1", lx, cy, "SL Profile:", cMuted);
   Lbl("V_SL1", lv, cy, StringFormat("%s | BE:%.2f TSL:%.2f", g_slProf.profileName, g_slProf.beTrigDist, g_slProf.tslTrailDist), cGold); cy += rh;

   string beTslTxt = g_tslTriggered ? StringFormat("TSL ACTIVE @ %s", DoubleToString(b.activeSL, _Digits))
                   : (g_beTriggered ? StringFormat("BE LOCKED @ %s", DoubleToString(b.activeSL, _Digits))
                   : StringFormat("ARM BE:+%.2f | TSL:+%.2f", g_slProf.beTrigDist, g_slProf.tslStartDist));
   Lbl("L_SL2", lx, cy, "BE / TSL State:", cMuted);
   Lbl("V_SL2", lv, cy, beTslTxt, (g_tslTriggered || g_beTriggered) ? cGreen : cText); cy += rh;

   Lbl("L_SL3", lx, cy, "Locked Profit:", cMuted);
   Lbl("V_SL3", lv, cy, b.activeSL > 0.0 ? StringFormat("%+.2f USD (SL %s)", b.lockedProfit, DoubleToString(b.activeSL, _Digits)) : "None yet (waiting move)",
       b.lockedProfit > 0.0 ? cGreen : cMuted); cy += rh;

   double needEq = g_inCycle ? (g_cycleTargetEq - eq) : 0.0;
   Lbl("L_TG", lx, cy, "Target / Need:", cMuted);
   Lbl("V_TG", lv, cy, g_inCycle ? StringFormat("$%.2f | Need %+.2f", g_cycleTargetEq, needEq) : "Waiting next scalp...", (g_inCycle && needEq <= 0) ? cGreen : cText); cy += rh;

   double nextG = 0.0;
   if(g_inCycle && g_effGridOn && !g_hedgeActive && g_gridOpened < InpGridMaxOrders)
   {
      if(b.netLots > 0 && b.lowestBuy > 0)        nextG = b.lowestBuy - g_effGridStep;
      else if(b.netLots < 0 && b.highestSell > 0) nextG = b.highestSell + g_effGridStep;
   }
   double dispStopEq = g_inCycle ? g_cycleStopEq : (InpCycleStopLossPct > 0 ? NormalizeDouble(bal * (1.0 - InpCycleStopLossPct / 100.0), 2) : 0.0);
   Lbl("L_GD", lx, cy, "Grid / SL Cap:", cMuted);
   Lbl("V_GD", lv, cy, StringFormat("%s %d/%d @ %s | SL %s", g_effGridOn ? "ON" : "OFF", g_gridOpened, InpGridMaxOrders, nextG > 0 ? DoubleToString(nextG, _Digits) : "-", dispStopEq > 0 ? StringFormat("$%.0f", dispStopEq) : "OFF"), g_effGridOn ? cGreen : cMuted); cy += rh;

   Lbl("L_HD", lx, cy, "Amort / Unwind:", cMuted);
   Lbl("V_HD", lv, cy, StringFormat("Bk:$%.0f Clr:%.2fL | U:%dW/%dS +$%.0f", g_amortBankUSD, g_amortLotsCleared, g_unwindWins, g_unwindStops, g_unwindErasedUSD), (g_unwindActive || g_amortBankUSD > 0 || g_lockedNeutral) ? cGold : cText); cy += rh;

   Lbl("L_AC", lx, cy, "Last Action:", cMuted);
   Lbl("V_AC", lv, cy, StringSubstr(g_lastActionLog, 0, 27), cGold);

   //================== RIGHT COLUMN ==================//
   int ry = y + 40;
   Rect("CARD_R1", col2X, ry, colW, 138, cCard, cBorder);
   int rx = col2X + 8, rv = col2X + 118;
   Lbl("H_BR", rx, ry + 5, "MULTI-TF STRATEGY MATRIX (AUTO TF)", cCyan);
   cy = ry + 23;

   Lbl("L_TF", rx, cy, "MTF Matrix:", cMuted);
   Lbl("V_TF", rv, cy, StringFormat("M1:%s M5:%s M15:%s H1:%s", g_brain.dirM1, g_brain.dirM5, g_brain.dirM15, g_brain.dirH1), cText); cy += rh;

   Lbl("L_RG", rx, cy, "Regime/ExecTF:", cMuted);
   Lbl("V_RG", rv, cy, StringFormat("%s [%s]", g_brain.regime, g_brain.execTF), g_brain.strategy == "DEFENSE" ? cRed : cGold); cy += rh;

   Lbl("L_ST", rx, cy, "Active Strat:", cMuted);
   Lbl("V_ST", rv, cy, g_brain.strategy, cGreen); cy += rh;

   Lbl("L_SC", rx, cy, "Signal Score:", cMuted);
   color sigClr = (g_brain.signalDir == "BUY") ? cGreen : ((g_brain.signalDir == "SELL") ? cRed : cMuted);
   Lbl("V_SC", rv, cy, StringFormat("BUY %d | SELL %d -> %s", g_brain.buyScore, g_brain.sellScore, g_brain.signalDir), sigClr); cy += rh;

   Lbl("L_IN", rx, cy, "ADX/ATR/RSI:", cMuted);
   Lbl("V_IN", rv, cy, StringFormat("%.1f | %.2f(%.1fx) | %.1f", g_brain.adxM5, g_brain.atrM5, g_brain.atrRatio, g_brain.rsiM5), cText); cy += rh;

   Lbl("L_BB", rx, cy, "Stoch/BB/CCI:", cMuted);
   Lbl("V_BB", rv, cy, StringFormat("K%.0f | BB%.0f%% | CCI%.0f", g_brain.stochK_M5, g_brain.bbPosM5 * 100.0, g_brain.cciM5), cMuted);

   // Card R2: 4-Key Free API Pool, Thinking & Quota
   ry += 144;
   Rect("CARD_R2", col2X, ry, colW, 138, cCard, cBorder);
   Lbl("H_AI", rx, ry + 5, "MULTI-AI POOL (AUTO-MODEL & 4-KEY FAILOVER)", cGold);
   cy = ry + 23;

   color apiClr = (StringFind(g_apiConnText, "OK ") == 0 || StringFind(g_apiConnText, "CONNECTED") >= 0 || StringFind(g_apiConnText, "READY") >= 0) ? cGreen
                : ((StringFind(g_apiConnText, "FAIL") >= 0 || StringFind(g_apiConnText, "ERR") >= 0 || StringFind(g_apiConnText, "EXHAUSTED") >= 0) ? cRed : cGold);
   Lbl("L_CN", rx, cy, "API Status:", cMuted);
   Lbl("V_CN", rv, cy, StringSubstr(g_apiConnText, 0, 27), apiClr); cy += rh;

   string kBar = "";
   for(int i = 0; i < 4; i++)
   {
      string st = (g_keyStatus[i] == "EMPTY") ? "--" : StringSubstr(g_keyStatus[i], 0, 3);
      kBar += StringFormat("K%d:%s ", i + 1, st);
   }
   Lbl("L_KP", rx, cy, "4-Key Slots:", cMuted);
   Lbl("V_KP", rv, cy, kBar, cText); cy += rh;

   string thk = g_aiThinkState;
   if(InpEnableAI && CountKeys() > 0 && g_lastAICall > 0 && StringFind(thk, "THINKING") < 0)
   {
      int cd = InpAIIntervalSec - (int)(TimeCurrent() - g_lastAICall);
      if(cd > 0) thk += StringFormat(" (%ds)", cd);
   }
   color thkClr = (StringFind(thk, "THINKING") >= 0) ? cGold : ((g_aiBias == "BUY" || g_aiBias == "SELL") ? cGreen : cText);
   Lbl("L_TK", rx, cy, "Thinking:", cMuted);
   Lbl("V_TK", rv, cy, StringSubstr(thk, 0, 27), thkClr); cy += rh;

   Lbl("L_AR", rx, cy, "AI Insight:", cMuted);
   Lbl("V_AR", rv, cy, StringSubstr(g_aiReason, 0, 27), cMuted); cy += rh;

   int qUsed = 0, qCap = 0, qRem = 0;
   GetQuotaTotals(qUsed, qCap, qRem);
   double qRemPct = (qCap > 0) ? (100.0 * (double)qRem / (double)qCap) : 0.0;
   color qClr = (qCap == 0) ? cMuted : ((qRemPct > 30.0) ? cGreen : ((qRemPct > 10.0) ? cGold : cRed));
   Lbl("L_QU", rx, cy, "Quota Used/Rem:", cMuted);
   Lbl("V_QU", rv, cy, StringFormat("Used %d | Rem %d / %d", qUsed, qRem, qCap), qClr); cy += rh;

   Lbl("L_QB", rx, cy, "Quota Gauge:", cMuted);
   string actKeyQ = (g_activeKeyIdx >= 0) ? StringFormat(" K%d:%d/%d", g_activeKeyIdx + 1, g_keyUsedToday[g_activeKeyIdx], InpDailyQuotaPerKey) : " QuantFree";
   Lbl("V_QB", rv, cy, MakeBar(qRemPct, 10) + actKeyQ, qClr);

   // Card R3: News Filter & Alerts
   ry += 144;
   Rect("CARD_R3", col2X, ry, colW, 86, cCard, cBorder);
   Lbl("H_NW", rx, ry + 5, "NEWS FILTER (NATIVE MT5) & ALERTS", cCyan);
   cy = ry + 23;

   string nwStr = g_inNewsWindow
      ? StringFormat("DEFENSE (%dm) %s:%s", g_newsMins, g_newsCurr, StringSubstr(g_newsTitle, 0, 14))
      : StringFormat("CLEAR | %s (%s)", StringSubstr(g_newsTitle, 0, 17), g_newsMins < 9000 ? (IntegerToString(g_newsMins) + "m") : "-");
   Lbl("L_NW", rx, cy, "News Status:", cMuted);
   Lbl("V_NW", rv, cy, nwStr, g_inNewsWindow ? cRed : cGreen); cy += rh;

   Lbl("L_SLM", rx, cy, "Auto BE/TSL:", cMuted);
   Lbl("V_SLM", rv, cy, StringFormat("BE:%s TSL:%s | Adapt:%s",
       InpEnableAutoBE ? "ON" : "OFF", InpEnableAutoTSL ? "ON" : "OFF", "AUTO"), cGreen); cy += rh;

   Lbl("L_AL", rx, cy, "Telegram / AI:", cMuted);
   Lbl("V_AL", rv, cy, StringFormat("TG:%s | AI:%s", (InpEnableTelegram && InpTgBotToken != "") ? "ON" : "OFF",
       InpAIMode == AI_STRICT_GATE ? "STRICT" : "ADVISORY"), cMuted);

   //================== BOTTOM INTERACTIVE CONTROL BAR ==================//
   int by = y + totalH - 34;
   Btn("BTN_AUTO",  col1X,       by, 215, 24, g_runtimeAutoOn ? "AUTO SCALP: ON  [CLICK PAUSE]" : "AUTO SCALP: PAUSED [CLICK ON]", g_runtimeAutoOn ? C'28,96,60' : C'120,42,42', cText);
   Btn("BTN_SCAN",  col1X + 227, by, 215, 24, "AI SCAN NOW (TEST API)", C'32,68,110', cText);
   Btn("BTN_CLOSE", col1X + 454, by, 215, 24, "CLOSE ALL POSITIONS", C'135,40,40', cText);

   // Chart Price Lines
   HLine("AVG_B",  b.avgBuy,     cCyan,  STYLE_DASH,  "BXQ2 Avg BUY");
   HLine("AVG_S",  b.avgSell,    cRed,   STYLE_DASH,  "BXQ2 Avg SELL");
   HLine("ACT_SL", b.activeSL,   cGreen, STYLE_SOLID, "BXQ2 Auto BE/TSL Stop Loss");
   HLine("NGRID",  nextG,        cGold,  STYLE_DOT,   "BXQ2 Next Grid");
   HLine("HDG_PX", g_hedgeOpenPx, cRed,  STYLE_SOLID, "BXQ2 Active Hedge Entry");
   HLine("HDG_BP", g_hedgeBestPx, cGreen, STYLE_DOT,  "BXQ2 Hedge Best Trail");

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Interactive Chart Button Events                                  |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(sparam == PFX + "BTN_AUTO")
   {
      g_runtimeAutoOn = !g_runtimeAutoOn;
      g_lastActionLog = g_runtimeAutoOn ? "AUTO SCALPING RESUMED" : "AUTO SCALPING PAUSED";
      UpdateDashboard(InspectBasket());
   }
   else if(sparam == PFX + "BTN_SCAN")
   {
      ResetKeyCooldowns();
      BasketInfo b = InspectBasket();
      AnalyzeMarketBrain();
      QueryGeminiBrain("MANUAL_SCAN", b);
      UpdateDashboard(b);
   }
   else if(sparam == PFX + "BTN_CLOSE")
   {
      CloseAllBXQ("BXQ2|MANUAL_CLOSE");
      CloseAllAmortPositions("BXQ2|MANUAL_CLOSE");
      ResetCycleState();
      g_lastActionLog = "MANUAL CLOSE ALL EXECUTED";
      RefreshCashflowStats();
      UpdateDashboard(InspectBasket());
   }
}

//+------------------------------------------------------------------+
//| Expert Lifecycle                                                 |
//+------------------------------------------------------------------+
int OnInit()
{
   g_isTester = (bool)MQLInfoInteger(MQL_TESTER);
   g_isVisual = (!g_isTester || (bool)MQLInfoInteger(MQL_VISUAL_MODE));
   g_runtimeAutoOn = InpAutoTrading;
   g_trade.SetExpertMagicNumber(InpMagicNumber);
   g_trade.SetDeviationInPoints(80);
   g_trade.SetTypeFillingBySymbol(_Symbol);

   g_amortTrade.SetExpertMagicNumber(AmortMagic());
   g_amortTrade.SetDeviationInPoints(80);
   g_amortTrade.SetTypeFillingBySymbol(_Symbol);
   ArrayInitialize(g_seenAmortDeals, 0);
   g_amortLastCheck = TimeCurrent();

   g_hEma9_M1   = iMA(_Symbol, PERIOD_M1,  9,  0, MODE_EMA, PRICE_CLOSE);
   g_hEma21_M1  = iMA(_Symbol, PERIOD_M1,  21, 0, MODE_EMA, PRICE_CLOSE);
   g_hRsi_M1    = iRSI(_Symbol, PERIOD_M1, 14, PRICE_CLOSE);
   g_hStoch_M1  = iStochastic(_Symbol, PERIOD_M1, 5, 3, 3, MODE_SMA, STO_LOWHIGH);
   g_hBb_M1     = iBands(_Symbol, PERIOD_M1, 20, 0, 2.0, PRICE_CLOSE);

   g_hEma9_M5   = iMA(_Symbol, PERIOD_M5,  9,  0, MODE_EMA, PRICE_CLOSE);
   g_hEma21_M5  = iMA(_Symbol, PERIOD_M5,  21, 0, MODE_EMA, PRICE_CLOSE);
   g_hEma50_M5  = iMA(_Symbol, PERIOD_M5,  50, 0, MODE_EMA, PRICE_CLOSE);
   g_hAdx_M5    = iADX(_Symbol, PERIOD_M5, 14);
   g_hAtr14_M5  = iATR(_Symbol, PERIOD_M5, 14);
   g_hAtr50_M5  = iATR(_Symbol, PERIOD_M5, 50);
   g_hRsi_M5    = iRSI(_Symbol, PERIOD_M5, 14, PRICE_CLOSE);
   g_hStoch_M5  = iStochastic(_Symbol, PERIOD_M5, 5, 3, 3, MODE_SMA, STO_LOWHIGH);
   g_hBb_M5     = iBands(_Symbol, PERIOD_M5, 20, 0, 2.0, PRICE_CLOSE);
   g_hCci_M5    = iCCI(_Symbol, PERIOD_M5, 14, PRICE_TYPICAL);

   g_hEma9_M15  = iMA(_Symbol, PERIOD_M15, 9,  0, MODE_EMA, PRICE_CLOSE);
   g_hEma21_M15 = iMA(_Symbol, PERIOD_M15, 21, 0, MODE_EMA, PRICE_CLOSE);
   g_hEma50_M15 = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   g_hAdx_M15   = iADX(_Symbol, PERIOD_M15, 14);
   g_hRsi_M15   = iRSI(_Symbol, PERIOD_M15, 14, PRICE_CLOSE);

   g_hEma21_H1  = iMA(_Symbol, PERIOD_H1, 21, 0, MODE_EMA, PRICE_CLOSE);
   g_hEma50_H1  = iMA(_Symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
   g_hEma200_H1 = iMA(_Symbol, PERIOD_H1, 200, 0, MODE_EMA, PRICE_CLOSE);

   InitAPIPool();
   UpdateNewsFilter();
   RefreshCashflowStats();
   AnalyzeMarketBrain();

   BasketInfo b = InspectBasket();
   if(b.count > 0)
   {
      StartNewCycle(b);
      ManageBreakevenAndTrailing(b);
      b = InspectBasket();
   }

   if(!g_isTester)
      EventSetMillisecondTimer(1000);
   UpdateDashboard(b);

   SendTelegram(StringFormat("🚀 <b>BXQ v2.7 Started</b>\nSymbol: <code>%s</code> | Bal: <code>$%.2f</code>\nAPI Pool: <code>%d/4</code> | SL Profile: <code>%s</code>",
                             _Symbol, AccountInfoDouble(ACCOUNT_BALANCE), CountKeys(), g_slProf.profileName));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
   IndicatorRelease(g_hEma9_M1);  IndicatorRelease(g_hEma21_M1); IndicatorRelease(g_hRsi_M1);
   IndicatorRelease(g_hStoch_M1); IndicatorRelease(g_hBb_M1);
   IndicatorRelease(g_hEma9_M5);  IndicatorRelease(g_hEma21_M5); IndicatorRelease(g_hEma50_M5);
   IndicatorRelease(g_hAdx_M5);   IndicatorRelease(g_hAtr14_M5); IndicatorRelease(g_hAtr50_M5);
   IndicatorRelease(g_hRsi_M5);   IndicatorRelease(g_hStoch_M5); IndicatorRelease(g_hBb_M5); IndicatorRelease(g_hCci_M5);
   IndicatorRelease(g_hEma9_M15); IndicatorRelease(g_hEma21_M15); IndicatorRelease(g_hEma50_M15);
   IndicatorRelease(g_hAdx_M15);  IndicatorRelease(g_hRsi_M15);
   IndicatorRelease(g_hEma21_H1); IndicatorRelease(g_hEma50_H1); IndicatorRelease(g_hEma200_H1);
   ChartRedraw(0);
}

void OnTick()
{
   ProcessBXQ();
   UpdateDashboard(InspectBasket());
}

void OnTimer()
{
   ProcessBXQ();
   UpdateDashboard(InspectBasket());
}
//+------------------------------------------------------------------+
