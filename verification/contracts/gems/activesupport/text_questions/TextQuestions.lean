/- What a question about an inquirer gives, for every text and question.

   The library compares the text with the name asked, without its last
   mark. A String has methods of its own that end so, such as `empty?`, and
   those are not asked here: the contract declares none of them. -/
namespace Sigfactory.TextQuestions

/-- The answer of `method_missing` to a name that ends with a mark. -/
def ask (text question : String) : Bool := text == question

theorem a_question_is_true_for_its_own_text (text question : String) : ask text question = true ↔ text = question := by
  simp [ask]

/-- No text answers two questions with true. -/
theorem one_question_at_most (text first second : String) (a : ask text first = true) (b : ask text second = true) : first = second := by
  simp only [ask, beq_iff_eq] at a b
  exact a ▸ b

def texts : List String := ["", "draft", "a b", "draft?"]
def questions : List String := ["draft", "paid", "draft_paid"]
def answers : List Bool := texts.flatMap fun text => questions.map (ask text)

/-- The checker `certify` asks: every text gave an inquirer, and the
    answers are those of the model. -/
def agrees (classes : List String) (seen : List Bool) : Bool :=
  classes == texts.map (fun _ => "ActiveSupport::StringInquirer") && seen == answers

theorem agrees_sound (classes : List String) (seen : List Bool) (h : agrees classes seen = true) :
    (∀ name ∈ classes, name = "ActiveSupport::StringInquirer") ∧ seen = answers := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  obtain ⟨c, a⟩ := h
  refine ⟨?_, a⟩
  intro name held
  rw [c] at held
  obtain ⟨_, _, same⟩ := List.mem_map.mp held
  exact same.symm

end Sigfactory.TextQuestions
