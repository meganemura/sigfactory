# frozen_string_literal: true
# The app writes another inquiry.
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
    "app/models/loud_text.rb" => <<~RUBY,
      class LoudText
        def swap = String.define_method(:inquiry) { 7 }
      end
    RUBY
  }
}.freeze
CASES = [
  ["another inquiry", nil, "7", "NoteState#state"]
].freeze
