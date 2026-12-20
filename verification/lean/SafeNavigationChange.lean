import NilAssociation

namespace Sigfactory.SafeNavigationChange
open NilAssociation

-- S includes the modeled store and observable effects, V the non-nil values,
-- E the observable exceptions. A false value is a non-nil value.
inductive Exit (V E : Type) where
  | returned (value : Option V)
  | raised (error : E)
  deriving DecidableEq

structure Observation (S V E : Type) where
  state : S
  result : Exit V E

variable {S V E : Type}

-- Both versions evaluate the same receiver expression exactly once.
-- A send can itself return nil, raise or change the state.
def finish (safe : Bool) (read : Observation S V E)
    (send : S → Option V → Observation S V E) : Observation S V E :=
  match read.result with
  | .raised _ => read
  | .returned receiver =>
    if safe && receiver.isNone then ⟨read.state, .returned none⟩
    else send read.state receiver

theorem preserved (read : Observation S V E) (send : S → Option V → Observation S V E)
    (notNil : read.result ≠ .returned none) :
    finish false read send = finish true read send := by
  cases h : read.result with
  | raised => simp [finish, h]
  | returned v => cases v <;> simp_all [finish]

-- Exact even if a custom nil.name returns normally or has side effects.
theorem changed_iff (read : Observation S V E) (send : S → Option V → Observation S V E) :
    finish false read send ≠ finish true read send ↔
      read.result = .returned none ∧
      send read.state none ≠ ⟨read.state, .returned none⟩ := by
  by_cases h : read.result = .returned none
  · simp [finish, h]
  · simp [h, preserved read send h]

-- Bridge the Rails reader and ordinary nil dispatch from finding 2 to
-- the two executions. Their correspondence to Ruby is an explicit premise.
theorem fresh_change (s : State) (shape : Send) (read : Observation S V E)
    (send : S → Option V → Observation S V E) (err : E)
    (cold : s.cache = .cold) (fk : s.keyPresent = false)
    (ordinary : shape.safe = false) (missing : shape.definedOnNil = false)
    (fallback : shape.basicFallback = true)
    (readRuby : reader s = .nilValue → read.result = .returned none)
    (sendRuby : evaluate s shape "name" = .noMethod "name" →
      (send read.state none).result = .raised err) :
    (finish false read send).result = .raised err ∧
    finish true read send = ⟨read.state, .returned none⟩ ∧
    finish false read send ≠ finish true read send := by
  obtain ⟨a, b⟩ := fresh_failure s shape "name" cold fk ordinary missing fallback
  have r := readRuby a
  have e := sendRuby b
  refine ⟨by simp [finish, r, e], by simp [finish, r], (changed_iff ..).mpr ⟨r, ?_⟩⟩
  intro eq
  rw [eq] at e
  contradiction

theorem assigned_preserved (s : State) (read : Observation S V E)
    (send : S → Option V → Observation S V E) (loaded : s.cache = .loadedObject)
    (readRuby : reader s = .object → read.result ≠ .returned none) :
    finish false read send = finish true read send :=
  preserved read send (readRuby (by simp [reader, loaded]))

end Sigfactory.SafeNavigationChange

namespace Sigfactory.SafeNavigationChange

-- A custom NilClass#name can silently lose a normal value or a write.
private def nilRead : Observation Nat String String := ⟨0, .returned none⟩
example : (finish false nilRead (fun s _ => ⟨s, .returned (some "custom")⟩)).result ≠
    (finish true nilRead (fun s _ => ⟨s, .returned (some "custom")⟩)).result := by decide
example : (finish false nilRead (fun s _ => ⟨s + 1, .returned none⟩)).state ≠
    (finish true nilRead (fun s _ => ⟨s + 1, .returned none⟩)).state := by decide

end Sigfactory.SafeNavigationChange
