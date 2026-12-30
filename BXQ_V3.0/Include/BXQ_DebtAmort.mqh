//+------------------------------------------------------------------+
//|                                                BXQ_DebtAmort.mqh |
//|     BXQ V3.0 — Optional Experimental Debt Amortization Engine    |
//|     DISABLED BY DEFAULT. Separate Magic, max 1 open, mandatory   |
//|     SL/TP, OrderCalcProfit() sizing (ZERO fallback lot!),        |
//|     persisted watermark (no double-count), Unified Risk Budget!  |
//|     NOTE: Additional micro-scalp trading carries real risk;      |
//|     it is NOT guaranteed debt repayment.                         |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_DEBT_AMORT_MQH
#define BXQ_V3_DEBT_AMORT_MQH

#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"
#include "BXQ_Execution.mqh"
#include "BXQ_RiskManager.mqh"
#include "BXQ_RegimeAndEntry.mqh"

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

#endif
//+------------------------------------------------------------------+
