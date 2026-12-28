//+------------------------------------------------------------------+
//|                                                    BXQ_V.2.8.mq5 |
//|     BXQ v2.8 — Positive-Expectancy Quant & Fast-Recovery Engine  |
//|     + Kaufman Efficiency Ratio (KER) + Z-Score + M15 S/R Guard   |
//|     + Spread/ATR Cost Gate + Closed-M5 Execution (No Churn)      |
//|     + 50% Partial TP @ +1.2R + Chandelier ATR Runner + 6h Stop   |
//|     + Fractional Kelly Sizing + Bounded Micro-Recovery Mode      |
//|     + Multi-AI Free Pool + Native MT5 News Filter + Telegram     |
//+------------------------------------------------------------------+
#property copyright "BXQ Quantitative Cashflow System v2.8"
#property version   "2.80"
#property strict

#include <Trade\Trade.mqh>

enum ENUM_AI_MODE
{
   AI_ADVISORY_FREE = 0, // Advisory (Quant + AI Bias, never blocks if idle)
   AI_STRICT_GATE   = 1  // Strict Gate (Require AI agreement before entry)
};

enum ENUM_V28_MODE
{
   MODE_QUANT_PRECISION = 0, // Quant Precision (Hard R-SL + Partial TP + Chandelier)
   MODE_FAST_RECOVERY   = 1  // Bounded Micro-Recovery (Max 2 KER-Gated Adds + 1.5% Cap)
};

//==================== INPUT PARAMETERS ====================//
input group "=== 1. CORE, ANTI-OVERTRADING & SESSION FILTERS ==="
input ulong        InpMagicNumber       = 880880;       // EA Magic Number (880880)
input bool         InpManageManualPos   = true;         // Manage Manual Trades on This Symbol
input bool         InpAutoTrading       = true;         // Enable Auto Trading Entries
input ENUM_V28_MODE InpSystemMode       = MODE_QUANT_PRECISION; // Trading & Recovery Mode
input int          InpMaxSpreadPts      = 350;          // Max Allowed Spread (Points)
input double       InpMaxSpreadATRRatio = 0.14;         // Max Spread / M5 ATR Ratio (Cost Gate)
input int          InpEntryCooldownSec  = 180;          // Min Cooldown Between New Cycles (Seconds)
input bool         InpOneTradePerM5Bar  = true;         // Max 1 New Entry per Closed M5 Bar
input bool         InpSkipRollover      = true;         // Skip Rollover / High-Spread Hours (21-22 & 0)
input int          InpRolloverStartHr   = 21;           // Broker Hour to Pause (Inclusive, 21-22)
input int          InpRolloverEndHr     = 0;            // Broker Hour to Resume After (Skips 0 too)

input group "=== 2. RISK, FRACTIONAL KELLY & CIRCUIT BREAKERS ==="
input double       InpRiskLotPct        = 0.50;         // Base Risk per Trade (% of Balance, 0 = Fixed Lot)
input double       InpFixedLot          = 0.10;         // Fixed Lot Size (Used when Risk % = 0)
input bool         InpUseFractionalKelly = true;        // Adaptive Quarter-Kelly Sizing (Last 30 Trades)
input double       InpMinRiskPct        = 0.20;         // Kelly Min Risk % (Drawdown Dampener)
input double       InpMaxRiskPct        = 0.75;         // Kelly Max Risk % (Edge Throttle)
input double       InpDailyGoalPct      = 5.00;         // Daily Profit Goal (% of Balance)
input bool         InpStopAtDailyGoal   = false;        // Pause New Entries After Daily Goal
input double       InpMaxDailyLossPct   = 3.00;         // Daily Loss Circuit Breaker (% of Balance)
input int          InpMaxConsecLosses   = 3;            // Pause After N Consecutive Losses (0 = Off)
input int          InpConsecPauseMin    = 30;           // Pause Duration After Loss Streak (Minutes)
input double       InpMaxTotalLots      = 3.00;         // Hard Cap on Total Open Lots
input double       InpMinMarginLevel    = 300.0;        // Min Margin Level % to Add Recovery Orders

input group "=== 3. EXPECTANCY (R-MULT, CHANDELIER & FAST RECOVERY) ==="
input double       InpHardSL_ATR        = 1.60;         // Initial Hard Stop Loss (x M5 ATR)
input double       InpInitialTP_R       = 2.60;         // Initial Hard TP (R-Multiple, Precision Mode)
input double       InpPartialTP_R       = 1.20;         // Partial TP Trigger (R-Multiple, 0 = Off)
input double       InpPartialTPPct      = 50.0;         // % of Position to Close at Partial TP
input double       InpBELock_R          = 0.15;         // Breakeven SL Lock After Partial TP (+R)
input double       InpChandelierATR     = 1.80;         // Chandelier Trail Distance (x M5 ATR)
input int          InpChandelierBars    = 10;           // Chandelier Swing Lookback (M5 Bars)
input int          InpMaxHoldHours      = 6;            // Max Hold Time-Stop (Hours, Kills Multi-Day Tail)
input double       InpMaxKER_Reversion  = 0.28;         // Max KER for Mean-Reversion / Recovery
input double       InpMinKER_Trend      = 0.38;         // Min KER for Clean Trend Entries
input double       InpMaxChaseZScore    = 1.80;         // Block Momentum Chase Beyond |Z-Score|
input double       InpMinRevZScore      = 1.80;         // Min |Z-Score| for Reversion Entries
input int          InpFastMaxAdds       = 2;            // Fast Recovery Mode: Max Micro-Adds (1-3)
input double       InpFastStepATR       = 1.80;         // Fast Recovery Mode: Step Distance (x M5 ATR)
input double       InpFastLotMult       = 1.15;         // Fast Recovery Mode: Gentle Lot Mult
input double       InpMaxBasketLossPct  = 1.50;         // Fast Recovery Mode: Hard Basket SL %
input double       InpCycleTargetPct    = 0.40;         // Legacy Display / Target Ref (% Balance)
input double       InpCycleTrailPct     = 0.15;         // Legacy Display / Trail Ref (% Balance)
input bool         InpEnableAutoBE      = true;         // Enable Breakeven Lock at Partial TP
input bool         InpEnableAutoTSL     = true;         // Enable Chandelier ATR Trailing Stop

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
   double kerM5;          // Kaufman Efficiency Ratio [0..1]
   double zScoreM5;       // Statistical Z-Score of M5 close (20 bars)
   double spreadATRRatio; // Spread / ATR_M5 cost drag ratio
   double swingHi15;      // 20-bar M15 swing high resistance
   double swingLo15;      // 20-bar M15 swing low support
   datetime barM5Time;    // Last closed M5 bar timestamp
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
double   g_cycleInitLot     = 0.10;
double   g_cycleRealizedPnL = 0.0;
int      g_gridOpened       = 0;
int      g_trimCount        = 0;
bool     g_hedgeActive      = false;
bool     g_lockedNeutral    = false;
bool     g_trailingActive   = false;
bool     g_beTriggered      = false;
bool     g_tslTriggered     = false;
double   g_peakEquity       = 0.0;
datetime g_lastCycleClose   = 0;
datetime g_lastRecAction    = 0;
datetime g_lastBrainTick    = 0;
datetime g_lastSLModifyTs   = 0;
string   g_lastActionLog    = "BXQ v2.8 Quant Engine Ready";

