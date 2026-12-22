import Evidence
namespace LiteralRead

-- The extractor receives the entire dependency key, not a filename alone.
structure Input where
  path : String
  bytes : List UInt8
  context : List String
  deriving DecidableEq

abbrev Extract := Input → Option Report

-- A trusted producer or a checked proof is necessary for a prior result.
structure Receipt (extract : Extract) where
  input : Input
  result : Option Report
  origin : result = extract input

def cold (extract : Extract) (input : Nat → Option Input) (i : Nat) :=
  (input i).bind extract

def replay (extract : Extract) (input : Nat → Option Input)
    (cache : Nat → Option (Receipt extract)) (i : Nat) : Option Report := do
  let current ← input i
  match cache i with
  | none => extract current
  | some r => if r.input = current then r.result else extract current

theorem same_reports (extract : Extract) (input : Nat → Option Input)
    (cache : Nat → Option (Receipt extract)) :
    replay extract input cache = cold extract input := by
  funext i
  cases h : input i with
  | none => simp [cold,replay,h]
  | some x =>
    cases hc : cache i with
    | none => simp [cold,replay,h,hc]
    | some r =>
      by_cases eq : r.input = x
      · simp [cold,replay,h,hc,eq,r.origin]
      · simp [cold,replay,h,hc,eq]

theorem same_verdict (extract : Extract) (input : Nat → Option Input)
    (cache : Nat → Option (Receipt extract)) (ids : List Nat) (tag : String) (owner : Nat) :
    check tag owner (replay extract input cache) ids =
      check tag owner (cold extract input) ids := by
  rw [same_reports]

theorem deleted (extract : Extract) (input : Nat → Option Input)
    (cache : Nat → Option (Receipt extract)) (ids : List Nat) (tag : String) (owner i : Nat)
    (listed : i ∈ ids) (gone : input i = none) :
    check tag owner (replay extract input cache) ids = false := by
  rw [same_verdict]
  exact missing_denied _ _ _ ids i listed (by simp [cold,gone])

#print axioms same_verdict
#print axioms deleted
end LiteralRead

namespace LiteralRead.Example
-- A two-literal fixture, not a Ruby parser.
def src (v : String) : Input :=
  ⟨"probe.rb", ("LIMIT = " ++ v).toUTF8.data.toList, ["plain"]⟩
def scan (x : Input) : Option Report :=
  if x = src "90" then some ⟨[(0,some "Integer")],[]⟩
  else if x = src ":later" then some ⟨[(0,some "Symbol")],[]⟩
  else none
def prior : Receipt scan := ⟨src "90",scan (src "90"),rfl⟩
def cache : Nat → Option (Receipt scan) := fun _ => some prior
def probe (x : Option Input) := check "Integer" 0 (replay scan (fun _ => x) cache) [0]

#guard probe (some (src "90"))
#guard !probe (some (src ":later"))
#guard !probe (some (src "unknown()"))
#guard !probe (some {src "90" with path := "moved.rb"})
#guard !probe (some {src "90" with context := ["changed"]})
#guard !probe none
#guard check "Integer" 0 (fun _ => prior.result) [0]
#guard check "Symbol" 0 (replay scan (fun _ => some (src ":later")) cache) [0]
end LiteralRead.Example
