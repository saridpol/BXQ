//+------------------------------------------------------------------+
//|                                         BXQ_EquityProtection.mqh |
//|     BXQ V3.0 — Highest-Priority Dual Equity Protection Engine    |
//|     1) Daily Equity DD (2.00%)  2) Account Peak-to-Valley (2.00%)|
//|     NOTE: Thresholds are triggers, NOT guarantees against gaps,  |
//|     slippage, illiquidity, or broker execution failures.         |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_EQUITY_PROTECTION_MQH
#define BXQ_V3_EQUITY_PROTECTION_MQH

#include "BXQ_Types.mqh"
#include "BXQ_StateStore.mqh"
#include "BXQ_Execution.mqh"

//--- Compute effective equity value based on configured protection scope
double GetEffectiveProtectedEquity(const SBXQConfig &cfg, const SBXQBasketInfo &basket)
{
   double accEq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double accBal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT)
      return accEq;

   // BXQ-only scope: balance + managed floating P/L (excludes unrelated EAs/manual floating)
   return accBal + basket.floatingNetPnL + basket.amortFloatingNetPnL;
}

//--- Update daily server-day boundary, HWM, and check authorized manual resets
void UpdateEquityAnchors(SBXQState &st, const SBXQConfig &cfg, const SBXQBasketInfo &basket, bool &stateDirty)
{
   datetime nowSrv = TimeTradeServer();
   int todayKey = ServerDayKey(nowSrv);
   double effEq = GetEffectiveProtectedEquity(cfg, basket);
   double accEq = AccountInfoDouble(ACCOUNT_EQUITY);
   double evalEq = (cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT) ? accEq : effEq;

   // 1) Server trading-day rollover boundary
   if(st.dailyBoundaryDayKey != todayKey)
   {
      st.dailyBoundaryDayKey = todayKey;
      st.dailyStartEquity    = evalEq;
      if(cfg.dailyUnlockMode == UNLOCK_AUTO_NEXT_DAY && !st.accountDDLock && !st.emergencyActive)
      {
         st.dailyDDLock        = false;
         st.lastDailyResetTime = nowSrv;
      }
      stateDirty = true;
   }

   // Guard invalid anchors
   if(st.dailyStartEquity <= 0.0 && evalEq > 0.0)
   {
      st.dailyStartEquity = evalEq;
      stateDirty = true;
   }
   if(st.equityHighWaterMark <= 0.0 && evalEq > 0.0)
   {
      st.equityHighWaterMark = evalEq;
      stateDirty = true;
   }

   // 2) Update persistent High-Water Mark (never auto-lowered on restart!)
   if(evalEq > st.equityHighWaterMark)
   {
      st.equityHighWaterMark = evalEq;
      stateDirty = true;
   }

   // 3) Reset daily entry counter on new broker day
   if(st.dailyEntriesDayKey != todayKey)
   {
      st.dailyEntriesDayKey = todayKey;
      st.dailyEntriesCount  = 0;
      stateDirty = true;
   }

   // 4) Authorized manual resets (require explicit token to prevent accidental unlock)
   bool tokenOk = (cfg.resetConfirmToken == "RESET_LOCK_V3");
   if(tokenOk && cfg.manualResetDailyLock && st.dailyDDLock && !st.emergencyActive)
   {
      st.dailyDDLock        = false;
      st.dailyStartEquity   = evalEq;
      st.lastDailyResetTime = nowSrv;
      stateDirty = true;
      Print("BXQ V3.0 [PROTECTION] Authorized manual Daily DD Lock reset completed. New base=", DoubleToString(evalEq, 2));
   }
   if(tokenOk && cfg.manualResetAccountHWM && (st.accountDDLock || st.lastHWMResetTime == 0))
   {
      // Prevent repeated reset on every tick by checking if locked or significantly newer session
      if(st.accountDDLock)
      {
         st.accountDDLock       = false;
         st.equityHighWaterMark = evalEq;
         st.lastHWMResetTime    = nowSrv;
         stateDirty = true;
         Print("BXQ V3.0 [PROTECTION] Authorized manual Account HWM reset completed. New HWM=", DoubleToString(evalEq, 2));
      }
   }
}

//--- Calculate current Daily DD % and Account Peak-to-Valley DD %
void CalcDrawdowns(const SBXQState &st, const SBXQConfig &cfg, const SBXQBasketInfo &basket,
                   double &dailyDDPct, double &accountDDPct, double &evalEquity)
{
   evalEquity   = GetEffectiveProtectedEquity(cfg, basket);
   dailyDDPct   = 0.0;
   accountDDPct = 0.0;

   if(st.dailyStartEquity > 0.0)
      dailyDDPct = ((st.dailyStartEquity - evalEquity) / st.dailyStartEquity) * 100.0;
   if(st.equityHighWaterMark > 0.0)
      accountDDPct = ((st.equityHighWaterMark - evalEquity) / st.equityHighWaterMark) * 100.0;

   if(dailyDDPct < 0.0)   dailyDDPct = 0.0;
   if(accountDDPct < 0.0) accountDDPct = 0.0;
}

