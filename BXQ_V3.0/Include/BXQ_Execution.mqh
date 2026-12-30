//+------------------------------------------------------------------+
//|                                                BXQ_Execution.mqh |
//|     BXQ V3.0 — Verified Trade Execution, Retries & Position Scan |
//|     Checks CTrade bool, retcode, deal, order, filled & remaining |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_EXECUTION_MQH
#define BXQ_V3_EXECUTION_MQH

#include <Trade\Trade.mqh>
#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"

//--- Determine if a retcode is transient and safe to retry
bool IsRetryableRetcode(uint rc)
{
   switch(rc)
   {
      case TRADE_RETCODE_REQUOTE:
      case TRADE_RETCODE_PRICE_OFF:
      case TRADE_RETCODE_PRICE_CHANGED:
      case TRADE_RETCODE_CONNECTION:
      case TRADE_RETCODE_TIMEOUT:
      case TRADE_RETCODE_TOO_MANY_REQUESTS:
      case TRADE_RETCODE_LOCKED:
      case TRADE_RETCODE_ERROR:
         return true;
      default:
         return false;
   }
}

//--- Identify whether currently selected position belongs to BXQ main magic (or optional manual)
bool IsMainManagedMagic(ulong magic, const SBXQConfig &cfg)
{
   if(magic == cfg.magicNumber) return true;
   if(cfg.manageManualPos && magic == 0) return true;
   return false;
}

//--- Identify whether a position ticket is managed by BXQ (optionally include amort magic)
bool IsManagedTicket(ulong ticket, const SBXQConfig &cfg, bool includeAmort = false)
{
   if(!PositionSelectByTicket(ticket)) return false;
   if(PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
   if(IsMainManagedMagic(mg, cfg)) return true;
   if(includeAmort && mg == cfg.amortMagic) return true;
   return false;
}

//--- Exact net P/L of currently selected position (profit + swap + proportional entry comm/fee)
double CalcSelectedPositionNetPnL()
{
   double net    = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   double posVol = PositionGetDouble(POSITION_VOLUME);
   long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
   if(posId <= 0 || posVol <= 0.0) return net;

   if(!HistorySelectByPosition((ulong)posId)) return net;
   double inVol = 0.0, inCosts = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
      {
         inVol   += HistoryDealGetDouble(d, DEAL_VOLUME);
         inCosts += HistoryDealGetDouble(d, DEAL_COMMISSION)
                  + HistoryDealGetDouble(d, DEAL_FEE);
      }
   }
   if(inVol > 0.0)
      net += inCosts * MathMin(1.0, posVol / inVol);
   return net;
}

//--- Collect all managed positions into an array and fill basket summary
int ScanManagedPositions(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                         SBXQPositionRec &recs[], SBXQBasketInfo &basket, bool includeAmort = true)
{
   ArrayResize(recs, 0);
   ZeroMemory(basket);
   basket.primarySide   = -1;
   basket.allMainHaveSL = true;

   double wBuy = 0.0, wSell = 0.0;
   int count = 0;
   int total = PositionsTotal();

   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsManagedTicket(tk, cfg, includeAmort)) continue;

      ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool isAmort = (mg == cfg.amortMagic);
      bool isBuy   = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double vol   = PositionGetDouble(POSITION_VOLUME);
      double op    = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      double netP  = CalcSelectedPositionNetPnL();

      if(count < BXQ_MAX_POS_SCAN)
      {
         ArrayResize(recs, count + 1);
         recs[count].ticket    = tk;
         recs[count].posId     = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
         recs[count].magic     = mg;
         recs[count].isBuy     = isBuy;
         recs[count].isAmort   = isAmort;
         recs[count].volume    = vol;
         recs[count].openPrice = op;
         recs[count].sl        = sl;
         recs[count].tp        = tp;
         recs[count].profit    = PositionGetDouble(POSITION_PROFIT);
         recs[count].swap      = PositionGetDouble(POSITION_SWAP);
         recs[count].netPnL    = netP;
         recs[count].entryComm = netP - (recs[count].profit + recs[count].swap);
         recs[count].pnlPerLot = (vol > 0.0) ? (netP / vol) : 0.0;
         recs[count].openTime  = (datetime)PositionGetInteger(POSITION_TIME);
         recs[count].comment   = PositionGetString(POSITION_COMMENT);
         count++;
      }

      basket.totalCount++;
      if(isAmort)
      {
         basket.amortCount++;
         basket.amortLots           += vol;
         basket.amortFloatingNetPnL += netP;
      }
      else
      {
         basket.mainCount++;
         basket.floatingNetPnL += netP;
         if(sl <= 0.0) basket.allMainHaveSL = false;
         if(isBuy)
         {
            basket.buyLots += vol;
            wBuy += vol * op;
            if(basket.lowestBuy == 0.0 || op < basket.lowestBuy) basket.lowestBuy = op;
         }
         else
         {
            basket.sellLots += vol;
            wSell += vol * op;
            if(basket.highestSell == 0.0 || op > basket.highestSell) basket.highestSell = op;
         }
      }
   }

   int d = spec.valid ? spec.volDigits : 2;
   basket.buyLots   = NormalizeDouble(basket.buyLots, d);
   basket.sellLots  = NormalizeDouble(basket.sellLots, d);
   basket.amortLots = NormalizeDouble(basket.amortLots, d);
   basket.netLots   = NormalizeDouble(basket.buyLots - basket.sellLots, d);
   basket.totalLots = NormalizeDouble(basket.buyLots + basket.sellLots + basket.amortLots, d);
   if(basket.buyLots > 0.0)  basket.avgBuy  = wBuy / basket.buyLots;
   if(basket.sellLots > 0.0) basket.avgSell = wSell / basket.sellLots;
   if(basket.mainCount == 0) basket.allMainHaveSL = false;

   if(basket.netLots > 0.0)      basket.primarySide = 0;
   else if(basket.netLots < 0.0) basket.primarySide = 1;
   else if(basket.buyLots > 0.0) basket.primarySide = 0;
   return count;
}

