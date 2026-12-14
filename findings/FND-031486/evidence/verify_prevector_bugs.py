#!/usr/bin/env python3
"""Clean-room memory model verification for FND-031486.

Models prevector<36, uint8_t, uint32_t, int32_t> (CScriptBase) from
shrincsnet/bitcoin-dev src/prevector.h (blob e8a71bc9a02a082b6bea9f5f567410a09b8b47d9)
without compiling or running any upstream binaries.
"""

from __future__ import annotations

import struct

MASK32 = (1 << 32) - 1


class PrevectorModel:
    """Models the packed direct_or_indirect union and heap buffers of prevector<N, uint8_t>."""

    def __init__(self, n: int = 36):
        self.N = n
        self.union_bytes = bytearray(n)  # direct[N] overlaid with {char* indirect; uint32_t cap;}
        self._size: int = 0
        self.heap: dict[int, bytearray] = {}
        self.freed_ptrs: set[int] = set()
        self._next_heap_addr: int = 0x7F00_0000_1234  # low byte 0x34

    def is_direct(self) -> bool:
        return self._size <= self.N

    def size(self) -> int:
        return self._size if self.is_direct() else (self._size - self.N - 1)

    def _get_indirect_ptr(self) -> int:
        return struct.unpack_from("<Q", self.union_bytes, 0)[0]

    def _get_indirect_cap(self) -> int:
        return struct.unpack_from("<I", self.union_bytes, 8)[0]

    def _set_indirect(self, ptr: int, cap: int) -> None:
        struct.pack_into("<Q", self.union_bytes, 0, ptr)
        struct.pack_into("<I", self.union_bytes, 8, cap & MASK32)

    def capacity(self) -> int:
        return self.N if self.is_direct() else self._get_indirect_cap()

    def ref_at(self, idx: int) -> tuple[str, int, int]:
        """Return a C++ reference descriptor (space, base_ptr, offset)."""
        if self.is_direct():
            return ("direct", 0, idx)
        return ("heap", self._get_indirect_ptr(), idx)

    def deref(self, ref: tuple[str, int, int]) -> int:
        space, base, off = ref
        if space == "direct":
            return self.union_bytes[off]
        if base in self.freed_ptrs:
            raise RuntimeError(f"HEAP-USE-AFTER-FREE reading freed buffer {hex(base)}+{off}")
        return self.heap[base][off]

    def change_capacity(self, new_capacity: int, *, force_realloc_move: bool = True, fail_alloc: bool = False) -> str:
        new_capacity &= MASK32
        if new_capacity <= self.N:
            if not self.is_direct():
                # prevector.h:134 memcpy(dst, src, size() * sizeof(T)) into direct[N]
                if self.size() > self.N:
                    return f"STACK_OVERFLOW_MEMCPY({self.size()} > {self.N})"
                old = self._get_indirect_ptr()
                self.union_bytes[: self.size()] = self.heap[old][: self.size()]
                self.freed_ptrs.add(old)
                del self.heap[old]
                self._size -= self.N + 1
            return "ok"
        else:
            if not self.is_direct():
                old = self._get_indirect_ptr()
                if fail_alloc:
                    # prevector.h:143 overwrites indirect with NULL, leaking old!
                    self._set_indirect(0, new_capacity)
                    return f"NULL_OVERWRITE_LEAK(old={hex(old)})"
                new_ptr = self._next_heap_addr if force_realloc_move else old
                if force_realloc_move:
                    self._next_heap_addr += 0x1000
                    buf = bytearray(new_capacity)
                    buf[: min(self.size(), new_capacity)] = self.heap[old][: min(self.size(), new_capacity)]
                    self.heap[new_ptr] = buf
                    self.freed_ptrs.add(old)
                    del self.heap[old]
                self._set_indirect(new_ptr, new_capacity)
                return "ok"
            else:
                if fail_alloc:
                    return "NULL_MALLOC"
                new_ptr = self._next_heap_addr
                self._next_heap_addr += 0x1000
                buf = bytearray(new_capacity)
                buf[: self.size()] = self.union_bytes[: self.size()]
                self.heap[new_ptr] = buf
                # prevector.h:152-153 overwrites union.direct[0..11] with {new_ptr, new_capacity}!
                self._set_indirect(new_ptr, new_capacity)
                self._size += self.N + 1
                return "ok"

    def push_back_val(self, byte_val: int) -> None:
        new_size = (self.size() + 1) & MASK32
        if self.capacity() < new_size:
            self.change_capacity((new_size + (new_size >> 1)) & MASK32)
        if self.is_direct():
            self.union_bytes[self.size()] = byte_val
        else:
            self.heap[self._get_indirect_ptr()][self.size()] = byte_val
        self._size += 1

    def push_back_ref(self, ref: tuple[str, int, int]) -> None:
        # Mirrors prevector.h:383-394: change_capacity BEFORE reading ref!
        new_size = (self.size() + 1) & MASK32
        if self.capacity() < new_size:
            self.change_capacity((new_size + (new_size >> 1)) & MASK32)
        val = self.deref(ref)
        if self.is_direct():
            self.union_bytes[self.size()] = val
        else:
            self.heap[self._get_indirect_ptr()][self.size()] = val
        self._size += 1

    def insert_ref(self, pos: int, ref: tuple[str, int, int]) -> None:
        # Mirrors prevector.h:307-319: change_capacity + memmove BEFORE reading ref!
        new_size = (self.size() + 1) & MASK32
        if self.capacity() < new_size:
            self.change_capacity((new_size + (new_size >> 1)) & MASK32)
        buf = self.union_bytes if self.is_direct() else self.heap[self._get_indirect_ptr()]
        cur = self.size()
        # memmove(ptr + 1, ptr, cur - pos)
        buf[pos + 1 : cur + 1] = buf[pos:cur]
        self._size += 1
        buf[pos] = self.deref(ref)

    def to_list(self) -> list[int]:
        buf = self.union_bytes if self.is_direct() else self.heap[self._get_indirect_ptr()]
        return list(buf[: self.size()])


