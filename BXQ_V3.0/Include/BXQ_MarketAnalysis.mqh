//+------------------------------------------------------------------+
//|                                           BXQ_MarketAnalysis.mqh |
//|     BXQ V3.0 — Validated Quant Market Analysis Engine            |
//|     Closed-M5 (Shift 1) base, validated handles & CopyBuffer()   |
//|     Indicators: EMA 9/21/50, ADX+DI, ATR 14/50, RSI, Stoch, BB,  |
//|                 CCI, Kaufman Efficiency Ratio (KER), Z-Score     |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_MARKET_ANALYSIS_MQH
#define BXQ_V3_MARKET_ANALYSIS_MQH

#include "BXQ_Types.mqh"
#include "BXQ_SymbolCompat.mqh"

class CBXQMarketAnalysis
{
private:
   // M1 timing handles
   int m_hEma9_M1;
   int m_hEma21_M1;
   int m_hRsi_M1;

   // M5 signal generation handles (closed shift=1!)
   int m_hEma9_M5;
   int m_hEma21_M5;
   int m_hEma50_M5;
   int m_hAdx_M5;
   int m_hAtr14_M5;
   int m_hAtr50_M5;
   int m_hRsi_M5;
   int m_hStoch_M5;
   int m_hBb_M5;
   int m_hCci_M5;

   // M15 trend confirmation handles
   int m_hEma9_M15;
   int m_hEma21_M15;
   int m_hAdx_M15;

   // H1 main trend handles
   int m_hEma21_H1;
   int m_hEma50_H1;

   bool m_initialized;

   bool ReadBuf(int handle, int bufferIdx, int shift, double &valOut)
   {
      valOut = 0.0;
      if(handle == INVALID_HANDLE) return false;
      double buf[1];
      ResetLastError();
      if(CopyBuffer(handle, bufferIdx, shift, 1, buf) != 1) return false;
      if(!MathIsValidNumber(buf[0]) || buf[0] == EMPTY_VALUE) return false;
      valOut = buf[0];
      return true;
   }

   bool CalcKER_M5(int period, double &kerOut)
   {
      kerOut = 0.0;
      if(period < 2) return false;
      double cNew = iClose(_Symbol, PERIOD_M5, 1);
      double cOld = iClose(_Symbol, PERIOD_M5, 1 + period);
      if(cNew <= 0.0 || cOld <= 0.0) return false;
      double direction = MathAbs(cNew - cOld);
      double volatility = 0.0;
      for(int i = 1; i <= period; i++)
      {
         double a = iClose(_Symbol, PERIOD_M5, i);
         double b = iClose(_Symbol, PERIOD_M5, i + 1);
         if(a <= 0.0 || b <= 0.0) return false;
         volatility += MathAbs(a - b);
      }
      if(volatility <= 1e-9) { kerOut = 0.0; return true; }
      kerOut = MathMax(0.0, MathMin(1.0, direction / volatility));
      return true;
   }

   bool CalcZScore_M5(int period, double &zOut)
   {
      zOut = 0.0;
      if(period < 5) return false;
      double sum = 0.0;
      for(int i = 1; i <= period; i++)
      {
         double c = iClose(_Symbol, PERIOD_M5, i);
         if(c <= 0.0) return false;
         sum += c;
      }
      double mean = sum / period;
      double varSum = 0.0;
      for(int i = 1; i <= period; i++)
      {
         double c = iClose(_Symbol, PERIOD_M5, i);
         double d = c - mean;
         varSum += d * d;
      }
      double stdev = MathSqrt(varSum / period);
      if(stdev <= 1e-9) { zOut = 0.0; return true; }
      zOut = (iClose(_Symbol, PERIOD_M5, 1) - mean) / stdev;
      return true;
   }

   void SafeRelease(int &h)
   {
      if(h != INVALID_HANDLE)
      {
         IndicatorRelease(h);
         h = INVALID_HANDLE;
      }
   }

public:
   CBXQMarketAnalysis()
   {
      m_hEma9_M1 = m_hEma21_M1 = m_hRsi_M1 = INVALID_HANDLE;
      m_hEma9_M5 = m_hEma21_M5 = m_hEma50_M5 = INVALID_HANDLE;
      m_hAdx_M5 = m_hAtr14_M5 = m_hAtr50_M5 = m_hRsi_M5 = INVALID_HANDLE;
      m_hStoch_M5 = m_hBb_M5 = m_hCci_M5 = INVALID_HANDLE;
      m_hEma9_M15 = m_hEma21_M15 = m_hAdx_M15 = INVALID_HANDLE;
      m_hEma21_H1 = m_hEma50_H1 = INVALID_HANDLE;
      m_initialized = false;
   }

