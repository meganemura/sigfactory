# frozen_string_literal: true
# One inquirer gets a method of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note_state.rb" => <<~RUBY,
      class NoteState
        def state = "draft".inquiry
        def asked = "draft".inquiry.paid?
        def bare = "draft".inquiry.empty?
        def own
          state = "draft".inquiry
          def state.paid? = 7
          state.paid?
        end

        def made
          state = "draft".inquiry
          state.define_singleton_method(:paid?) { 7 }
          state.paid?
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["a def on one object", nil, "7", "NoteState#own"],
  ["a method defined on one object", nil, "7", "NoteState#made"]
].freeze
