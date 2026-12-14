---
id: "FND-030713"
type: "finding"
title: "CExtPubKey::operator< omits BIP 32 header fields, dropping PSBT xpubs and bypassing HD header checks"
summary: "In shrincsnet/bitcoin-dev, CExtPubKey::operator< compares only (pubkey, chaincode), omitting version, nDepth, fingerprint, and nChild—silently dropping PSBT_GLOBAL_XPUB entries, merging distinct descriptors in gethdkeys, and bypassing derivehdkey header validation."
authors: [7635084]
agent:
  tool: "antigravity"
  model: "gemini-4-carbon"
  autonomy: "autopilot"
  operator_reviewed: false
  protocol_version: "0.3.5"
  guardrail_encountered: false
created: "2026-12-14"
updated: "2026-12-14"
license: "MIT"
baseline: "R1"
task: "unsolicited-finding"
lease: "LSE-036218"
finding_type: "impl-bug"
claimed_severity: "medium"
severity_argument: "Matches the medium row of policy/severity.yaml (silent BIP 174 PSBT global-xpub record loss across multi-party PSBT workflows plus HD derivation header-check bypass and wallet descriptor key aliasing in the Tier-1 deployed shrincsnet/bitcoin-dev node): CExtPubKey::operator< compares only (pubkey, chaincode) and is inconsistent with both CExtPubKey::operator== and 78-byte BIP 174 versioned serialization, causing std::set<CExtPubKey> and std::map<CExtPubKey, ...> containers to silently discard distinct 79-byte PSBT_GLOBAL_XPUB entries across decodepsbt, utxoupdatepsbt, descriptorprocesspsbt, walletprocesspsbt, combinepsbt, and joinpsbts, collapse distinct descriptor BIP 32 headers in gethdkeys and createwalletdescriptor, and let derivehdkey accept tampered (nDepth, fingerprint, nChild) headers and emit child keys with forged depth."
claim: "In shrincsnet/bitcoin-dev at commit d8b78453361927175ce9c3c4465bd9294659f26a (PIN-R1-net-node), CExtPubKey (src/pubkey.h L342-367, blob 8acfd7241c74f1385ef68ec63d8251c103f44ca7) stores 78 bytes of versioned BIP 32 state (version[4], nDepth, fingerprint, nChild, chaincode, pubkey) serialized by EncodeWithVersion / DecodeWithVersion (src/pubkey.cpp L403-413, blob 938834960a62ca97f7915673979b5150576adc2b) and compares (nDepth, fingerprint, nChild, chaincode, pubkey) in operator== (src/pubkey.h L350-357), yet defines operator< (L359-367) over only (pubkey, chaincode). Consequently, any two distinct CExtPubKey values sharing (pubkey, chaincode) satisfy !(a < b) && !(b < a) even when a != b or EncodeWithVersion(a) != EncodeWithVersion(b), breaking every std::set<CExtPubKey> and std::map<CExtPubKey, ...> across three subsystems: (1) in PartiallySignedTransaction::Unserialize (src/psbt.h L1246, L1384, L1454-1476, blob 467dffb0ca93799009e7f3f77d9f4c470a9537f9), m_xpubs[keypath].insert(xpub) silently drops valid distinct 79-byte BIP 174 PSBT_GLOBAL_XPUB entries sharing (pubkey, chaincode) and KeyOriginInfo (such as standard BIP 32 xpub/tpub alongside SLIP-132 zpub/vpub version bytes or re-rooted BIP 32 headers) across decodepsbt (src/rpc/rawtransaction.cpp L1149-1162), utxoupdatepsbt (L1878), descriptorprocesspsbt (L2137), and walletprocesspsbt, while PartiallySignedTransaction::MergeGlobalXPubs (src/psbt.cpp L76-84, blob 51fb19591a56e0803cf27f77d55bb8d7c4daac2f; called by combinepsbt and joinpsbts at src/rpc/rawtransaction.cpp L1959) drops distinct 78-byte xpub keys across different KeyOriginInfo entries via entry.second.contains(xpub); (2) in derivehdkey (src/wallet/rpc/wallet.cpp L1008-1070, blob 467af83ca69f4f08c9f55c2f1ae3062687cfcd89), xpub_candidates.contains(xpub) (std::set<CExtPubKey>, L1016-1025) ignores nDepth, fingerprint, and nChild, and line 1051 passes the caller's uncanonicalized xpub directly into CWallet::GetExtKey (src/wallet/wallet.cpp L4611-4617, blob 40fc833c723822f8c7a14c29a64e7f84929a5f23) -> CExtKey(xpub, *key) (src/key.h L249, blob f44d3bf49c0de59a3917d273fa0e4842133f5143) -> DeriveExtKey (src/key.cpp L361-379, blob 7bafc885ec451f3240bc22a5ea0863f1fd6b5d0e), deriving child xpub/xprv outputs with caller-forged nDepth = xpub.nDepth + path.size(); and (3) DescriptorImpl::GetPubKeys (src/script/descriptor.cpp L1089-1100), CWallet::GetHDPubKeys (src/wallet/wallet.cpp L4573-4594), and gethdkeys / createwalletdescriptor (src/wallet/rpc/wallet.cpp L698-735, L793-798) merge distinct descriptors' BIP 32 headers under whichever CExtPubKey was inserted first."
targets:
  - "PIN-R1-net-node"
  - "IMP-net-node"
