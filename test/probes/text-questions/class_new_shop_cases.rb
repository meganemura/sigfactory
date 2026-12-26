# frozen_string_literal: true
# Another new makes the inquirer.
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
    "app/models/loud_maker.rb" => <<~RUBY,
      class LoudMaker
        def swap = ActiveSupport::StringInquirer.define_singleton_method(:new) { |_| 7 }
      end
    RUBY
  }
}.freeze
CASES = [
  ["another new", nil, "7", "NoteState#state"]
].freeze
