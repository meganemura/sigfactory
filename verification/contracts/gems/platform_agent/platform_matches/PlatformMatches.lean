/- What `PlatformAgent#match?` gives, for every application.

   Its body is `user_agent_string.to_s.match?(pattern)`: the user agent,
   or nil, becomes a String, and the String is asked. The model takes the
   pattern as any question of a text. There is an answer with every user
   agent and with none (`always_an_answer`), and with none it is what the
   empty text gives (`no_agent_is_the_empty_text`). Ruby decodes what the
   conformance saw. -/
namespace Sigfactory.PlatformMatches

def answer (pattern : String → Bool) (agent : Option String) : Bool := pattern (agent.getD "")

theorem always_an_answer (pattern : String → Bool) (agent : Option String) :
    answer pattern agent = true ∨ answer pattern agent = false := by
  cases answer pattern agent <;> simp

theorem no_agent_is_the_empty_text (pattern : String → Bool) : answer pattern none = pattern "" := rfl

/-- The checker `certify` asks about one run: the answer for a phone, a
    desktop, and no user agent, none where it was neither true nor
    false. -/
def agrees (phone desktop absent : Option Bool) : Bool := phone == some true && desktop == some false && absent == some false

theorem agrees_sound (phone desktop absent : Option Bool) (h : agrees phone desktop absent = true) :
    phone = some true ∧ desktop = some false ∧ absent = some false := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  exact ⟨h.1.1, h.1.2, h.2⟩

end Sigfactory.PlatformMatches
