# frozen_string_literal: true
# Another [] of a Symbol gives what the comparison reads.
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
      module LoudSymbol
        def [](*) = LoudEqual.new
      end

      class LoudEqual
        def to_str = "a"
        def ==(other) = 7
      end
      Symbol.prepend(LoudSymbol)
    RUBY
  }
}.freeze
CASES = [
  ["another name", nil, "7", "NoteState#asked"]
].freeze
