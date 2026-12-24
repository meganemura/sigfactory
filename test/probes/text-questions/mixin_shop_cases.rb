# frozen_string_literal: true
# A module between the inquirer and String answers a method of String.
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
      module LoudNote
        def empty? = 7
      end
      ActiveSupport::StringInquirer.include(LoudNote)
    RUBY
  }
}.freeze
CASES = [
  ["a mixin before String", nil, "7", "NoteState#bare"]
].freeze
