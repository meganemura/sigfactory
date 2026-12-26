# Where a module that holds a to_s may come to the class after the boot, the
# name may be any. A write of a variable whose name a method computes from the name of its
# object's class lands on the variable that the booted app gives for each
# class, and on no other (Sigfactory::ClassNamed).
SHOP = {
  "write" => {
    "app/models/lent_card.rb" => <<~'RUBY',
      class LentCard
        include LentMarks

        def initialize
          @note = "a"
        end

        def lent_card_read = @note
      end
    RUBY
    "app/models/concerns/lent_marks.rb" => <<~'RUBY',
      module LentMarks
        def mark_lent_marks
          instance_variable_set "@#{lent_marks_name}", 1
          self
        end

        private

        def lent_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/concerns/lent_words.rb" => <<~'RUBY',
      module LentWords
        def to_s = "Note"
      end
    RUBY
    "app/services/card_loans.rb" => <<~'RUBY'
      class CardLoans
        def self.lend = LentCard.extend(LentWords)
      end
    RUBY
  }
}.freeze

CASES = [
  ["the class gets a to_s from a module after the boot", nil, "1", "LentCard#lent_card_read"]
].freeze
