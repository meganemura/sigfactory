# A false exception flag makes Integer return nil on malformed input.
# The checker may take the raising overload when the flag is unknown.
CASES = [
  ["OA1 direct overload result", <<~RUBY, "Q.new.run(false)", "Q#keep"],
    class Q
      def run(flag) = keep(Integer("bad", exception: flag))
      private
      def keep(value) = value || nil
    end
  RUBY
  ["OA2 keyword overload result", <<~RUBY, "Q.new.run(false)", "Q#keep"],
    class Q
      def run(flag) = keep(value: Integer("bad", exception: flag))
      private
      def keep(value:) = value || nil
    end
  RUBY
  ["OA3 known conversion", <<~RUBY, "Q.new.run", "Q#keep"],
    class Q
      def run = keep(Integer("1"))
      private
      def keep(value) = value || nil
    end
  RUBY
  ["OA4 parallel target", <<~RUBY, "Q.new.run(false)", "Q#keep"],
    class Q
      def run(flag)
        a, b = Integer("bad", exception: flag), 2
        keep(a)
      end
      private
      def keep(value) = value || nil
    end
  RUBY
  ["OA5 keyword splat", <<~RUBY, "Q.new.run(false)", "Q#keep"],
    class Q
      def run(flag) = keep(Integer("bad", **{ exception: flag }))
      private
      def keep(value) = value || nil
    end
  RUBY
  ["OA6 direct return of splat", <<~RUBY, "Q.new.run(false)", "Q#run"]
    class Q
      def run(flag) = Integer("bad", **{ exception: flag })
    end
  RUBY
].freeze