   void Deinit()
   {
      SafeRelease(m_hEma9_M1);  SafeRelease(m_hEma21_M1); SafeRelease(m_hRsi_M1);
      SafeRelease(m_hEma9_M5);  SafeRelease(m_hEma21_M5); SafeRelease(m_hEma50_M5);
      SafeRelease(m_hAdx_M5);   SafeRelease(m_hAtr14_M5); SafeRelease(m_hAtr50_M5);
      SafeRelease(m_hRsi_M5);   SafeRelease(m_hStoch_M5); SafeRelease(m_hBb_M5);
      SafeRelease(m_hCci_M5);
      SafeRelease(m_hEma9_M15); SafeRelease(m_hEma21_M15); SafeRelease(m_hAdx_M15);
      SafeRelease(m_hEma21_H1); SafeRelease(m_hEma50_H1);
      m_initialized = false;
   }

   bool Init(const SBXQConfig &cfg, string &errOut)
   {
      errOut = "";
      Deinit();

      m_hEma9_M1   = iMA(_Symbol, PERIOD_M1,  cfg.emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma21_M1  = iMA(_Symbol, PERIOD_M1,  cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hRsi_M1    = iRSI(_Symbol, PERIOD_M1, cfg.rsiPeriod, PRICE_CLOSE);

      m_hEma9_M5   = iMA(_Symbol, PERIOD_M5,  cfg.emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma21_M5  = iMA(_Symbol, PERIOD_M5,  cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hEma50_M5  = iMA(_Symbol, PERIOD_M5,  cfg.emaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hAdx_M5    = iADX(_Symbol, PERIOD_M5, cfg.adxPeriod);
      m_hAtr14_M5  = iATR(_Symbol, PERIOD_M5, cfg.atrFastPeriod);
      m_hAtr50_M5  = iATR(_Symbol, PERIOD_M5, cfg.atrSlowPeriod);
      m_hRsi_M5    = iRSI(_Symbol, PERIOD_M5, cfg.rsiPeriod, PRICE_CLOSE);
      m_hStoch_M5  = iStochastic(_Symbol, PERIOD_M5, cfg.stochK, cfg.stochD, cfg.stochSlow, MODE_SMA, STO_LOWHIGH);
      m_hBb_M5     = iBands(_Symbol, PERIOD_M5, cfg.bbPeriod, 0, cfg.bbDev, PRICE_CLOSE);
      m_hCci_M5    = iCCI(_Symbol, PERIOD_M5, cfg.cciPeriod, PRICE_TYPICAL);

      m_hEma9_M15  = iMA(_Symbol, PERIOD_M15, cfg.emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma21_M15 = iMA(_Symbol, PERIOD_M15, cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hAdx_M15   = iADX(_Symbol, PERIOD_M15, cfg.adxPeriod);

      m_hEma21_H1  = iMA(_Symbol, PERIOD_H1,  cfg.emaMid,  0, MODE_EMA, PRICE_CLOSE);
      m_hEma50_H1  = iMA(_Symbol, PERIOD_H1,  cfg.emaSlow, 0, MODE_EMA, PRICE_CLOSE);

      if(m_hEma9_M1 == INVALID_HANDLE || m_hEma21_M1 == INVALID_HANDLE || m_hRsi_M1 == INVALID_HANDLE ||
         m_hEma9_M5 == INVALID_HANDLE || m_hEma21_M5 == INVALID_HANDLE || m_hEma50_M5 == INVALID_HANDLE ||
         m_hAdx_M5 == INVALID_HANDLE  || m_hAtr14_M5 == INVALID_HANDLE || m_hAtr50_M5 == INVALID_HANDLE ||
         m_hRsi_M5 == INVALID_HANDLE  || m_hStoch_M5 == INVALID_HANDLE || m_hBb_M5 == INVALID_HANDLE ||
         m_hCci_M5 == INVALID_HANDLE  || m_hEma9_M15 == INVALID_HANDLE || m_hEma21_M15 == INVALID_HANDLE ||
         m_hAdx_M15 == INVALID_HANDLE || m_hEma21_H1 == INVALID_HANDLE || m_hEma50_H1 == INVALID_HANDLE)
      {
         errOut = StringFormat("Indicator handle creation failed (err=%d)", GetLastError());
         Deinit();
         return false;
      }

      m_initialized = true;
      return true;
   }

   //--- Update market snapshot using strictly closed bars (Shift >= 1)
   bool Update(const SBXQConfig &cfg, const SBXQSymbolSpec &spec, SBXQMarketBrain &b)
   {
      ZeroMemory(b);
      b.dataValid = false;
      b.regime    = REGIME_UNKNOWN;
      b.strategy  = STRAT_DEFENSE;
      b.signal    = SIG_WAIT;
      b.execTF    = "M5";
      b.dirM1     = "--";
      b.dirM5     = "--";
      b.dirM15    = "--";
      b.dirH1     = "--";

      if(!m_initialized) { b.invalidReason = "Indicators not initialized"; return false; }

      double e9_1, e21_1, rsi1;
      double e9_5, e9_5p, e21_5, e50_5, adx5, pdi5, mdi5, atr14, atr50, rsi5, rsi5p;
      double stK5, stD5, bbUp, bbMid, bbLo, cci5;
      double e9_15, e21_15, adx15, e21_h, e50_h;

      bool ok = true;
      ok = ok && ReadBuf(m_hEma9_M1,   0, 1, e9_1);
      ok = ok && ReadBuf(m_hEma21_M1,  0, 1, e21_1);
      ok = ok && ReadBuf(m_hRsi_M1,    0, 1, rsi1);

      ok = ok && ReadBuf(m_hEma9_M5,   0, 1, e9_5);
      ok = ok && ReadBuf(m_hEma9_M5,   0, 3, e9_5p);
      ok = ok && ReadBuf(m_hEma21_M5,  0, 1, e21_5);
      ok = ok && ReadBuf(m_hEma50_M5,  0, 1, e50_5);
      ok = ok && ReadBuf(m_hAdx_M5,    0, 1, adx5);
      ok = ok && ReadBuf(m_hAdx_M5,    1, 1, pdi5);
      ok = ok && ReadBuf(m_hAdx_M5,    2, 1, mdi5);
      ok = ok && ReadBuf(m_hAtr14_M5,  0, 1, atr14);
      ok = ok && ReadBuf(m_hAtr50_M5,  0, 1, atr50);
      ok = ok && ReadBuf(m_hRsi_M5,    0, 1, rsi5);
      ok = ok && ReadBuf(m_hRsi_M5,    0, 2, rsi5p);
      ok = ok && ReadBuf(m_hStoch_M5,  0, 1, stK5);
      ok = ok && ReadBuf(m_hStoch_M5,  1, 1, stD5);
      ok = ok && ReadBuf(m_hBb_M5,     0, 1, bbMid);
      ok = ok && ReadBuf(m_hBb_M5,     1, 1, bbUp);
      ok = ok && ReadBuf(m_hBb_M5,     2, 1, bbLo);
      ok = ok && ReadBuf(m_hCci_M5,    0, 1, cci5);

      ok = ok && ReadBuf(m_hEma9_M15,  0, 1, e9_15);
      ok = ok && ReadBuf(m_hEma21_M15, 0, 1, e21_15);
      ok = ok && ReadBuf(m_hAdx_M15,   0, 1, adx15);
      ok = ok && ReadBuf(m_hEma21_H1,  0, 1, e21_h);
      ok = ok && ReadBuf(m_hEma50_H1,  0, 1, e50_h);

      if(!ok || atr14 <= 0.0 || atr50 <= 0.0)
      {
         b.invalidReason = "CopyBuffer incomplete or ATR invalid";
         return false;
      }

      double ker = 0.0, z = 0.0;
      if(!CalcKER_M5(cfg.kerPeriod, ker) || !CalcZScore_M5(cfg.zScorePeriod, z))
      {
         b.invalidReason = "Insufficient M5 history for KER/Z-Score";
         return false;
      }

      b.m5Open1  = iOpen(_Symbol, PERIOD_M5, 1);
      b.m5High1  = iHigh(_Symbol, PERIOD_M5, 1);
      b.m5Low1   = iLow(_Symbol, PERIOD_M5, 1);
      b.m5Close1 = iClose(_Symbol, PERIOD_M5, 1);
      b.m5Open2  = iOpen(_Symbol, PERIOD_M5, 2);
      b.m5High2  = iHigh(_Symbol, PERIOD_M5, 2);
      b.m5Low2   = iLow(_Symbol, PERIOD_M5, 2);
      b.m5Close2 = iClose(_Symbol, PERIOD_M5, 2);
      b.barM5Time= iTime(_Symbol, PERIOD_M5, 1);

      if(b.m5Close1 <= 0.0 || b.m5Close2 <= 0.0 || b.barM5Time <= 0)
      {
         b.invalidReason = "M5 closed bar OHLC unavailable";
         return false;
      }

      // M5 Swing High/Low (bars 2..14)
      double sHi5 = iHigh(_Symbol, PERIOD_M5, 2);
      double sLo5 = iLow(_Symbol, PERIOD_M5, 2);
      for(int i = 3; i <= 14; i++)
      {
         double hi = iHigh(_Symbol, PERIOD_M5, i);
         double lo = iLow(_Symbol, PERIOD_M5, i);
         if(hi > sHi5) sHi5 = hi;
         if(lo < sLo5 && lo > 0.0) sLo5 = lo;
      }

      // M15 Swing High/Low (bars 1..20)
      double sHi15 = iHigh(_Symbol, PERIOD_M15, 1);
      double sLo15 = iLow(_Symbol, PERIOD_M15, 1);
      for(int i = 2; i <= 20; i++)
      {
         double hi = iHigh(_Symbol, PERIOD_M15, i);
         double lo = iLow(_Symbol, PERIOD_M15, i);
         if(hi > sHi15) sHi15 = hi;
         if(lo < sLo15 && lo > 0.0) sLo15 = lo;
      }

      double bid, ask, sprPts, sprPx;
      GetLiveSpread(spec, bid, ask, sprPts, sprPx);

      b.dirM1  = (e9_1  > e21_1)  ? "UP" : ((e9_1  < e21_1)  ? "DN" : "FL");
      b.dirM5  = (e9_5  > e21_5)  ? "UP" : ((e9_5  < e21_5)  ? "DN" : "FL");
      b.dirM15 = (e9_15 > e21_15) ? "UP" : ((e9_15 < e21_15) ? "DN" : "FL");
      b.dirH1  = (e21_h > e50_h)  ? "UP" : ((e21_h < e50_h)  ? "DN" : "FL");

      b.adxM5          = adx5;
      b.pdiM5          = pdi5;
      b.mdiM5          = mdi5;
      b.adxM15         = adx15;
      b.atrM5          = atr14;
      b.atr50M5        = atr50;
      b.atrRatio       = atr14 / atr50;
      b.rsiM1          = rsi1;
      b.rsiM5          = rsi5;
      b.rsiM5Prev      = rsi5p;
      b.stochK_M5      = stK5;
      b.stochD_M5      = stD5;
      b.cciM5          = cci5;
      b.bbUpM5         = bbUp;
      b.bbMidM5        = bbMid;
      b.bbLoM5         = bbLo;
      double bbSpan    = MathMax(spec.point, bbUp - bbLo);
      b.bbPosM5        = (b.m5Close1 - bbLo) / bbSpan;
      b.bbWidthRatio   = bbSpan / atr14;
      b.ema9_M5        = e9_5;
      b.ema9_M5Prev    = e9_5p;
      b.ema21_M5       = e21_5;
      b.ema50_M5       = e50_5;
      b.kerM5          = ker;
      b.zScoreM5       = z;
      b.spreadPts      = sprPts;
      b.spreadPrice    = sprPx;
      b.spreadATRRatio = sprPx / atr14;
      b.swingHi5       = sHi5;
      b.swingLo5       = sLo5;
      b.swingHi15      = sHi15;
      b.swingLo15      = sLo15;

      // Pinbar & strict wick-rejected SMC sweep (closed bar 1!)
      double range1    = MathMax(spec.point, b.m5High1 - b.m5Low1);
      double lowerWick = MathMin(b.m5Open1, b.m5Close1) - b.m5Low1;
      double upperWick = b.m5High1 - MathMax(b.m5Open1, b.m5Close1);
      double minWick   = MathMax(0.25, MathMin(0.80, cfg.smcMinWickRatio));

      b.bullPin1   = (lowerWick >= minWick * range1 && b.m5Close1 >= b.m5Open1);
      b.bearPin1   = (upperWick >= minWick * range1 && b.m5Close1 <= b.m5Open1);
      b.bullSweep1 = (b.m5Low1 < sLo5 && b.m5Close1 > sLo5 && b.m5Close1 > b.m5Open1 &&
                      lowerWick >= minWick * range1);
      b.bearSweep1 = (b.m5High1 > sHi5 && b.m5Close1 < sHi5 && b.m5Close1 < b.m5Open1 &&
                      upperWick >= minWick * range1);

      // Composite bias score (for dashboard)
      int bs = 50, ss = 50;
      if(b.dirM1  == "UP") { bs += 6;  ss -= 6;  } else if(b.dirM1  == "DN") { bs -= 6;  ss += 6;  }
      if(b.dirM5  == "UP") { bs += 12; ss -= 12; } else if(b.dirM5  == "DN") { bs -= 12; ss += 12; }
      if(b.dirM15 == "UP") { bs += 12; ss -= 12; } else if(b.dirM15 == "DN") { bs -= 12; ss += 12; }
      if(b.dirH1  == "UP") { bs += 8;  ss -= 8;  } else if(b.dirH1  == "DN") { bs -= 8;  ss += 8;  }
      if(b.zScoreM5 <= -cfg.minRevZScore) { bs += 10; ss -= 8; }
      else if(b.zScoreM5 >= cfg.minRevZScore) { ss += 10; bs -= 8; }
      b.buyScore  = (int)MathMax(0, MathMin(100, bs));
      b.sellScore = (int)MathMax(0, MathMin(100, ss));

      b.dataValid = true;
      return true;
   }
};

#endif
//+------------------------------------------------------------------+
