#!/usr/bin/env python3
"""Clean-room model of TorStreamIsolationCredentialsGenerator::Generate race.

Models src/netbase.cpp:780-785 in shrincsnet/bitcoin-dev (commit d8b784533619):
  auth.username = auth.password = strprintf("%s%i", m_prefix, m_counter);
  ++m_counter;
where reading m_counter and incrementing m_counter are two separate atomic ops,
allowing concurrent threads (e.g. ThreadPrivateBroadcast and ThreadOpenConnections)
to emit identical SOCKS5 credentials and share a Tor circuit.
"""
import threading


class SplitCounterGenerator:
    """Faithful model of the split load + increment in src/netbase.cpp:782-783."""

    def __init__(self, prefix: str = "0123456789abcdef-"):
        self.prefix = prefix
        self._lock = threading.Lock()
        self._counter = 0

    def _atomic_load(self) -> int:
        with self._lock:
            return self._counter

    def _atomic_inc(self) -> None:
        with self._lock:
            self._counter += 1

    def generate(self, barrier: threading.Barrier) -> tuple[str, str]:
        # Line 782: atomic load of m_counter passed into strprintf
        val = self._atomic_load()
        # Interleaving window during strprintf formatting/allocation before line 783
        barrier.wait()
        cred = f"{self.prefix}{val}"
        # Line 783: separate ++m_counter
        self._atomic_inc()
        return cred, cred


class AtomicFetchAddGenerator:
    """Fixed implementation using a single atomic fetch_add(1)."""

    def __init__(self, prefix: str = "0123456789abcdef-"):
        self.prefix = prefix
        self._lock = threading.Lock()
        self._counter = 0

    def _atomic_fetch_add(self) -> int:
        with self._lock:
            val = self._counter
            self._counter += 1
            return val

    def generate(self, barrier: threading.Barrier) -> tuple[str, str]:
        val = self._atomic_fetch_add()
        barrier.wait()
        cred = f"{self.prefix}{val}"
        return cred, cred


def run_concurrent(gen) -> list[tuple[str, str]]:
    barrier = threading.Barrier(2)
    results: list[tuple[str, str]] = [("", ""), ("", "")]

    def worker(slot: int) -> None:
        results[slot] = gen.generate(barrier)

    t1 = threading.Thread(target=worker, args=(0,), name="ThreadOpenConnections")
    t2 = threading.Thread(target=worker, args=(1,), name="ThreadPrivateBroadcast")
    t1.start()
    t2.start()
    t1.join()
    t2.join()
    return results


def main() -> None:
    buggy_creds = run_concurrent(SplitCounterGenerator())
    print("Split load+inc credentials:", buggy_creds)
    assert buggy_creds[0] == buggy_creds[1] == ("0123456789abcdef-0", "0123456789abcdef-0"), (
        f"Expected duplicate credentials under race, got {buggy_creds}"
    )

    fixed_creds = run_concurrent(AtomicFetchAddGenerator())
    print("Atomic fetch_add credentials:", fixed_creds)
    assert len(set(fixed_creds)) == 2, f"Expected distinct credentials, got {fixed_creds}"
    print("ALL ASSERTIONS PASSED")


if __name__ == "__main__":
    main()
