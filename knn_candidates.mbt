///|
const SORTED_CANDIDATE_LIMIT = 32

///|
priv enum CandidateOrder {
  Sorted
  MaxHeap
}

///|
priv struct Best {
  k : Int32
  order : CandidateOrder
  // Read only when full, so the sorted tail is always at k - 1.
  worst_slot : Int32
  dist : Array[Double]
  idx : Array[Int32]
}

///|
fn Best::new(k : Int32, n : Int32) -> Best {
  let order = if k <= SORTED_CANDIDATE_LIMIT || n <= SORTED_CANDIDATE_LIMIT {
    Sorted
  } else {
    MaxHeap
  }
  let worst_slot = if order is Sorted { k - 1 } else { 0 }
  { k, order, worst_slot, dist: [], idx: [], }
}

///|
#inline
fn candidate_precedes(
  d : Double,
  other_d : Double,
  index_precedes : () -> Bool,
) -> Bool {
  d < other_d || (d == other_d && index_precedes())
}

///|
#inline
fn Best::full(self : Best) -> Bool {
  self.dist.length() >= self.k
}

///|
/// The pruning distance when the candidate set is full.
#inline
fn Best::worst_distance(self : Best) -> Double {
  self.dist[self.worst_slot]
}

///|
#inline
fn Best::accepts(self : Best, d : Double, i : Int32) -> Bool {
  if !self.full() {
    return true
  }
  candidate_precedes(d, self.worst_distance(), () => {
    i < self.idx[self.worst_slot]
  })
}

///|
fn Best::insert_sorted(self : Best, d : Double, i : Int32) -> Unit {
  let len = self.dist.length()
  let full = len == self.k
  let mut lo = 0
  // When full, the accepted candidate is better than the last entry.
  let mut hi = if full { len - 1 } else { len }
  while lo < hi {
    let m = (lo + hi) / 2
    if candidate_precedes(self.dist[m], d, () => self.idx[m] < i) {
      lo = m + 1
    } else {
      hi = m
    }
  }
  if full {
    // Insert in place, overwriting the old tail without growing either array.
    let moved = len - 1 - lo
    Array::unsafe_blit(self.dist, lo + 1, self.dist, lo, moved)
    Array::unsafe_blit(self.idx, lo + 1, self.idx, lo, moved)
    self.dist[lo] = d
    self.idx[lo] = i
  } else if lo == len {
    self.dist.push(d)
    self.idx.push(i)
  } else {
    self.dist.insert(lo, d)
    self.idx.insert(lo, i)
  }
}

///|
#inline
fn Best::precedes(self : Best, a : Int32, b : Int32) -> Bool {
  // Sift loops only pass slots inside the heap.
  candidate_precedes(self.dist.unsafe_get(a), self.dist.unsafe_get(b), () => {
    self.idx.unsafe_get(a) < self.idx.unsafe_get(b)
  })
}

///|
#inline
fn Best::swap_candidate(
  self : Best,
  from : Int32,
  to : Int32,
  d : Double,
  i : Int32,
) -> Unit {
  // The sift loop already has the candidate (d, i) at the source slot.
  self.dist.unsafe_set(from, self.dist.unsafe_get(to))
  self.idx.unsafe_set(from, self.idx.unsafe_get(to))
  self.dist.unsafe_set(to, d)
  self.idx.unsafe_set(to, i)
}

///|
fn Best::sift_up(self : Best, slot : Int32, d : Double, i : Int32) -> Unit {
  let mut child = slot
  while child > 0 {
    let parent = (child - 1) / 2
    if !candidate_precedes(self.dist.unsafe_get(parent), d, () => {
        self.idx.unsafe_get(parent) < i
      }) {
      break
    }
    self.swap_candidate(child, parent, d, i)
    child = parent
  }
}

///|
fn Best::sift_down(self : Best, d : Double, i : Int32) -> Unit {
  let len = self.dist.length()
  let mut parent = 0
  while parent < len / 2 {
    let left = 2 * parent + 1
    let right = left + 1
    let child = if right < len && self.precedes(left, right) {
      right
    } else {
      left
    }
    if !candidate_precedes(d, self.dist.unsafe_get(child), () => {
        i < self.idx.unsafe_get(child)
      }) {
      break
    }
    self.swap_candidate(parent, child, d, i)
    parent = child
  }
}

///|
#inline
fn Best::insert(self : Best, d : Double, i : Int32) -> Unit {
  match self.order {
    Sorted => self.insert_sorted(d, i)
    MaxHeap =>
      if self.full() {
        self.dist[0] = d
        self.idx[0] = i
        self.sift_down(d, i)
      } else {
        let slot = self.dist.length()
        self.dist.push(d)
        self.idx.push(i)
        self.sift_up(slot, d, i)
      }
  }
}

///|
fn Best::into_neighbors(self : Best) -> Array[Neighbor] {
  let found = Array::makei(self.dist.length(), r => {
    index: self.idx[r],
    distance: self.dist[r],
  })
  if self.order is MaxHeap {
    found.sort_by((a, b) => a.compare_to(b))
  }
  found
}
