//+------------------------------------------------------------------+
//|                                               BXQ_StateStore.mqh |
//|     BXQ V3.0 — Versioned Atomic Persistent State & Recovery      |
//|     Keyed by AccountLogin + Symbol + MagicNumber (FILE_COMMON)   |
//+------------------------------------------------------------------+
#ifndef BXQ_V3_STATE_STORE_MQH
#define BXQ_V3_STATE_STORE_MQH

#include "BXQ_Types.mqh"

string SanitizeFileToken(string s)
{
   StringReplace(s, ".", "_");
   StringReplace(s, "/", "_");
   StringReplace(s, "\\", "_");
   StringReplace(s, ":", "_");
   StringReplace(s, " ", "_");
   return s;
}

string BuildStateFilePath(long login, const string sym, ulong magic)
{
   return StringFormat("BXQ_V3\\state_%I64d_%s_%I64u.dat", login, SanitizeFileToken(sym), magic);
}

void InitDefaultState(SBXQState &st, const SBXQConfig &cfg, double currentEquity)
{
   ZeroMemory(st);
   st.schemaVersion       = BXQ_V3_STATE_VERSION;
   st.accountLogin        = AccountInfoInteger(ACCOUNT_LOGIN);
   st.symbol              = _Symbol;
   st.magic               = cfg.magicNumber;
   st.dailyBoundaryDayKey = ServerDayKey(TimeTradeServer());
   st.dailyStartEquity    = currentEquity;
   st.dailyDDLock         = false;
   st.equityHighWaterMark = currentEquity;
   st.accountDDLock       = false;
   st.dailyEntriesDayKey  = st.dailyBoundaryDayKey;
   st.dailyEntriesCount   = 0;
   st.runtimeAutoOn       = cfg.autoTrading;
}

//--- Serialize a single key=value line
void WriteKV(int h, const string k, const string v)
{
   FileWriteString(h, k + "=" + v + "\r\n");
}

