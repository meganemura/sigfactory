# frozen_string_literal: true
# The app gives the inquirer's class the question.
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
    "config/initializers/inquirer.rb" => <<~RUBY,
      class ActiveSupport::StringInquirer
        def paid? = 7
      end
    RUBY
  }
}.freeze
CASES = [
  ["the question is a def", nil, "7", "NoteState#asked"]
].freeze
