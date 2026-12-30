#!/usr/bin/env python3
"""Read /proc for the Mango client currently under the inspection cursor."""
import json
import os
from pathlib import Path
import subprocess
import sys
import time


TICKS = os.sysconf("SC_CLK_TCK")
PAGE_SIZE = os.sysconf("SC_PAGE_SIZE")


def query_pid(client_id):
    # Some IPC versions provide process information only on individual clients.
    try:
        output = subprocess.check_output(["mmsg", "get", "client", str(client_id)],
                                         stderr=subprocess.DEVNULL, timeout=1)
        data = json.loads(output)
        return int(data.get("client", data).get("pid", 0))
    except (subprocess.SubprocessError, OSError, ValueError, TypeError, AttributeError):
        return 0


def read_stats(line, uptime, now, previous):
    # The comm field in /proc/pid/stat can contain spaces and parentheses.
    fields = line.rsplit(")", 1)[1].split()
    pid = int(line.split(" ", 1)[0])
    cpu = int(fields[11]) + int(fields[12])
    start = int(fields[19])
    percent = None
    if previous and previous[:2] == (pid, start) and now > previous[3] and cpu >= previous[2]:
        percent = round(100 * (cpu-previous[2]) / (TICKS * (now-previous[3])), 1)
    return dict(pid=pid, cpu=percent, memory=round(int(fields[21]) * PAGE_SIZE / 1048576, 1),
                seconds=max(0, int(uptime - start/TICKS))), (pid, start, cpu, now)


def main():
    previous = None
    last_id = None
    pid = 0
    for line in sys.stdin:
        try:
            client, known_pid = map(int, line.split())
            if client != last_id or (known_pid and pid != known_pid):
                pid = known_pid or query_pid(client)
                last_id = client
                previous = None
            if pid <= 0:
                raise ValueError()
            text = Path(f"/proc/{pid}/stat").read_bytes().decode(errors="replace")
            uptime = float(Path("/proc/uptime").read_text().split()[0])
            result, previous = read_stats(text, uptime, time.monotonic(), previous)
            result["id"] = client
        except (OSError, ValueError, IndexError):
            result = {"unavailable": True, "id": last_id}
            previous = None
        print(json.dumps(result), flush=True)


if __name__ == "__main__":
    main()