// v2.8 Expectancy, Partial TP, Chandelier, Time-Stop & Kelly State
double   g_cycleInitRPrice   = 0.0;
double   g_cycleInitRiskUSD  = 0.0;
double   g_cycleInitEntryPx  = 0.0;
bool     g_cyclePartialDone  = false;
bool     g_cycleTimeStopHit  = false;
datetime g_lastEntryBarM5    = 0;
datetime g_lossCooldownUntil = 0;
int      g_consecLosses      = 0;
double   g_kellyRiskPct      = 0.50;
double   g_kellyEdgeF        = 0.0;
int      g_partialTPCount    = 0;
int      g_timeStopCount     = 0;
datetime g_lastConsecScan    = 0;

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

void ResetCycleState()
{
   g_inCycle          = false;
   g_cycleOpenTime    = 0;
   g_cycleRealizedPnL = 0.0;
   g_gridOpened       = 0;
   g_trimCount        = 0;
   g_hedgeActive      = false;
   g_lockedNeutral    = false;
   g_trailingActive   = false;
   g_beTriggered      = false;
   g_tslTriggered     = false;
   g_peakEquity       = 0.0;
   g_cycleInitRPrice  = 0.0;
   g_cycleInitRiskUSD = 0.0;
   g_cycleInitEntryPx = 0.0;
   g_cyclePartialDone = false;
   g_cycleTimeStopHit = false;
}

// Kaufman Efficiency Ratio (closed M5 bars 1..period): 1.0 = pure trend, 0.0 = pure noise
double ComputeKER_M5(int period = 14)
{
   double cNew = iClose(_Symbol, PERIOD_M5, 1);
   double cOld = iClose(_Symbol, PERIOD_M5, 1 + period);
   if(cNew <= 0.0 || cOld <= 0.0) return 0.5;
   double direction = MathAbs(cNew - cOld);
   double volatility = 0.0;
   for(int i = 1; i <= period; i++)
   {
      double a = iClose(_Symbol, PERIOD_M5, i);
      double b = iClose(_Symbol, PERIOD_M5, i + 1);
      if(a > 0.0 && b > 0.0) volatility += MathAbs(a - b);
   }
   if(volatility <= 1e-9) return 0.0;
   return MathMax(0.0, MathMin(1.0, direction / volatility));
}

// Statistical Z-Score of closed M5 bar vs N-bar mean/stdev
double ComputeZScore_M5(int period = 20)
{
   double sum = 0.0;
   int n = 0;
   for(int i = 1; i <= period; i++)
   {
      double c = iClose(_Symbol, PERIOD_M5, i);
      if(c > 0.0) { sum += c; n++; }
   }
   if(n < 5) return 0.0;
   double mean = sum / n;
   double varSum = 0.0;
   for(int i = 1; i <= period; i++)
   {
      double c = iClose(_Symbol, PERIOD_M5, i);
      if(c > 0.0) { double d = c - mean; varSum += d * d; }
   }
   double stdev = MathSqrt(varSum / n);
   if(stdev <= 1e-9) return 0.0;
   return (iClose(_Symbol, PERIOD_M5, 1) - mean) / stdev;
}

// Skip daily broker rollover / Asian-open spread-spike hour (Hour 0 & 21-22)
bool IsRolloverOrBadSession()
{
   if(!InpSkipRollover) return false;
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   int h = dt.hour;
   if(h == InpRolloverEndHr) return true;
   if(h >= InpRolloverStartHr && h <= 22) return true;
   return false;
}

// Fractional Kelly sizing (quarter-Kelly clamped to [InpMinRiskPct, InpMaxRiskPct])
double ComputeFractionalKellyRiskPct()
{
   if(InpRiskLotPct <= 0.0) return 0.0;
   if(!InpUseFractionalKelly)
   {
      g_kellyEdgeF = 0.0;
      g_kellyRiskPct = InpRiskLotPct;
      return InpRiskLotPct;
   }
   datetime now = TimeCurrent();
   if(!HistorySelect(now - 30 * 86400, now + 60))
   {
      g_kellyRiskPct = InpRiskLotPct;
      return InpRiskLotPct;
   }

   double pnls[64];
   int cnt = 0;
   int total = HistoryDealsTotal();
   for(int i = total - 1; i >= 0 && cnt < 30; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagicNumber) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) continue;
      pnls[cnt++] = HistoryDealGetDouble(d, DEAL_PROFIT)
                  + HistoryDealGetDouble(d, DEAL_SWAP)
                  + HistoryDealGetDouble(d, DEAL_COMMISSION);
   }

   if(cnt < 10)
   {
      g_kellyEdgeF = 0.0;
      g_kellyRiskPct = InpRiskLotPct;
      return InpRiskLotPct;
   }

   int wins = 0, losses = 0;
   double gWin = 0.0, gLoss = 0.0;
   for(int i = 0; i < cnt; i++)
   {
      if(pnls[i] >= 0.0) { wins++; gWin += pnls[i]; }
      else               { losses++; gLoss += MathAbs(pnls[i]); }
   }
   if(wins == 0 || losses == 0 || gLoss <= 0.0)
   {
      g_kellyRiskPct = InpRiskLotPct;
      return InpRiskLotPct;
   }
   double p = (double)wins / (double)cnt;
   double b = (gWin / wins) / (gLoss / losses);
   double fStar = p - ((1.0 - p) / MathMax(0.01, b));
   g_kellyEdgeF = fStar;
   double quarterK = 0.25 * fStar * 100.0;
   g_kellyRiskPct = NormalizeDouble(MathMax(InpMinRiskPct, MathMin(InpMaxRiskPct, (fStar > 0.0 ? quarterK : InpMinRiskPct))), 2);
   return g_kellyRiskPct;
}

// Track consecutive losing closed trades to pause during hostile regime shifts
void UpdateConsecLossGuard()
{
   if(InpMaxConsecLosses <= 0) return;
   datetime now = TimeCurrent();
   if((now - g_lastConsecScan) < 5) return;
   g_lastConsecScan = now;
   if(!HistorySelect(now - 3 * 86400, now + 60)) return;

   int streak = 0;
   datetime lastLossTime = 0;
   int total = HistoryDealsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagicNumber) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) continue;
      double p = HistoryDealGetDouble(d, DEAL_PROFIT)
               + HistoryDealGetDouble(d, DEAL_SWAP)
               + HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(p < -1.0)
      {
         streak++;
         if(lastLossTime == 0) lastLossTime = (datetime)HistoryDealGetInteger(d, DEAL_TIME);
      }
      else if(p > 1.0)
      {
         break;
      }
   }
   if(streak >= InpMaxConsecLosses && streak > g_consecLosses && lastLossTime > 0)
   {
      g_lossCooldownUntil = MathMax(g_lossCooldownUntil, lastLossTime + InpConsecPauseMin * 60);
      g_lastActionLog = StringFormat("STREAK %dL -> PAUSE %dm", streak, InpConsecPauseMin);
      SendTelegram(StringFormat("⏸️ <b>BXQ v2.8 LOSS STREAK GUARD</b>\nConsecutive losses: <code>%d</code> | Pause: <code>%dm</code>",
                                streak, InpConsecPauseMin));
   }
   g_consecLosses = streak;
}

