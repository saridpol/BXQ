//+------------------------------------------------------------------+
//|                                              BXQ_RiskManager.mqh |
//|     BXQ V3.0 — Single-Authority Unified Risk Manager             |
//|     Exclusively uses OrderCalcProfit() — ZERO fallback lots!     |
//|     Every trade/recovery/unwind/amort must pass ApproveExposure. |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_RISK_MANAGER_MQH
#define BXQ_V3_RISK_MANAGER_MQH

#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"
#include "BXQ_Execution.mqh"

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

#endif
//+------------------------------------------------------------------+
