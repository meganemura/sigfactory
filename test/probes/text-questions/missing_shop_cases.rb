# frozen_string_literal: true
# Another method_missing answers the questions.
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
    "app/models/loud_missing.rb" => <<~RUBY,
      class LoudMissing
        def swap = ActiveSupport::StringInquirer.prepend(Module.new { def method_missing(name, ...) = 7 })
      end
    RUBY
  }
}.freeze
CASES = [
  ["another method_missing", nil, "7", "NoteState#asked"]
].freeze
