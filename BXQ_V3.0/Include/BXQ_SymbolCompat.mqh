//+------------------------------------------------------------------+
//|                                             BXQ_SymbolCompat.mqh |
//|     BXQ V3.0 — Dynamic XAUUSD / Multi-Broker Compatibility Layer |
//|     Reads contract, volume, tick, stop/freeze, filling & modes   |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_SYMBOL_COMPAT_MQH
#define BXQ_V3_SYMBOL_COMPAT_MQH

#include "BXQ_Types.mqh"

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

#endif
//+------------------------------------------------------------------+