def test_direct_to_indirect_union_pointer_leak() -> None:
    v = PrevectorModel(36)
    for i in range(36):
        v.push_back_val(0xAA)  # v[0] == 0xAA
    assert v.is_direct() and v.size() == 36
    ref0 = v.ref_at(0)
    v.push_back_ref(ref0)
    # Expected std::vector result: v[36] == 0xAA.
    # Actual prevector result: _union.direct[0] was overwritten by low byte of heap pointer 0x34!
    leaked_byte = v.to_list()[36]
    assert leaked_byte == 0x34 and leaked_byte != 0xAA
    print(f"[PASS] Defect 1a (direct->indirect union alias): v.push_back(v[0]) pushed heap pointer byte {hex(leaked_byte)} instead of 0xaa")


def test_indirect_realloc_uaf() -> None:
    v = PrevectorModel(36)
    for i in range(55):  # fills first indirect capacity=55 exactly
        v.push_back_val(i & 0xFF)
    assert not v.is_direct() and v.size() == 55 and v.capacity() == 55
    ref0 = v.ref_at(0)
    try:
        v.push_back_ref(ref0)
        assert False, "expected heap use-after-free"
    except RuntimeError as exc:
        assert "HEAP-USE-AFTER-FREE" in str(exc)
        print(f"[PASS] Defect 1b (indirect realloc UAF): {exc}")


def test_memmove_self_insert_corruption() -> None:
    v = PrevectorModel(36)
    for b in (0xAA, 0xBB, 0xCC):
        v.push_back_val(b)
    # No reallocation (size 3 < capacity 36): insert(begin(), v[1])
    v.insert_ref(0, v.ref_at(1))
    # Expected std::vector: [0xBB, 0xAA, 0xBB, 0xCC]
    # Actual prevector: memmove overwrote v[1] with 0xAA before reading value!
    assert v.to_list() == [0xAA, 0xAA, 0xBB, 0xCC]
    print(f"[PASS] Defect 1c (non-reallocating memmove alias): insert(begin(), v[1]) produced {[hex(x) for x in v.to_list()]} instead of [0xbb, 0xaa, 0xbb, 0xcc]")


def test_uint32_capacity_overflow() -> None:
    # Case A: emplace_back at size = 0xAAAAAAAA -> new_size = 0xAAAAAAAB -> growth wraps to 0 (<= N=36!)
    size = 0xAAAA_AAAA
    new_size = (size + 1) & MASK32
    growth_cap = (new_size + (new_size >> 1)) & MASK32
    assert new_size == 0xAAAA_AAAB
    assert growth_cap == 0 and growth_cap <= 36
    print(f"[PASS] Defect 2a (uint32 growth wrap): new_size={hex(new_size)} -> new_size+(new_size>>1) mod 2^32 = {growth_cap} (<= N=36, triggers shrink memcpy overflow)")

    # Case B: insert(pos, count, val) with size=10, count=0xFFFFFFFC wraps new_size to 6 < capacity(36)
    cur_size, cap, count = 10, 36, 0xFFFF_FFFC
    wrapped_new_size = (cur_size + count) & MASK32
    assert wrapped_new_size == 6 and wrapped_new_size < cap
    print(f"[PASS] Defect 2b (uint32 insert count wrap): size=10 + count={hex(count)} wraps to {wrapped_new_size} < cap={cap} (skips change_capacity)")


def test_realloc_failure_pointer_leak() -> None:
    v = PrevectorModel(36)
    for _ in range(37):
        v.push_back_val(1)
    res = v.change_capacity(100, fail_alloc=True)
    assert res.startswith("NULL_OVERWRITE_LEAK") and v._get_indirect_ptr() == 0
    print(f"[PASS] Defect 3 (unchecked realloc under -DNDEBUG): {res}, indirect pointer now NULL")


if __name__ == "__main__":
    test_direct_to_indirect_union_pointer_leak()
    test_indirect_realloc_uaf()
    test_memmove_self_insert_corruption()
    test_uint32_capacity_overflow()
    test_realloc_failure_pointer_leak()
    print("ALL ASSERTIONS PASSED")