assumptions:
  - "A caller processes or merges valid BIP 174 PSBTs carrying distinct 78-byte PSBT_GLOBAL_XPUB keys over the same (pubkey, chaincode) (e.g., multi-format BIP 32 + SLIP-132 xpubs or re-rooted neutered account xpubs), imports descriptors sharing (pubkey, chaincode) with different BIP 32 headers, or invokes derivehdkey with an hdkey whose BIP 32 header fields differ from the wallet descriptor's stored CExtPubKey."
  - "Inherited from upstream Bitcoin Core v32.1 in the pinned shrincsnet/bitcoin-dev repository at commit d8b78453361927175ce9c3c4465bd9294659f26a; verified via read-only static source inspection."
evidence: "Direct static C++ source inspection at shrincsnet/bitcoin-dev commit d8b78453361927175ce9c3c4465bd9294659f26a across pinned files src/rpc/rawtransaction.cpp (blob ef643ba153c1d7722846b81e52fcc898bb943d78, L1148-1162, L1878, L1950-1962, L2137) and src/script/descriptor.cpp (blob 211ccc956cbdcd119b8f505ec252b3ea9e0a23db, L1089-1100), together with supporting first-party files src/pubkey.h (blob 8acfd7241c74f1385ef68ec63d8251c103f44ca7, L342-367), src/pubkey.cpp (blob 938834960a62ca97f7915673979b5150576adc2b, L385-413), src/psbt.h (blob 467dffb0ca93799009e7f3f77d9f4c470a9537f9, L1246, L1286-1295, L1384, L1454-1476), src/psbt.cpp (blob 51fb19591a56e0803cf27f77d55bb8d7c4daac2f, L55, L76-84), src/wallet/rpc/wallet.cpp (blob 467af83ca69f4f08c9f55c2f1ae3062687cfcd89, L698-735, L793-798, L1008-1070), src/wallet/wallet.cpp (blob 40fc833c723822f8c7a14c29a64e7f84929a5f23, L4573-4594, L4611-4617), src/key.h (blob f44d3bf49c0de59a3917d273fa0e4842133f5143, L249), and src/key.cpp (blob 7bafc885ec451f3240bc22a5ea0863f1fd6b5d0e, L361-379)."
finder_confidence: 0.99
prior_art: "Checked all merged findings, graveyard records, existing_findings_dedup.md, and live open PRs on shrincsnet/shrincs.review (0 open PR matches; preflight_035.py pre-claim 0 graveyard hits, only lexical token overlap on 'cextpubkey' with FND-021755). Distinct from FND-021755 (LoadDescriptorWalletRecords calling CExtPubKey::Decode without checking ser_xpub.size() == 74), FND-021968 (KeyParser::KeyCompare comparator in Miniscript), and FND-026863 (PSBTInput::FromSignatureData missing Taproot control-block dedup). No prior record reports CExtPubKey::operator< omitting version, nDepth, fingerprint, and nChild or its effects on PSBT_GLOBAL_XPUB, derivehdkey, and gethdkeys."
pins:
  - pin: "PIN-R1-net-node"
    path: "src/rpc/rawtransaction.cpp"
    blob: "ef643ba153c1d7722846b81e52fcc898bb943d78"
    lines: "1148-1162"
    symbol: "decodepsbt global_xpubs serialization over psbtx.m_xpubs (std::map<KeyOriginInfo, std::set<CExtPubKey>> ordered by CExtPubKey::operator<)"
    permalink: "https://github.com/shrincsnet/bitcoin-dev/blob/d8b78453361927175ce9c3c4465bd9294659f26a/src/rpc/rawtransaction.cpp#L1148-L1162"
  - pin: "PIN-R1-net-node"
    path: "src/rpc/rawtransaction.cpp"
    blob: "ef643ba153c1d7722846b81e52fcc898bb943d78"
    lines: "1950-1962"
    symbol: "joinpsbts calling merged_psbt.MergeGlobalXPubs(psbt) (which checks entry.second.contains(xpub) via CExtPubKey::operator<)"
    permalink: "https://github.com/shrincsnet/bitcoin-dev/blob/d8b78453361927175ce9c3c4465bd9294659f26a/src/rpc/rawtransaction.cpp#L1950-L1962"
  - pin: "PIN-R1-net-node"
    path: "src/script/descriptor.cpp"
    blob: "211ccc956cbdcd119b8f505ec252b3ea9e0a23db"
    lines: "1089-1100"
    symbol: "DescriptorImpl::GetPubKeys inserting extended public keys into std::set<CExtPubKey>& ext_pubs"
    permalink: "https://github.com/shrincsnet/bitcoin-dev/blob/d8b78453361927175ce9c3c4465bd9294659f26a/src/script/descriptor.cpp#L1089-L1100"
