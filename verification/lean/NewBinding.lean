import Positionals

namespace Sigfactory.NewBinding

inductive Keywords where
  | hash
  | forbid
  | named (required optional : List String) (rest : Bool)

-- One normalized ordinary method and an exact call, before evaluating the body.
def Binds (s : Shape) (k : Keywords) (n : Nat) (keys : List String) : Prop :=
  match k with
  | .hash => Accepts s (if keys = [] then n else n + 1)
  | .forbid => keys = [] ∧ Accepts s n
  | .named req opt rest =>
    Accepts s n ∧ (∀ x ∈ req, x ∈ keys) ∧
      (rest = true ∨ ∀ x ∈ keys, x ∈ req ∨ x ∈ opt)

def fits (s : Shape) (n : Nat) : Bool :=
  decide (lower s ≤ n) && (s.rest || decide (n ≤ upper s))

def takes (s : Shape) (k : Keywords) (n : Nat) (keys : List String) : Bool :=
  match k with
  | .hash => fits s (n + if keys.isEmpty then 0 else 1)
  | .forbid => keys.isEmpty && fits s n
  | .named req opt rest =>
    fits s n && (rest || keys.all fun x => (req ++ opt).contains x) &&
      req.all fun x => keys.contains x

theorem exact_shape (s : Shape) (k : Keywords) (n : Nat) (keys : List String) :
    takes s k n keys = true ↔ Binds s k n keys := by
  have h (m : Nat) : fits s m = true ↔ Accepts s m := by
    simp [fits, bounds]
  cases k with
  | hash => cases keys <;> simp [takes, Binds, h]
  | forbid => simp [takes, Binds, h]
  | named req opt rest => simp [takes, Binds, h, and_assoc, and_comm]

-- Only use the filter when forwarding has been ruled out and no spread occurs.
def keep (ordinary spread : Bool) (s : Shape) (k : Keywords) (n : Nat)
    (keys : List String) := !ordinary || spread || takes s k n keys

theorem sound (ordinary spread : Bool) (s : Shape) (k : Keywords) (n : Nat)
    (keys : List String) (enters : Prop)
    (entry : ordinary = true → spread = false → enters → Binds s k n keys)
    (reached : enters) : keep ordinary spread s k n keys = true := by
  cases ordinary <;> cases spread <;> simp [keep, exact_shape]
  exact entry rfl rfl reached

structure Site where
  count : Nat
  keys : List String
  spread : Bool

def candidates (ordinary : Bool) (s : Shape) (k : Keywords) (sites : List Site) :=
  sites.filter fun c => keep ordinary c.spread s k c.count c.keys

-- Precision is relative to binding evidence, not receiver dispatch.
theorem retained_iff (ordinary : Bool) (s : Shape) (k : Keywords)
    (sites : List Site) (c : Site) :
    c ∈ candidates ordinary s k sites ↔
      c ∈ sites ∧ (ordinary = false ∨ c.spread = true ∨ Binds s k c.count c.keys) := by
  simp [candidates, keep, exact_shape, or_assoc]

theorem covers (ordinary : Bool) (s : Shape) (k : Keywords)
    (sites : List Site) (enters : Site → Prop)
    (inventory : ∀ c, enters c → c ∈ sites)
    (entry : ∀ c, ordinary = true → c.spread = false → enters c → Binds s k c.count c.keys)
    (c : Site) (h : enters c) : c ∈ candidates ordinary s k sites :=
  List.mem_filter.mpr ⟨inventory c h, sound _ _ _ _ _ _ _ (entry c) h⟩


-- One argument cannot reach an ordinary two-argument initializer.
-- A spread or a subclass forwarding an extra argument changes the answer.
section
private def pair : Shape := ⟨2, 0, false, 0⟩
#guard !keep true false pair .hash 1 []
#guard keep true true pair .hash 1 []
#guard keep false false pair .hash 1 []
end
end Sigfactory.NewBinding
