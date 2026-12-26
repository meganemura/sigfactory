# A write of a variable whose name a method computes from the name of its
# object's class lands on the variable that the booted app gives for each
# class, and on no other (Sigfactory::ClassNamed).
SHOP = {
  "write" => {
    "app/models/right_card.rb" => <<~'RUBY',
      class RightCard
        include RightMarks

        def initialize
          @note = "a"
        end

        def right_card_read = @note
      end
    RUBY
    "app/models/concerns/right_marks.rb" => <<~'RUBY',
      module RightMarks
        def mark_right_marks
          instance_variable_set "@#{right_marks_name}", 1
          self
        end

        private

        def right_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/own_card.rb" => <<~'RUBY',
      class OwnCard
        include OwnMarks

        def initialize
          @own = "a"
        end

        def own_card_read = @own
      end
    RUBY
    "app/models/concerns/own_marks.rb" => <<~'RUBY',
      module OwnMarks
        def mark_own_marks
          instance_variable_set "@#{own_marks_name}", 1
          self
        end

        private

        def own_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/other_card.rb" => <<~'RUBY',
      class OtherCard
        include OtherMarks

        def initialize
          @note = "a"
        end

        def other_card_read = @note

        private

        def other_marks_name = "note"
      end
    RUBY
    "app/models/concerns/other_marks.rb" => <<~'RUBY',
      module OtherMarks
        def mark_other_marks
          instance_variable_set "@#{other_marks_name}", 1
          self
        end

        private

        def other_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/made_card.rb" => <<~'RUBY',
      class MadeCard
        include MadeMarks

        def initialize
          @late = "a"
        end

        def made_card_read = @late
      end
    RUBY
    "app/models/concerns/made_marks.rb" => <<~'RUBY',
      module MadeMarks
        def mark_made_marks
          instance_variable_set "@#{made_marks_name}", 1
          self
        end

        private

        def made_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/spoken_card.rb" => <<~'RUBY',
      class SpokenCard
        include SpokenMarks

        def initialize
          @note = "a"
        end

        def spoken_card_read = @note
      end
    RUBY
    "app/models/concerns/spoken_marks.rb" => <<~'RUBY',
      module SpokenMarks
        def mark_spoken_marks
          instance_variable_set "@#{spoken_marks_name}", 1
          self
        end

        private

        def spoken_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/above_card.rb" => <<~'RUBY',
      class AboveCard
        include AboveMarks

        def initialize
          @below = "a"
        end

        def above_card_read = @below
      end
    RUBY
    "app/models/concerns/above_marks.rb" => <<~'RUBY',
      module AboveMarks
        def mark_above_marks
          instance_variable_set "@#{above_marks_name}", 1
          self
        end

        private

        def above_marks_name = self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/models/below_card.rb" => <<~'RUBY',
      class BelowCard < AboveCard
      end
    RUBY
    "app/models/kept_card.rb" => <<~'RUBY',
      class KeptCard
        include KeptMarks

        def initialize
          @note = "a"
        end

        def kept_card_read = @note
      end
    RUBY
    "app/models/concerns/kept_marks.rb" => <<~'RUBY',
      module KeptMarks
        def mark_kept_marks
          instance_variable_set "@#{kept_marks_name}", 1
          self
        end

        private

        def kept_marks_name = @kept_marks_name ||= self.class.to_s.remove("Card").underscore
      end
    RUBY
    "app/services/card_changes.rb" => <<~'RUBY'
      class CardChanges
        def self.make = Object.const_set(:LateCard, Class.new(MadeCard))

        def self.speak = SpokenCard.define_singleton_method(:to_s) { "Note" }
      end
    RUBY
  }
}.freeze

CASES = [
  ["the variable that no class's name gives (right)", nil, "\"a\"", "RightCard#right_card_read"],
  ["the variable that the class's own name gives", nil, "1", "OwnCard#own_card_read"],
  ["a class gives the name by a method of its own", nil, "1", "OtherCard#other_card_read"],
  ["a class made after the boot has another name", nil, "1", "MadeCard#made_card_read"],
  ["the class gets a to_s of its own after the boot", nil, "1", "SpokenCard#spoken_card_read"],
  ["a class below has the name", nil, "1", "AboveCard#above_card_read"],
  ["a method that keeps the name is not followed", nil, "1", "KeptCard#kept_card_read"]
].freeze
