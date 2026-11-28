#property strict
#property script_show_inputs

#include <XAUUSD/MarketSignals.mqh>
#include <XAUUSD/RiskManager.mqh>

int g_failures = 0;

void Check(const bool condition, const string test_name)
  {
   if(condition)
      Print("PASS: ", test_name);
   else
     {
      Print("FAIL: ", test_name);
      g_failures++;
     }
  }

void OnStart()
  {
   Check(CalculateOpportunityScore(true, true, true, true, true, true) == 100,
         "all six signal components score 100");
   Check(CalculateOpportunityScore(false, true, true, true, true, true) == 75,
         "missing trend alignment removes its 25 points");
   Check(CalculateOpportunityScore(false, false, false, false, false, false) == 0,
         "no qualifying components score zero");
   Check(CalculateWeightedOpportunityScore(true, true, true, true, true, true,
                                           20, 20, 20, 20, 10, 10) == 100,
         "configurable weights preserve the 100-point full score");
   Check(CalculateWeightedOpportunityScore(true, true, true, false, true, true,
                                           20, 20, 20, 20, 10, 10) == 80,
         "configurable structure weight is removed when structure fails");

   double normalized = 0.0;
   Check(NormalizeRiskVolume(0.019, 0.01, 100.0, 0.01, normalized) &&
         MathAbs(normalized - 0.01) < 0.0000001,
         "volume floors to broker step without rounding risk upward");
   Check(!NormalizeRiskVolume(0.009, 0.01, 100.0, 0.01, normalized),
         "volume below broker minimum is rejected");
   Check(NormalizeRiskVolume(1.239, 0.10, 100.0, 0.10, normalized) &&
         MathAbs(normalized - 1.20) < 0.0000001,
         "fractional volume is floored to a non-decimal step");
   Check(CalculateRiskVolume(10000.0, 0.25, 100.0, 5.0,
                             0.01, 100.0, 0.01, normalized) &&
         MathAbs(normalized - 0.23) < 0.0000001,
         "risk budget includes commission and floors volume without exceeding budget");
   Check(!CalculateRiskVolume(10000.0, 0.25, 3000.0, 5.0,
                              0.01, 100.0, 0.01, normalized),
         "position size below broker minimum is rejected rather than rounded up");

   Check(IsQuoteFresh(100, 115, 30), "fresh quote is accepted");
   Check(!IsQuoteFresh(100, 131, 30), "stale quote is rejected");
   Check(!IsQuoteFresh(120, 115, 30), "future-dated quote is rejected");

   if(g_failures == 0)
      Print("Self-test complete: all checks passed.");
   else
      Print("Self-test complete: ", g_failures, " check(s) failed.");
  }