//--- Count open managed positions (re-enumeration helper for close verification)
int CountRemainingManagedPositions(const SBXQConfig &cfg, bool includeAmort = true, bool includeAllOtherSys = false)
{
   int rem = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(includeAllOtherSys)
      {
         rem++;
         continue;
      }
      if(IsManagedTicket(tk, cfg, includeAmort))
         rem++;
   }
   return rem;
}

//--- Count managed pending orders
int CountRemainingManagedPending(const SBXQConfig &cfg, bool includeAmort = true)
{
   int rem = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      ulong mg = (ulong)OrderGetInteger(ORDER_MAGIC);
      if(IsMainManagedMagic(mg, cfg) || (includeAmort && mg == cfg.amortMagic))
         rem++;
   }
   return rem;
}

//--- Trade Executor class wrapping CTrade with full result verification
class CBXQExecutor
{
private:
   CTrade         m_trade;
   SBXQExecResult m_lastRes;
   string         m_lastCloseVerify;

   void ResetResult(double reqVol)
   {
      ZeroMemory(m_lastRes);
      m_lastRes.requestedVol = reqVol;
      m_lastRes.remainingVol = reqVol;
   }

   void CaptureTradeResult(bool boolOk, double requestedPrice, bool isBuy, const SBXQSymbolSpec &spec, double reqVol)
   {
      m_lastRes.retcode      = m_trade.ResultRetcode();
      m_lastRes.deal         = m_trade.ResultDeal();
      m_lastRes.order        = m_trade.ResultOrder();
      m_lastRes.executedVol  = m_trade.ResultVolume();
      m_lastRes.execPrice    = m_trade.ResultPrice();
      m_lastRes.lastError    = GetLastError();
      m_lastRes.remainingVol = MathMax(0.0, reqVol - m_lastRes.executedVol);
      if(requestedPrice > 0.0 && m_lastRes.execPrice > 0.0 && spec.point > 0.0)
      {
         double diff = isBuy ? (m_lastRes.execPrice - requestedPrice) : (requestedPrice - m_lastRes.execPrice);
         m_lastRes.slippagePts = diff / spec.point;
      }
      bool rcOk = (m_lastRes.retcode == TRADE_RETCODE_DONE ||
                   m_lastRes.retcode == TRADE_RETCODE_DONE_PARTIAL ||
                   m_lastRes.retcode == TRADE_RETCODE_PLACED);
      m_lastRes.ok = (boolOk && rcOk);
      m_lastRes.summary = StringFormat("ok=%s rc=%u deal=%I64u ord=%I64u vol=%.3f/%.3f px=%.3f slip=%.1fpt",
                                       m_lastRes.ok ? "Y" : "N", m_lastRes.retcode,
                                       m_lastRes.deal, m_lastRes.order,
                                       m_lastRes.executedVol, reqVol,
                                       m_lastRes.execPrice, m_lastRes.slippagePts);
   }

public:
   CBXQExecutor() { ZeroMemory(m_lastRes); m_lastCloseVerify = "NONE"; }

