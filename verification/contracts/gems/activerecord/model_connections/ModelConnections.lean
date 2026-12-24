/- The lease of a thread, for every order of leases and releases.

   A lease holds a connection and a mark: none where nothing asked for it,
   true where lease_connection made it stay, false inside with_connection
   that prevents a permanent checkout. ConnectionHandling#connection
   leases one where the mark is none, and gives the held connection
   otherwise. Every step below leaves a held connection wherever the mark
   is set (`marked_is_held`), so `connection` always gives one
   (`connection_is_held`).

   A block that releases its connection under an outer block that
   prevents a permanent checkout is no step here: the type is not written
   where the app has such a block. Ruby decodes the observations of one run. -/
namespace Sigfactory.ModelConnections

structure Lease where
  held : Bool
  mark : Option Bool
  deriving DecidableEq, Repr

inductive Step where
  | lease                      -- lease_connection
  | enter (prevent : Bool)     -- with_connection's block starts
  | release                    -- release, or clear of the held connection
  deriving DecidableEq, Repr

def step (l : Lease) : Step → Lease
  | .lease => ⟨true, some true⟩
  | .enter prevent => ⟨true, if prevent then some false else l.mark⟩
  | .release => ⟨false, none⟩

def run (steps : List Step) : Lease := steps.foldl step ⟨false, none⟩

theorem marked_is_held (steps : List Step) (l : Lease) (h : l.mark ≠ none → l.held = true) :
    (steps.foldl step l).mark ≠ none → (steps.foldl step l).held = true := by
  induction steps generalizing l with
  | nil => simpa using h
  | cons s rest ih =>
    apply ih
    cases s <;> simp_all [step]

/-- ConnectionHandling#connection: whether it gives a connection. -/
def connection (l : Lease) : Bool :=
  match l.mark with
  | none => (step l .lease).held
  | some _ => l.held

theorem connection_is_held (steps : List Step) : connection (run steps) = true := by
  unfold connection
  split
  · rfl
  · rename_i mark h
    exact marked_is_held steps ⟨false, none⟩ (by simp) (by unfold run at h; simp [h])

/-- The ways of asking the conformance ran. -/
def agrees (seen : List (List Step)) : Bool := !seen.isEmpty && seen.all (fun steps => connection (run steps))

end Sigfactory.ModelConnections
