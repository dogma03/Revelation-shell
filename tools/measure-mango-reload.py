#!/usr/bin/env python3
"""Measure one MangoWM reload and Wayland response times around it."""
import ctypes
import statistics
import subprocess
import sys
import time


def report(label, samples):
    print(f"{label}: медиана {statistics.median(samples):.1f} мс, "
          f"максимум {max(samples):.1f} мс ({len(samples)} запросов)")


def main():
    observe = sys.argv[1:] == ["--observe"]
    if sys.argv[1:] and not observe:
        sys.exit("Использование: measure-mango-reload.py [--observe]")
    subprocess.run(["mmsg", "get", "version"], check=True, stdout=subprocess.DEVNULL,
                   timeout=3)
    wl = ctypes.CDLL("libwayland-client.so.0")
    wl.wl_display_connect.argtypes = [ctypes.c_char_p]
    wl.wl_display_connect.restype = ctypes.c_void_p
    wl.wl_display_roundtrip.argtypes = [ctypes.c_void_p]
    wl.wl_display_disconnect.argtypes = [ctypes.c_void_p]
    display = wl.wl_display_connect(None)
    if not display:
        raise RuntimeError("нет подключения к Wayland")

    def sample():
        start = time.monotonic()
        if wl.wl_display_roundtrip(display) < 0:
            raise RuntimeError("Wayland разорвал соединение")
        return (time.monotonic() - start) * 1000

    try:
        baseline = []
        for _ in range(100):
            baseline.append(sample())
            time.sleep(0.01)
        report("Исходный уровень", baseline)
        if observe:
            print("Сейчас выбери одну палитру или одни обои. Замер длится 8 секунд.", flush=True)
            start = time.monotonic()
            around = []
            while time.monotonic() - start < 8:
                around.append(sample())
                time.sleep(0.005)
            report("Во время выбора", around)
            return
        print("Сейчас один reload_config", flush=True)
        start = time.monotonic()
        with subprocess.Popen(["mmsg", "dispatch", "reload_config"],
                              stdout=subprocess.DEVNULL) as reload:
            around = []
            finished = None
            while finished is None or time.monotonic() < finished + 1:
                around.append(sample())
                if finished is None and reload.poll() is not None:
                    finished = time.monotonic()
                time.sleep(0.005)
            if reload.returncode:
                raise RuntimeError(f"reload_config завершился с кодом {reload.returncode}")
        report("Во время reload и секунду после", around)
        print(f"Завершение mmsg замечено через {(finished - start) * 1000:.0f} мс")
    finally:
        wl.wl_display_disconnect(display)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as err:
        sys.exit(f"Замер не выполнен: {err}")
