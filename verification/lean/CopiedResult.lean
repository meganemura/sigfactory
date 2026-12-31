/-
  A shared result for module_function. The input is one unchanged body,
  with resolved literal values and one argument. A helper denotes a
  zero-argument send to self. Its supplied relation must include every
  normal result in every reachable state on that side, including overrides.
  Both arms are possible independently at every branch. This forgets guards
  and correlations, so necessity below is for the abstraction only.
  Ruby lowering, lookup, visibility and argument checking are outside it.

  Ruby 4.1.0 control (run in a fresh process):
    module Box
      module_function
      def value = "1"
      def label(x) = x ? value : x
      def fixed = true ? 1 : value
    end
    module Box
      private
      def value = 1
    end
    item = Object.new.extend(Box)
    raise unless [item.send(:label, true), Box.label(true)] == [1, "1"]
    raise unless [item.send(:label, false), Box.label(false)] == [false, false]
    raise unless [item.send(:fixed), Box.fixed] == [1, 1]

  For Boolean inputs, label needs both helper results. The abstraction
  also admits true as the argument result. For fixed it admits a string
  through the dead arm although both actual calls return integers.
-/
namespace Sigfactory.CopiedResult

inductive Body (V Name : Type) where
  | literal (v : V)
  | arg
  | helper (name : Name)
  | branch (yes no : Body V Name)

variable {V Name : Type}

/-- A possible normal return on one receiver. -/
inductive Returns (input : V → Prop) (send : Name → V → Prop) :
    Body V Name → V → Prop where
  | literal : Returns input send (.literal v) v
  | arg : input v → Returns input send .arg v
  | helper : send n v → Returns input send (.helper n) v
  | yes : Returns input send a v → Returns input send (.branch a b) v
  | no : Returns input send b v → Returns input send (.branch a b) v

/-- Collect obligations only for leaves actually present in the body. -/
def Covers (input : V → Prop) (inst copy : Name → V → Prop)
    (out : V → Prop) : Body V Name → Prop
  | .literal v => out v
  | .arg => ∀ v, input v → out v
  | .helper n => ∀ v, inst n v ∨ copy n v → out v
  | .branch a b => Covers input inst copy out a ∧ Covers input inst copy out b

def Shared (input : V → Prop) (inst copy : Name → V → Prop)
    (out : V → Prop) (body : Body V Name) : Prop :=
  ∀ v, Returns input inst body v ∨ Returns input copy body v → out v

theorem covers_iff_shared (input : V → Prop) (inst copy : Name → V → Prop)
    (out : V → Prop) (body : Body V Name) :
    Covers input inst copy out body ↔ Shared input inst copy out body := by
  induction body with
  | literal v =>
    constructor
    · intro h w hw
      rcases hw with h' | h' <;> cases h' <;> exact h
    · exact fun h => h v (.inl .literal)
  | arg =>
    constructor
    · intro h w hw
      rcases hw with h' | h' <;> cases h' <;> exact h w ‹input w›
    · exact fun h w hw => h w (.inl (.arg hw))
  | helper n =>
    constructor
    · intro h w hw
      rcases hw with h' | h' <;> cases h'
      · exact h w (.inl ‹inst n w›)
      · exact h w (.inr ‹copy n w›)
    · intro h w hw
      exact h w (hw.imp Returns.helper Returns.helper)
  | branch a b ia ib =>
    rw [Covers, ia, ib]
    constructor
    · rintro ⟨ha, hb⟩ w (h | h) <;> cases h
      · exact ha w (.inl (by assumption))
      · exact hb w (.inl (by assumption))
      · exact ha w (.inr (by assumption))
      · exact hb w (.inr (by assumption))
    · exact fun h => ⟨fun w hw => h w (hw.imp Returns.yes Returns.yes),
                       fun w hw => h w (hw.imp Returns.no Returns.no)⟩

-- false represents the integer result, true the string.
example : ¬ Shared (fun _ => False) (fun _ v => v = false)
    (fun _ v => v = true) (fun v => v = false) (.helper ()) := by
  intro h
  cases h true (.inr (.helper rfl))

end Sigfactory.CopiedResult
