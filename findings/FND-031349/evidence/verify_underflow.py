#!/usr/bin/env python3
"""Clean-room verification of TxConfirmStats::EstimateMedianVal unsigned underflow.

Models src/policy/fees/block_policy_estimator.cpp L308-310 and
src/policy/fees/block_policy_estimator.h L149-156 in shrincsnet/bitcoin-dev
at commit d8b78453361927175ce9c3c4465bd9294659f26a (MIT License).
"""

U32_MASK = 0xFFFFFFFF

HORIZONS = {
    "short": (12, 1),   # SHORT_BLOCK_PERIODS=12, SHORT_SCALE=1 -> bins=12
    "medium": (24, 2),  # MED_BLOCK_PERIODS=24,   MED_SCALE=2   -> bins=48
    "long": (42, 24),   # LONG_BLOCK_PERIODS=42,  LONG_SCALE=24 -> bins=1008
}


def eval_extra_num(n_block_height: int, conf_target: int, bins: int, unconf_by_height: dict[int, int]):
    unconf_txs = [0] * bins
    for h, cnt in unconf_by_height.items():
        assert 0 <= h <= n_block_height and (n_block_height - h) < bins
        unconf_txs[h % bins] += cnt

    buggy_extra = 0
    buggy_hits = []
    for confct in range(conf_target, bins):
        idx = ((n_block_height - confct) & U32_MASK) % bins
        if unconf_txs[idx]:
            buggy_hits.append((confct, idx, unconf_txs[idx]))
        buggy_extra += unconf_txs[idx]

    true_extra = 0
    for confct in range(conf_target, min(bins, n_block_height + 1)):
        idx = (n_block_height - confct) % bins
        true_extra += unconf_txs[idx]

    return true_extra, buggy_extra, buggy_hits


def main() -> None:
    for name, (periods, scale) in HORIZONS.items():
        bins = periods * scale
        rem = (1 << 32) % bins
        assert rem != 0, f"Expected non-zero 2^32 % {bins}"
        print(f"{name:6s}: bins={bins:4d}, 2^32 % bins = {rem}")

    # 1. longStats (bins=1008): height=200, target=12 (estimatesmartfee 6 conservative)
    # 150 historical txs confirmed in 1 block (passes SUFFICIENT_FEETXS/(1-0.99931)=144.93).
    # 10 brand-new age-0 txs enter mempool at current tip height 200.
    true_e, buggy_e, hits = eval_extra_num(200, 12, 1008, {200: 10})
    assert true_e == 0 and buggy_e == 10 and hits == [(256, 200, 10)]
    true_pct = 150.0 / (150.0 + true_e)
    buggy_pct = 150.0 / (150.0 + buggy_e)
    assert true_pct >= 0.95 and buggy_pct < 0.95
    print(f"longStats  h=200 target=12: true_extra={true_e} (pct={true_pct:.4f} PASS), "
          f"buggy_extra={buggy_e} (pct={buggy_pct:.4f} FAIL), hits={hits}")

    # 2. longStats economical: height=60, target=52 (estimatesmartfee 26 economical -> 2*26=52)
    true_e, buggy_e, hits = eval_extra_num(60, 52, 1008, {60: 10})
    assert true_e == 0 and buggy_e == 10 and hits == [(256, 60, 10)]
    print(f"longStats  h=60  target=52: true_extra={true_e}, buggy_extra={buggy_e}, hits={hits}")

    # 3. feeStats (bins=48): height=15, target=14 (estimatesmartfee 7 economical -> 2*7=14)
    true_e, buggy_e, hits = eval_extra_num(15, 14, 48, {15: 10, 1: 5})
    assert true_e == 5 and buggy_e == 20 and hits == [(14, 1, 5), (16, 15, 10), (30, 1, 5)]
    print(f"feeStats   h=15  target=14: true_extra={true_e}, buggy_extra={buggy_e}, hits={hits}")

    # 4. shortStats (bins=12): height=7, target=6 (estimatesmartfee 3 economical -> 2*3=6)
    true_e, buggy_e, hits = eval_extra_num(7, 6, 12, {1: 5, 3: 10})
    assert true_e == 5 and buggy_e == 20 and hits == [(6, 1, 5), (8, 3, 10), (10, 1, 5)]
    print(f"shortStats h=7   target=6 : true_extra={true_e}, buggy_extra={buggy_e}, hits={hits}")

    print("ALL ASSERTIONS PASSED")


if __name__ == "__main__":
    main()
