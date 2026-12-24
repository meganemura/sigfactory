# frozen_string_literal: true
# Nothing touches the inquirer: each question is typed.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note_state.rb" => <<~RUBY,
      class NoteState
        def state = "draft".inquiry
        def asked = "draft".inquiry.paid?
        def bare = "draft".inquiry.empty?
      end
    RUBY
  }
}.freeze
CASES = [
  ["a question", nil, "false", "NoteState#asked"],
  ["a question of a String", nil, "false", "NoteState#bare"]
].freeze