double ComputeEntryLotForSL(double slDistPrice)
{
   double lot = InpFixedLot;
   if(InpRiskLotPct > 0.0)
   {
      double bal     = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskPct = ComputeFractionalKellyRiskPct();
      double riskUSD = bal * (riskPct / 100.0);
      double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double tickSz  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double slDist  = MathMax(DEF_GRID_STEP_MIN, slDistPrice);
      if(tickVal > 0.0 && tickSz > 0.0)
         lot = riskUSD / ((slDist / tickSz) * tickVal);
      else
         lot = (bal / 1000.0) * 0.01 * riskPct * 2.0;
   }
   return NormalizeLot(MathMin(lot, InpMaxTotalLots));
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
            SendTelegram(StringFormat("🔒 <b>BXQ v2.8 AUTO TRAILING SL</b>\nProfile: <code>%s</code> | SL: <code>%s</code>\nLocked Profit: <b>+$%.2f</b>",
                                      g_slProf.profileName, DoubleToString(desiredSL, _Digits), estLock));
      }
      else if(isBEMove && !g_beTriggered)
      {
         g_beTriggered   = true;
         g_lastActionLog = StringFormat("BREAKEVEN [%s] -> %s (+$%.2f)", g_slProf.profileName, DoubleToString(desiredSL, _Digits), estLock);
         SendTelegram(StringFormat("🛡️ <b>BXQ v2.8 BREAKEVEN LOCKED</b>\nProfile: <code>%s</code> | SL: <code>%s</code>\nGuaranteed: <b>+$%.2f</b>",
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
      "BXQ v2.8 scalping strategist for %s (%s). Trigger=%s Bid=%.3f Ask=%.3f "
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
            Print("BXQ v2.8 AI OK [Key #", idx + 1, " ", provTag, ":", models[m], " ", latMs, "ms] -> ", act, " (", conf, "%) : ", rsn);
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
            Print("BXQ v2.8 AI HTTP 403 [Key #", idx + 1, " ", models[m], "] body=", bodySnip);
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
            Print("BXQ v2.8 AI HTTP 400 [Key #", idx + 1, " ", models[m], "] msg=", em400);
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
   // Use CLOSED M5 bar (shift=1) for core signals -> eliminates intrabar flicker & false churn!
   double e9_5   = Buf(g_hEma9_M5, 0, 1),  e9_5p = Buf(g_hEma9_M5, 0, 3);
   double e21_5  = Buf(g_hEma21_M5, 0, 1), e50_5 = Buf(g_hEma50_M5, 0, 1);
   double adx5   = Buf(g_hAdx_M5, 0, 1),   pdi5  = Buf(g_hAdx_M5, 1, 1), mdi5 = Buf(g_hAdx_M5, 2, 1);
   double atr14  = Buf(g_hAtr14_M5, 0, 1), atr50 = Buf(g_hAtr50_M5, 0, 1);
   double rsi5   = Buf(g_hRsi_M5, 0, 1),   rsi5p = Buf(g_hRsi_M5, 0, 2);
   double stK5   = Buf(g_hStoch_M5, 0, 1), stD5  = Buf(g_hStoch_M5, 1, 1);
   double bbUp   = Buf(g_hBb_M5, 1, 1),    bbLo  = Buf(g_hBb_M5, 2, 1);
   double cci5   = Buf(g_hCci_M5, 0, 1);

   double e9_1   = Buf(g_hEma9_M1, 0, 1),  e21_1  = Buf(g_hEma21_M1, 0, 1);
   double rsi1   = Buf(g_hRsi_M1, 0, 1);
   double e9_15  = Buf(g_hEma9_M15, 0, 1), e21_15 = Buf(g_hEma21_M15, 0, 1);
   double adx15  = Buf(g_hAdx_M15, 0, 1);
   double e21_h  = Buf(g_hEma21_H1, 0, 1), e50_h  = Buf(g_hEma50_H1, 0, 1);

   if(atr14 <= 0.0) atr14 = DEF_GRID_STEP_MIN;
   if(atr50 <= 0.0) atr50 = atr14;

   double close5  = iClose(_Symbol, PERIOD_M5, 1), open5  = iOpen(_Symbol, PERIOD_M5, 1);
   double high5   = iHigh(_Symbol, PERIOD_M5, 1),  low5   = iLow(_Symbol, PERIOD_M5, 1);
   double prevHi5 = iHigh(_Symbol, PERIOD_M5, 2),  prevLo5 = iLow(_Symbol, PERIOD_M5, 2), prevCl5 = iClose(_Symbol, PERIOD_M5, 2);
   double barRange = MathMax(0.0001, high5 - low5);
   double lowerWick = MathMin(open5, close5) - low5;
   double upperWick = high5 - MathMax(open5, close5);
   bool bullPin = (lowerWick >= 0.45 * barRange && close5 >= open5);
   bool bearPin = (upperWick >= 0.45 * barRange && close5 <= open5);

   double swingHi5 = iHigh(_Symbol, PERIOD_M5, 2), swingLo5 = iLow(_Symbol, PERIOD_M5, 2);
   for(int i = 3; i <= 14; i++)
   {
      double hi = iHigh(_Symbol, PERIOD_M5, i), lo = iLow(_Symbol, PERIOD_M5, i);
      if(hi > swingHi5) swingHi5 = hi;
      if(lo < swingLo5) swingLo5 = lo;
   }

   // M15 20-bar Structural Support / Resistance
   double swingHi15 = iHigh(_Symbol, PERIOD_M15, 1), swingLo15 = iLow(_Symbol, PERIOD_M15, 1);
   for(int i = 2; i <= 20; i++)
   {
      double hi = iHigh(_Symbol, PERIOD_M15, i), lo = iLow(_Symbol, PERIOD_M15, i);
      if(hi > swingHi15) swingHi15 = hi;
      if(lo < swingLo15) swingLo15 = lo;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spreadPx = MathMax(0.0, ask - bid);

   g_brain.dirM1  = (e9_1  > e21_1)  ? "UP" : ((e9_1  < e21_1)  ? "DN" : "FL");
   g_brain.dirM5  = (e9_5  > e21_5)  ? "UP" : ((e9_5  < e21_5)  ? "DN" : "FL");
   g_brain.dirM15 = (e9_15 > e21_15) ? "UP" : ((e9_15 < e21_15) ? "DN" : "FL");
   g_brain.dirH1  = (e21_h > e50_h)  ? "UP" : ((e21_h < e50_h)  ? "DN" : "FL");

   g_brain.adxM5          = adx5;
   g_brain.adxM15         = adx15;
   g_brain.atrM5          = atr14;
   g_brain.atrRatio       = atr14 / atr50;
   g_brain.rsiM1          = rsi1;
   g_brain.rsiM5          = rsi5;
   g_brain.stochK_M5      = stK5;
   g_brain.stochD_M5      = stD5;
   g_brain.cciM5          = cci5;
   double bbSpan          = MathMax(0.0001, bbUp - bbLo);
   g_brain.bbPosM5        = (close5 - bbLo) / bbSpan;
   g_brain.bbWidthRatio   = bbSpan / MathMax(0.0001, atr14);
   g_brain.kerM5          = ComputeKER_M5(14);
   g_brain.zScoreM5       = ComputeZScore_M5(20);
   g_brain.spreadATRRatio = spreadPx / MathMax(0.01, atr14);
   g_brain.swingHi15      = swingHi15;
   g_brain.swingLo15      = swingLo15;
   g_brain.barM5Time      = iTime(_Symbol, PERIOD_M5, 1);

   bool bullSweep = (low5 < swingLo5 && close5 > swingLo5 && close5 > open5) ||
                    (prevLo5 < swingLo5 && prevCl5 > swingLo5 && close5 > open5);
   bool bearSweep = (high5 > swingHi5 && close5 < swingHi5 && close5 < open5) ||
                    (prevHi5 > swingHi5 && prevCl5 < swingHi5 && close5 < open5);
   bool bbSqueeze = (g_brain.bbWidthRatio < 2.2);
   bool brkUp     = (bbSqueeze && close5 > bbUp && (close5 - open5) > 0.40 * atr14 && g_brain.kerM5 >= 0.35);
   bool brkDn     = (bbSqueeze && close5 < bbLo && (open5 - close5) > 0.40 * atr14 && g_brain.kerM5 >= 0.35);

   g_brain.signalDir    = "WAIT";
   g_brain.signalReason = "Scanning high-expectancy setup";

   if(g_inNewsWindow || g_brain.atrRatio >= 1.75 || barRange >= 2.5 * atr14 || g_brain.spreadATRRatio > InpMaxSpreadATRRatio)
   {
      g_brain.regime   = g_inNewsWindow ? "NEWS_WINDOW"
                       : (g_brain.spreadATRRatio > InpMaxSpreadATRRatio ? "HIGH_SPREAD" : "HIGH_VOLATILITY");
      g_brain.strategy = "DEFENSE";
      g_brain.execTF   = "M15";
      g_brain.signalReason = (g_brain.spreadATRRatio > InpMaxSpreadATRRatio)
         ? StringFormat("Spread/ATR %.1f%% > cap", g_brain.spreadATRRatio * 100.0)
         : (g_inNewsWindow ? "High-Impact News Pause" : "Extreme Volatility Spike");
   }
   else if(g_brain.kerM5 >= InpMinKER_Trend && adx5 >= 22.0 && g_brain.dirM5 == g_brain.dirM15)
   {
      // Clean Directional Trend -> ONLY pullback or squeeze breakout with trend!
      if(brkUp || brkDn)
      {
         g_brain.regime   = "SQUEEZE_BREAKOUT";
         g_brain.strategy = "VOL_BREAKOUT";
         g_brain.execTF   = "M5";
         if(brkUp && g_brain.dirM15 == "UP" && g_brain.zScoreM5 <= InpMaxChaseZScore)
         { g_brain.signalDir = "BUY"; g_brain.signalReason = "KER Trend Squeeze Break UP"; }
         else if(brkDn && g_brain.dirM15 == "DN" && g_brain.zScoreM5 >= -InpMaxChaseZScore)
         { g_brain.signalDir = "SELL"; g_brain.signalReason = "KER Trend Squeeze Break DN"; }
      }
      else
      {
         g_brain.regime   = "CLEAN_TREND";
         g_brain.strategy = "TREND_PULLBACK";
         g_brain.execTF   = "M5";
         double slope5 = e9_5 - e9_5p;
         if(g_brain.dirM5 == "UP" && pdi5 > mdi5 && slope5 > 0 && close5 >= e50_5 &&
            low5 <= e9_5 * 1.0008 && close5 > e9_5 && close5 > open5 &&
            rsi5 >= 42.0 && rsi5 <= 66.0 && g_brain.zScoreM5 <= InpMaxChaseZScore)
         { g_brain.signalDir = "BUY"; g_brain.signalReason = "M5 Closed Pullback UP (KER)"; }
         else if(g_brain.dirM5 == "DN" && mdi5 > pdi5 && slope5 < 0 && close5 <= e50_5 &&
                 high5 >= e9_5 * 0.9992 && close5 < e9_5 && close5 < open5 &&
                 rsi5 >= 34.0 && rsi5 <= 58.0 && g_brain.zScoreM5 >= -InpMaxChaseZScore)
         { g_brain.signalDir = "SELL"; g_brain.signalReason = "M5 Closed Pullback DN (KER)"; }
      }
   }
   else if(g_brain.kerM5 <= InpMaxKER_Reversion)
   {
      // Mean-Reversion / Chop -> ONLY high Z-Score extremes + rejection wick or SMC sweep!
      if(bullSweep || bearSweep)
      {
         g_brain.regime   = "LIQUIDITY_SWEEP";
         g_brain.strategy = "SMC_SWEEP";
         g_brain.execTF   = "M5";
         if(bullSweep && rsi5 <= 46.0 && g_brain.zScoreM5 <= -1.2)
         { g_brain.signalDir = "BUY"; g_brain.signalReason = "SMC Sweep Low + Low Z"; }
         else if(bearSweep && rsi5 >= 54.0 && g_brain.zScoreM5 >= 1.2)
         { g_brain.signalDir = "SELL"; g_brain.signalReason = "SMC Sweep High + High Z"; }
      }
      else
      {
         g_brain.regime   = "MEAN_REVERSION";
         g_brain.strategy = "Z_REVERSION";
         g_brain.execTF   = "M5";
         if(g_brain.zScoreM5 <= -InpMinRevZScore && g_brain.bbPosM5 <= 0.18 && rsi5 <= 36.0 &&
            (bullPin || (close5 > open5 && rsi5 > rsi5p)))
         { g_brain.signalDir = "BUY"; g_brain.signalReason = "Z-Score Oversold Reversion"; }
         else if(g_brain.zScoreM5 >= InpMinRevZScore && g_brain.bbPosM5 >= 0.82 && rsi5 >= 64.0 &&
                 (bearPin || (close5 < open5 && rsi5 < rsi5p)))
         { g_brain.signalDir = "SELL"; g_brain.signalReason = "Z-Score Overbought Reversion"; }
      }
   }
   else
   {
      // Hybrid regime: strict M15+H1 aligned momentum only (no counter-HTF traps!)
      g_brain.regime   = "HYBRID_MOMENTUM";
      g_brain.strategy = "EMA_MOMENTUM";
      g_brain.execTF   = "M5";
      double slope5 = e9_5 - e9_5p;
      if(g_brain.dirM5 == "UP" && g_brain.dirM15 == "UP" && g_brain.dirH1 == "UP" &&
         slope5 > 0 && close5 > e9_5 && close5 > open5 && cci5 > 25.0 &&
         rsi5 >= 48.0 && rsi5 <= 64.0 && g_brain.zScoreM5 <= 1.5)
      { g_brain.signalDir = "BUY"; g_brain.signalReason = "HTF-Aligned Momentum UP"; }
      else if(g_brain.dirM5 == "DN" && g_brain.dirM15 == "DN" && g_brain.dirH1 == "DN" &&
              slope5 < 0 && close5 < e9_5 && close5 < open5 && cci5 < -25.0 &&
              rsi5 >= 36.0 && rsi5 <= 52.0 && g_brain.zScoreM5 >= -1.5)
      { g_brain.signalDir = "SELL"; g_brain.signalReason = "HTF-Aligned Momentum DN"; }
   }

   // M15 Swing S/R Proximity Guard (don't buy straight into ceiling / sell into floor!)
   if(g_brain.signalDir == "BUY" && swingHi15 > 0 &&
      close5 < swingHi15 && (swingHi15 - close5) < 0.25 * atr14 && g_brain.strategy != "VOL_BREAKOUT")
   {
      g_brain.signalDir    = "WAIT";
      g_brain.signalReason = "Blocked near M15 resistance";
   }
   else if(g_brain.signalDir == "SELL" && swingLo15 > 0 &&
           close5 > swingLo15 && (close5 - swingLo15) < 0.25 * atr14 && g_brain.strategy != "VOL_BREAKOUT")
   {
      g_brain.signalDir    = "WAIT";
      g_brain.signalReason = "Blocked near M15 support";
   }

   int bScore = 50, sScore = 50;
   if(g_brain.dirM1  == "UP") { bScore += 6;  sScore -= 6;  } else { bScore -= 6;  sScore += 6;  }
   if(g_brain.dirM5  == "UP") { bScore += 12; sScore -= 12; } else { bScore -= 12; sScore += 12; }
   if(g_brain.dirM15 == "UP") { bScore += 12; sScore -= 12; } else { bScore -= 12; sScore += 12; }
   if(g_brain.dirH1  == "UP") { bScore += 8;  sScore -= 8;  } else { bScore -= 8;  sScore += 8;  }
   if(g_brain.zScoreM5 <= -1.8) { bScore += 10; sScore -= 8; }
   else if(g_brain.zScoreM5 >= 1.8) { sScore += 10; bScore -= 8; }
   if(g_brain.signalDir == "BUY")  bScore += 14;
   if(g_brain.signalDir == "SELL") sScore += 14;
   if(g_aiBias == "BUY"  && g_aiConf >= 65) bScore += 8;
   if(g_aiBias == "SELL" && g_aiConf >= 65) sScore += 8;

   g_brain.buyScore  = (int)MathMax(0, MathMin(100, bScore));
   g_brain.sellScore = (int)MathMax(0, MathMin(100, sScore));

   ComputeAdaptiveSLProfile();
}

//+------------------------------------------------------------------+
//| Trade Execution Helpers (Standardized BXQ2 Comments)             |
//+------------------------------------------------------------------+
bool OpenBXQOrderSLTP(bool isBuy, double vol, double slPx, double tpPx, string comment)
{
   double lot = NormalizeLot(vol);
   if(lot <= 0.0) return false;
   string cmt = SafeComment(comment);
   double sl = (slPx > 0.0) ? NormalizeDouble(slPx, _Digits) : 0.0;
   double tp = (tpPx > 0.0) ? NormalizeDouble(tpPx, _Digits) : 0.0;
   bool ok = isBuy ? g_trade.Buy(lot, _Symbol, 0.0, sl, tp, cmt)
                   : g_trade.Sell(lot, _Symbol, 0.0, sl, tp, cmt);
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
   if(vmin <= 0.0) vmin = 0.01;
   double vol = NormalizeLot(closeVol);
   if(vol < vmin) return false;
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
   if(inVol > 0.0) net += inComm * MathMin(1.0, posVol / inVol);
   return net;
}

// Compute Chandelier Exit price from last N closed M5 bars
double ComputeChandelierSL(bool isBuy, double multATR)
{
   int bars = MathMax(3, InpChandelierBars);
   double atr = MathMax(0.50, g_brain.atrM5);
   if(isBuy)
   {
      double hi = iHigh(_Symbol, PERIOD_M5, 1);
      for(int i = 2; i <= bars; i++) { double h = iHigh(_Symbol, PERIOD_M5, i); if(h > hi) hi = h; }
      return NormalizeDouble(hi - multATR * atr, _Digits);
   }
   else
   {
      double lo = iLow(_Symbol, PERIOD_M5, 1);
      for(int i = 2; i <= bars; i++) { double l = iLow(_Symbol, PERIOD_M5, i); if(l < lo) lo = l; }
      return NormalizeDouble(lo + multATR * atr, _Digits);
   }
}

void StartNewCycle(const BasketInfo &b)
{
   ResetCycleState();
   g_inCycle        = true;
   g_cycleBaseBal   = AccountInfoDouble(ACCOUNT_BALANCE);
   g_cycleInitLot   = MathMax(0.01, b.totalLots);
   g_peakEquity     = AccountInfoDouble(ACCOUNT_EQUITY);

   datetime earliest = TimeCurrent();
   double refSL = 0.0, refOpen = 0.0;
   int addCnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
      if(ot > 0 && ot < earliest) earliest = ot;
      double sl = PositionGetDouble(POSITION_SL);
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      if(refOpen == 0.0) { refOpen = op; refSL = sl; }
      if(StringFind(PositionGetString(POSITION_COMMENT), "MREC_") >= 0) addCnt++;
   }
   g_cycleOpenTime    = earliest;
   g_gridOpened       = addCnt;
   g_cycleInitEntryPx = refOpen;
   double atr         = MathMax(1.0, g_brain.atrM5);
   g_cycleInitRPrice  = (refSL > 0.0 && refOpen > 0.0) ? MathAbs(refOpen - refSL) : MathMax(DEF_GRID_STEP_MIN, atr * InpHardSL_ATR);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   g_cycleInitRiskUSD = (tv > 0.0 && ts > 0.0) ? ((g_cycleInitRPrice / ts) * tv * g_cycleInitLot) : (g_cycleBaseBal * InpRiskLotPct / 100.0);
   g_cycleStopEq      = NormalizeDouble(g_cycleBaseBal * (1.0 - InpMaxBasketLossPct / 100.0), 2);
   g_cycleTargetEq    = NormalizeDouble(g_cycleBaseBal + MathMax(2.0, g_cycleInitRiskUSD * 0.50), 2);
}

// Unified v2.8 Position Manager: Partial TP + BE Lock + Chandelier Runner + 6h Time-Stop
void ManagePrecisionRPosition(const BasketInfo &b)
{
   if(b.count == 0) return;
   bool allBuy  = (b.buyLots > 0.0 && b.sellLots == 0.0);
   bool allSell = (b.sellLots > 0.0 && b.buyLots == 0.0);
   if(!allBuy && !allSell) return;

   datetime now = TimeCurrent();
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spreadPx = MathMax(0.0, ask - bid);
   double stopsMin = (MathMax((long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                              (long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL)) + 20) * _Point;
   double rDist = MathMax(DEF_GRID_STEP_MIN, g_cycleInitRPrice);
   double refPx = allBuy ? b.avgBuy : b.avgSell;
   double movePx = allBuy ? (bid - refPx) : (refPx - ask);
   double rMult  = movePx / rDist;

   // 1) 6-Hour Time-Stop (kills the 14h-163h catastrophic negative-drift tail!)
   if(InpMaxHoldHours > 0 && g_cycleOpenTime > 0 && (now - g_cycleOpenTime) >= (InpMaxHoldHours * 3600))
   {
      if(b.floatingPnL >= -0.25 * MathMax(10.0, g_cycleInitRiskUSD))
      {
         CloseAllBXQ("BXQ2|TIME_STOP");
         g_timeStopCount++;
         double net = AccountInfoDouble(ACCOUNT_BALANCE) - g_cycleBaseBal;
         g_lastActionLog = StringFormat("TIME STOP %+.2f USD", net);
         SendTelegram(StringFormat("⏱️ <b>BXQ v2.8 TIME-STOP (%dh)</b>\nNet: <b>%+.2f USD</b>", InpMaxHoldHours, net));
         ResetCycleState();
         g_lastCycleClose = now;
         RefreshCashflowStats();
         return;
      }
      g_cycleTimeStopHit = true;
   }

   // 2) Partial Take-Profit @ +InpPartialTP_R (banks 50% early + locks BE +0.15R!)
   if(!g_cyclePartialDone && InpPartialTP_R > 0.0 && InpPartialTPPct > 0.0 && InpPartialTPPct < 100.0 && rMult >= InpPartialTP_R)
   {
      double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
      if(vmin <= 0.0) vmin = 0.01;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong tk = PositionGetTicket(i);
         if(!IsManagedPos(tk)) continue;
         double vol = PositionGetDouble(POSITION_VOLUME);
         double cutVol = NormalizeLot(vol * (InpPartialTPPct / 100.0));
         if(cutVol >= vmin && (vol - cutVol) >= vmin)
         {
            if(ClosePartialTicketBXQ(tk, cutVol, "BXQ2|PARTIAL_TP"))
            {
               g_cyclePartialDone = true;
               g_partialTPCount++;
               g_lastActionLog = StringFormat("PARTIAL TP %.2fL @ +%.2fR", cutVol, rMult);
               SendTelegram(StringFormat("💰 <b>BXQ v2.8 PARTIAL TP (%.0f%%)</b>\nClosed: <code>%.2fL</code> @ <b>+%.2fR</b> | Runner BE locked!",
                                         InpPartialTPPct, cutVol, rMult));
               break;
            }
         }
         else
         {
            // Lot too small to split -> just lock BE + Chandelier immediately!
            g_cyclePartialDone = true;
         }
      }
   }

   // 3) One-Way Ratcheting BE Lock & Chandelier ATR Trail on remaining runner
   if((!InpEnableAutoBE && !InpEnableAutoTSL) || (now - g_lastSLModifyTs) < 1) return;
   bool trailArmed = g_cyclePartialDone || g_cycleTimeStopHit || (rMult >= MathMax(1.0, InpPartialTP_R));
   if(!trailArmed) return;

   double beLockPx = allBuy ? (refPx + spreadPx + InpBELock_R * rDist)
                            : (refPx - spreadPx - InpBELock_R * rDist);
   double chandMult = g_cycleTimeStopHit ? 0.60 : InpChandelierATR;
   double chandSL   = ComputeChandelierSL(allBuy, chandMult);
   double desiredSL = 0.0;
   if(allBuy)
   {
      desiredSL = InpEnableAutoTSL ? (g_cycleTimeStopHit ? chandSL : MathMax(beLockPx, chandSL)) : beLockPx;
      if(desiredSL > bid - stopsMin) desiredSL = NormalizeDouble(bid - stopsMin, _Digits);
   }
   else
   {
      desiredSL = InpEnableAutoTSL ? (g_cycleTimeStopHit ? chandSL : MathMin(beLockPx, chandSL)) : beLockPx;
      if(desiredSL < ask + stopsMin) desiredSL = NormalizeDouble(ask + stopsMin, _Digits);
   }
   desiredSL = NormalizeDouble(desiredSL, _Digits);

   int mod = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(!IsManagedPos(tk)) continue;
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      bool upd = allBuy ? (curSL == 0.0 || desiredSL >= curSL + MathMax(15 * _Point, 0.08 * g_brain.atrM5))
                        : (curSL == 0.0 || desiredSL <= curSL - MathMax(15 * _Point, 0.08 * g_brain.atrM5));
      if(upd && g_trade.PositionModify(tk, desiredSL, curTP)) mod++;
   }
   if(mod > 0)
   {
      g_lastSLModifyTs = now;
      g_beTriggered  = true;
      g_tslTriggered = InpEnableAutoTSL;
      g_lastActionLog = StringFormat("CHAND SL -> %s (+%.2fR)", DoubleToString(desiredSL, _Digits), rMult);
   }
}

// Mode 1: Bounded Mean-Reversion Micro-Recovery (max 2 KER-gated adds + hard 1.5% basket cap!)
void ManageFastMicroRecovery(const BasketInfo &b)
{
   if(b.count == 0) return;
   datetime now = TimeCurrent();
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr = MathMax(1.0, g_brain.atrM5);

   // 1) Hard Basket Loss Cap (MATHEMATICALLY prevents -$3,100 / -15% bombs!)
   double stopEq = NormalizeDouble(g_cycleBaseBal * (1.0 - InpMaxBasketLossPct / 100.0), 2);
   g_cycleStopEq = stopEq;
   if(eq <= stopEq)
   {
      CloseAllBXQ("BXQ2|MREC_CAP");
      double net = AccountInfoDouble(ACCOUNT_BALANCE) - g_cycleBaseBal;
      g_lastActionLog = StringFormat("MREC CAP %+.2f (%.1f%%)", net, InpMaxBasketLossPct);
      SendTelegram(StringFormat("🛑 <b>BXQ v2.8 MICRO-REC CAP</b>\nCapped Loss: <b>%+.2f USD</b> (max %.2f%%)", net, InpMaxBasketLossPct));
      ResetCycleState();
      g_lastCycleClose = now;
      RefreshCashflowStats();
      return;
   }

   // 2) Single trade behaves like Precision R-mode until a micro-add triggers
   if(b.count == 1)
   {
      ManagePrecisionRPosition(b);
      if(!g_inCycle) return;
   }
   else
   {
      // Geometric Breakeven + Spread + 0.25*ATR Exit (fastest safe recovery on first bounce!)
      double spreadPx = MathMax(0.0, ask - bid);
      double targetPx = (b.buyLots > 0.0)
         ? (b.avgBuy + spreadPx + 0.25 * atr)
         : (b.avgSell - spreadPx - 0.25 * atr);
      bool hitBE = (b.buyLots > 0.0) ? (bid >= targetPx) : (ask <= targetPx);
      double timeLimitSec = InpMaxHoldHours * 3600;
      bool hitTime = (InpMaxHoldHours > 0 && g_cycleOpenTime > 0 && (now - g_cycleOpenTime) >= timeLimitSec &&
                      eq >= g_cycleBaseBal * (1.0 - 0.0035));
      if(hitBE || hitTime || eq >= g_cycleBaseBal + MathMax(2.0, bal * 0.0008))
      {
         CloseAllBXQ(hitTime ? "BXQ2|MREC_TIME" : "BXQ2|MREC_BE");
         double net = AccountInfoDouble(ACCOUNT_BALANCE) - g_cycleBaseBal;
         g_lastActionLog = StringFormat("MREC EXIT %+.2f USD", net);
         SendTelegram(StringFormat("💰 <b>BXQ v2.8 FAST REC EXIT</b>\nNet: <b>%+.2f USD</b> | Orders: %d", net, b.count));
         ResetCycleState();
         g_lastCycleClose = now;
         RefreshCashflowStats();
         return;
      }
   }

   // 3) Add micro-recovery leg ONLY in mean-reversion regime (KER <= InpMaxKER_Reversion) + |Z| >= 1.6 + closed M5 turn!
   if(g_gridOpened >= InpFastMaxAdds || (now - g_lastRecAction) < 180) return;
   if(g_inNewsWindow || g_brain.strategy == "DEFENSE" || g_brain.kerM5 > InpMaxKER_Reversion) return;
   double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(ml > 0.0 && ml < InpMinMarginLevel) return;

   double step = MathMax(DEF_GRID_STEP_MIN, atr * InpFastStepATR) * MathPow(1.25, g_gridOpened);
   double c1 = iClose(_Symbol, PERIOD_M5, 1), o1 = iOpen(_Symbol, PERIOD_M5, 1);
   double nextLot = NormalizeLot(MathMin(g_cycleInitLot * MathPow(InpFastLotMult, g_gridOpened + 1), InpMaxTotalLots - b.totalLots));
   if(nextLot <= 0.0) return;

   if(b.buyLots > 0.0 && b.sellLots == 0.0 && ask <= (b.lowestBuy - step) && g_brain.zScoreM5 <= -1.6 && c1 > o1)
   {
      if(OpenBXQOrderSLTP(true, nextLot, 0.0, 0.0, StringFormat("BXQ2|MREC_B#%d", g_gridOpened + 1)))
      {
         // Clear single-order TP so basket exits at unified geometric BE!
         for(int i = PositionsTotal() - 1; i >= 0; i--)
         {
            ulong tk = PositionGetTicket(i);
            if(IsManagedPos(tk)) g_trade.PositionModify(tk, 0.0, 0.0);
         }
         g_gridOpened++;
         g_lastRecAction = now;
      }
   }
   else if(b.sellLots > 0.0 && b.buyLots == 0.0 && bid >= (b.highestSell + step) && g_brain.zScoreM5 >= 1.6 && c1 < o1)
   {
      if(OpenBXQOrderSLTP(false, nextLot, 0.0, 0.0, StringFormat("BXQ2|MREC_S#%d", g_gridOpened + 1)))
      {
         for(int i = PositionsTotal() - 1; i >= 0; i--)
         {
            ulong tk = PositionGetTicket(i);
            if(IsManagedPos(tk)) g_trade.PositionModify(tk, 0.0, 0.0);
         }
         g_gridOpened++;
         g_lastRecAction = now;
      }
   }
}

//+------------------------------------------------------------------+
//| Main Autonomous Engine v2.8 (Closed-M5, Anti-Churn, Positive EV) |
//+------------------------------------------------------------------+
void ProcessBXQ()
{
   datetime now = TimeCurrent();
   CheckDailyQuotaReset();

   if((now - g_lastNewsCheck) >= 60)  { UpdateNewsFilter();      g_lastNewsCheck = now; }
   if((now - g_lastCfRefresh) >= 10)  { RefreshCashflowStats();  g_lastCfRefresh = now; }
   if((now - g_lastBrainTick) >= 2)   { AnalyzeMarketBrain();    g_lastBrainTick = now; }
   UpdateConsecLossGuard();

   BasketInfo b = InspectBasket();
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   int    spr = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);

   double maxLossUSD   = bal * (InpMaxDailyLossPct / 100.0);
   double dailyGoalUSD = ComputeDailyGoalUSD();
   bool dailyLossHit   = (g_cf.todayPnL <= -maxLossUSD && maxLossUSD > 0.0);
   bool dailyGoalHit   = (InpStopAtDailyGoal && dailyGoalUSD > 0.0 && g_cf.todayPnL >= dailyGoalUSD);

   if(!g_isTester && InpEnableAI && CountKeys() > 0 && (now - g_lastAICall) >= InpAIIntervalSec && !g_inNewsWindow)
      QueryGeminiBrain(b.count == 0 ? "SCAN_ENTRY" : "MONITOR_CYCLE", b);

   //=== CASE 1: FLAT — WAIT FOR HIGH-EXPECTANCY CLOSED-M5 SETUP ===
   if(b.count == 0)
   {
      if(g_inCycle)
      {
         double closedNet = bal - g_cycleBaseBal;
         g_lastActionLog = StringFormat("CLOSED %+.2f USD", closedNet);
         ResetCycleState();
         g_lastCycleClose = now;
         RefreshCashflowStats();
      }

      if(!g_runtimeAutoOn || !InpAutoTrading || g_inNewsWindow || dailyLossHit || dailyGoalHit) return;
      if(IsRolloverOrBadSession() || now < g_lossCooldownUntil) return;
      if((now - g_lastCycleClose) < InpEntryCooldownSec) return;
      if(spr > InpMaxSpreadPts || g_brain.spreadATRRatio > InpMaxSpreadATRRatio) return;
      if(InpOneTradePerM5Bar && g_brain.barM5Time > 0 && g_brain.barM5Time == g_lastEntryBarM5) return;
      if(g_brain.strategy == "DEFENSE" || g_brain.signalDir == "WAIT") return;

      if(!g_isTester && InpAIMode == AI_STRICT_GATE && InpEnableAI && CountKeys() > 0)
      {
         if(g_aiBias != g_brain.signalDir || g_aiConf < InpAIMinConfidence) return;
      }
      if(!g_isTester && InpAIMode == AI_ADVISORY_FREE && g_aiConf >= 80 &&
         ((g_brain.signalDir == "BUY" && g_aiBias == "SELL") || (g_brain.signalDir == "SELL" && g_aiBias == "BUY")))
         return;

      double atr    = MathMax(1.0, g_brain.atrM5);
      double slDist = MathMax(DEF_GRID_STEP_MIN, atr * InpHardSL_ATR);
      double tpDist = slDist * MathMax(1.20, InpInitialTP_R);
      double lot    = ComputeEntryLotForSL(slDist);
      bool   isBuy  = (g_brain.signalDir == "BUY");
      double slPx   = isBuy ? (ask - slDist) : (bid + slDist);
      double tpPx   = (InpSystemMode == MODE_QUANT_PRECISION) ? (isBuy ? (ask + tpDist) : (bid - tpDist)) : 0.0;
      string cmt    = SafeComment("BXQ2|" + g_brain.strategy + "|M5");

      if(OpenBXQOrderSLTP(isBuy, lot, slPx, tpPx, cmt))
      {
         g_lastEntryBarM5 = g_brain.barM5Time;
         SendTelegram(StringFormat("⚡ <b>BXQ v2.8 %s</b> %.2fL <code>%s</code>\nStrat: <code>%s</code> | KER:%.2f Z:%.2f\nSL: <code>%s</code> | TP: <code>%s</code> (Risk %.2f%%)",
                                   isBuy ? "BUY" : "SELL", lot, _Symbol, g_brain.strategy, g_brain.kerM5, g_brain.zScoreM5,
                                   DoubleToString(slPx, _Digits), tpPx > 0 ? DoubleToString(tpPx, _Digits) : "GEO-BE", g_kellyRiskPct));
      }
      return;
   }

   //=== CASE 2: ACTIVE CYCLE ===
   if(!g_inCycle)
      StartNewCycle(b);

   if(InpSystemMode == MODE_FAST_RECOVERY)
      ManageFastMicroRecovery(b);
   else
      ManagePrecisionRPosition(b);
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
   Lbl("BRAND", x + 12, y + 6, "BXQ v2.8 // QUANT EXPECTANCY & CHANDELIER ENGINE", cGold, UI_FONT_SIZE + 1);

   string modeState = !g_runtimeAutoOn ? "PAUSED"
                    : (TimeCurrent() < g_lossCooldownUntil ? "STREAK PAUSE"
                    : (IsRolloverOrBadSession() ? "ROLLOVER"
                    : (g_cycleTimeStopHit ? "TIME TIGHT"
                    : (g_cyclePartialDone ? "RUNNER TRAIL"
                    : (g_tslTriggered ? "CHANDELIER"
                    : (g_beTriggered ? "BE LOCKED"
                    : (g_inCycle ? (InpSystemMode == MODE_FAST_RECOVERY ? "FAST REC" : "IN R-TRADE")
                    : (g_inNewsWindow ? "NEWS WAIT" : "SCANNING"))))))));
   color stClr = (!g_runtimeAutoOn || TimeCurrent() < g_lossCooldownUntil || IsRolloverOrBadSession()) ? cRed
               : ((g_cyclePartialDone || g_tslTriggered || g_beTriggered) ? cGreen
               : (g_inCycle ? cGold : (g_inNewsWindow ? cRed : cGreen)));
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

   Lbl("L_CF4", lx, cy, "Kelly / Risk:", cMuted);
   Lbl("V_CF4", lv, cy, StringFormat("Risk %.2f%% (f*=%.2f) | Streak:%dL", g_kellyRiskPct, g_kellyEdgeF, g_consecLosses), g_consecLosses >= 2 ? cRed : cMuted);

   // Card L3: R-Multiple, Partial TP, Chandelier & Time-Stop
   ly += 98;
   Rect("CARD_L3", col1X, ly, colW, 152, cCard, cBorder);
   Lbl("H_RC", lx, ly + 5, "EXPECTANCY, PARTIAL TP & CHANDELIER ENGINE", cCyan);
   cy = ly + 23;

   Lbl("L_SL1", lx, cy, "Mode / HardSL:", cMuted);
   Lbl("V_SL1", lv, cy, StringFormat("%s | %.1fxATR TP:%.1fR", InpSystemMode == MODE_FAST_RECOVERY ? "FAST_REC" : "PREC_R", InpHardSL_ATR, InpInitialTP_R), cGold); cy += rh;

   double curR = (g_inCycle && g_cycleInitRiskUSD > 0.0) ? (b.floatingPnL / g_cycleInitRiskUSD) : 0.0;
   Lbl("L_SL2", lx, cy, "Live R / State:", cMuted);
   Lbl("V_SL2", lv, cy, g_inCycle ? StringFormat("%+.2fR | %s", curR, g_cyclePartialDone ? "50% RUNNER" : "FULL POS") : "Ready (closed M5 gate)", curR >= 0 ? cGreen : cRed); cy += rh;

   Lbl("L_SL3", lx, cy, "SL / Locked:", cMuted);
   Lbl("V_SL3", lv, cy, b.activeSL > 0.0 ? StringFormat("SL %s (%+.0f USD)", DoubleToString(b.activeSL, _Digits), b.lockedProfit) : "None yet", b.lockedProfit > 0.0 ? cGreen : cMuted); cy += rh;

   Lbl("L_TG", lx, cy, "Partial / Time:", cMuted);
   Lbl("V_TG", lv, cy, StringFormat("PT:%d @+%.1fR | TS:%d (%dh)", g_partialTPCount, InpPartialTP_R, g_timeStopCount, InpMaxHoldHours), cText); cy += rh;

   double nextG = 0.0;
   if(InpSystemMode == MODE_FAST_RECOVERY && g_inCycle && g_gridOpened < InpFastMaxAdds)
   {
      double st = MathMax(DEF_GRID_STEP_MIN, g_brain.atrM5 * InpFastStepATR) * MathPow(1.25, g_gridOpened);
      if(b.buyLots > 0 && b.lowestBuy > 0) nextG = b.lowestBuy - st;
      else if(b.sellLots > 0 && b.highestSell > 0) nextG = b.highestSell + st;
   }
   Lbl("L_GD", lx, cy, "FastRec / Cap:", cMuted);
   Lbl("V_GD", lv, cy, InpSystemMode == MODE_FAST_RECOVERY ? StringFormat("%d/%d @ %s | Cap %.1f%%", g_gridOpened, InpFastMaxAdds, nextG > 0 ? DoubleToString(nextG, _Digits) : "-", InpMaxBasketLossPct) : "OFF (Precision R-Mode)", InpSystemMode == MODE_FAST_RECOVERY ? cGold : cMuted); cy += rh;

   Lbl("L_HD", lx, cy, "Chandelier/Cost:", cMuted);
   Lbl("V_HD", lv, cy, StringFormat("%.1fxATR(%db) | Spr/ATR:%.1f%%", InpChandelierATR, InpChandelierBars, g_brain.spreadATRRatio * 100.0), g_brain.spreadATRRatio <= InpMaxSpreadATRRatio ? cGreen : cRed); cy += rh;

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

   Lbl("L_BB", rx, cy, "KER / Z-Score:", cMuted);
   Lbl("V_BB", rv, cy, StringFormat("KER %.2f | Z %+.2f | BB%.0f%%", g_brain.kerM5, g_brain.zScoreM5, g_brain.bbPosM5 * 100.0), cGold);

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
   HLine("SW_HI", g_brain.swingHi15, cRed,   STYLE_DOT, "BXQ2 M15 Resistance");
   HLine("SW_LO", g_brain.swingLo15, cGreen, STYLE_DOT, "BXQ2 M15 Support");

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
      if(InpSystemMode == MODE_FAST_RECOVERY) ManageFastMicroRecovery(b);
      else ManagePrecisionRPosition(b);
      b = InspectBasket();
   }

   if(!g_isTester)
      EventSetMillisecondTimer(1000);
   UpdateDashboard(b);

   SendTelegram(StringFormat("🚀 <b>BXQ v2.8 Started</b>\nSymbol: <code>%s</code> | Bal: <code>$%.2f</code>\nAPI Pool: <code>%d/4</code> | SL Profile: <code>%s</code>",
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
