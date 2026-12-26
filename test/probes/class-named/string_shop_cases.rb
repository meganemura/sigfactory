# Where a String may get another method for one of the calls after the boot,
# the name may be any. A write of a variable whose name a method computes from the name of its
# object's class lands on the variable that the booted app gives for each
# class, and on no other (Sigfactory::ClassNamed).
SHOP = {
  "write" => {
    "app/models/plain_card.rb" => <<~'RUBY',
      class PlainCard
        include PlainMarks

        def initialize
          @note = "a"
        end

        def plain_card_read = @note
      end
    RUBY
    "app/models/concerns/plain_marks.rb" => <<~'RUBY',
      module PlainMarks
        def mark_plain_marks
          instance_variable_set "@#{plain_marks_name}", 1
          self
        end

        private

        def plain_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/services/word_changes.rb" => <<~'RUBY'
      class WordChanges
        def self.change = String.define_method(:underscore) { "note" }
      end
    RUBY
  }
}.freeze

CASES = [
  ["a String gets another underscore after the boot", nil, "1", "PlainCard#plain_card_read"]
].freeze
