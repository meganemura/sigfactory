# frozen_string_literal: true

# A body whose every branch ends with a literal, after a call whose overload
# an untyped argument chose. The literal is the value whatever that call gave.
CASES = [
  ["LE1 text at the end of each branch", <<~RUBY, 'Ago.new.told(0)', 'Ago#told'],
    class Ago
      def told(time)
        left = (1 - time).to_i
        if left < 1
          "now"
        elsif left < 9
          days = (left / 1.0).floor
          "\#{days} day"
        else
          case left
          when 9 then "later"
          else "long ago"
          end
        end
      end
    end
  RUBY
  ["LE2 a branch the text leaves out", <<~RUBY, 'Ago.new.told(0)', 'Ago#told'],
    class Ago
      def told(time)
        left = (1 - time).to_i
        if left < 1
          "now"
        elsif left > 9
          "later"
        end
      end
    end
  RUBY
  ["LE3 a branch of another class", <<~RUBY, 'Ago.new.told(0)', 'Ago#told'],
    class Ago
      def told(time)
        left = (1 - time).to_i
        left < 1 ? "now" : left
      end
    end
  RUBY
  ["LE4 a guard before the literals", <<~RUBY, 'Ago.new.told(0)', 'Ago#told'],
    class Ago
      def told(time)
        left = (1 - time).to_i
        return :odd if left == 1
        if left < 1
          "now"
        else
          "later"
        end
      end
    end
  RUBY
  ["LE5 a local written where a def names its receiver", <<~RUBY, 'Shelf.new.count("s")', 'Shelf#count'],
    class Shelf
      def count(given)
        found = 1
        def (found = given).label = 1
        found
      end
    end
  RUBY
  ["LE6 a local written where a class << names its object", <<~RUBY, 'Shelf.new.count("s")', 'Shelf#count'],
    class Shelf
      def count(given)
        found = 1
        class << (found = given); end
        found
      end
    end
  RUBY
].freeze
