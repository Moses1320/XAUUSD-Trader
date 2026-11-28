#!/usr/bin/env python3
"""Summarize closed EA positions from XAUUSD_Scalper CSV exports.

No broker connection or external dependency is used. Drawdown is reported in
account currency on the exported EA closed-trade P&L curve; percentage drawdown
is intentionally omitted because the trade log does not establish a reliable
starting account-equity series.
"""

from __future__ import annotations

import argparse
import csv
import json
import math
from collections import defaultdict
from datetime import datetime
from pathlib import Path
from typing import Any


REQUIRED_COLUMNS = {
    "row_type",
    "timestamp",
    "position_id",
    "deal_entry",
    "net",
    "session",
}
EXIT_ENTRIES = {"DEAL_ENTRY_OUT", "DEAL_ENTRY_OUT_BY"}


def _timestamp(value: str) -> datetime:
    value = (value or "").strip()
    for pattern in ("%Y.%m.%d %H:%M:%S", "%Y-%m-%d %H:%M:%S", "%Y-%m-%dT%H:%M:%S"):
        try:
            return datetime.strptime(value, pattern)
        except ValueError:
            pass
    raise ValueError(f"unsupported or invalid timestamp: {value!r}")


def _number(value: str, column: str, row_number: int) -> float:
    try:
        number = float(value)
    except (TypeError, ValueError) as error:
        raise ValueError(f"row {row_number}: {column} is not numeric: {value!r}") from error
    if not math.isfinite(number):
        raise ValueError(f"row {row_number}: {column} must be finite")
    return number


def _metrics(trades: list[dict[str, Any]]) -> dict[str, Any]:
    nets = [trade["net"] for trade in trades]
    winners = [value for value in nets if value > 0]
    losers = [value for value in nets if value < 0]
    cumulative = 0.0
    high_water = 0.0
    maximum_drawdown = 0.0
    for value in nets:
        cumulative += value
        high_water = max(high_water, cumulative)
        maximum_drawdown = max(maximum_drawdown, high_water - cumulative)
    gross_profit = sum(winners)
    gross_loss = sum(losers)
    count = len(trades)
    entry_deltas = [trade["entry_adverse_price_delta"] for trade in trades
                    if trade.get("entry_adverse_price_delta") is not None]
    return {
        "trade_count": count,
        "net_profit": round(sum(nets), 8),
        "gross_profit": round(gross_profit, 8),
        "gross_loss": round(gross_loss, 8),
        "profit_factor": round(gross_profit / abs(gross_loss), 8) if gross_loss else None,
        "expectancy": round(sum(nets) / count, 8) if count else None,
        "win_rate_percent": round(len(winners) / count * 100, 8) if count else None,
        "average_win": round(sum(winners) / len(winners), 8) if winners else None,
        "average_loss": round(sum(losers) / len(losers), 8) if losers else None,
        "max_drawdown_cash": round(maximum_drawdown, 8),
        "mean_entry_adverse_price_delta": round(sum(entry_deltas) / len(entry_deltas), 8)
        if entry_deltas else None,
        "max_entry_adverse_price_delta": round(max(entry_deltas), 8) if entry_deltas else None,
    }


def _group_metrics(trades: list[dict[str, Any]], key: str) -> dict[str, dict[str, Any]]:
    groups: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for trade in trades:
        groups[trade.get(key) or "Unknown"].append(trade)
    return {name: _metrics(group) for name, group in sorted(groups.items())}


def analyze(path: str | Path) -> dict[str, Any]:
    """Return closed-position statistics, aggregating all deals by position ID."""
    path = Path(path)
    with path.open("r", newline="", encoding="utf-8-sig") as handle:
        reader = csv.DictReader(handle)
        columns = set(reader.fieldnames or [])
        missing = REQUIRED_COLUMNS - columns
        if missing:
            raise ValueError(f"CSV missing required columns: {', '.join(sorted(missing))}")

        positions: dict[str, dict[str, Any]] = {}
        setup_by_position: dict[str, dict[str, str]] = {}
        for row_number, row in enumerate(reader, start=2):
            row_type = (row.get("row_type") or "").strip().upper()
            position_id = (row.get("position_id") or "").strip()
            if row_type == "SIGNAL" and position_id:
                setup_by_position[position_id] = row
                continue
            if row_type != "DEAL" or not position_id:
                continue
            position = positions.setdefault(
                position_id,
                {"position_id": position_id, "net": 0.0, "exited": False, "exit_time": None,
                 "session": "Unknown", "direction": "Unknown", "strategy": "Unknown", "regime": "Unknown",
                 "entry_value_sum": 0.0, "entry_volume_sum": 0.0, "entry_adverse_price_delta": None},
            )
            position["net"] += _number(row.get("net", ""), "net", row_number)
            entry_type = (row.get("deal_entry") or "").strip()
            if entry_type == "DEAL_ENTRY_IN":
                fill_price = _number(row.get("entry_price", ""), "entry_price", row_number)
                fill_volume = _number(row.get("volume", ""), "volume", row_number)
                position["entry_value_sum"] += fill_price * fill_volume
                position["entry_volume_sum"] += fill_volume
            if entry_type in EXIT_ENTRIES:
                exited_at = _timestamp(row.get("timestamp", ""))
                if position["exit_time"] is None or exited_at >= position["exit_time"]:
                    position["exit_time"] = exited_at
                    position["session"] = (row.get("session") or "Unknown").strip() or "Unknown"
                    position["direction"] = (row.get("direction") or "Unknown").strip() or "Unknown"
                position["exited"] = True

        trades: list[dict[str, Any]] = []
        for position_id, position in positions.items():
            if not position["exited"]:
                continue
            setup = setup_by_position.get(position_id, {})
            position["strategy"] = (setup.get("strategy") or position["strategy"]).strip() or "Unknown"
            position["regime"] = (setup.get("regime") or position["regime"]).strip() or "Unknown"
            if position["entry_volume_sum"] > 0.0 and setup.get("entry_price"):
                requested = _number(setup["entry_price"], "signal entry_price", 0)
                actual = position["entry_value_sum"] / position["entry_volume_sum"]
                direction = (setup.get("direction") or position["direction"]).strip().upper()
                position["entry_adverse_price_delta"] = (
                    actual - requested if direction == "BUY" else requested - actual
                )
            position["net"] = round(position["net"], 8)
            trades.append(position)
        trades.sort(key=lambda item: (item["exit_time"], item["position_id"]))

    result = _metrics(trades)
    result["by_session"] = _group_metrics(trades, "session")
    result["by_weekday"] = _group_metrics(
        [{**trade, "weekday": trade["exit_time"].strftime("%A")} for trade in trades], "weekday"
    )
    result["by_strategy"] = _group_metrics(trades, "strategy")
    result["by_regime"] = _group_metrics(trades, "regime")
    result["trades"] = trades
    return result


