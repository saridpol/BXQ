//+------------------------------------------------------------------+
//|                                              BXQ_SwingUnwind.mqh |
//|     BXQ V3.0 — Optional Experimental Swing-Extreme Unwind        |
//|     DISABLED BY DEFAULT. Strictly Risk-Manager gated, persisted, |
//|     bounded attempts, cooldown, verified re-lock & emergency     |
//|     abort support. Derived from audited V2.6/V2.7 concepts.      |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_SWING_UNWIND_MQH
#define BXQ_V3_SWING_UNWIND_MQH

#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"
#include "BXQ_Execution.mqh"
#include "BXQ_RiskManager.mqh"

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

#endif
//+------------------------------------------------------------------+
