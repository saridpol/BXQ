//+------------------------------------------------------------------+
//|                                                BXQ_Dashboard.mqh |
//|     BXQ V3.0 — Throttled Upper-Right Professional Dashboard      |
//|     Updates chart objects in-place (minimal churn & overhead).   |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_DASHBOARD_MQH
#define BXQ_V3_DASHBOARD_MQH

#include "BXQ_Types.mqh"
#include "BXQ_Execution.mqh"
#include "BXQ_RegimeAndEntry.mqh"

#define BXQ3_PFX "BXQ3_UI_"

class CBXQDashboard
{
private:
   ulong m_lastDrawMs;
   bool  m_created;

   void EnsureRect(const string name, int xDist, int yDist, int w, int h, color bg, color brd)
   {
      string obj = BXQ3_PFX + name;
      if(ObjectFind(0, obj) < 0)
      {
         ObjectCreate(0, obj, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
      }
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
      ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, obj, OBJPROP_COLOR, brd);
   }

   void SetLabel(const string name, int xDist, int yDist, const string txt, color clr, int fontSize = 8, bool bold = false)
   {
      string obj = BXQ3_PFX + name;
      if(ObjectFind(0, obj) < 0)
      {
         ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
      }
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
      ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
      ObjectSetString(0, obj, OBJPROP_FONT, bold ? "Consolas Bold" : "Consolas");
      ObjectSetInteger(0, obj, OBJPROP_COLOR, clr);
      ObjectSetString(0, obj, OBJPROP_TEXT, txt);
   }

   void SetButton(const string name, int xDist, int yDist, int w, int h, const string txt, color bg, color fg)
   {
      string obj = BXQ3_PFX + name;
      if(ObjectFind(0, obj) < 0)
      {
         ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
         ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
         ObjectSetString(0, obj, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
      }
      ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, xDist);
      ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yDist);
      ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
      ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
      ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
      ObjectSetInteger(0, obj, OBJPROP_COLOR, fg);
      ObjectSetString(0, obj, OBJPROP_TEXT, txt);
      ObjectSetInteger(0, obj, OBJPROP_STATE, false);
   }