   SBXQExecResult LastResult()      const { return m_lastRes; }
   string         LastCloseVerify() const { return m_lastCloseVerify; }

   void Configure(ulong magic, int maxSlippagePts, const SBXQSymbolSpec &spec)
   {
      m_trade.SetExpertMagicNumber(magic);
      m_trade.SetDeviationInPoints(MathMax(1, maxSlippagePts));
      m_trade.SetAsyncMode(false);
      m_trade.SetTypeFilling(ResolveFillingMode(spec));
   }

   //--- Open verified market order with mandatory SL check
   bool OpenMarket(const SBXQSymbolSpec &spec, ulong magic, int maxSlippagePts,
                   bool isBuy, double volume, double slPx, double tpPx,
                   const string comment, int maxRetries = 2)
   {
      double lot = NormalizeLotDynamic(spec, volume);
      ResetResult(lot);
      if(lot <= 0.0)
      {
         m_lastRes.summary = "Rejected: normalized lot <= 0";
         return false;
      }
      if(!IsSymbolTradable(spec, false))
      {
         m_lastRes.summary = "Rejected: symbol not tradable";
         return false;
      }

      Configure(magic, maxSlippagePts, spec);
      string cmt = SafeComment(comment);
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);
      double slN = (slPx > 0.0) ? NormalizePriceDynamic(spec, slPx) : 0.0;
      double tpN = (tpPx > 0.0) ? NormalizePriceDynamic(spec, tpPx) : 0.0;

