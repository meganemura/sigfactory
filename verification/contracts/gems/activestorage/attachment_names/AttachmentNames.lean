/- The keys of attachment_reflections, for every application.

   has_one_attached and has_many_attached end with Active Storage's
   add_attachment_reflection, which writes the class attribute
   attachment_reflections of the class they run on as its hash merged
   with the attachment's name, made a String. A class attribute that a
   class never wrote gives its parent's hash, and a record's reader
   gives its class's hash. So the keys a class gives are the names that
   it and each class above it declared: a class is the chain of what
   each class from Active Record's base down to it declared, and its
   keys are their join.

   So every key any class of the application gives is among the names
   all of its classes declared (`keys_are_declared`), which is the union
   the booted application lists. Ruby decodes the observations of one
   run. -/
namespace Sigfactory.AttachmentNames

/-- A class, as the names each class from the base down to it declared. -/
abbrev Chain := List (List String)

/-- The keys attachment_reflections gives on a class of the chain, or on
    one of its records: the names every class of the chain declared. -/
def keys (chain : Chain) : List String := chain.flatten

/-- The names the booted application lists: every name any of its
    classes declared. -/
def declared (app : List Chain) : List String := (app.map keys).flatten

theorem keys_are_declared (app : List Chain) (chain : Chain) (h : chain ∈ app) :
    ∀ k ∈ keys chain, k ∈ declared app := by
  intro k hk
  simp only [declared, List.mem_flatten, List.mem_map]
  exact ⟨keys chain, ⟨chain, h, rfl⟩, hk⟩

/-- A subclass gives its parent's keys and its own: a name the subclass
    declares never leaves the parent's hash. -/
theorem parent_keys_stay (chain : Chain) (own : List String) :
    ∀ k ∈ keys chain, k ∈ keys (chain ++ [own]) := by
  intro k hk
  simp only [keys, List.flatten_append, List.mem_append]
  exact Or.inl hk

/-- What the conformance saw: the keys of each class and record it read,
    each among the names its classes declared. -/
def agrees (names : List String) (seen : List (List String)) : Bool :=
  !seen.isEmpty && seen.all (fun row => row.all (fun k => names.contains k))

theorem agrees_sound (names : List String) (seen : List (List String)) (h : agrees names seen = true) :
    ∀ row ∈ seen, ∀ k ∈ row, k ∈ names := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem] at h
  intro row hrow k hk
  have := h.2 row hrow k hk
  simpa using this

end Sigfactory.AttachmentNames
