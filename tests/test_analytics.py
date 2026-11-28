import csv
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "analytics"))
import analyze_trades


FIELDS = [
    "row_type", "timestamp", "symbol", "magic", "strategy", "direction",
    "regime", "score", "trend_score", "momentum_score", "pullback_score", "structure_score",
    "volatility_score", "execution_score", "atr_ratio", "spread_points", "spread_price", "atr", "entry_price",
    "stop_loss", "take_profit", "volume", "risk_pct", "reward_risk",
    "rejection_reason", "retcode", "position_id", "deal_entry", "deal_reason",
    "profit", "commission", "swap", "fee", "net", "session",
]


def deal(timestamp, position_id, entry, net, session="UNFILTERED"):
    row = {field: "" for field in FIELDS}
    row.update(
        row_type="DEAL",
        timestamp=timestamp,
        symbol="XAUUSD",
        magic="123",
        strategy="TrendPullback",
        position_id=str(position_id),
        deal_entry=entry,
        entry_price="100.0",
        volume="1.0",
        net=str(net),
        session=session,
    )
    return row


def signal(position_id, direction, requested_entry):
    row = {field: "" for field in FIELDS}
    row.update(
        row_type="SIGNAL",
        position_id=str(position_id),
        direction=direction,
        entry_price=str(requested_entry),
        strategy="TrendPullback",
        regime="TREND UP" if direction == "BUY" else "TREND DOWN",
    )
    return row


class AnalyzeTradesTests(unittest.TestCase):
    def write_csv(self, rows):
        handle = tempfile.NamedTemporaryFile("w", newline="", delete=False, encoding="utf-8")
        writer = csv.DictWriter(handle, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(rows)
        handle.close()
        self.addCleanup(lambda: os.path.exists(handle.name) and os.unlink(handle.name))
        return handle.name

    def test_empty_export_has_no_fabricated_performance(self):
        path = self.write_csv([])
        result = analyze_trades.analyze(path)
        self.assertEqual(result["trade_count"], 0)
        self.assertEqual(result["net_profit"], 0.0)
        self.assertIsNone(result["profit_factor"])
        self.assertIsNone(result["expectancy"])
        self.assertEqual(result["max_drawdown_cash"], 0.0)

    def test_open_positions_are_excluded_and_closed_deals_include_all_costs(self):
        rows = [
            deal("2026.11.28 10:00:00", 11, "DEAL_ENTRY_IN", -1.0),
            deal("2026.11.28 10:05:00", 11, "DEAL_ENTRY_OUT", 8.0),
            deal("2026.11.28 10:10:00", 12, "DEAL_ENTRY_IN", -0.5),
        ]
        result = analyze_trades.analyze(self.write_csv(rows))
        self.assertEqual(result["trade_count"], 1)
        self.assertEqual(result["net_profit"], 7.0)
        self.assertEqual(result["average_win"], 7.0)

    def test_profit_factor_is_undefined_when_no_losing_trade_exists(self):
        rows = [
            deal("2026.11.28 10:00:00", 11, "DEAL_ENTRY_IN", -1.0),
            deal("2026.11.28 10:05:00", 11, "DEAL_ENTRY_OUT", 8.0),
        ]
        result = analyze_trades.analyze(self.write_csv(rows))
        self.assertIsNone(result["profit_factor"])

    def test_maximum_drawdown_uses_high_water_mark_of_closed_trade_pnl(self):
        nets = [10.0, -5.0, -12.0, 3.0]
        rows = []
        for i, net in enumerate(nets):
            position_id = i + 1
            rows.extend([
                deal(f"2026.11.28 10:{i:02d}:00", position_id, "DEAL_ENTRY_IN", 0.0),
                deal(f"2026.11.28 11:{i:02d}:00", position_id, "DEAL_ENTRY_OUT", net),
            ])
        result = analyze_trades.analyze(self.write_csv(rows))
        self.assertEqual(result["max_drawdown_cash"], 17.0)

    def test_session_and_weekday_breakdowns_use_close_time(self):
        rows = [
            deal("2026.11.27 10:00:00", 21, "DEAL_ENTRY_IN", 0.0, "London"),
            deal("2026.11.27 10:05:00", 21, "DEAL_ENTRY_OUT", 4.0, "London"),
            deal("2026.11.28 10:00:00", 22, "DEAL_ENTRY_IN", 0.0, "New York"),
            deal("2026.11.28 10:05:00", 22, "DEAL_ENTRY_OUT", -2.0, "New York"),
        ]
        result = analyze_trades.analyze(self.write_csv(rows))
        self.assertEqual(result["by_session"]["London"]["trade_count"], 1)
        self.assertEqual(result["by_weekday"]["Friday"]["net_profit"], 4.0)
        self.assertEqual(result["by_weekday"]["Saturday"]["net_profit"], -2.0)

    def test_equity_curve_export_writes_csv_and_svg_for_real_closed_trades(self):
        rows = [
            deal("2026.11.28 10:00:00", 31, "DEAL_ENTRY_IN", 0.0),
            deal("2026.11.28 10:05:00", 31, "DEAL_ENTRY_OUT", 5.0),
        ]
        result = analyze_trades.analyze(self.write_csv(rows))
        with tempfile.TemporaryDirectory() as output_dir:
            csv_path, svg_path = analyze_trades.write_equity_curve(result["trades"], output_dir)
            self.assertEqual(csv_path.read_text(encoding="utf-8").splitlines()[1].split(",")[4], "5.0")
            self.assertIn("Closed-trade cumulative net P&amp;L", svg_path.read_text(encoding="utf-8"))

    def test_entry_fill_delta_is_reported_against_signal_quote(self):
        entry = deal("2026.11.28 10:00:00", 41, "DEAL_ENTRY_IN", -0.5)
        entry["entry_price"] = "100.2"
        entry["volume"] = "1.0"
        exit_deal = deal("2026.11.28 10:05:00", 41, "DEAL_ENTRY_OUT", 2.0)
        rows = [signal(41, "BUY", 100.0), entry, exit_deal]
        result = analyze_trades.analyze(self.write_csv(rows))
        self.assertAlmostEqual(result["mean_entry_adverse_price_delta"], 0.2)

    def test_closed_positions_are_ordered_by_exit_timestamp(self):
        rows = [
            deal("2026.11.28 10:00:00", 52, "DEAL_ENTRY_IN", 0.0),
            deal("2026.11.28 12:00:00", 52, "DEAL_ENTRY_OUT", 2.0),
            deal("2026.11.28 09:00:00", 51, "DEAL_ENTRY_IN", 0.0),
            deal("2026.11.28 09:30:00", 51, "DEAL_ENTRY_OUT", 1.0),
        ]
        result = analyze_trades.analyze(self.write_csv(rows))
        self.assertEqual([trade["position_id"] for trade in result["trades"]], ["51", "52"])


if __name__ == "__main__":
    unittest.main()