//--- Atomic write to temp file then swap via FileMove
//--- NOTE: Skip FILE_COMMON inside Strategy Tester so backtests never poison each other or live/demo state!
bool SaveStateAtomic(const SBXQState &st, string &errOut)
{
   errOut = "";
   if((bool)MQLInfoInteger(MQL_TESTER))
      return true;

   string path = BuildStateFilePath(st.accountLogin, st.symbol, st.magic);
   string tmp  = path + ".tmp";

   // Ensure folder exists (FileOpen creates nested folders in FILE_COMMON on MT5)
   ResetLastError();
   int h = FileOpen(tmp, FILE_WRITE | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE)
   {
      errOut = StringFormat("FileOpen write failed (%d): %s", GetLastError(), tmp);
      return false;
   }

   WriteKV(h, "schemaVersion",        IntegerToString(BXQ_V3_STATE_VERSION));
   WriteKV(h, "accountLogin",         IntegerToString(st.accountLogin));
   WriteKV(h, "symbol",               st.symbol);
   WriteKV(h, "magic",                IntegerToString((long)st.magic));

   WriteKV(h, "dailyBoundaryDayKey",  IntegerToString(st.dailyBoundaryDayKey));
   WriteKV(h, "dailyStartEquity",     DoubleToString(st.dailyStartEquity, 6));
   WriteKV(h, "dailyDDLock",          st.dailyDDLock ? "1" : "0");
   WriteKV(h, "equityHighWaterMark",  DoubleToString(st.equityHighWaterMark, 6));
   WriteKV(h, "accountDDLock",        st.accountDDLock ? "1" : "0");
   WriteKV(h, "lastHWMResetTime",     IntegerToString((long)st.lastHWMResetTime));
   WriteKV(h, "lastDailyResetTime",   IntegerToString((long)st.lastDailyResetTime));

   WriteKV(h, "emergencyActive",      st.emergencyActive ? "1" : "0");
   WriteKV(h, "emergencyReason",      st.emergencyReason);
   WriteKV(h, "emergencyRetries",     IntegerToString(st.emergencyRetries));
   WriteKV(h, "emergencyStartedAt",   IntegerToString((long)st.emergencyStartedAt));

   WriteKV(h, "cycleID",              IntegerToString((long)st.cycleID));
   WriteKV(h, "inCycle",              st.inCycle ? "1" : "0");
   WriteKV(h, "cycleStartEquity",     DoubleToString(st.cycleStartEquity, 6));
   WriteKV(h, "cycleStartTime",       IntegerToString((long)st.cycleStartTime));
   WriteKV(h, "cycleInitLot",         DoubleToString(st.cycleInitLot, 8));
   WriteKV(h, "cycleInitEntryPx",     DoubleToString(st.cycleInitEntryPx, 8));
   WriteKV(h, "cycleInitRPrice",      DoubleToString(st.cycleInitRPrice, 8));
   WriteKV(h, "cycleInitRiskUSD",     DoubleToString(st.cycleInitRiskUSD, 6));
   WriteKV(h, "cyclePlannedRiskUSD",  DoubleToString(st.cyclePlannedRiskUSD, 6));
   WriteKV(h, "cycleRealizedNetPnL",  DoubleToString(st.cycleRealizedNetPnL, 6));
   WriteKV(h, "cyclePartialDone",     st.cyclePartialDone ? "1" : "0");
   WriteKV(h, "cycleTimeStopHit",     st.cycleTimeStopHit ? "1" : "0");
   WriteKV(h, "cycleBeLocked",        st.cycleBeLocked ? "1" : "0");
   WriteKV(h, "cycleTslActive",       st.cycleTslActive ? "1" : "0");
   WriteKV(h, "recoveryCount",        IntegerToString(st.recoveryCount));
   WriteKV(h, "lastRecoveryTime",     IntegerToString((long)st.lastRecoveryTime));
   WriteKV(h, "lastCycleCloseTime",   IntegerToString((long)st.lastCycleCloseTime));

   WriteKV(h, "dailyEntriesDayKey",   IntegerToString(st.dailyEntriesDayKey));
   WriteKV(h, "dailyEntriesCount",    IntegerToString(st.dailyEntriesCount));
   WriteKV(h, "lastEntryBarM5",       IntegerToString((long)st.lastEntryBarM5));
   WriteKV(h, "consecLosingCycles",   IntegerToString(st.consecLosingCycles));
   WriteKV(h, "lossCooldownUntil",    IntegerToString((long)st.lossCooldownUntil));
   WriteKV(h, "gapCooldownUntil",     IntegerToString((long)st.gapCooldownUntil));
   WriteKV(h, "lastSeenM5BarTime",    IntegerToString((long)st.lastSeenM5BarTime));
   WriteKV(h, "lastSeenM5Close",      DoubleToString(st.lastSeenM5Close, 8));
   WriteKV(h, "runtimeAutoOn",        st.runtimeAutoOn ? "1" : "0");

   WriteKV(h, "unwindActive",         st.unwindActive ? "1" : "0");
   WriteKV(h, "unwindPeeledBuy",      st.unwindPeeledBuy ? "1" : "0");
   WriteKV(h, "unwindLot",            DoubleToString(st.unwindLot, 8));
   WriteKV(h, "unwindRefPx",          DoubleToString(st.unwindRefPx, 8));
   WriteKV(h, "unwindBestPx",         DoubleToString(st.unwindBestPx, 8));
   WriteKV(h, "unwindStopPx",         DoubleToString(st.unwindStopPx, 8));
   WriteKV(h, "unwindTargetPx",       DoubleToString(st.unwindTargetPx, 8));
   WriteKV(h, "unwindAttempts",       IntegerToString(st.unwindAttempts));
   WriteKV(h, "unwindWins",           IntegerToString(st.unwindWins));
   WriteKV(h, "unwindStops",          IntegerToString(st.unwindStops));
   WriteKV(h, "unwindRealizedUSD",    DoubleToString(st.unwindRealizedUSD, 6));
   WriteKV(h, "unwindCooldownUntil",  IntegerToString((long)st.unwindCooldownUntil));

   WriteKV(h, "amortBankUSD",         DoubleToString(st.amortBankUSD, 6));
   WriteKV(h, "amortGrossProfit",     DoubleToString(st.amortGrossProfit, 6));
   WriteKV(h, "amortNetProfit",       DoubleToString(st.amortNetProfit, 6));
   WriteKV(h, "amortPaidDebt",        DoubleToString(st.amortPaidDebt, 6));
   WriteKV(h, "amortLotsCleared",     DoubleToString(st.amortLotsCleared, 8));
   WriteKV(h, "amortWins",            IntegerToString(st.amortWins));
   WriteKV(h, "amortLosses",          IntegerToString(st.amortLosses));
   WriteKV(h, "amortLastEntryTime",   IntegerToString((long)st.amortLastEntryTime));
   WriteKV(h, "amortLastScanTime",    IntegerToString((long)st.amortLastScanTime));
   WriteKV(h, "amortLastDealTicket",  IntegerToString((long)st.amortLastDealTicket));
   WriteKV(h, "END_MARKER",           "OK");

   FileFlush(h);
   FileClose(h);

   ResetLastError();
   if(!FileMove(tmp, FILE_COMMON, path, FILE_COMMON | FILE_REWRITE))
   {
      errOut = StringFormat("FileMove failed (%d): %s -> %s", GetLastError(), tmp, path);
      return false;
   }
   return true;
}

