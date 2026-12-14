#!/usr/bin/env python3
"""
Clean-room verification script for Family B (`PIN-R1-famB-spec` + `PIN-R1-famB-c`)
Bitcoin / Lightning stateful budget exhaustion, non-idempotent retry state burn,
and stateless backup / fallback witness weight jump.

Strictly uses Python standard library (`python3 -I`) and never executes upstream code.
"""

import math


def famb_stateful_sig_bytes(q: int, hsf: int, l: int, n: int = 16, r_len: int = 32, c: int = 4) -> int:
    """
    `10-shrincs.tex` L93-155 / `11-data-structures.tex` L36-99 /
    `include/constants.h` L12-65 / `src/shrincs.c` L88-112, L174-185:
      1 <= q <= hsf + 1
      WOTS_SIGN_LEN = r_len + c + l * n
      auth_nodes    = min(q, hsf)
      sig_stateful  = n + WOTS_SIGN_LEN + auth_nodes * n
    """
    assert 1 <= q <= hsf + 1
    wots_sign_len = r_len + c + l * n
    auth_nodes = min(q, hsf)
    return n + wots_sign_len + auth_nodes * n


def famb_stateless_sig_bytes(
    l: int, hsl: int, d: int, k: int, m_max: int, n: int = 16, r_len: int = 32, c: int = 4
) -> int:
    """
    `10-shrincs.tex` L157-170 / `11-data-structures.tex` L36-99 / `include/constants.h` L59-65:
      H_PRIME       = hsl // d
      WOTS_SIGN_LEN = r_len + c + l * n
      XMSS_SIGN_LEN = WOTS_SIGN_LEN + H_PRIME * n
      PORS_SIGN_LEN = r_len + (k + m_max) * n
      SL_SIZE       = n + PORS_SIGN_LEN + XMSS_SIGN_LEN * d
    """
    h_prime = hsl // d
    wots_sign_len = r_len + c + l * n
    xmss_sign_len = wots_sign_len + h_prime * n
    pors_sign_len = r_len + (k + m_max) * n
    return n + pors_sign_len + xmss_sign_len * d


def verify_all() -> None:
    # Exact Family B parameters from `4-params.tex` L16-34, `11-data-structures.tex` L36-99,
    # and `include/constants.h` L12-65:
    instances = [
        {
            "name": "SHRINCS-B",
            "l": 16, "hsf": 141, "hsl": 24, "d": 2, "k": 6, "m_max": 91,
            "expected_q1": 324, "expected_max_sf": 2564, "expected_sl": 2568,
        },
        {
            "name": "SHRINCS-B32",
            "l": 16, "hsf": 210, "hsl": 32, "d": 4, "k": 11, "m_max": 111,
            "expected_q1": 324, "expected_max_sf": 3668, "expected_sl": 3680,
        },
        {
            "name": "SHRINCS-L",
            "l": 64, "hsf": 189, "hsf_spec": 188, "hsl": 24, "d": 2, "k": 6, "m_max": 91,
            "expected_q1": 1092, "expected_max_sf": 4100, "expected_max_sf_spec": 4084, "expected_sl": 4104,
        },
    ]

    print("=== 1. Exact Stateful vs. Stateless Signature Sizes Across Family B ===")
    for p in instances:
        q1 = famb_stateful_sig_bytes(1, p["hsf"], p["l"])
        max_sf = famb_stateful_sig_bytes(p["hsf"] + 1, p["hsf"], p["l"])
        sl = famb_stateless_sig_bytes(p["l"], p["hsl"], p["d"], p["k"], p["m_max"])
        assert q1 == p["expected_q1"], (p["name"], q1, p["expected_q1"])
        assert max_sf == p["expected_max_sf"], (p["name"], max_sf, p["expected_max_sf"])
        assert sl == p["expected_sl"], (p["name"], sl, p["expected_sl"])
        ratio = sl / q1
        print(
            f"  {p['name']:11s}: max_stateful_sigs={p['hsf']+1:3d}, q=1 sig={q1:4d} B, "
            f"max_sf sig={max_sf:4d} B, stateless sig={sl:4d} B "
            f"(jump from q=1: {ratio:.2f}x, +{sl - q1} B)"
        )

    print("\n=== 2. SHRINCS-B32 ('preferable for Ligthing', 4-params.tex L6) Leaf Exhaustion ===")
    max_b32_sigs = 210 + 1  # hsf + 1 = 211 stateful leaves (`src/shrincs.c` L89: `if (q > HSF + 1) return 0;`)
    assert max_b32_sigs == 211
    for sigs_per_payment in (2, 4, 6):
        routed_payments = max_b32_sigs // sigs_per_payment
        print(
            f"  SHRINCS-B32 (211 leaves): at {sigs_per_payment} state-update sigs/payment -> "
            f"exhausts entire stateful tree in {routed_payments} payments"
        )
    assert max_b32_sigs // 2 == 105
    assert max_b32_sigs // 6 == 35

    print("\n=== 3. Non-Idempotent Retry Burn & Pre-Signed / Backup Witness Fee-Rate Collapse ===")
    # Standard 1-input 2-output Tapscript / SegWit tx (150 non-witness bytes = 600 WU + 6 WU witness framing = 606 WU)
    base_wu = 150 * 4 + 6  # 606 WU
    for p in instances:
        q1 = p["expected_q1"]
        sl = p["expected_sl"]
        wu_q1 = base_wu + q1
        vb_q1 = math.ceil(wu_q1 / 4)
        wu_sl = base_wu + sl
        vb_sl = math.ceil(wu_sl / 4)

        fee_at_2_0 = 2 * vb_q1
        feerate_sl_from_2_0 = fee_at_2_0 / vb_sl

        fee_at_1_5 = math.ceil(1.5 * vb_q1)
        feerate_sl_from_1_5 = fee_at_1_5 / vb_sl

        print(
            f"  {p['name']:11s}: q=1 tx={wu_q1:4d} WU ({vb_q1:4d} vB) -> stateless backup/fallback tx="
            f"{wu_sl:4d} WU ({vb_sl:4d} vB, {vb_sl / vb_q1:.2f}x vB); "
            f"budgeted @ 2.00 sat/vB ({fee_at_2_0} sat) -> {feerate_sl_from_2_0:.2f} sat/vB; "
            f"budgeted @ 1.50 sat/vB ({fee_at_1_5} sat) -> {feerate_sl_from_1_5:.2f} sat/vB"
        )
        if p["name"] in ("SHRINCS-B", "SHRINCS-B32"):
            assert feerate_sl_from_2_0 < 1.0
        assert feerate_sl_from_1_5 < 1.0

    print("\nALL CHECKS PASSED")


if __name__ == "__main__":
    verify_all()
