/- What destroy_all and destroy_by give, for every application.

   `destroy_all` is `records.each(&:destroy).tap { reset }`. `each` gives
   the list it walks and `tap` its receiver, so the result is the list of
   the records the relation loaded, whatever `destroy` gives for each and
   whatever `reset` does to the relation (`destroy_all_gives_the_records`).
   `destroy_by` is `destroy_all` on a narrower relation, whose records are
   some of the same (`destroy_by_gives_matching_records`). Ruby decodes the
   shipped types of one run. -/
namespace Sigfactory.RelationDestroys

/-- `list.each(&block)`: it runs the block on each and gives the list. -/
def each {Record World : Type} (block : Record → World → World) (list : List Record) (world : World) : List Record × World :=
  (list, list.foldl (fun held record => block record held) world)

/-- `destroy_all` with what `destroy` does to the world and `reset` after. -/
def destroyAll {Record World : Type} (destroy : Record → World → World) (reset : World → World) (records : List Record) (world : World) :
    List Record × World :=
  let (list, after) := each destroy records world
  (list, reset after)

theorem destroy_all_gives_the_records {Record World : Type} (destroy : Record → World → World) (reset : World → World)
    (records : List Record) (world : World) : (destroyAll destroy reset records world).1 = records := rfl

/-- `destroy_by`: `where` keeps the records its condition holds of. -/
def destroyBy {Record World : Type} (cond : Record → Bool) (destroy : Record → World → World) (reset : World → World)
    (records : List Record) (world : World) : List Record × World :=
  destroyAll destroy reset (records.filter cond) world

theorem destroy_by_gives_matching_records {Record World : Type} (cond : Record → Bool) (destroy : Record → World → World)
    (reset : World → World) (records : List Record) (world : World) :
    ∀ record ∈ (destroyBy cond destroy reset records world).1, record ∈ records ∧ cond record = true := by
  intro record member
  simpa [destroyBy, destroyAll, each] using member

/-- The result a shipped type writes. -/
inductive Result where
  | records | other
  deriving DecidableEq

/-- The members the contract ships. -/
def members : List String :=
  ["ActiveRecord_Relation", "ActiveRecord_AssociationRelation", "<<self"].flatMap fun receiver =>
    [receiver ++ "#destroy_all", receiver ++ "#destroy_by"]

/-- Every member is there, and each names the model's records. -/
def agrees (rows : List (String × Result)) : Bool :=
  members.all (fun name => rows.any (·.1 == name)) && rows.all (fun row => members.contains row.1 && row.2 = .records)

theorem agrees_sound (rows : List (String × Result)) (h : agrees rows = true) : ∀ row ∈ rows, row.2 = .records := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact fun row member => (h.2 row member).2

end Sigfactory.RelationDestroys