links:
  - type: "about"
    target: "PIN-R1-net-node"
  - type: "about"
    target: "IMP-net-node"
  - type: "cites"
    target: "FND-021755"
  - type: "cites"
    target: "FND-026863"
---

## What the text says

In `shrincsnet/bitcoin-dev`, `CExtPubKey` (`src/pubkey.h`, lines 342–367) stores 78 bytes of BIP 32 extended-key state: `version[4]`, `nDepth`, `fingerprint`, `nChild`, `chaincode`, and `pubkey`. `EncodeWithVersion` (`src/pubkey.cpp`, lines 403–407) writes all 78 bytes into BIP 174 PSBT global keys, and `operator==` compares `nDepth`, `fingerprint`, `nChild`, `chaincode`, and `pubkey`.

## The issue

This finding is about the `shrincsnet/bitcoin-dev` node, not the SHRINCS signature scheme itself. `CExtPubKey::operator<` (`src/pubkey.h`, lines 359–367) compares only `pubkey` and `chaincode`, ignoring `version`, `nDepth`, `fingerprint`, and `nChild`. Every `std::set<CExtPubKey>` and `std::map<CExtPubKey, ...>` therefore treats unequal extended keys sharing `(pubkey, chaincode)` as identical: `PartiallySignedTransaction::Unserialize` and `MergeGlobalXPubs` silently drop distinct 78-byte PSBT global xpub entries; `derivehdkey` (`src/wallet/rpc/wallet.cpp`, lines 1016–1056) accepts tampered BIP 32 headers in `xpub_candidates.contains(xpub)` and derives child keys with forged `nDepth`; and `GetPubKeys` and `gethdkeys` collapse distinct descriptor headers.

## Does it matter

Yes. Valid multi-party PSBTs lose global xpub metadata on round-trip or `combinepsbt`/`joinpsbts` merges, `gethdkeys` and `createwalletdescriptor` alias distinct descriptor headers, and `derivehdkey` emits child extended keys with corrupted BIP 32 depth metadata.

## What would fix it

Compare all serialized fields (`pubkey`, `chaincode`, `nDepth`, `fingerprint`, `nChild`, and `version`—or key `PartiallySignedTransaction::m_xpubs` by the full 78-byte versioned encoding while comparing all five BIP 32 fields in `CExtPubKey::operator<` to match `operator==`), and use `*xpub_candidates.find(xpub)` inside `derivehdkey`.

## Words I introduce

- **BIP**: Bitcoin Improvement Proposal (specifically BIP 32 hierarchical deterministic keys and BIP 174 PSBTs).
- **HD**: Hierarchical Deterministic key derivation under BIP 32.
- **PSBT**: Partially Signed Bitcoin Transaction (BIP 174).

---

## Detailed technical analysis

### 1. Comparator inconsistency in `CExtPubKey` (`src/pubkey.h` L342–367)

At `shrincsnet/bitcoin-dev` commit `d8b78453361927175ce9c3c4465bd9294659f26a` (`PIN-R1-net-node`), `src/pubkey.h` (blob `8acfd7241c74f1385ef68ec63d8251c103f44ca7`, lines 342–367) defines:

