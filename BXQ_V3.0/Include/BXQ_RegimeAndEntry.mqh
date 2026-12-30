//+------------------------------------------------------------------+
//|                                           BXQ_RegimeAndEntry.mqh |
//|     BXQ V3.0 — Regime Classifier, News/Gap/Session Filters       |
//|     & 6-Strategy Hybrid Closed-M5 Entry Engine                   |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_REGIME_AND_ENTRY_MQH
#define BXQ_V3_REGIME_AND_ENTRY_MQH

#include "BXQ_Types.mqh"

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

#endif
//+------------------------------------------------------------------+