def write_equity_curve(trades: list[dict[str, Any]], output_dir: str | Path) -> tuple[Path, Path]:
    output_dir = Path(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    csv_path = output_dir / "equity_curve.csv"
    svg_path = output_dir / "equity_drawdown.svg"
    cumulative = 0.0
    high_water = 0.0
    curve = []
    for index, trade in enumerate(trades, start=1):
        cumulative += trade["net"]
        high_water = max(high_water, cumulative)
        curve.append(
            {
                "trade": index,
                "exit_time": trade["exit_time"].strftime("%Y-%m-%d %H:%M:%S"),
                "position_id": trade["position_id"],
                "net": trade["net"],
                "cumulative_net": round(cumulative, 8),
                "drawdown_cash": round(high_water - cumulative, 8),
            }
        )
    with csv_path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=["trade", "exit_time", "position_id", "net", "cumulative_net", "drawdown_cash"],
        )
        writer.writeheader()
        writer.writerows(curve)

    width, height, margin = 900, 420, 42
    values = [row["cumulative_net"] for row in curve] or [0.0]
    low, high = min(values + [0.0]), max(values + [0.0])
    if low == high:
        low -= 1.0
        high += 1.0
    plot_width, plot_height = width - 2 * margin, height - 2 * margin
    points = []
    for index, value in enumerate(values):
        x = margin if len(values) == 1 else margin + index * plot_width / (len(values) - 1)
        y = margin + (high - value) * plot_height / (high - low)
        points.append(f"{x:.1f},{y:.1f}")
    baseline_y = margin + (high - 0.0) * plot_height / (high - low)
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
        '<rect width="100%" height="100%" fill="#182027"/>'
        f'<line x1="{margin}" y1="{baseline_y:.1f}" x2="{width-margin}" y2="{baseline_y:.1f}" stroke="#62717d" stroke-dasharray="4 5"/>'
        f'<polyline fill="none" stroke="#d5ab62" stroke-width="2" points="{" ".join(points)}"/>'
        f'<text x="{margin}" y="24" fill="#e9edf0" font-family="sans-serif" font-size="14">Closed-trade cumulative net P&amp;L (cash drawdown)</text>'
        f'<text x="{margin}" y="{height-12}" fill="#9ba7af" font-family="sans-serif" font-size="11">0</text>'
        f'<text x="{width-margin-4}" y="{height-12}" text-anchor="end" fill="#9ba7af" font-family="sans-serif" font-size="11">{len(values)} closed trades</text>'
        '</svg>'
    )
    svg_path.write_text(svg, encoding="utf-8")
    return csv_path, svg_path


def _print_result(result: dict[str, Any]) -> None:
    summary = {key: value for key, value in result.items() if key not in {"trades", "by_session", "by_weekday", "by_strategy", "by_regime"}}
    print(json.dumps(summary, indent=2, allow_nan=False))
    for group_name in ("by_session", "by_weekday", "by_strategy", "by_regime"):
        print(f"\n{group_name}:")
        print(json.dumps(result[group_name], indent=2, allow_nan=False))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv_file", type=Path, help="EA CSV log created in the MT5 Files folder")
    parser.add_argument("--output-dir", type=Path, help="write equity_curve.csv and equity_drawdown.svg here")
    args = parser.parse_args(argv)
    try:
        result = analyze(args.csv_file)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    _print_result(result)
    if args.output_dir is not None:
        csv_path, svg_path = write_equity_curve(result["trades"], args.output_dir)
        print(f"\nWrote {csv_path} and {svg_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