//--- Load persisted state and verify completeness & identity
bool LoadState(SBXQState &st, const SBXQConfig &cfg, double currentEquity, string &infoOut)
{
   infoOut = "";
   InitDefaultState(st, cfg, currentEquity);

   if((bool)MQLInfoInteger(MQL_TESTER))
   {
      infoOut = "Strategy Tester mode — isolated clean state (FILE_COMMON skipped)";
      return false;
   }

   string path = BuildStateFilePath(st.accountLogin, st.symbol, st.magic);

   if(!FileIsExist(path, FILE_COMMON))
   {
      infoOut = "No prior state file (fresh start)";
      return false;
   }

   int h = FileOpen(path, FILE_READ | FILE_TXT | FILE_COMMON | FILE_ANSI);
   if(h == INVALID_HANDLE)
   {
      infoOut = StringFormat("State open error (%d) — starting safely", GetLastError());
      return false;
   }

   bool endMarkerOk = false;
   SBXQState tmp = st;

   while(!FileIsEnding(h))
   {
      string line = FileReadString(h);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(line == "") continue;
      int eq = StringFind(line, "=");
      if(eq <= 0) continue;
      string k = StringSubstr(line, 0, eq);
      string v = StringSubstr(line, eq + 1);

      if(k == "schemaVersion")           tmp.schemaVersion       = (int)StringToInteger(v);
      else if(k == "accountLogin")       tmp.accountLogin        = StringToInteger(v);
      else if(k == "symbol")             tmp.symbol              = v;
      else if(k == "magic")              tmp.magic               = (ulong)StringToInteger(v);
      else if(k == "dailyBoundaryDayKey")tmp.dailyBoundaryDayKey = (int)StringToInteger(v);
      else if(k == "dailyStartEquity")   tmp.dailyStartEquity    = StringToDouble(v);
      else if(k == "dailyDDLock")        tmp.dailyDDLock         = (v == "1");
      else if(k == "equityHighWaterMark")tmp.equityHighWaterMark = StringToDouble(v);
      else if(k == "accountDDLock")      tmp.accountDDLock       = (v == "1");
      else if(k == "lastHWMResetTime")   tmp.lastHWMResetTime    = (datetime)StringToInteger(v);
      else if(k == "lastDailyResetTime") tmp.lastDailyResetTime  = (datetime)StringToInteger(v);
      else if(k == "emergencyActive")    tmp.emergencyActive     = (v == "1");
      else if(k == "emergencyReason")    tmp.emergencyReason     = v;
      else if(k == "emergencyRetries")   tmp.emergencyRetries    = (int)StringToInteger(v);
      else if(k == "emergencyStartedAt") tmp.emergencyStartedAt  = (datetime)StringToInteger(v);
      else if(k == "cycleID")            tmp.cycleID             = (ulong)StringToInteger(v);
      else if(k == "inCycle")            tmp.inCycle             = (v == "1");
      else if(k == "cycleStartEquity")   tmp.cycleStartEquity    = StringToDouble(v);
      else if(k == "cycleStartTime")     tmp.cycleStartTime      = (datetime)StringToInteger(v);
      else if(k == "cycleInitLot")       tmp.cycleInitLot        = StringToDouble(v);
      else if(k == "cycleInitEntryPx")   tmp.cycleInitEntryPx    = StringToDouble(v);
      else if(k == "cycleInitRPrice")    tmp.cycleInitRPrice     = StringToDouble(v);
      else if(k == "cycleInitRiskUSD")   tmp.cycleInitRiskUSD    = StringToDouble(v);
      else if(k == "cyclePlannedRiskUSD")tmp.cyclePlannedRiskUSD = StringToDouble(v);
      else if(k == "cycleRealizedNetPnL")tmp.cycleRealizedNetPnL = StringToDouble(v);
      else if(k == "cyclePartialDone")   tmp.cyclePartialDone    = (v == "1");
      else if(k == "cycleTimeStopHit")   tmp.cycleTimeStopHit    = (v == "1");
      else if(k == "cycleBeLocked")      tmp.cycleBeLocked       = (v == "1");
      else if(k == "cycleTslActive")     tmp.cycleTslActive      = (v == "1");
      else if(k == "recoveryCount")      tmp.recoveryCount       = (int)StringToInteger(v);
      else if(k == "lastRecoveryTime")   tmp.lastRecoveryTime    = (datetime)StringToInteger(v);
      else if(k == "lastCycleCloseTime") tmp.lastCycleCloseTime  = (datetime)StringToInteger(v);
      else if(k == "dailyEntriesDayKey") tmp.dailyEntriesDayKey  = (int)StringToInteger(v);
      else if(k == "dailyEntriesCount")  tmp.dailyEntriesCount   = (int)StringToInteger(v);
      else if(k == "lastEntryBarM5")     tmp.lastEntryBarM5      = (datetime)StringToInteger(v);
      else if(k == "consecLosingCycles") tmp.consecLosingCycles  = (int)StringToInteger(v);
      else if(k == "lossCooldownUntil")  tmp.lossCooldownUntil   = (datetime)StringToInteger(v);
      else if(k == "gapCooldownUntil")   tmp.gapCooldownUntil    = (datetime)StringToInteger(v);
      else if(k == "lastSeenM5BarTime")  tmp.lastSeenM5BarTime   = (datetime)StringToInteger(v);
      else if(k == "lastSeenM5Close")    tmp.lastSeenM5Close     = StringToDouble(v);
      else if(k == "runtimeAutoOn")      tmp.runtimeAutoOn       = (v == "1");
      else if(k == "unwindActive")       tmp.unwindActive        = (v == "1");
      else if(k == "unwindPeeledBuy")    tmp.unwindPeeledBuy     = (v == "1");
      else if(k == "unwindLot")          tmp.unwindLot           = StringToDouble(v);
      else if(k == "unwindRefPx")        tmp.unwindRefPx         = StringToDouble(v);
      else if(k == "unwindBestPx")       tmp.unwindBestPx        = StringToDouble(v);
      else if(k == "unwindStopPx")       tmp.unwindStopPx        = StringToDouble(v);
      else if(k == "unwindTargetPx")     tmp.unwindTargetPx      = StringToDouble(v);
      else if(k == "unwindAttempts")     tmp.unwindAttempts      = (int)StringToInteger(v);
      else if(k == "unwindWins")         tmp.unwindWins          = (int)StringToInteger(v);
      else if(k == "unwindStops")        tmp.unwindStops         = (int)StringToInteger(v);
      else if(k == "unwindRealizedUSD")  tmp.unwindRealizedUSD   = StringToDouble(v);
      else if(k == "unwindCooldownUntil")tmp.unwindCooldownUntil = (datetime)StringToInteger(v);
      else if(k == "amortBankUSD")       tmp.amortBankUSD        = StringToDouble(v);
      else if(k == "amortGrossProfit")   tmp.amortGrossProfit    = StringToDouble(v);
      else if(k == "amortNetProfit")     tmp.amortNetProfit      = StringToDouble(v);
      else if(k == "amortPaidDebt")      tmp.amortPaidDebt       = StringToDouble(v);
      else if(k == "amortLotsCleared")   tmp.amortLotsCleared    = StringToDouble(v);
      else if(k == "amortWins")          tmp.amortWins           = (int)StringToInteger(v);
      else if(k == "amortLosses")        tmp.amortLosses         = (int)StringToInteger(v);
      else if(k == "amortLastEntryTime") tmp.amortLastEntryTime  = (datetime)StringToInteger(v);
      else if(k == "amortLastScanTime")  tmp.amortLastScanTime   = (datetime)StringToInteger(v);
      else if(k == "amortLastDealTicket")tmp.amortLastDealTicket = (ulong)StringToInteger(v);
      else if(k == "END_MARKER" && v == "OK") endMarkerOk        = true;
   }
   FileClose(h);

   if(!endMarkerOk)
   {
      infoOut = "State file truncated (missing END_MARKER) — rejected";
      return false;
   }
   if(tmp.schemaVersion != BXQ_V3_STATE_VERSION ||
      tmp.accountLogin != AccountInfoInteger(ACCOUNT_LOGIN) ||
      tmp.symbol != _Symbol || tmp.magic != cfg.magicNumber)
   {
      infoOut = "State file identity/schema mismatch — rejected";
      return false;
   }

   // Guard against corrupted zero/negative equity anchors
   if(tmp.dailyStartEquity <= 0.0)    tmp.dailyStartEquity = currentEquity;
   if(tmp.equityHighWaterMark <= 0.0) tmp.equityHighWaterMark = currentEquity;
   if(currentEquity > tmp.equityHighWaterMark) tmp.equityHighWaterMark = currentEquity;

   st = tmp;
   infoOut = StringFormat("State loaded v%d (CycleID=%I64u, HWM=%.2f, DailyBase=%.2f, Locks=D%d/A%d/E%d)",
                          st.schemaVersion, st.cycleID, st.equityHighWaterMark, st.dailyStartEquity,
                          st.dailyDDLock ? 1 : 0, st.accountDDLock ? 1 : 0, st.emergencyActive ? 1 : 0);
   return true;
}

#endif
//+------------------------------------------------------------------+
