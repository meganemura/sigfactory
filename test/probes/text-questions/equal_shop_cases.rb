# frozen_string_literal: true
# A module that later code prepends answers the comparison.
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
    "app/models/equal_note.rb" => <<~RUBY,
      class EqualNote
        def swap = ActiveSupport::StringInquirer.prepend(Module.new { def ==(other) = 7 })
      end
    RUBY
  }
}.freeze
CASES = [
  ["the comparison is another", nil, "7", "NoteState#asked"]
].freeze
