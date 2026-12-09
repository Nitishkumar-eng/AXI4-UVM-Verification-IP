"""Run isolated fault cases against the same executable as the clean tests."""
import re
import subprocess
from pathlib import Path

build = Path(__file__).resolve().parents[1] / "build"
executable = build / "obj" / "Vtop"


def simulate(fault):
    result = subprocess.run(
        [executable, f"+fault={fault}"],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=30,
    )
    log = result.stdout
    (build / f"{fault}.log").write_text(log)
    if "AXI test timed out" in log:
        raise RuntimeError(f"{fault} hit the testbench watchdog")
    return result.returncode, log


def require(condition, fault, log):
    if not condition:
        raise RuntimeError(f"{fault} did not produce its expected diagnostic\n{log[-2000:]}")


# A UVM fatal can finish with exit status zero. Check the actual first report.
for fault, report_id in (
    ("wrong_bid", "BID"),
    ("wrong_rid", "RID"),
    ("early_last", "RLAST"),
    ("missing_last", "RLAST"),
):
    _, log = simulate(fault)
    first = re.search(r"^UVM_(ERROR|FATAL) .*?\[([^]]+)\]", log, re.MULTILINE)
    require(first and first.groups() == ("FATAL", report_id), fault, log)
    print(f"PASS {fault} -> UVM_FATAL [{report_id}]")

for fault, report_id, count in (("write_slverr", "BRESP", 4), ("read_decerr", "RRESP", 22)):
    status, log = simulate(fault)
    reports = re.findall(r"^UVM_ERROR .*?\[([^]]+)\]", log, re.MULTILINE)
    bins = "B=0100 R=0001" if report_id == "BRESP" else "B=0001 R=1000"
    require(bins in log and status == 0 and reports == [report_id] * count
            and "writes=4 reads=4 words=22" in log
            and re.search(r"UVM_FATAL\s*:\s*0\s*$", log, re.MULTILINE)
            and re.search(rf"UVM_ERROR\s*:\s*{count}\s*$", log, re.MULTILINE), fault, log)
    print(f"PASS {fault} -> {count} UVM_ERROR [{report_id}]")

status, log = simulate("unstable_r")
require(status != 0 and "AXI_R_HOLD: stalled read payload or VALID changed" in log,
        "unstable_r", log)
print("PASS unstable_r -> AXI_R_HOLD")
