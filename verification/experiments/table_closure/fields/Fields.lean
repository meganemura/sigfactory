import Closure

open Sigfactory.CoreRuby TableClosure
namespace TableClosure.Fields

-- An app-wide name avoids assuming a particular dynamic class of self.
structure Field where
  name : IvarName
  spelling : String
  sites : Contracts

def Field.fits (f : Field) (v : Val) := v = .nil ∨ accepts f.spelling v

def noCalls : Table := fun _ _ => False

def CheckedWrite (f : Field) (e : Expr) : Prop :=
  ∃ t, Checks noCalls f.sites e t ∧ (t = .nil ∨ render t = some f.spelling)

theorem checked_value {f lib p i e s u v} (law : Library f.sites lib)
    (check : CheckedWrite f e) (run : Eval lib p i e s u (.val v)) : f.fits v := by
  obtain ⟨t, ch, ht⟩ := check
  rcases ht with rfl | text
  · have hv := independent (emit ch rfl) law run
    cases v <;> simp_all [accepts, Field.fits]
  · exact .inr (independent (emit ch text) law run)

-- Check nested stores even in receivers, prefixes, blocks, and deferred bodies.
mutual
  def Safe (f : Field) : Expr → Prop
    | .ivarWrite y rhs => Safe f rhs ∧ (y = f.name → CheckedWrite f rhs)
    | .seq a b | .loop a b => Safe f a ∧ Safe f b
    | .branch c a b => Safe f c ∧ Safe f a ∧ Safe f b
    | .call recv _ args blk | .ext _ recv args blk =>
      SafeOpt f recv ∧ SafeList f args ∧ SafeOpt f blk
    | .singletonCall _ _ args => SafeList f args
    | .singletonDef _ _ body | .given _ _ body => Safe f body
    | .havocAt .. => False
    | _ => True

  def SafeList (f : Field) : List Expr → Prop
    | [] => True
    | e :: es => Safe f e ∧ SafeList f es

  def SafeOpt (f : Field) : Option Expr → Prop
    | none => True
    | some e => Safe f e
end

structure Ready (f : Field) (s : State) : Prop where
  heap : ∀ i o, s.heap i = some o → f.fits (o.ivars f.name)
  methods : ∀ k m e, s.methods k m = some e → Safe f e
  singleton : ∀ k m e, s.singletonMethods k m = some e → Safe f e

-- A library may allocate or discard objects. It cannot install an unchecked
-- method, and each selected field is either absent, reset to nil or unchanged.
def Boundary (f : Field) (lib : LibStep) : Prop :=
  ∀ h s u v, lib h s u v →
    u.methods = s.methods ∧ u.singletonMethods = s.singletonMethods ∧
    ∀ i o, u.heap i = some o → o.ivars f.name = .nil ∨
      ∃ old, s.heap i = some old ∧ old.ivars f.name = o.ivars f.name

theorem after_external {f lib h s u v} (frame : Boundary f lib)
    (step : lib h s u v) (ready : Ready f s) : Ready f u := by
  obtain ⟨m, sm, mem⟩ := frame _ _ _ _ step
  refine ⟨?_, by rw [m]; exact ready.methods, by rw [sm]; exact ready.singleton⟩
  intro i o here
  rcases mem i o here with hn | ⟨old, was, same⟩
  · exact .inl hn
  · rw [← same]
    exact ready.heap _ _ was

theorem store {f s i y v} (ready : Ready f s) (typed : y = f.name → f.fits v) :
    Ready f (s.writeIvar i y v) := by
  refine ⟨?_, ready.methods, ready.singleton⟩
  intro j o h
  simp only [State.writeIvar] at h
  split at h
  · subst j
    cases hx : s.heap i with
    | none => simp [hx] at h
    | some prior =>
      simp only [hx, Option.some.injEq] at h
      subst o
      dsimp
      split
      · exact typed (by symm; assumption)
      · exact ready.heap _ _ hx
  · exact ready.heap _ _ h

