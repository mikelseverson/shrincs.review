-- SPDX-License-Identifier: MIT
-- PRF-000034 / TASK-045393
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Sinc
import Mathlib.Analysis.SpecialFunctions.Trigonometric.Deriv
import Mathlib.Analysis.Calculus.Deriv.MeanValue
import Mathlib.Tactic.FieldSimp
import Mathlib.Tactic.Linarith
import Mathlib.Tactic.Positivity
import Mathlib.Tactic.Ring
import Mathlib.Tactic.FunProp
import Mathlib.Tactic.GCongr

open Real Filter Topology Finset
noncomputable section
namespace QueryAllocation

lemma sin_tangent {x y : ℝ} (hx : 0 ≤ x) (hx' : x ≤ π/2) (hy : 0 ≤ y) (hy' : y ≤ π/2) :
    sin y - sin x ≤ cos x * (y-x) := by
  rcases lt_trichotomy x y with h|h|h
  · obtain ⟨z, ⟨hz,hz'⟩, he⟩ := exists_hasDerivAt_eq_slope sin cos h
      continuous_sin.continuousOn (fun x _ => hasDerivAt_sin x)
    rw [← (eq_div_iff (sub_pos.mpr h).ne').mp he]
    exact mul_le_mul_of_nonneg_right
      (cos_le_cos_of_nonneg_of_le_pi hx (by linarith) hz.le) (by linarith)
  · simp [h]
  · obtain ⟨z, ⟨hz,hz'⟩, he⟩ := exists_hasDerivAt_eq_slope sin cos h
      continuous_sin.continuousOn (fun x _ => hasDerivAt_sin x)
    have hle := mul_le_mul_of_nonneg_right
      (cos_le_cos_of_nonneg_of_le_pi (show 0 ≤ z by linarith) (by linarith) hz'.le)
      (sub_pos.mpr h).le
    linarith [(eq_div_iff (sub_pos.mpr h).ne').mp he]

lemma budget {a r : ℝ} (ha : 0 ≤ a) (hr : 0 ≤ r) (hp : a+r ≤ π/2) :
    cos (a+r) * r ≤ sin (a+r) := by
  have h := sin_tangent (add_nonneg ha hr) hp ha (by linarith)
  linarith [sin_nonneg_of_nonneg_of_le_pi ha (by linarith)]

lemma ratio {a r s : ℝ} (ha : 0 ≤ a) (hr : 0 ≤ r) (hrs : r ≤ s) (hp : a+s ≤ π/2) :
    sin (a+s) * r ≤ sin (a+r) * s := by
  have h := sin_tangent (add_nonneg ha hr) (by linarith) (by linarith) hp
  linarith [mul_le_mul_of_nonneg_right h hr,
    mul_le_mul_of_nonneg_right (budget ha hr (by linarith)) (sub_nonneg.mpr hrs)]

/-- The squared-coordinate tangent, cleared of denominators. -/
lemma tangent {a r s : ℝ} (ha : 0 ≤ a) (hr : 0 ≤ r) (hs : 0 ≤ s)
    (hp : a+r ≤ π/2) (hq : a+s ≤ π/2) :
    2*r*(cos (a+r) - cos (a+s)) ≤ sin (a+r)*(s^2-r^2) := by
  let f := fun x : ℝ => 2*r*cos (a+x) + sin (a+r)*x^2
  let g := fun x : ℝ => 2*(sin (a+r)*x - sin (a+x)*r)
  have hd (x : ℝ) : HasDerivAt f (g x) x := by
    have h := ((((hasDerivAt_id' x).const_add a).cos).const_mul (2*r)).add
      (((hasDerivAt_id' x).pow 2).const_mul (sin (a+r)))
    convert h using 1
    simp [g]
    ring
  have hc : Continuous f := continuous_iff_continuousAt.mpr fun x => (hd x).continuousAt
  suffices f r ≤ f s by unfold f at this; linarith
  rcases lt_trichotomy r s with h|h|h
  · obtain ⟨z, ⟨hz,hz'⟩, he⟩ := exists_hasDerivAt_eq_slope f g h hc.continuousOn (fun x _ => hd x)
    have hz0 : 0 ≤ g z := by unfold g; linarith [ratio ha hr hz.le (by linarith)]
    linarith [(eq_div_iff (sub_pos.mpr h).ne').mp he, mul_nonneg hz0 (sub_pos.mpr h).le]
  · simp [h]
  · obtain ⟨z, ⟨hz,hz'⟩, he⟩ := exists_hasDerivAt_eq_slope f g h hc.continuousOn (fun x _ => hd x)
    have hz0 : g z ≤ 0 := by unfold g; linarith [ratio ha (hs.trans hz.le) hz'.le hp]
    linarith [(eq_div_iff (sub_pos.mpr h).ne').mp he,
      mul_nonpos_of_nonpos_of_nonneg hz0 (sub_pos.mpr h).le]

def H (c w : ℝ) := if 2*c ≤ w then w else c + w^2/(4*c)

lemma envelope {c w b y : ℝ} (hw : 0 < w) (hy : 0 ≤ y) (hu : b^2+y^2 = 1) :
    c*b^2+w*y ≤ H c w := by
  unfold H
  split
  next h =>
    have hy1 : y ≤ 1 := by nlinarith [sq_nonneg b]
    linarith [mul_le_mul_of_nonneg_right h (sq_nonneg b),
      mul_nonneg hw.le (sq_nonneg (1-y)), congrArg (w * ·) hu]
  next h =>
    have hc : 0 < c := by linarith
    rw [← sub_le_iff_le_add', le_div_iff₀ (by positivity : 0 < 4*c)]
    linarith [sq_nonneg (2*c*y-w), congrArg (4*c^2 * ·) hu]

lemma tight {c w b y : ℝ} (hw : 0 < w) (hb : 0 < b) (hy : 0 ≤ y)
    (hu : b^2+y^2 = 1) (he : 2*c*y = w) :
    c*b^2+w*y = H c w := by
  have hy1 : y < 1 := by nlinarith
  have hc : 0 < c := by by_contra! h; linarith [mul_nonpos_of_nonpos_of_nonneg h hy]
  rw [H, ite_eq_right (by nlinarith : ¬ 2*c ≤ w)]
  field_simp
  linarith [congrArg (4*c^2 * ·) hu, congrArg (· ^ 2) he, congrArg (2*w * ·) he]

end QueryAllocation
end
open Real Filter Topology Finset
noncomputable section
namespace QueryAllocation

variable {I J : Type} [Fintype I] [Fintype J]

/-- Columns index query positions and rows index comparisons. Zero rows
are allowed since they contribute only constants to the objective. -/
structure Model (I J : Type) [Fintype I] [Fintype J] where
  w : I → ℝ
  V : J → I → ℝ
  a : J → ℝ
  cost : ∀ i, 0 < w i
  coeff : ∀ j i, 0 ≤ V j i
  offset : ∀ j, 0 ≤ a j
  cap : ∀ j, a j + ∑ i, V j i ≤ π/2

def Cube (x : I → ℝ) := ∀ i, 0 ≤ x i ∧ x i ≤ 1
def side (b : ℝ) := √(1-b^2)
lemma unitSq {b : ℝ} (hb : 0 ≤ b ∧ b ≤ 1) : b^2 + side b ^ 2 = 1 := by
  rw [side, sq_sqrt (by nlinarith [hb.1,hb.2])]
  ring

namespace Model
variable (m : Model I J) {x y : I → ℝ}

def S (x : I → ℝ) (j : J) := ∑ i, m.V j i * x i
def A (x : I → ℝ) (j : J) := m.a j + m.S x j
def h (x : I → ℝ) (i : I) := ∑ j, m.V j i * sin (m.A x j)
def D (x : I → ℝ) (i : I) := √(m.w i ^ 2 + m.h x i ^ 2)
def T (x : I → ℝ) (i : I) := m.h x i / m.D x i
def F (x : I → ℝ) := (∑ j, (1 - cos (m.A x j))) + ∑ i, m.w i * side (x i)
def Maximal (x : I → ℝ) := Cube x ∧ ∀ y, Cube y → m.F y ≤ m.F x

lemma linear (x : I → ℝ) (p : J → ℝ) :
    ∑ j, p j * m.S x j = ∑ i, (∑ j, m.V j i * p j) * x i := by
  simp only [S, mul_sum, sum_mul]
  rw [sum_comm]
  exact sum_congr rfl fun i _ => sum_congr rfl fun j _ => by ring

lemma sn (hx : Cube x) (j) : 0 ≤ m.S x j :=
  sum_nonneg fun i _ => mul_nonneg (m.coeff j i) (hx i).1
lemma an (hx : Cube x) (j) : 0 ≤ m.A x j := add_nonneg (m.offset j) (m.sn hx j)
lemma capA (hx : Cube x) (j) : m.A x j ≤ π/2 :=
  le_trans (add_le_add le_rfl (sum_le_sum fun i _ =>
    mul_le_of_le_one_right (m.coeff j i) (hx i).2)) (m.cap j)
lemma cn (hx : Cube x) (j) : 0 ≤ cos (m.A x j) :=
  cos_nonneg_of_mem_Icc ⟨by linarith [m.an hx j, pi_pos], m.capA hx j⟩
lemma sine (hx : Cube x) (j) : 0 ≤ sin (m.A x j) :=
  sin_nonneg_of_nonneg_of_le_pi (m.an hx j) (by linarith [m.capA hx j, pi_pos])
lemma hn (hx : Cube x) (i) : 0 ≤ m.h x i :=
  sum_nonneg fun j _ => mul_nonneg (m.coeff j i) (m.sine hx j)
lemma hm (hx : Cube x) (hy : Cube y) (hxy : x ≤ y) (i) : m.h x i ≤ m.h y i :=
  sum_le_sum fun j _ => mul_le_mul_of_nonneg_left
    (sin_le_sin_of_le_of_le_pi_div_two (by linarith [m.an hx j, pi_pos] : -(π/2) ≤ m.A x j)
      (m.capA hy j) (add_le_add le_rfl (sum_le_sum fun k _ =>
        mul_le_mul_of_nonneg_left (hxy k) (m.coeff j k)))) (m.coeff j i)
lemma dp (x : I → ℝ) (i) : 0 < m.D x i := by
  have := m.cost i
  unfold D
  positivity
lemma ds (x : I → ℝ) (i) : m.D x i ^ 2 = m.w i ^ 2 + m.h x i ^ 2 :=
  sq_sqrt (by positivity)
lemma tc (hx : Cube x) : Cube (m.T x) := by
  intro i
  refine ⟨div_nonneg (m.hn hx i) (m.dp x i).le, (div_le_iff₀ (m.dp x i)).mpr ?_⟩
  rw [one_mul, ← sq_le_sq₀ (m.hn hx i) (m.dp x i).le, m.ds]
  exact le_add_of_nonneg_left (sq_nonneg _)
lemma tm (hx : Cube x) (hy : Cube y) (hxy : x ≤ y) : m.T x ≤ m.T y := by
  intro i
  rw [← sq_le_sq₀ (m.tc hx i).1 (m.tc hy i).1, T, T, div_pow, div_pow,
    div_le_div_iff₀ (pow_pos (m.dp x i) 2) (pow_pos (m.dp y i) 2), m.ds, m.ds]
  linarith [mul_le_mul_of_nonneg_left ((sq_le_sq₀ (m.hn hx i) (m.hn hy i)).mpr
    (m.hm hx hy hxy i)) (sq_nonneg (m.w i))]

lemma fixed {u : I → ℝ} (hu : Cube u) (hf : m.T u = u) (i) :
    m.h u i = m.D u i * u i ∧ m.w i = m.D u i * side (u i) := by
  have hh := (div_eq_iff (m.dp u i).ne').mp (show m.h u i / m.D u i = u i from congrFun hf i)
  refine ⟨by linarith, ?_⟩
  apply (sq_eq_sq₀ (m.cost i).le (mul_nonneg (m.dp u i).le (sqrt_nonneg _))).mp
  rw [mul_pow]
  linarith! [m.ds u i, congrArg (· ^ 2) hh, congrArg (m.D u i ^ 2 * ·) (unitSq (hu i))]

/-- Only columns used by some comparison need a positive trial value. -/
def Covers (x : I → ℝ) := ∀ j i, 0 < m.V j i → 0 < x i

lemma rowPos (hx : Cube x) (hc : m.Covers x) {j i} (hv : 0 < m.V j i) : 0 < m.S x j :=
  sum_pos' (fun k _ => mul_nonneg (m.coeff j k) (hx k).1)
    ⟨i, mem_univ _, mul_pos hv (hc j i hv)⟩

lemma nextCovers (hx : Cube x) (hc : m.Covers x) : m.Covers (m.T x) := by
  intro j i hv
  apply div_pos _ (m.dp x i)
  exact sum_pos' (fun k _ => mul_nonneg (m.coeff k i) (m.sine hx k))
    ⟨j, mem_univ _, mul_pos hv (sin_pos_of_pos_of_lt_pi
      (add_pos_of_nonneg_of_pos (m.offset j) (m.rowPos hx hc hv))
      (by linarith [m.capA hx j, pi_pos]))⟩

def q (x z : I → ℝ) (j : J) := m.S (fun i => z i ^ 2 / x i) j

/-- Weighted Cauchy inequality with only the support of the row in
the denominator. The zero case also covers an empty comparison. -/
lemma row (hx : Cube x) (hc : m.Covers x) (z : I → ℝ) (j) :
    m.S z j ^ 2 ≤ m.S x j * m.q x z j ∧
    (m.S x j = 0 → m.S z j = 0 ∧ m.q x z j = 0) := by
  have hz (he : m.S x j = 0) (i) : m.V j i = 0 :=
    ((m.coeff j i).eq_or_lt.resolve_right fun hv => (m.rowPos hx hc hv).ne' he).symm
  have hn (he : m.S x j = 0) : m.S z j = 0 ∧ m.q x z j = 0 := by
    simp [q, S, hz he]
  refine ⟨?_, hn⟩
  rcases (m.sn hx j).eq_or_lt with h|h
  · simp [h.symm, (hn h.symm).1]
  let r := m.S x j
  let s := m.S z j
  have aux : 2*r*s*m.S z j ≤ r^2*m.q x z j + s^2*m.S x j := by
    unfold q S
    rw [mul_sum, mul_sum, mul_sum, ← sum_add_distrib]
    apply sum_le_sum
    intro i _
    rcases (m.coeff j i).eq_or_lt with hv|hv
    · simp [← hv]
    have hp := hc j i hv
    have hh : 2*r*s*z i ≤ r^2*(z i ^ 2 / x i) + s^2*x i := by
      field_simp
      nlinarith [sq_nonneg (r*z i-s*x i)]
    linarith [mul_le_mul_of_nonneg_left hh hv.le]
  apply le_of_mul_le_mul_left _ h
  unfold r s at aux
  linarith

lemma rowBounds (hx : Cube x) (hc : m.Covers x) (hy : Cube y) (z : I → ℝ) (j) :
    2*(cos (m.A x j)-cos (m.A y j)) + sin (m.A x j)*m.S x j ≤
      sin (m.A x j)*m.q x y j ∧
    cos (m.A x j)*m.S z j ^ 2 ≤ sin (m.A x j)*m.q x z j := by
  have hyq := m.row hx hc y j
  have hzq := m.row hx hc z j
  rcases (m.sn hx j).eq_or_lt with he|hp
  · obtain ⟨ey,ey'⟩ := hyq.2 he.symm
    obtain ⟨ez,ez'⟩ := hzq.2 he.symm
    simp [A, he.symm, ey, ey', ez, ez']
  constructor
  · apply le_of_mul_le_mul_left _ hp
    have ht := tangent (m.offset j) hp.le (m.sn hy j) (m.capA hx j) (m.capA hy j)
    unfold A
    linarith only [ht, mul_le_mul_of_nonneg_left hyq.1 (show 0 ≤ sin (m.a j + m.S x j) from m.sine hx j)]
  · have hq : 0 ≤ m.q x z j := sum_nonneg fun i _ =>
      mul_nonneg (m.coeff j i) (div_nonneg (sq_nonneg _) (hx i).1)
    have hb : cos (m.A x j)*m.S x j ≤ sin (m.A x j) :=
      budget (m.offset j) hp.le (m.capA hx j)
    linarith only [mul_le_mul_of_nonneg_left hzq.1 (m.cn hx j), mul_le_mul_of_nonneg_right hb hq]

def angle (x : I → ℝ) := ∑ j, (1 - cos (m.A x j))
def Q (x z : I → ℝ) := ∑ j, cos (m.A x j) * m.S z j ^ 2

lemma bounds (hx : Cube x) (hc : m.Covers x) (hy : Cube y) (z : I → ℝ) :
    2*(m.angle y-m.angle x) + (∑ i, m.h x i*x i) ≤ ∑ i, m.h x i*(y i^2/x i) ∧
    m.Q x z ≤ ∑ i, m.h x i*(z i^2/x i) := by
  have eqn (b : I → ℝ) : ∑ j, sin (m.A x j)*m.q x b j = ∑ i, m.h x i*(b i^2/x i) :=
    m.linear (fun i => b i^2/x i) (fun j => sin (m.A x j))
  rw [← eqn, ← eqn, show (∑ i, m.h x i*x i) = ∑ j, sin (m.A x j)*m.S x j from
    (m.linear x (fun j => sin (m.A x j))).symm]
  unfold angle Q
  rw [← sum_sub_distrib, mul_sum, ← sum_add_distrib]
  constructor
  · exact sum_le_sum fun j _ => by linarith only [(m.rowBounds hx hc hy z j).1]
  · exact sum_le_sum fun j _ => (m.rowBounds hx hc hy z j).2

def c (x : I → ℝ) (i : I) := m.h x i / (2*x i)
def cert (x : I → ℝ) :=
  (∑ j, (1-cos (m.A x j)-m.S x j*sin (m.A x j)/2)) + ∑ i, H (m.c x i) (m.w i)

lemma certEq (x : I → ℝ) : m.cert x =
    m.angle x - (∑ i, m.h x i*x i)/2 + ∑ i, H (m.c x i) (m.w i) := by
  have he := m.linear x (fun j => sin (m.A x j))
  unfold cert angle h
  rw [← he, sum_sub_distrib (f := fun j => 1 - cos (m.A x j))]
  congr 2
  simp only [div_eq_mul_inv, sum_mul]
  exact sum_congr rfl fun j _ => by ring

theorem certificate (hx : Cube x) (hp : ∀ i, 0 < x i) (hy : Cube y) : m.F y ≤ m.cert x := by
  have hb := (m.bounds hx (fun _ i _ => hp i) hy y).1
  have he : (∑ i, (m.h x i*(y i^2/x i) + 2*(m.w i*side (y i)))) ≤
      ∑ i, 2*H (m.c x i) (m.w i) := by
    apply sum_le_sum
    intro i _
    have e := envelope (m.cost i) (sqrt_nonneg _) (unitSq (hy i)) (c := m.c x i)
    change m.c x i * y i ^ 2 + m.w i * side (y i) ≤ _ at e
    have eq : m.h x i*(y i^2/x i) = 2*m.c x i*y i^2 := by
      unfold c
      have := hp i
      field_simp
    rw [eq]
    linarith
  rw [sum_add_distrib, ← mul_sum, ← mul_sum] at he
  rw [m.certEq]
  change m.angle y + _ ≤ _
  linarith

theorem certificate_exact (hx : Cube x) (hp : ∀ i, 0 < x i) (hf : m.T x = x) :
    m.F x = m.cert x := by
  have he : (∑ i, (m.h x i*x i + 2*(m.w i*side (x i)))) =
      ∑ i, 2*H (m.c x i) (m.w i) := by
    apply sum_congr rfl
    intro i _
    have hc : 2*m.c x i = m.D x i := by
      rw [c, (m.fixed hx hf i).1]
      have := hp i
      field_simp
    have ht := tight (m.cost i) (hp i) (show 0 ≤ side (x i) from sqrt_nonneg _)
      (unitSq (hx i)) (c := m.c x i) (by rw [hc, ← (m.fixed hx hf i).2])
    rw [← ht, (m.fixed hx hf i).1, ← hc]
    ring
  rw [sum_add_distrib, ← mul_sum, ← mul_sum] at he
  rw [m.certEq]
  change m.angle x + _ = _
  linarith

def iter : ℕ → I → ℝ
  | 0 => fun _ => 1
  | n+1 => m.T (iter n)

lemma ic (n) : Cube (m.iter n) := by
  induction n with
  | zero => exact fun _ => ⟨zero_le_one, le_rfl⟩
  | succ n ih => exact m.tc ih

lemma covers (n) : m.Covers (m.iter n) := by
  induction n with
  | zero => exact fun _ _ _ => zero_lt_one
  | succ n ih => exact m.nextCovers (m.ic n) ih

theorem decreasing : Antitone m.iter := by
  apply antitone_nat_of_succ_le
  intro n
  induction n with
  | zero => exact fun i => (m.ic 1 i).2
  | succ n ih => exact m.tm (m.ic (n+1)) (m.ic n) ih

def opt (i : I) := ⨅ n, m.iter n i
lemma below (n) : m.opt ≤ m.iter n := fun i =>
  ciInf_le (show BddBelow (Set.range (fun k => m.iter k i)) from
    ⟨0, by rintro _ ⟨k,rfl⟩; exact (m.ic k i).1⟩) n
lemma oc : Cube m.opt := fun i => ⟨le_ciInf fun n => (m.ic n i).1, m.below 0 i⟩
theorem converges : Tendsto m.iter atTop (𝓝 m.opt) := by
  apply tendsto_pi_nhds.mpr
  intro i
  exact tendsto_atTop_ciInf (fun _ _ h => m.decreasing h i)
    ⟨0, by rintro _ ⟨k,rfl⟩; exact (m.ic k i).1⟩

@[fun_prop] lemma hcont (i) : Continuous (fun x => m.h x i) := by
  unfold h A S
  fun_prop
@[fun_prop] lemma dcont (i) : Continuous (fun x => m.D x i) := by
  unfold D
  fun_prop
theorem opt_fixed : m.T m.opt = m.opt := by
  have ht : Continuous m.T := continuous_pi fun i =>
    (m.hcont i).div (m.dcont i) fun x => (m.dp x i).ne'
  exact tendsto_nhds_unique ((ht.tendsto _).comp m.converges)
    (show Tendsto (fun n => m.iter (n+1)) atTop (𝓝 m.opt) from
      m.converges.comp (tendsto_add_atTop_nat 1))

def energy (x z : I → ℝ) := ∑ i, m.D x i * z i ^ 2

lemma majorize (n) (z : I → ℝ) :
    (∑ i, m.h (m.iter n) i*(z i^2/m.iter n i)) ≤ m.energy (m.iter n) z := by
  apply sum_le_sum
  intro i _
  rcases (m.ic n i).1.eq_or_lt with h|h
  · rw [← h, div_zero, mul_zero]
    exact mul_nonneg (m.dp _ _).le (sq_nonneg _)
  have he := (div_le_iff₀ (m.dp (m.iter n) i)).mp
    (show m.T (m.iter n) i ≤ m.iter n i from m.decreasing (Nat.le_succ n) i)
  rw [← mul_div_assoc, div_le_iff₀ h]
  linarith only [mul_le_mul_of_nonneg_right he (sq_nonneg (z i))]

lemma econt (z) : Continuous (fun x => m.energy x z) := by
  unfold energy
  fun_prop

/-- Passing the finite upper bounds to the limit avoids division at zero coordinates. -/
theorem quadratic (z) : m.Q m.opt z ≤ m.energy m.opt z := by
  have hc : Continuous (fun x => m.Q x z) := by unfold Q A S; fun_prop
  exact le_of_tendsto_of_tendsto ((hc.tendsto _).comp m.converges)
    (((m.econt z).tendsto _).comp m.converges)
    (Eventually.of_forall fun n =>
      (m.bounds (m.ic n) (m.covers n) m.oc z).2.trans (m.majorize n z))

lemma angular (hy : Cube y) :
    2*(m.angle y-m.angle m.opt) + (∑ i, m.h m.opt i*m.opt i) ≤ m.energy m.opt y := by
  have hc : Continuous (fun x => 2*(m.angle y-m.angle x) + (∑ i, m.h x i*x i)) := by
    unfold angle A S
    fun_prop
  exact le_of_tendsto_of_tendsto ((hc.tendsto _).comp m.converges)
    (((m.econt y).tendsto _).comp m.converges)
    (Eventually.of_forall fun n =>
      (m.bounds (m.ic n) (m.covers n) hy y).1.trans (m.majorize n y))

/-- The remaining slack is a sum of squared differences of the complementary
components. Since the costs are positive it detects every distinct point. -/
lemma gap (hy : Cube y) :
    2*(m.F y-m.F m.opt) + ∑ i, m.D m.opt i*(side (y i)-side (m.opt i))^2 ≤ 0 := by
  have e : (∑ i, (m.D m.opt i*y i^2 +
      2*(m.w i * side (y i) - m.w i * side (m.opt i)) +
      m.D m.opt i*(side (y i)-side (m.opt i))^2)) = ∑ i, m.h m.opt i*m.opt i := by
    apply sum_congr rfl
    intro i _
    obtain ⟨hh,hw⟩ := m.fixed m.oc m.opt_fixed i
    rw [hh, hw]
    linarith only [congrArg (m.D m.opt i * ·) (unitSq (hy i)),
      congrArg (m.D m.opt i * ·) (unitSq (m.oc i))]
  rw [sum_add_distrib, sum_add_distrib, ← mul_sum, sum_sub_distrib] at e
  have ha := m.angular hy
  unfold energy angle at ha
  unfold F
  linarith only [ha,e]

theorem optimal : m.Maximal m.opt := by
  refine ⟨m.oc, fun y hy => ?_⟩
  have h : 0 ≤ ∑ i, m.D m.opt i*(side (y i)-side (m.opt i))^2 :=
    sum_nonneg fun i _ => mul_nonneg (m.dp _ _).le (sq_nonneg _)
  linarith [m.gap hy]

theorem unique (hy : m.Maximal y) : y = m.opt := by
  have hn (i : I) (_ : i ∈ (univ : Finset I)) :
      0 ≤ m.D m.opt i*(side (y i)-side (m.opt i))^2 :=
    mul_nonneg (m.dp _ _).le (sq_nonneg _)
  have he := (sum_eq_zero_iff_of_nonneg hn).mp
    (le_antisymm (by linarith [m.gap hy.1, hy.2 _ m.oc]) (sum_nonneg hn))
  funext i
  have hs := sub_eq_zero.mp (sq_eq_zero_iff.mp
    ((mul_eq_zero.mp (he i (mem_univ _))).resolve_left (m.dp _ _).ne'))
  apply (sq_eq_sq₀ (hy.1 i).1 (m.oc i).1).mp
  linarith [unitSq (hy.1 i), unitSq (m.oc i), congrArg (· ^ 2) hs]

theorem positive_optimum (hx : Cube x) (hp : ∀ i, 0 < x i) (hf : m.T x = x) :
    x = m.opt :=
  m.unique ⟨hx, fun _ hy => (m.certificate hx hp hy).trans_eq
    (m.certificate_exact hx hp hf).symm⟩

theorem boundary (i) : m.opt i < 1 ∧ (m.opt i = 0 ↔ m.h m.opt i = 0) := by
  obtain ⟨hh, hw⟩ := m.fixed m.oc m.opt_fixed i
  constructor
  · refine lt_of_le_of_ne (m.oc i).2 ?_
    intro he
    have hz : m.w i = 0 := by simpa [side, he] using hw
    exact (m.cost i).ne' hz
  · rw [hh, mul_eq_zero, or_iff_right (m.dp _ _).ne']

theorem threshold (ha : ∀ j, m.a j = 0) :
    m.Maximal 0 ↔ ∀ z : I → ℝ, (∑ j, m.S z j ^ 2) ≤ ∑ i, m.w i * z i ^ 2 := by
  constructor
  · intro hz z
    have hq := m.quadratic z
    rw [← m.unique hz] at hq
    simpa [Q, energy, D, h, A, S, ha, fun i => sqrt_sq (m.cost i).le] using hq
  · intro hq
    refine ⟨fun _ => ⟨le_rfl, zero_le_one⟩, fun y hy => ?_⟩
    have h1 : 2*m.angle y ≤ ∑ j, m.S y j ^ 2 := by
      rw [angle, mul_sum]
      apply sum_le_sum
      intro j _
      have hs := m.sn hy j
      have hp := m.capA hy j
      rw [A, ha, zero_add] at hp ⊢
      have hsin := sin_nonneg_of_nonneg_of_le_pi (show 0 ≤ m.S y j / 2 by linarith)
        (by linarith)
      have he := cos_two_mul' (m.S y j / 2)
      rw [mul_div_cancel₀ _ two_ne_zero] at he
      nlinarith [sin_sq_add_cos_sq (m.S y j/2), sin_le (show 0 ≤ m.S y j/2 by linarith)]
    have h2 : (∑ i, (m.w i*y i^2 + 2*(m.w i*side (y i)))) ≤ ∑ i, 2*m.w i := by
      apply sum_le_sum
      intro i _
      linarith only [congrArg (m.w i * ·) (unitSq (hy i)),
        mul_nonneg (m.cost i).le (sq_nonneg (1-side (y i)))]
    rw [sum_add_distrib, ← mul_sum, ← mul_sum] at h2
    rw [show m.F 0 = ∑ i, m.w i by simp [F,A,S,ha,side]]
    change m.angle y + _ ≤ _
    linarith [hq y]

def delta (x : I → ℝ) (i : I) := (m.h x i - m.h m.opt i) / m.D m.opt i

lemma pair (x z : I → ℝ) : ∑ j, (sin (m.A x j)-sin (m.A m.opt j))*m.S z j =
    ∑ i, (m.h x i-m.h m.opt i)*z i := by
  simp only [sub_mul, sum_sub_distrib]
  rw [m.linear, m.linear]
  rfl

/-- Testing against the normalized gradient increment avoids a spectral decomposition. -/
lemma contraction (hx : Cube x) (ho : m.opt ≤ x) :
    m.energy m.opt (m.delta x) ≤ m.energy m.opt (x-m.opt) := by
  let z := m.delta x
  have hz (i) : 0 ≤ z i := div_nonneg (sub_nonneg.mpr (m.hm m.oc hx ho i)) (m.dp _ _).le
  have hp : 2*m.energy m.opt z ≤ m.Q m.opt z + m.Q m.opt (x-m.opt) := by
    have he : m.energy m.opt z = ∑ j, (sin (m.A x j)-sin (m.A m.opt j))*m.S z j := by
      rw [m.pair]
      apply sum_congr rfl
      intro i _
      unfold z delta
      have := m.dp m.opt i
      field_simp
    rw [he, mul_sum, Q, Q, ← sum_add_distrib]
    apply sum_le_sum
    intro j _
    have hn : 0 ≤ m.S z j := sum_nonneg fun i _ => mul_nonneg (m.coeff j i) (hz i)
    have h := sin_tangent (m.an m.oc j) (m.capA m.oc j) (m.an hx j) (m.capA hx j)
    rw [show m.A x j - m.A m.opt j = m.S (x - m.opt) j by
      simp [A, S, mul_sub, sum_sub_distrib]] at h
    linarith only [mul_le_mul_of_nonneg_right h hn,
      mul_nonneg (m.cn m.oc j) (sq_nonneg (m.S z j-m.S (x-m.opt) j))]
  change m.energy m.opt z ≤ _
  linarith only [hp, m.quadratic z, m.quadratic (x-m.opt)]

/-- Clear the denominator in the tangent bound for z/(1+z) at e.
The slack after normalization is controlled by (e - delta²)². -/
lemma normalize (hx : Cube x) (ho : m.opt ≤ x) (i) (e : ℝ) :
    (1+e)^2*(m.T x i-m.opt i)^2 ≤ e^2 + m.delta x i ^ 2 := by
  let d := m.h x i - m.h m.opt i
  have hd : 0 ≤ d := sub_nonneg.mpr (m.hm m.oc hx ho i)
  have hD : m.D m.opt i ≤ m.D x i := by
    rw [← sq_le_sq₀ (m.dp _ _).le (m.dp _ _).le, m.ds, m.ds]
    exact add_le_add le_rfl ((sq_le_sq₀ (m.hn m.oc i) (m.hn hx i)).mpr (m.hm m.oc hx ho i))
  have hlo : 0 ≤ m.T x i-m.opt i := sub_nonneg.mpr
    ((congrFun m.opt_fixed i).symm.le.trans (m.tm m.oc hx ho i))
  have hhi : m.T x i-m.opt i ≤ d / m.D x i := by
    rw [T, sub_le_iff_le_add, ← sub_le_iff_le_add', ← sub_div, div_le_iff₀ (m.dp _ _)]
    unfold d
    linarith only [(m.fixed m.oc m.opt_fixed i).1,
      mul_le_mul_of_nonneg_right hD (m.oc i).1]
  have hsq := (sq_le_sq₀ hlo (div_nonneg hd (m.dp _ _).le)).mpr hhi
  rw [div_pow, le_div_iff₀ (pow_pos (m.dp _ _) 2)] at hsq
  have he : m.D m.opt i ^ 2 + d^2 ≤ m.D x i ^ 2 := by
    rw [m.ds, m.ds]
    unfold d
    linarith only [mul_nonneg (m.hn m.oc i) (sub_nonneg.mpr (m.hm m.oc hx ho i))]
  have hs : (m.T x i-m.opt i)^2 * (1+m.delta x i ^ 2) ≤ m.delta x i ^ 2 := by
    change _ * (1+(d/m.D m.opt i)^2) ≤ (d/m.D m.opt i)^2
    have := m.dp m.opt i
    field_simp
    linarith only [hsq, mul_le_mul_of_nonneg_left he (sq_nonneg (m.T x i-m.opt i))]
  apply le_of_mul_le_mul_right _ (show 0 < 1+m.delta x i ^ 2 by positivity)
  linarith only [mul_le_mul_of_nonneg_left hs (sq_nonneg (1+e)), sq_nonneg (e-m.delta x i ^ 2)]

variable [Nonempty I]

def mass := ∑ i, m.D m.opt i
lemma mp : 0 < m.mass := sum_pos (fun i _ => m.dp _ i) univ_nonempty

def E (n : ℕ) := m.energy m.opt (m.iter n-m.opt) / m.mass
lemma en (n) : 0 ≤ m.E n := div_nonneg
  (sum_nonneg fun i _ => mul_nonneg (m.dp _ i).le (sq_nonneg _)) m.mp.le

theorem recurrence (n : ℕ) : m.E (n+1) ≤ m.E n / (1+m.E n) := by
  let e := m.E n
  have hp : 0 < 1+e := add_pos_of_pos_of_nonneg one_pos (m.en n)
  have h : (1+e)^2 * m.energy m.opt (m.iter (n+1)-m.opt) ≤
      e^2*m.mass + m.energy m.opt (m.delta (m.iter n)) := by
    unfold energy mass
    rw [mul_sum, mul_sum, ← sum_add_distrib]
    apply sum_le_sum
    intro i _
    rw [Pi.sub_apply, iter]
    linarith only [mul_le_mul_of_nonneg_left (m.normalize (m.ic n) (m.below n) i e)
      (m.dp m.opt i).le]
  have he : e*m.mass = m.energy m.opt (m.iter n-m.opt) := div_mul_cancel₀ _ m.mp.ne'
  change m.energy m.opt (m.iter (n+1)-m.opt) / m.mass ≤ e/(1+e)
  rw [div_le_div_iff₀ m.mp hp]
  apply le_of_mul_le_mul_left _ hp
  linarith only [h,he,m.contraction (m.ic n) (m.below n)]

theorem rate (n : ℕ) : m.E n ≤ 1 / ((n : ℝ)+1) := by
  induction n with
  | zero =>
    simp only [Nat.cast_zero, zero_add, div_one, E, div_le_iff₀ m.mp, one_mul]
    apply sum_le_sum
    intro i _
    apply mul_le_of_le_one_right (m.dp _ _).le
    rw [Pi.sub_apply, iter]
    nlinarith [(m.oc i).1,(m.oc i).2]
  | succ n ih =>
    apply (m.recurrence n).trans
    push_cast
    have := m.en n
    rw [div_le_div_iff₀ (by positivity) (by positivity)]
    linarith [(le_div_iff₀ (by positivity : 0 < (n : ℝ)+1)).mp ih]

theorem computable (n : ℕ) :
    (∑ i, m.w i * (m.iter n i-m.opt i)^2) / (∑ i, m.w i) ≤
      (1/((n : ℝ)+1)) * (∑ i, √(m.w i ^ 2 + (∑ j, m.V j i)^2)) / (∑ i, m.w i) := by
  apply div_le_div_of_nonneg_right _ (sum_nonneg fun i _ => (m.cost i).le)
  apply le_trans (b := m.energy m.opt (m.iter n-m.opt))
  · apply sum_le_sum
    intro i _
    apply mul_le_mul_of_nonneg_right _ (sq_nonneg _)
    rw [← sq_le_sq₀ (m.cost i).le (m.dp _ _).le, m.ds]
    exact le_add_of_nonneg_right (sq_nonneg _)
  apply ((div_le_iff₀ m.mp).mp (m.rate n)).trans
  apply mul_le_mul_of_nonneg_left _ (by positivity)
  apply sum_le_sum
  intro i _
  apply sqrt_le_sqrt
  apply add_le_add le_rfl
  have h : m.h m.opt i ≤ ∑ j, m.V j i :=
    sum_le_sum fun j _ => mul_le_of_le_one_right (m.coeff j i) (sin_le_one _)
  exact (sq_le_sq₀ (m.hn m.oc i) ((m.hn m.oc i).trans h)).mpr h

end Model

/-- At the threshold every member has zero optimum. The limiting update
extends continuously in the parameter even though zero cost is excluded. -/
def singleton (e : ℝ) (hp : 0 < e) (hc : e ≤ π/2) : Model Unit Unit where
  w := fun _ => e^2
  V := fun _ _ => e
  a := fun _ => 0
  cost := fun _ => pow_pos hp _
  coeff := fun _ _ => hp.le
  offset := fun _ => le_rfl
  cap := by simpa using hc

def track (e : ℝ) : ℕ → ℝ
  | 0 => 1
  | n+1 =>
    let v := track e n * sinc (e * track e n)
    v / √(1+v^2)

lemma track_cont (n : ℕ) : Continuous (fun e => track e n) := by
  induction n with
  | zero => exact continuous_const
  | succ n ih =>
    have h := ih.mul (continuous_sinc.comp (continuous_id'.mul ih))
    simp only [Function.comp_def] at h
    simp only [track]
    exact h.div (continuous_const.add (h.pow 2)).sqrt fun e => by positivity

lemma track_zero (n : ℕ) : track 0 n ^ 2 = 1/((n : ℝ)+1) := by
  induction n with
  | zero => simp [track]
  | succ n ih =>
    simp only [track, zero_mul, sinc_zero, mul_one, div_pow, sq_sqrt (by positivity :
      0 ≤ 1+track 0 n ^ 2), Nat.cast_succ]
    rw [ih]
    field_simp

lemma singleton_zero {e : ℝ} (hp : 0 < e) (hc : e ≤ π/2) :
    (singleton e hp hc).opt = 0 := by
  apply Eq.symm
  apply Model.unique
  rw [Model.threshold _ (fun _ => rfl)]
  intro z
  simp [Model.S, singleton, mul_pow]

lemma singleton_iter {e : ℝ} (hp : 0 < e) (hc : e ≤ π/2) (n) :
    (singleton e hp hc).iter n () = track e n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    let v := track e n * sinc (e * track e n)
    have hs : e * sin (e*track e n) = e^2*v := by
      have he (x : ℝ) : sin x = x*sinc x := by
        by_cases hz : x = 0
        · simp [hz]
        rw [sinc_of_ne_zero hz]
        field_simp
      rw [he]
      unfold v
      ring
    have hh : (singleton e hp hc).h ((singleton e hp hc).iter n) () = e^2*v := by
      simp only [Model.h, Model.A, Model.S, Fintype.sum_unique]
      change e * sin (0 + e * (singleton e hp hc).iter n ()) = _
      rw [zero_add, ih, hs]
    rw [Model.iter, Model.T, Model.D, hh]
    change e^2*v / √((e^2)^2+(e^2*v)^2) = v / √(1+v^2)
    rw [show (e^2)^2+(e^2*v)^2 = (e^2)^2*(1+v^2) by ring,
      sqrt_mul (by positivity), sqrt_sq (sq_nonneg _)]
    field_simp

lemma singleton_error {e : ℝ} (hp : 0 < e) (hc : e ≤ π/2) (n) :
    (singleton e hp hc).E n = track e n ^ 2 := by
  simp only [Model.E, Model.mass, Model.energy, Fintype.sum_unique,
    Pi.sub_apply, singleton_zero hp hc, Pi.zero_apply, sub_zero, singleton_iter hp hc]
  have := (singleton e hp hc).dp 0 ()
  field_simp

def errors (n : ℕ) : Set ℝ := {r | ∃ (K L : Type) (_ : Fintype K) (_ : Fintype L)
    (_ : Nonempty K) (m : Model K L), m.E n = r}

theorem sharp (n : ℕ) : IsLUB (errors n) (1/((n : ℝ)+1)) := by
  constructor
  · rintro _ ⟨K,L,fk,fl,hk,m,rfl⟩
    exact m.rate n
  · intro b hb
    rw [← track_zero]
    apply le_of_tendsto (((track_cont n).pow 2).continuousWithinAt
      (s := Set.Ioi 0) (x := 0) |>.tendsto)
    filter_upwards [self_mem_nhdsWithin, mem_nhdsWithin_of_mem_nhds
      (gt_mem_nhds pi_div_two_pos)] with e he he'
    exact hb ⟨Unit,Unit,inferInstance,inferInstance,inferInstance,
      singleton e he (le_of_lt he'), singleton_error he (le_of_lt he') n⟩

end QueryAllocation
end

namespace QueryAllocation
open Filter Topology
variable {I J : Type} [Fintype I] [Fintype J] [Nonempty I]

/-- Every maximizing allocation gives the same weights and the sharp rate. -/
theorem allocation (m : Model I J) :
    (∃! u, m.Maximal u) ∧ Antitone m.iter ∧
    (∀ u, m.Maximal u → m.T u = u ∧ Tendsto m.iter atTop (𝓝 u) ∧
      ∀ n, m.energy u (m.iter n-u) / (∑ i, m.D u i) ≤ 1/((n : ℝ)+1)) ∧
    (∀ n, m.E (n+1) ≤ m.E n / (1+m.E n)) ∧
    ∀ n, IsLUB (errors n) (1/((n : ℝ)+1)) := by
  refine ⟨⟨m.opt, m.optimal, fun _ => m.unique⟩, m.decreasing, ?_, m.recurrence, sharp⟩
  intro u hu
  rw [m.unique hu]
  exact ⟨m.opt_fixed, m.converges, m.rate⟩

#print axioms Model.certificate
#print axioms Model.certificate_exact
#print axioms Model.positive_optimum
#print axioms Model.boundary
#print axioms Model.threshold
#print axioms Model.quadratic
#print axioms Model.recurrence
#print axioms Model.rate
#print axioms Model.computable
#print axioms sharp
#print axioms allocation
end QueryAllocation
