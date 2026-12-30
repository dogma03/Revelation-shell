"""Print resident memory for each Quickshell instance on the current desktop."""
import json
import subprocess
from pathlib import Path


def main():
    instances = json.loads(subprocess.check_output(["qs", "list", "--all", "--json"]))
    total = 0
    measured = 0
    for app in instances:
        pid = int(app["pid"])
        config = app["config_path"]
        try:
            lines = Path(f"/proc/{pid}/smaps_rollup").read_text().splitlines()
            mem = {}
            for line in lines:
                fields = line.split()
                if fields[0] in ("Pss:", "Rss:"):
                    mem[fields[0]] = int(fields[1]) / 1024
            pss, rss = mem["Pss:"], mem["Rss:"]
        except (OSError, ValueError, KeyError) as error:
            print(f"{pid}  {config}  — замер недоступен ({error})")
            continue
        print(f"{pid:7}  PSS {pss:7.1f} МиБ  RSS {rss:7.1f} МиБ  {config}")
        total += pss
        measured += 1
    if measured:
        print(f"Сумма PSS: {total:.1f} МиБ (измерено {measured} из {len(instances)})")


if __name__ == "__main__":
    main()