      for(int attempt = 0; attempt <= maxRetries; attempt++)
      {
         double bid, ask, sprPts, sprPx;
         GetLiveSpread(spec, bid, ask, sprPts, sprPx);
         double entryPx = isBuy ? ask : bid;
         string stopErr = "";
         if(!ValidateSLTPForEntry(spec, isBuy, entryPx, slN, tpN, stopErr))
         {
            m_lastRes.summary = "Rejected: " + stopErr;
            return false;
         }

         double reqMargin = 0.0;
         if(!CalcExactMarginUSD(spec, isBuy, lot, entryPx, reqMargin))
         {
            m_lastRes.summary = "Rejected: OrderCalcMargin failed";
            return false;
         }
         double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
         if(freeMargin < reqMargin)
         {
            m_lastRes.summary = StringFormat("Rejected: free margin %.2f < req %.2f", freeMargin, reqMargin);
            return false;
         }

         ResetLastError();
         bool bOk = isBuy ? m_trade.Buy(lot, spec.symbol, 0.0, slN, tpN, cmt)
                          : m_trade.Sell(lot, spec.symbol, 0.0, slN, tpN, cmt);
         CaptureTradeResult(bOk, entryPx, isBuy, spec, lot);

         if(m_lastRes.ok)
            return true;
         if(!IsRetryableRetcode(m_lastRes.retcode) || attempt == maxRetries)
            return false;
         if(!isTester) Sleep(60);
      }
      return false;
   }

   //--- Modify SL/TP with strict StopsLevel/FreezeLevel validation (never wipes SL to 0.0!)
   bool ModifySLTP(const SBXQSymbolSpec &spec, ulong ticket, double newSL, double newTP, bool allowZeroSL = false)
   {
      ResetResult(0.0);
      if(!PositionSelectByTicket(ticket))
      {
         m_lastRes.summary = "Modify failed: ticket not found";
         return false;
      }
      if(!allowZeroSL && newSL <= 0.0)
      {
         m_lastRes.summary = "Blocked: refusing to clear SL to 0.0";
         return false;
      }

      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      ulong mg   = (ulong)PositionGetInteger(POSITION_MAGIC);
      double bid, ask, sprPts, sprPx;
      GetLiveSpread(spec, bid, ask, sprPts, sprPx);

      double slN = (newSL > 0.0) ? NormalizePriceDynamic(spec, newSL) : 0.0;
      double tpN = (newTP > 0.0) ? NormalizePriceDynamic(spec, newTP) : 0.0;
      if(slN > 0.0)
      {
         string err = "";
         if(!ValidateSLModify(spec, isBuy, bid, ask, slN, err))
         {
            m_lastRes.summary = "Modify blocked: " + err;
            return false;
         }
      }

      m_trade.SetExpertMagicNumber(mg);
      ResetLastError();
      bool bOk = m_trade.PositionModify(ticket, slN, tpN);
      CaptureTradeResult(bOk, isBuy ? bid : ask, isBuy, spec, PositionGetDouble(POSITION_VOLUME));
      return m_lastRes.ok;
   }

   //--- Partial or full close of a specific position ticket with verification & retries
   bool ClosePartial(const SBXQSymbolSpec &spec, int maxSlippagePts, ulong ticket,
                     double closeVol, const string comment, int maxRetries = 3)
   {
      ResetResult(closeVol);
      if(!PositionSelectByTicket(ticket))
      {
         m_lastRes.summary = "ClosePartial: ticket already closed/missing";
         return false;
      }
      if(!IsSymbolTradable(spec, true))
      {
         m_lastRes.summary = "ClosePartial rejected: symbol disabled";
         return false;
      }

      double posVol = PositionGetDouble(POSITION_VOLUME);
      double reqVol = NormalizeLotDynamic(spec, closeVol);
      if(reqVol <= 0.0)
      {
         m_lastRes.summary = "ClosePartial rejected: vol < volMin";
         return false;
      }
      // Prevent leaving unusable residual dust below SYMBOL_VOLUME_MIN
      if(reqVol >= posVol - spec.volMin + 1e-10)
         reqVol = posVol;

      ulong mg   = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      string sym = PositionGetString(POSITION_SYMBOL);
      string cmt = SafeComment(comment);
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);

      for(int attempt = 0; attempt <= maxRetries; attempt++)
      {
         if(!PositionSelectByTicket(ticket))
         {
            m_lastRes.ok           = true;
            m_lastRes.remainingVol = 0.0;
            m_lastRes.summary      = "Position confirmed gone";
            return true;
         }

         double bid = SymbolInfoDouble(sym, SYMBOL_BID);
         double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
         double refPx = isBuy ? bid : ask;

         MqlTradeRequest req;
         MqlTradeResult  res;
         ZeroMemory(req);
         ZeroMemory(res);
         req.action       = TRADE_ACTION_DEAL;
         req.symbol       = sym;
         req.position     = ticket;
         req.volume       = reqVol;
         req.type         = isBuy ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
         req.price        = refPx;
         req.deviation    = (ulong)MathMax(1, maxSlippagePts);
         req.magic        = mg;
         req.comment      = cmt;
         req.type_time    = ORDER_TIME_GTC;
         req.type_filling = ResolveFillingMode(spec);

         ResetLastError();
         bool sent = OrderSend(req, res);
         m_lastRes.retcode      = res.retcode;
         m_lastRes.deal         = res.deal;
         m_lastRes.order        = res.order;
         m_lastRes.executedVol  = res.volume;
         m_lastRes.execPrice    = res.price;
         m_lastRes.lastError    = GetLastError();
         if(refPx > 0.0 && res.price > 0.0 && spec.point > 0.0)
         {
            double diff = isBuy ? (refPx - res.price) : (res.price - refPx);
            m_lastRes.slippagePts = diff / spec.point;
         }

         double leftVol = 0.0;
         if(PositionSelectByTicket(ticket))
            leftVol = PositionGetDouble(POSITION_VOLUME);
         m_lastRes.remainingVol = leftVol;

         bool rcOk = (res.retcode == TRADE_RETCODE_DONE || res.retcode == TRADE_RETCODE_DONE_PARTIAL);
         m_lastRes.ok = (sent && rcOk);
         m_lastRes.summary = StringFormat("ok=%s rc=%u deal=%I64u exec=%.3f rem=%.3f",
                                          m_lastRes.ok ? "Y" : "N", res.retcode, res.deal, res.volume, leftVol);

         if(m_lastRes.ok && (reqVol < posVol - 1e-10 || leftVol <= 1e-10))
            return true;
         if(res.retcode == TRADE_RETCODE_DONE_PARTIAL && leftVol > 0.0)
         {
            // Continue closing remaining requested volume
            reqVol = NormalizeLotDynamic(spec, MathMax(0.0, reqVol - res.volume));
            if(reqVol <= 0.0) return true;
         }
         if(!IsRetryableRetcode(res.retcode) && res.retcode != TRADE_RETCODE_DONE_PARTIAL)
            return false;
         if(attempt < maxRetries && !isTester) Sleep(80);
      }
      return false;
   }

   //--- Close entire ticket and confirm it is gone (or volume == 0)
   bool CloseTicket(const SBXQSymbolSpec &spec, int maxSlippagePts, ulong ticket,
                    const string comment, int maxRetries = 3)
   {
      if(!PositionSelectByTicket(ticket)) return true;
      double posVol = PositionGetDouble(POSITION_VOLUME);
      bool ok = ClosePartial(spec, maxSlippagePts, ticket, posVol, comment, maxRetries);
      return (ok && !PositionSelectByTicket(ticket));
   }

   //--- Verified CloseBy (hedging accounts only, returns false if unsupported or failed)
   bool CloseByPair(const SBXQSymbolSpec &spec, ulong ticketA, ulong ticketB)
   {
      ResetResult(0.0);
      if(!spec.supportsCloseBy)
      {
         m_lastRes.summary = "CloseBy unsupported on this account/symbol";
         return false;
      }
      if(!PositionSelectByTicket(ticketA) || !PositionSelectByTicket(ticketB))
      {
         m_lastRes.summary = "CloseBy failed: ticket missing";
         return false;
      }
      m_trade.SetTypeFilling(ResolveFillingMode(spec));
      ResetLastError();
      bool bOk = m_trade.PositionCloseBy(ticketA, ticketB);
      CaptureTradeResult(bOk, 0.0, true, spec, 0.0);
      return m_lastRes.ok;
   }

   //--- Cancel all managed pending orders and verify 0 remain
   bool CancelManagedPendingOrders(const SBXQConfig &cfg, bool includeAmort = true, int maxPasses = 3)
   {
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);
      for(int pass = 0; pass < maxPasses; pass++)
      {
         int rem = 0;
         for(int i = OrdersTotal() - 1; i >= 0; i--)
         {
            ulong tk = OrderGetTicket(i);
            if(tk == 0) continue;
            if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
            ulong mg = (ulong)OrderGetInteger(ORDER_MAGIC);
            if(!IsMainManagedMagic(mg, cfg) && !(includeAmort && mg == cfg.amortMagic)) continue;
            rem++;
            ResetLastError();
            bool bOk = m_trade.OrderDelete(tk);
            SBXQSymbolSpec emptySpec;
            ZeroMemory(emptySpec);
            CaptureTradeResult(bOk, 0.0, true, emptySpec, 0.0);
         }
         if(CountRemainingManagedPending(cfg, includeAmort) == 0)
            return true;
         if(rem == 0) return true;
         if(!isTester) Sleep(60);
      }
      return (CountRemainingManagedPending(cfg, includeAmort) == 0);
   }

   //--- Verified CloseAllBXQ(): returns TRUE ONLY when EVERY target position is confirmed closed!
   bool CloseAllBXQ(const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                    const string comment, bool includeAmort = true,
                    bool includeAllOtherSys = false, int maxPasses = 5)
   {
      bool isTester = (bool)MQLInfoInteger(MQL_TESTER);
      int attempts = MathMax(1, maxPasses);

      for(int pass = 0; pass < attempts; pass++)
      {
         int seen = 0;
         for(int i = PositionsTotal() - 1; i >= 0; i--)
         {
            ulong tk = PositionGetTicket(i);
            if(tk == 0 || !PositionSelectByTicket(tk)) continue;
            if(!includeAllOtherSys && !IsManagedTicket(tk, cfg, includeAmort)) continue;

            seen++;
            // For non-chart symbols when includeAllOtherSys=true, refresh spec dynamically
            SBXQSymbolSpec useSpec = spec;
            string pSym = PositionGetString(POSITION_SYMBOL);
            if(pSym != spec.symbol) RefreshSymbolSpec(pSym, useSpec);

            double vol = PositionGetDouble(POSITION_VOLUME);
            ClosePartial(useSpec, cfg.maxSlippagePts, tk, vol, comment, 1);
         }

         int remaining = CountRemainingManagedPositions(cfg, includeAmort, includeAllOtherSys);
         if(remaining == 0)
         {
            m_lastCloseVerify = StringFormat("VERIFIED 0 REM (pass %d)", pass + 1);
            return true;
         }
         if(seen == 0 && remaining == 0)
         {
            m_lastCloseVerify = "VERIFIED 0 REM";
            return true;
         }
         if(!isTester) Sleep(100);
      }

      int finalRem = CountRemainingManagedPositions(cfg, includeAmort, includeAllOtherSys);
      m_lastCloseVerify = StringFormat("FAILED: %d POS STILL OPEN", finalRem);
      return (finalRem == 0);
   }
};

#endif
//+------------------------------------------------------------------+