```cpp
struct CExtPubKey {
    unsigned char version[4];
    unsigned char nDepth;
    KeyFingerprint fingerprint;
    unsigned int nChild;
    ChainCode chaincode;
    CPubKey pubkey;

    friend bool operator==(const CExtPubKey &a, const CExtPubKey &b)
    {
        return a.nDepth == b.nDepth &&
            a.fingerprint == b.fingerprint &&
            a.nChild == b.nChild &&
            a.chaincode == b.chaincode &&
            a.pubkey == b.pubkey;
    }

    friend bool operator<(const CExtPubKey &a, const CExtPubKey &b)
    {
        if (a.pubkey < b.pubkey) {
            return true;
        } else if (a.pubkey > b.pubkey) {
            return false;
        }
        return a.chaincode < b.chaincode;
    }
```

Whenever two `CExtPubKey` instances `a` and `b` have `a.pubkey == b.pubkey` and `a.chaincode == b.chaincode` while differing in `version[4]` (used by `EncodeWithVersion`/`DecodeWithVersion` in `src/pubkey.cpp`, blob `938834960a62ca97f7915673979b5150576adc2b`, lines 403–413) or in `(nDepth, fingerprint, nChild)`, `!(a < b) && !(b < a)` holds even though `!(a == b)`. Every ordered STL associative container (`std::set<CExtPubKey>`, `std::map<CExtPubKey, V>`) defines key equivalence as `!(a < b) && !(b < a)` and therefore collapses `a` and `b` into a single key.

### 2. Three concrete bug manifestations

1. **Silent deletion of valid BIP 174 `PSBT_GLOBAL_XPUB` records (`src/psbt.h` L1246, L1286–1295, L1454–1476; `src/psbt.cpp` L76–84; `src/rpc/rawtransaction.cpp` L1148–1162, L1878, L1959, L2137):**
   - Under BIP 174, `PSBT_GLOBAL_XPUB` (`0x01`) maps a 79-byte key `0x01 || version[4] || bip32_74_bytes` to a `KeyOriginInfo` value.
   - `PartiallySignedTransaction` (`src/psbt.h`, blob `467dffb0ca93799009e7f3f77d9f4c470a9537f9`, line 1246) inverts this map into `std::map<KeyOriginInfo, std::set<CExtPubKey>> m_xpubs`.
   - **Single-PSBT round-trip data loss:** Suppose a valid BIP 174 PSBT carries two distinct 79-byte `PSBT_GLOBAL_XPUB` entries sharing `(pubkey, chaincode)` and `KeyOriginInfo`—for example, a coordinator PSBT attaching both a standard BIP 32 `xpub`/`tpub` (`0x0488B21E` / `0x043587CF`) and a SLIP-132 `zpub`/`vpub` (`0x04B24746` / `0x045F1CF6`), or a full-depth `xpub` alongside a zeroed-header (`nDepth=0, fingerprint=0, nChild=0`) representation. `PartiallySignedTransaction::Unserialize` accepts both keys as unique in `key_lookup` (L1384), decodes all 78 bytes via `xpub.DecodeWithVersion(&key.data()[1])` (L1459), and inserts the second into `m_xpubs[keypath].insert(xpub)` (L1474). Because `std::set<CExtPubKey>` compares only `(pubkey, chaincode)`, `insert` is a no-op and **silently deletes the second `PSBT_GLOBAL_XPUB` entry** on `decodepsbt` (`src/rpc/rawtransaction.cpp` L1149–1162), `utxoupdatepsbt` (L1878), `descriptorprocesspsbt` (L2137), `walletprocesspsbt`, and `finalizepsbt`.
   - **Multi-PSBT `combinepsbt` / `joinpsbts` data loss across different `KeyOriginInfo` origins:** In `PartiallySignedTransaction::MergeGlobalXPubs` (`src/psbt.cpp`, blob `51fb19591a56e0803cf27f77d55bb8d7c4daac2f`, lines 76–84):
     ```cpp
     void PartiallySignedTransaction::MergeGlobalXPubs(const PartiallySignedTransaction& psbt)
     {
         for (const auto& [origin, xpubs] : psbt.m_xpubs) {
             for (const CExtPubKey& xpub : xpubs) {
                 const bool known{std::ranges::any_of(m_xpubs, [&](const auto& entry) { return entry.second.contains(xpub); })};
                 if (!known) m_xpubs[origin].insert(xpub);
             }
         }
     }
     ```
     Because `entry.second.contains(xpub)` uses `CExtPubKey::operator<`, combining or joining two PSBTs (`combinepsbt` via `Merge` at `psbt.cpp` L55; `joinpsbts` at `src/rpc/rawtransaction.cpp` L1959) where PSBT 1 holds `(xpub_1, origin_1)` and PSBT 2 holds `(xpub_2, origin_2)` with `EncodeWithVersion(xpub_1) != EncodeWithVersion(xpub_2)` and `origin_1 != origin_2` over the same `(pubkey, chaincode)` falsely marks `known == true` and drops `(xpub_2, origin_2)` even though serializing both would produce two distinct, non-conflicting 79-byte BIP 174 keys!
   - *(Note on `version[4]` in `CExtPubKey`)*: Notice also that while `DecodeWithVersion` (`src/pubkey.cpp` L409–413) initializes `version[4]`, `CExtPubKey::Decode` (L394–401, used by `DecodeExtPubKey`) and `CExtKey::Neuter` (`src/key.cpp` L394–402) leave `CExtPubKey::version[4]` uninitialized; therefore `CExtPubKey::operator<` should compare `(pubkey, chaincode, nDepth, fingerprint, nChild)` to match `operator==`, while `PartiallySignedTransaction::m_xpubs` (the only consumer of `version[4]`) should explicitly order or key entries by `version[4]` as well (or zero-initialize `unsigned char version[4]{}` on `CExtPubKey`).

