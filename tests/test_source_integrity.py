import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MQL_ROOT = ROOT / "MQL5"


def without_comments_and_strings(source):
    output = []
    index = 0
    state = "code"
    while index < len(source):
        char = source[index]
        following = source[index + 1] if index + 1 < len(source) else ""
        if state == "code":
            if char == "/" and following == "/":
                state = "line_comment"
                output.extend("  ")
                index += 2
                continue
            if char == "/" and following == "*":
                state = "block_comment"
                output.extend("  ")
                index += 2
                continue
            if char == '"':
                state = "string"
                output.append(" ")
                index += 1
                continue
            output.append(char)
        elif state == "line_comment":
            if char == "\n":
                state = "code"
                output.append("\n")
            else:
                output.append(" ")
        elif state == "block_comment":
            if char == "*" and following == "/":
                state = "code"
                output.extend("  ")
                index += 2
                continue
            output.append("\n" if char == "\n" else " ")
        else:
            if char == "\\":
                output.extend("  ")
                index += 2
                continue
            if char == '"':
                state = "code"
            output.append(" ")
        index += 1
    return "".join(output)


class SourceIntegrityTests(unittest.TestCase):
    def test_project_mql_files_have_balanced_delimiters(self):
        pairs = {")": "(", "]": "[", "}": "{"}
        for source_path in MQL_ROOT.rglob("*.mq*"):
            source = without_comments_and_strings(source_path.read_text(encoding="utf-8"))
            stack = []
            for offset, char in enumerate(source):
                if char in "([{":
                    stack.append((char, offset))
                elif char in ")]}":
                    self.assertTrue(stack, f"unexpected {char} in {source_path} at {offset}")
                    opened, _ = stack.pop()
                    self.assertEqual(opened, pairs[char], f"mismatched {char} in {source_path} at {offset}")
            self.assertFalse(stack, f"unclosed delimiter in {source_path}: {stack[-1:]}")

    def test_all_project_includes_resolve_or_use_mt5_standard_library(self):
        for source_path in MQL_ROOT.rglob("*.mq*"):
            for include in re.findall(r'^\s*#include\s+["<]([^">]+)[">]', source_path.read_text(), re.MULTILINE):
                if include.startswith(("Trade/", "Arrays/", "Controls/", "ChartObjects/")):
                    continue
                self.assertTrue((MQL_ROOT / "Include" / include).is_file(),
                                f"unresolved include {include} from {source_path.relative_to(ROOT)}")

    def test_csv_schema_is_a_unique_contiguous_35_column_contract(self):
        source = (MQL_ROOT / "Include/XAUUSD/DecisionLog.mqh").read_text(encoding="utf-8")
        header = source.split("void WriteHeader", 1)[1].split("int OpenForAppend", 1)[0]
        indexed_fields = [(int(index), name) for index, name in
                          re.findall(r'fields\[(\d+)\]\s*=\s*"([^"]+)"', header)]
        self.assertEqual([index for index, _ in indexed_fields], list(range(35)))
        names = [name for _, name in indexed_fields]
        self.assertEqual(len(names), len(set(names)))
        self.assertIn('fields[13] = "execution_score";', header)
        self.assertIn('fields[14] = "atr_ratio";', header)

    def test_presets_match_all_ea_inputs_and_keep_live_trading_disabled(self):
        main_source = (MQL_ROOT / "Experts/XAUUSD_Scalper.mq5").read_text(encoding="utf-8")
        input_names = set(re.findall(r"^input\s+\w+\s+(\w+)\s*=", main_source, re.MULTILINE))
        for preset in (ROOT / "presets").glob("*.set"):
            values = {}
            for line in preset.read_text(encoding="utf-8").splitlines():
                if not line.strip() or line.lstrip().startswith(";"):
                    continue
                name, value = line.split("=", 1)
                values[name.strip()] = value.strip()
            self.assertEqual(set(values), input_names, f"preset inputs differ: {preset.name}")
            self.assertEqual(values["InpDemoOnlyMode"], "true", preset.name)
            self.assertEqual(values["InpAllowLiveTrading"], "false", preset.name)
            self.assertEqual(values["InpConfirmLiveTrading"], "false", preset.name)
            self.assertEqual(values["InpMaxOpenPositions"], "1", preset.name)


if __name__ == "__main__":
    unittest.main()