theorem preserved {f lib p i e s u out} (frame : Boundary f lib) (law : Library f.sites lib)
    (run : Eval lib p i e s u out) : Safe f e → Ready f s → Ready f u := by
  induction run using Eval.rec
    (motive_2 := fun _ es a b _ _ => SafeList f es → Ready f a → Ready f b)
    (motive_3 := fun _ r a b _ _ => SafeOpt f r → Ready f a → Ready f b) with
  | lit | ivarRead | havoc => exact fun _ h => h
  | nil | none => assumption
  | ivarWrite step ih =>
    intro safe h
    rw [Safe] at safe
    exact store (ih safe.1 h) fun eq => checked_value law (safe.2 eq) step
  | cons _ _ ha hb safe h =>
    rw [SafeList] at safe
    exact hb safe.2 (ha safe.1 h)
  | seq _ _ ha hb =>
    intro safe h
    rw [Safe] at safe
    exact hb safe.2 (ha safe.1 h)
  | seqExhausted _ ha | loopDone _ ha =>
    intro safe h
    rw [Safe] at safe
    exact ha safe.1 h
  | branchTrue _ _ hc ha =>
    intro safe h
    rw [Safe] at safe
    exact ha safe.2.1 (hc safe.1 h)
  | branchFalse _ _ hc hb =>
    intro safe h
    rw [Safe] at safe
    exact hb safe.2.2 (hc safe.1 h)
  | loopStep _ _ _ hc hb hl =>
    intro safe h
    apply hl safe
    rw [Safe] at safe
    exact hb safe.2 (hc safe.1 h)
  | callSelf _ _ _ _ lookup _ args blk body =>
    intro safe h
    rw [Safe] at safe
    have h' := blk safe.2.2 (args safe.2.1 h)
    exact body (h'.methods _ _ _ lookup) h'
  | callRecv _ _ _ _ _ lookup _ recv args blk body =>
    intro safe h
    rw [Safe, SafeOpt] at safe
    have h' := blk safe.2.2 (args safe.2.1 (recv safe.1 h))
    exact body (h'.methods _ _ _ lookup) h'
  | singletonCall _ _ _ lookup _ args body =>
    intro safe h
    rw [Safe] at safe
    have h' := args safe h
    exact body (h'.singleton _ _ _ lookup) h'
  | singletonDef =>
    intro safe h
    rw [Safe] at safe
    refine ⟨h.heap, h.methods, ?_⟩
    intro k m b hb
    simp only [State.defineSingleton] at hb
    split at hb
    · cases hb
      exact safe
    · exact h.singleton _ _ _ hb
  | aliasMethod =>
    intro _ h
    refine ⟨h.heap, ?_, h.singleton⟩
    intro k m b hb
    simp only [State.copyMethod] at hb
    split at hb <;> exact h.methods _ _ _ hb
  | mixin | constAlias =>
    intro _ h
    exact ⟨h.heap, h.methods, h.singleton⟩
  | ext _ _ _ step recv args blk =>
    intro safe h
    rw [Safe] at safe
    exact after_external frame step (blk safe.2.2 (args safe.2.1 (recv safe.1 h)))
  | some _ ih safe h =>
    rw [SafeOpt] at safe
    exact ih safe h
  | given _ ih =>
    intro safe h
    rw [Safe] at safe
    exact ih safe h
  | havocAt =>
    intro safe
    simp [Safe] at safe

-- The prefix may be any completed evaluation, including code reached by
-- dispatch. No assumption about the value of the read occurs here.
theorem read_after {f lib p i j e s u out a v}
    (frame : Boundary f lib) (law : Library f.sites lib)
    (safe : Safe f e) (start : Ready f s) (prefixRun : Eval lib p i e s u out)
    (read : Eval lib p j (.ivarRead f.name) u a (.val v)) : f.fits v := by
  cases read with
  | ivarRead found => exact (preserved frame law prefixRun safe start).heap _ _ found

namespace Shop

def total : Field := ⟨"@total", "::Integer", fun h t => h = ["length"] ∧ t = .int⟩
def blank : Obj := ⟨"Shop", fun _ => .nil⟩

def start : State :=
  ⟨fun i => if i = 0 then some blank else none, fun _ _ => none,
   fun _ _ => none, fun _ => [], fun _ => none⟩

def allocate (s : State) : State :=
  { s with heap := fun i => if i = 1 then some blank else s.heap i }

def library : LibStep := fun h s u v =>
  h = ["length"] ∧ s.heap 1 = none ∧ u = allocate s ∧ v = .int 3

def write := Expr.ivarWrite "@total" (.ext ["length"] none [] none)
def checkout := Expr.seq (.ivarRead "@total") write
def finish := (allocate start).writeIvar 0 "@total" (.int 3)
def program : Program := ⟨[], [checkout]⟩

theorem witness :
    Boundary total library ∧ Library total.sites library ∧
    Safe total checkout ∧ Ready total start ∧
    Eval library program 0 (.ivarRead "@total") start start (.val .nil) ∧
    Eval library program 0 checkout start finish (.val (.int 3)) ∧
    Eval library program 0 (.ivarRead "@total") finish finish (.val (.int 3)) ∧
    start.heap 1 = none ∧ finish.heap 1 = some blank := by
  refine ⟨?_, ?_, ?_, ?_, .ivarRead (o := blank) rfl, ?_, ?_, rfl, rfl⟩
  · intro h s u v step
    rcases step with ⟨_, _, rfl, _⟩
    refine ⟨rfl, rfl, ?_⟩
    intro i o here
    simp only [allocate] at here
    split at here
    · cases here
      exact .inl rfl
    · exact .inr ⟨o, here, rfl⟩
  · intro h s u v t step site
    rw [step.2.2.2, site.2]
    trivial
  · simp only [checkout, write, Safe, SafeOpt, SafeList, true_and]
    intro _
    exact ⟨.int, .ext ⟨rfl, rfl⟩, .inr rfl⟩
  · refine ⟨?_, ?_, ?_⟩
    · intro i o here
      simp only [start] at here
      split at here
      · cases here
        exact .inl rfl
      · contradiction
    · intro k m e found
      contradiction
    · intro k m e found
      contradiction
  · exact .seq (.ivarRead (o := blank) rfl)
      (.ivarWrite (.ext .none .nil .none ⟨rfl, rfl, rfl, rfl⟩))
  · exact .ivarRead (o := { blank with ivars := fun y =>
      if y = "@total" then (Val.int 3) else blank.ivars y }) rfl

end Shop
#print axioms preserved
#print axioms read_after
#print axioms Shop.witness
end TableClosure.Fields
