//+------------------------------------------------------------------+
//|                                          BXQ_PositionManager.mqh |
//|     BXQ V3.0 — Precision Position Management Engine              |
//|     Single coherent decision per event with strict precedence:   |
//|     1) Hard Basket SL  2) Basket TP  3) Pre-Break Flatten        |
//|     4) Time-Stop       5) Partial TP 6) BE Lock  7) Chandelier   |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_POSITION_MANAGER_MQH
#define BXQ_V3_POSITION_MANAGER_MQH

#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"
#include "BXQ_Execution.mqh"
#include "BXQ_RegimeAndEntry.mqh"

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

#endif
//+------------------------------------------------------------------+
