namespace Sigfactory.NilAssociation

-- A standard single-key belongs_to. No assumptions about the result of SQL.
inductive Cache where
  | cold | stale | loadedNil | loadedObject
  deriving DecidableEq

structure State where
  cache : Cache
  keyPresent : Bool

inductive Target where
  | nilValue | object | database
  deriving DecidableEq

-- SingularAssociation#reader reuses a non-stale target. Otherwise reload
-- resets the target, and BelongsToAssociation#find_target? requires a key.
def reader (s : State) : Target :=
  match s.cache with
  | .loadedNil => .nilValue
  | .loadedObject => .object
  | .cold | .stale => if s.keyPresent then .database else .nilValue

structure Send where
  safe : Bool
  definedOnNil : Bool
  basicFallback : Bool

inductive Result where
  | skipped | dispatch | unknown
  | noMethod (name : String)
  deriving DecidableEq

def evaluate (s : State) (send : Send) (name : String) : Result :=
  match reader s with
  | .database => .unknown
  | .object => .dispatch
  | .nilValue =>
    if send.safe then .skipped
    else if send.definedOnNil then .dispatch
    else if send.basicFallback then .noMethod name else .unknown

theorem nil_iff (s : State) :
    reader s = .nilValue ↔ s.cache = .loadedNil ∨
      ((s.cache = .cold ∨ s.cache = .stale) ∧ s.keyPresent = false) := by
  obtain ⟨c,k⟩ := s
  cases c <;> cases k <;> simp [reader]

-- Exact within the model. Unknown is never evidence of success or failure.
theorem failure_iff (s : State) (send : Send) (name : String) :
    evaluate s send name = .noMethod name ↔
      reader s = .nilValue ∧ send.safe = false ∧
      send.definedOnNil = false ∧ send.basicFallback = true := by
  obtain ⟨a,b,c⟩ := send
  cases h : reader s <;> cases a <;> cases b <;> cases c <;> simp [evaluate, h]

theorem fresh_failure (s : State) (send : Send) (name : String)
    (cold : s.cache = .cold) (fk : s.keyPresent = false)
    (ordinary : send.safe = false) (missing : send.definedOnNil = false)
    (fallback : send.basicFallback = true) :
    reader s = .nilValue ∧ evaluate s send name = .noMethod name := by
  have nil := (nil_iff s).mpr (.inr ⟨.inl cold, fk⟩)
  exact ⟨nil, (failure_iff ..).mpr ⟨nil, ordinary, missing, fallback⟩⟩

theorem assigned (s : State) (send : Send) (name : String)
    (loaded : s.cache = .loadedObject) :
    reader s = .object ∧ evaluate s send name = .dispatch := by
  simp [evaluate, reader, loaded]

#guard evaluate ⟨.cold, false⟩ ⟨true, false, true⟩ "name" == .skipped
#guard evaluate ⟨.cold, true⟩ ⟨false, false, true⟩ "name" == .unknown
#guard evaluate ⟨.cold, false⟩ ⟨false, true, true⟩ "to_s" == .dispatch
#guard evaluate ⟨.cold, false⟩ ⟨false, false, false⟩ "name" == .unknown

end Sigfactory.NilAssociation
