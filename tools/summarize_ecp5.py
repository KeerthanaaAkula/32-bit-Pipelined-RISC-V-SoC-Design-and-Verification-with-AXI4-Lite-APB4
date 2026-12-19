#!/usr/bin/env python3
"""Calculate same-edge, single-clock setup slack from nextpnr reports."""
import argparse
import json
from pathlib import Path
import re


def sdf_setup_limits(sdf):
    """Read rising-clock maximum setup delays from nextpnr's 1 ps SDF."""
    if "(TIMESCALE 1ps)" not in sdf:
        raise ValueError("Expected nextpnr SDF with a 1 ps timescale")
    instance = None
    limits = {}
    for line in sdf.splitlines():
        match = re.fullmatch(r"\s*\(INSTANCE (.*)\)", line)
        if match:
            instance = re.sub(r"\\(.)", r"\1", match[1])
            continue
        match = re.match(
            r"\s*\(SETUPHOLD \(posedge (\S+)\) \(posedge \S+\) \(([^)]+)\)",
            line,
        )
        if match:
            port = re.sub(r"\\(.)", r"\1", match[1])
            key = (instance, port)
            setup_ps = round(float(match[2].split(":")[-1]))
            if key in limits and limits[key] != setup_ps:
                raise ValueError(f"Multiple setup limits for {key}")
            limits[key] = setup_ps
    return limits


def setup_summary(report, sdf):
    if len(report["fmax"]) != 1:
        raise ValueError("Expected a single clock")
    clock, fmax = next(iter(report["fmax"].items()))
    event = f"posedge {clock}"
    period_ps = round(1_000_000 / fmax["constraint"])
    setup_limits = sdf_setup_limits(sdf)
    delays = {}
    for net in report["detailed_net_timings"]:
        if net["event"] != event:
            continue
        for endpoint in net["endpoints"]:
            if endpoint["event"] != event:
                continue
            key = (endpoint["cell"], endpoint["port"])
            delay = round(1000 * endpoint["delay"][1]) + setup_limits[key]
            delays[key] = max(delay, delays.get(key, delay))
    worst_key = max(delays, key=delays.get)
    worst_delay = delays[worst_key]
    if abs(worst_delay - 1_000_000 / fmax["achieved"]) > 1:
        raise ValueError("Endpoint calculation disagrees with nextpnr clock Fmax")
    slacks = [period_ps - delay for delay in delays.values()]
    return {
        "clock": clock,
        "target_period_ns": period_ps / 1000,
        "fmax_mhz": fmax["achieved"],
        "worst_endpoint": {"cell": worst_key[0], "port": worst_key[1]},
        "setup_endpoints": len(slacks),
        "failing_setup_endpoints": sum(slack < 0 for slack in slacks),
        "wns_ns": min(slacks) / 1000,
        "tns_ns": sum(min(0, slack) for slack in slacks) / 1000,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("timing_json", type=Path)
    parser.add_argument("sdf", type=Path)
    args = parser.parse_args()
    result = setup_summary(json.loads(args.timing_json.read_text()), args.sdf.read_text())
    print(json.dumps(result, indent=2))