//--- Check hard triggers and run Emergency Close FSM if triggered or already active.
//--- Returns TRUE when emergency/lock is active (caller must block ALL entries & recovery).
bool EvaluateEquityProtection(SBXQState &st, const SBXQConfig &cfg, const SBXQSymbolSpec &spec,
                              CBXQExecutor &exec, const SBXQBasketInfo &basket,
                              double &dailyDDPct, double &accountDDPct, bool &stateDirty)
{
   double evalEq = 0.0;
   CalcDrawdowns(st, cfg, basket, dailyDDPct, accountDDPct, evalEq);

   bool dailyTrigger   = (cfg.dailyDDLimitPct > 0.0   && dailyDDPct   >= cfg.dailyDDLimitPct);
   bool accountTrigger = (cfg.accountDDLimitPct > 0.0 && accountDDPct >= cfg.accountDDLimitPct);

   // Latch locks persistently on trigger
   if(dailyTrigger && !st.dailyDDLock)
   {
      st.dailyDDLock = true;
      stateDirty = true;
      Print(StringFormat("BXQ V3.0 [HARD LOCK] DAILY EQUITY DD HIT: %.2f%% >= %.2f%% (Base=%.2f, Eq=%.2f)",
                         dailyDDPct, cfg.dailyDDLimitPct, st.dailyStartEquity, evalEq));
   }
   if(accountTrigger && !st.accountDDLock)
   {
      st.accountDDLock = true;
      stateDirty = true;
      Print(StringFormat("BXQ V3.0 [HARD LOCK] ACCOUNT PEAK-TO-VALLEY DD HIT: %.2f%% >= %.2f%% (HWM=%.2f, Eq=%.2f)",
                         accountDDPct, cfg.accountDDLimitPct, st.equityHighWaterMark, evalEq));
   }

   // Enter emergency-close state whenever a hard lock triggers
   if((dailyTrigger || accountTrigger || st.dailyDDLock || st.accountDDLock) && !st.emergencyActive)
   {
      bool hasAnyManaged = (CountRemainingManagedPositions(cfg, true, false) > 0 ||
                            CountRemainingManagedPending(cfg, true) > 0);
      bool closeOthers   = (cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT && cfg.allowOtherSysCloseOnEmerg);
      bool hasAnyOther   = closeOthers && (CountRemainingManagedPositions(cfg, true, true) > 0);

      if(hasAnyManaged || hasAnyOther)
      {
         st.emergencyActive    = true;
         st.emergencyStartedAt = TimeCurrent();
         st.emergencyRetries   = 0;
         st.emergencyReason    = accountTrigger ? "ACCOUNT_DD_2PCT" : (dailyTrigger ? "DAILY_DD_2PCT" : "LOCK_CLEANUP");
         stateDirty = true;
      }
   }

   // Execute emergency-close state machine with bounded retry tracking
   if(st.emergencyActive)
   {
      bool closeOthers = (cfg.eqScope == EQ_SCOPE_WHOLE_ACCOUNT && cfg.allowOtherSysCloseOnEmerg);
      bool pendOk = exec.CancelManagedPendingOrders(cfg, true, 3);
      bool posOk  = exec.CloseAllBXQ(cfg, spec, "BXQ3|EMERG_CLOSE", true, closeOthers, 5);
      st.emergencyRetries++;
      stateDirty = true;

      if(posOk && pendOk)
      {
         // Verified zero managed positions & pending orders remain!
         st.emergencyActive = false;
         st.inCycle         = false;
         st.unwindActive    = false;
         st.recoveryCount   = 0;
         st.cyclePartialDone= false;
         st.cycleTimeStopHit= false;
         st.cycleBeLocked   = false;
         st.cycleTslActive  = false;
         st.cyclePlannedRiskUSD = 0.0;
         st.lastCycleCloseTime  = TimeCurrent();
         Print(StringFormat("BXQ V3.0 [EMERGENCY DONE] All target exposure verified closed (reason=%s, tries=%d). Locks remain active.",
                            st.emergencyReason, st.emergencyRetries));
      }
      else
      {
         int rem = CountRemainingManagedPositions(cfg, true, closeOthers);
         Print(StringFormat("BXQ V3.0 [EMERGENCY RETRY] Still %d position(s) open (reason=%s, attempt=%d/%d) — keeping cycle locked!",
                            rem, st.emergencyReason, st.emergencyRetries, cfg.emergMaxRetries));
      }
      return true;
   }

   return (st.dailyDDLock || st.accountDDLock);
}

#endif
//+------------------------------------------------------------------+
