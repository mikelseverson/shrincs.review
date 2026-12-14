#!/usr/bin/env python3
"""Clean-room state-machine verification for FND-031451.

Models PoolResource and PoolAllocator from shrincsnet/bitcoin-dev
src/support/allocators/pool.h (blob e4b1acc6d637f8463760d4a8ce84189017d8dda8)
without compiling or running any upstream binaries.
"""

from __future__ import annotations

MASK64 = (1 << 64) - 1


class BadAlloc(MemoryError):
    pass


class PoolResourceModel:
    """Faithful model of PoolResource<MAX_BLOCK_SIZE_BYTES, ALIGN_BYTES>."""

    def __init__(self, max_block: int = 128, align: int = 8, chunk_size: int = 262144):
        self.max_block = max_block
        self.elem_align = max(8, align)
        self.chunk_size = self._num_elem_align(chunk_size) * self.elem_align
        self.allocated_chunks: list[int] = []
        self.free_lists: list[int | None] = [None] * (max_block // self.elem_align + 1)
        # In-place ListNode storage: addr -> next_addr
        self.next_ptr: dict[int, int | None] = {}
        self.avail_it: int = 0
        self.avail_end: int = 0
        self._next_chunk_base: int = 0x1000_0000
        self.fail_operator_new: bool = False
        self.fail_list_emplace: bool = False
        self.leaked_chunks: list[int] = []
        self.freed_chunks: set[int] = set()
        self.asan_unpoison_after_delete: list[int] = []
        self.allocate_chunk()

    def _num_elem_align(self, nbytes: int) -> int:
        return ((nbytes + self.elem_align - 1) // self.elem_align) + (1 if nbytes == 0 else 0)

    def _is_freelist_usable(self, nbytes: int, alignment: int) -> bool:
        return alignment <= self.elem_align and nbytes <= self.max_block

    def _placement_add_to_list(self, p: int, slot: int) -> None:
        # pool.h:145-148: node = new (p) ListNode{node};
        self.next_ptr[p] = self.free_lists[slot]
        self.free_lists[slot] = p

    def allocate_chunk(self) -> None:
        # pool.h:159-164: puts leftover into m_free_lists BEFORE operator new!
        remaining = self.avail_end - self.avail_it
        if remaining != 0:
            self._placement_add_to_list(self.avail_it, remaining // self.elem_align)

        # pool.h:166
        if self.fail_operator_new:
            raise BadAlloc("simulated ::operator new failure")

        storage = self._next_chunk_base
        self._next_chunk_base += self.chunk_size * 2
        self.avail_it = storage
        self.avail_end = storage + self.chunk_size

        # pool.h:170: m_allocated_chunks.emplace_back can throw after chunk allocated
        if self.fail_list_emplace:
            self.leaked_chunks.append(storage)
            raise BadAlloc("simulated std::list::emplace_back failure")
        self.allocated_chunks.append(storage)

    def allocate(self, nbytes: int, alignment: int) -> tuple[str, int]:
        if self._is_freelist_usable(nbytes, alignment):
            num_alignments = self._num_elem_align(nbytes)
            head = self.free_lists[num_alignments]
            if head is not None:
                self.free_lists[num_alignments] = self.next_ptr[head]
                return ("freelist", head)

            round_bytes = num_alignments * self.elem_align
            if round_bytes > self.avail_end - self.avail_it:
                self.allocate_chunk()
            addr = self.avail_it
            self.avail_it += round_bytes
            return ("bump", addr)
        return ("operator_new", 0x9000_0000)

    def destroy(self) -> None:
        # pool.h:206-213: operator delete (L210) BEFORE ASAN_UNPOISON (L211)
        for chunk in self.allocated_chunks:
            self.freed_chunks.add(chunk)
            if chunk in self.freed_chunks:
                self.asan_unpoison_after_delete.append(chunk)


def test_double_allocation_on_oom() -> None:
    pool = PoolResourceModel(max_block=128, align=8, chunk_size=128)
    # Leave exactly 16 bytes at the end of the chunk
    for _ in range(7):
        pool.allocate(16, 8)
    assert pool.avail_end - pool.avail_it == 16
    tail_addr = pool.avail_it

    # Trigger AllocateChunk with 32-byte request while operator new fails
    pool.fail_operator_new = True
    try:
        pool.allocate(32, 8)
        assert False, "expected BadAlloc"
    except BadAlloc:
        pass
    pool.fail_operator_new = False

    # Bug: tail_addr is now in m_free_lists[2] AND still pointed to by avail_it
    src1, p1 = pool.allocate(16, 8)
    src2, p2 = pool.allocate(8, 8)
    assert src1 == "freelist" and src2 == "bump"
    assert p1 == tail_addr and p2 == tail_addr, (p1, p2, tail_addr)
    print(f"[PASS] Defect 1a (double-allocation): both Allocate(16) and Allocate(8) returned {hex(p1)}")


def test_self_loop_freelist_cycle() -> None:
    pool = PoolResourceModel(max_block=128, align=8, chunk_size=128)
    for _ in range(7):
        pool.allocate(16, 8)
    tail_addr = pool.avail_it

    pool.fail_operator_new = True
    for _ in range(2):
        try:
            pool.allocate(32, 8)
            assert False
        except BadAlloc:
            pass
    pool.fail_operator_new = False

    # m_free_lists[2] now points to tail_addr whose m_next == tail_addr!
    assert pool.free_lists[2] == tail_addr
    assert pool.next_ptr[tail_addr] == tail_addr
    addrs = [pool.allocate(16, 8)[1] for _ in range(5)]
    assert addrs == [tail_addr] * 5
    print(f"[PASS] Defect 1b (self-loop cycle): 5 consecutive Allocate(16) calls returned {hex(tail_addr)}")


def test_chunk_leak_on_emplace_back_oom() -> None:
    pool = PoolResourceModel(max_block=128, align=8, chunk_size=128)
    for _ in range(8):
        pool.allocate(16, 8)
    assert pool.avail_end - pool.avail_it == 0
    pool.fail_list_emplace = True
    try:
        pool.allocate(16, 8)
        assert False
    except BadAlloc:
        pass
    assert len(pool.leaked_chunks) == 1
    assert pool.leaked_chunks[0] not in pool.allocated_chunks
    print(f"[PASS] Defect 1c (chunk leak): untracked chunk {hex(pool.leaked_chunks[0])} not in m_allocated_chunks")


def test_pool_allocator_mul_overflow() -> None:
    pool = PoolResourceModel(max_block=128, align=8, chunk_size=262144)
    sizeof_t = 8
    for n in ((1 << 61) + 1, 1 << 61):
        wrapped_bytes = (n * sizeof_t) & MASK64
        assert wrapped_bytes <= pool.max_block
        src, addr = pool.allocate(wrapped_bytes, alignment=8)
        assert src == "bump" and addr != 0
    print("[PASS] Defect 2 (n * sizeof(T) wrap): overflowing n=(1<<61)+1 and 1<<61 returned small pool blocks")


def test_destructor_asan_unpoison_after_delete() -> None:
    pool = PoolResourceModel(max_block=128, align=8, chunk_size=128)
    pool.destroy()
    assert pool.asan_unpoison_after_delete == pool.allocated_chunks
    print(f"[PASS] Defect 3 (~PoolResource): ASAN_UNPOISON called after operator delete on {len(pool.asan_unpoison_after_delete)} chunk(s)")


if __name__ == "__main__":
    test_double_allocation_on_oom()
    test_self_loop_freelist_cycle()
    test_chunk_leak_on_emplace_back_oom()
    test_pool_allocator_mul_overflow()
    test_destructor_asan_unpoison_after_delete()
    print("ALL ASSERTIONS PASSED")