public:
   CBXQDashboard() { m_lastDrawMs = 0; m_created = false; }

   void Clear()
   {
      ObjectsDeleteAll(0, BXQ3_PFX);
      m_created = false;
      ChartRedraw(0);
   }

   void Update(const SBXQConfig &cfg, const SBXQSymbolSpec &spec, const SBXQState &st,
               const SBXQMarketBrain &brain, const SBXQBasketInfo &basket,
               const SBXQRiskSnapshot &risk, const CBXQNewsFilter &news,
               const CBXQExecutor &exec, const string lastLog, bool force = false)
   {
      if(!cfg.showDashboard) return;
      if((bool)MQLInfoInteger(MQL_TESTER) && !(bool)MQLInfoInteger(MQL_VISUAL_MODE)) return;

      ulong nowMs = GetTickCount64();
      if(!force && m_created && (nowMs - m_lastDrawMs) < (ulong)MathMax(250, cfg.dashRefreshMs))
         return;
      m_lastDrawMs = nowMs;

      const int W = 420;
      const int H = 415;
      const int X0 = 432; // panel X distance from right edge
      const int RX = 24;  // right-aligned text padding

      color cBg     = C'18,22,30';
      color cBorder = (st.emergencyActive || st.dailyDDLock || st.accountDDLock) ? C'220,60,60' : C'55,70,95';
      color cHdr    = C'100,190,255';
      color cSec    = C'245,195,95';
      color cTxt    = C'215,222,232';
      color cOk     = C'80,220,130';
      color cWarn   = C'250,185,65';
      color cBad    = C'245,85,85';

      EnsureRect("BG", X0, 14, W, H, cBg, cBorder);
      m_created = true;

      int y = 22;
      SetLabel("TITLE", RX, y, StringFormat("BXQ V%s | %s (%s)", BXQ_V3_VERSION, spec.symbol, spec.isHedging ? "HEDG" : "NETT"), cHdr, 9, true);
      y += 20;

      //--- ACCOUNT
      SetLabel("S_ACC", RX, y, "── ACCOUNT ────────────────────────────────", cSec); y += 14;
      double fl = basket.floatingNetPnL + basket.amortFloatingNetPnL;
      SetLabel("ACC1", RX, y, StringFormat("Bal: $%.2f | Eq: $%.2f", risk.currentBalance, risk.currentEquity), cTxt); y += 14;
      SetLabel("ACC2", RX, y, StringFormat("Floating P/L: %+.2f USD", fl), fl >= 0.0 ? cOk : cBad); y += 18;

      //--- RISK
      SetLabel("S_RSK", RX, y, "── RISK ───────────────────────────────────", cSec); y += 14;
      SetLabel("RSK1", RX, y, StringFormat("Daily DD: %.2f%% / %.2f%% | HWM DD: %.2f%% / %.2f%%",
                                           risk.dailyDDPct, cfg.dailyDDLimitPct, risk.accountDDPct, cfg.accountDDLimitPct),
               (risk.dailyDDPct >= cfg.dailyDDLimitPct * 0.75 || risk.accountDDPct >= cfg.accountDDLimitPct * 0.75) ? cBad : cTxt); y += 14;
      SetLabel("RSK2", RX, y, StringFormat("Cycle Risk: $%.2f / $%.2f | Rem: $%.2f",
                                           risk.totalExistingRiskUSD, risk.cycleMaxRiskUSD, risk.remainingBudgetUSD), cTxt); y += 18;

      //--- TRADING
      SetLabel("S_TRD", RX, y, "── TRADING ────────────────────────────────", cSec); y += 14;
      SetLabel("TRD1", RX, y, StringFormat("Regime: %s | Strat: %s", RegimeToString(brain.regime), StrategyToString(brain.strategy)), cTxt); y += 14;
      string d1 = (StringLen(brain.dirM1)  > 0) ? brain.dirM1  : "--";
      string d5 = (StringLen(brain.dirM5)  > 0) ? brain.dirM5  : "--";
      string d15= (StringLen(brain.dirM15) > 0) ? brain.dirM15 : "--";
      string dh = (StringLen(brain.dirH1)  > 0) ? brain.dirH1  : "--";
      SetLabel("TRD2", RX, y, StringFormat("TF M1/5/15/H1: %s/%s/%s/%s | KER:%.2f Z:%+.2f",
                                           d1, d5, d15, dh, brain.kerM5, brain.zScoreM5), cTxt); y += 14;
      SetLabel("TRD3", RX, y, StringFormat("Pos: %dM+%dA (%.2fL) | Entries: %d/%d",
                                           basket.mainCount, basket.amortCount, basket.totalLots,
                                           st.dailyEntriesCount, cfg.maxDailyEntries), cTxt); y += 18;

      //--- RECOVERY
      SetLabel("S_REC", RX, y, "── RECOVERY ───────────────────────────────", cSec); y += 14;
      SetLabel("REC1", RX, y, StringFormat("Rec Count: %d/%d | Unwind: %s",
                                           st.recoveryCount, cfg.maxRecoveryAdds,
                                           cfg.enableSwingUnwind ? (st.unwindActive ? "ACTIVE" : "ARMED") : "OFF"), cTxt); y += 14;
      SetLabel("REC2", RX, y, StringFormat("Amort: %s (Bank:$%.2f Net:$%+.2f)",
                                           cfg.enableDebtAmort ? "ON" : "OFF", st.amortBankUSD, st.amortNetProfit), cTxt); y += 14;
      double bNet = basket.floatingNetPnL + basket.amortFloatingNetPnL + st.cycleRealizedNetPnL;
      SetLabel("REC3", RX, y, StringFormat("Basket Net P/L: %+.2f USD | ConsecLoss: %d", bNet, st.consecLosingCycles),
               bNet >= 0.0 ? cOk : cWarn); y += 18;

      //--- PROTECTION
      SetLabel("S_PRT", RX, y, "── PROTECTION ─────────────────────────────", cSec); y += 14;
      SetLabel("PRT1", RX, y, StringFormat("DailyLock: %s | AcctLock: %s | Emerg: %s",
                                           st.dailyDDLock ? "LOCK" : "OK",
                                           st.accountDDLock ? "LOCK" : "OK",
                                           st.emergencyActive ? "ACTIVE" : "OFF"),
               (st.dailyDDLock || st.accountDDLock || st.emergencyActive) ? cBad : cOk); y += 14;
      bool sprOk = (brain.dataValid && brain.spreadPts <= cfg.maxSpreadPts && brain.spreadATRRatio <= cfg.maxSpreadATRRatio);
      SetLabel("PRT2", RX, y, StringFormat("Spread: %s (%.0fpt/%.1f%%) | News: %s",
                                           sprOk ? "OK" : "BLOCK", brain.spreadPts, brain.spreadATRRatio * 100.0,
                                           news.InWindow() ? "PAUSE" : "CLEAR"),
               (!sprOk || news.InWindow()) ? cWarn : cOk); y += 18;

      //--- EXECUTION
      SetLabel("S_EXE", RX, y, "── EXECUTION ──────────────────────────────", cSec); y += 14;
      SBXQExecResult lr = exec.LastResult();
      SetLabel("EXE1", RX, y, StringFormat("Last RC: %u | Err: %d", lr.retcode, lr.lastError), cTxt); y += 14;
      SetLabel("EXE2", RX, y, StringFormat("CloseVerify: %s", exec.LastCloseVerify()), cTxt); y += 14;
      SetLabel("EXE3", RX, y, StringFormat("Log: %s", StringSubstr(lastLog, 0, 44)), cHdr); y += 22;

      //--- BUTTONS
      SetButton("BTN_AUTO", 418, y, 192, 24,
                st.runtimeAutoOn ? "AUTO: ON (PAUSE)" : "AUTO: PAUSED (RUN)",
                st.runtimeAutoOn ? C'35,120,75' : C'150,95,30', clrWhite);
      SetButton("BTN_CLOSE", 216, y, 192, 24,
                "CLOSE ALL BXQ", C'165,45,45', clrWhite);

      ChartRedraw(0);
   }
};

#endif
//+------------------------------------------------------------------+