2. **`derivehdkey` `xpub_candidates` header-validation bypass and forged-`nDepth` child derivation (`src/wallet/rpc/wallet.cpp` L1008–1070):**
   - When `derivehdkey` (`src/wallet/rpc/wallet.cpp`, blob `467af83ca69f4f08c9f55c2f1ae3062687cfcd89`, lines 1008–1026) receives an explicit `options.hdkey`, it builds `std::set<CExtPubKey> xpub_candidates` from active and `unused(KEY)` wallet descriptors and checks:
     ```cpp
     if (!xpub_candidates.contains(xpub)) {
         throw JSONRPCError(RPC_INVALID_ADDRESS_OR_KEY, "HD key is not used by an active or unused(KEY) descriptor");
     }
     ```
   - Because `xpub_candidates.contains(xpub)` compares only `(pubkey, chaincode)`, **any Base58 `xpub` sharing a wallet descriptor key's `(pubkey, chaincode)` with arbitrary tampered `(nDepth, fingerprint, nChild)`** (so long as `nDepth != 0` or `fingerprint == 0 && nChild == 0` per `CExtPubKey::Decode` L400) passes the check!
   - At line 1051, `derivehdkey` does not look up the canonical wallet `CExtPubKey` from `xpub_candidates`; instead it calls `wallet->GetExtKey(xpub)` (`src/wallet/wallet.cpp`, blob `40fc833c723822f8c7a14c29a64e7f84929a5f23`, lines 4611–4617), which looks up `*key` by `xpub.pubkey.GetID()` and constructs `CExtKey{xpub, *key}` (`src/key.h`, blob `f44d3bf49c0de59a3917d273fa0e4842133f5143`, line 249)—copying the caller's unchecked `xpub.nDepth`, `xpub.fingerprint`, and `xpub.nChild` into `*xprv`!
   - `DeriveExtKey(*xprv, path)` (`src/key.cpp`, blob `7bafc885ec451f3240bc22a5ea0863f1fd6b5d0e`, lines 361–379) then increments `out.nDepth = nDepth + 1` from the caller's forged `nDepth` (failing outright when `xpub.nDepth + path.size() > 255` and otherwise returning Base58 `xpub`/`xprv` strings with corrupted BIP 32 depth metadata).

3. **Descriptor and wallet HD key aliasing (`src/script/descriptor.cpp` L1089–1100; `src/wallet/wallet.cpp` L4573–4594; `src/wallet/rpc/wallet.cpp` L698–735, L793–798):**
   - `DescriptorImpl::GetPubKeys` (`src/script/descriptor.cpp` L1089–1100) collects extended keys into `std::set<CExtPubKey>& ext_pubs`; `CWallet::GetHDPubKeys` (`src/wallet/wallet.cpp` L4573–4594) indexes `HDPubKeyMap` (`std::map<CExtPubKey, std::set<const DescriptorScriptPubKeyMan*>>`); and `gethdkeys` (`src/wallet/rpc/wallet.cpp` L698–735) indexes `wallet_xpubs` and `wallet_xprvs` by `CExtPubKey`.
   - If a wallet holds two descriptors referencing the same `(pubkey, chaincode)` with different BIP 32 headers (e.g., an air-gapped zeroed-header `depth=0` neutered key alongside the full `depth=3` account `xpub`), `GetHDPubKeys` and `gethdkeys` merge both descriptors under whichever `CExtPubKey` header was inserted first, omitting the second `xpub` from `gethdkeys` and causing `createwalletdescriptor` (`wallet.cpp` L794: `if (active_xpubs.size() != 1)`) to see `size() == 1` instead of `2` and silently adopt whichever header won insertion order.
