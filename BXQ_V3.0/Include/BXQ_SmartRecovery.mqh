//+------------------------------------------------------------------+
//|                                            BXQ_SmartRecovery.mqh |
//|     BXQ V3.0 — Controlled Smart Recovery & Smart Pairing Engine  |
//|     Max 1 Recovery Add, <=50% initial lot, 1.8xATR, KER/Z-Score  |
//|     NEVER removes broker Hard SL. Always Risk-Manager gated.     |
//|     Legacy progressive grid, martingale & hedge EXCLUDED.        |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_SMART_RECOVERY_MQH
#define BXQ_V3_SMART_RECOVERY_MQH

#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"
#include "BXQ_Execution.mqh"
#include "BXQ_RiskManager.mqh"
#include "BXQ_RegimeAndEntry.mqh"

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

#endif
//+------------------------------------------------------------------+
