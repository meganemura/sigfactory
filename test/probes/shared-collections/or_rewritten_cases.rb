# frozen_string_literal: true

# Forms of other files whose first write of a local is `||=`, which gives the
# same value there. Each was wrong while a guard read the plain write alone.
CASES = [
  ["k9 binding get", <<~'RUBY', "Q.new.get"],
    class Q
      def get
        h ||= { "a" => 1 }
        binding.local_variable_get(:h)["b"] = "s"
        h["b"]
      end
    end
  RUBY
  ["a tuple in a list: a block", <<~'RUBY', "Q.new.run", "Q#run"],
    class Q
      def hold = yield
      def run
        xs ||= [7.5].map { |x| x.divmod(2) }
        hold { xs.last }.shift
        xs.map { |x, _| x }.first
      end
    end
  RUBY
  ["a tuple in a list: a block under each", <<~'RUBY', "Q.new.run", "Q#run"],
    class Q
      def hold = yield
      def run
        xs ||= [7.5].map { |x| x.divmod(2) }
        xs.each { |b| hold { b }.shift }
        xs.map { |x, _| x }.first
      end
    end
  RUBY
  ["a list: a lambda a case asks", <<~'RUBY', "Q.new.run", "Q#run"],
    class Q
      def hold = yield
      def run
        xs ||= [1]
        case xs
        when ->(b) { b.push("a") } then 1
        end
        xs.last
      end
    end
  RUBY
  ["a list: a lambda a pattern asks", <<~'RUBY', "Q.new.run", "Q#run"],
    class Q
      def hold = yield
      def run
        xs ||= [1]
        case xs
        in ^(->(b) { b.push("a") }) then 1
        else 2
        end
        xs.last
      end
    end
  RUBY
  ["given back: an iterator of the app", <<~'RUBY', "Q.new.run", "Q#run"],
    class Cut
      def to_ary = [1]
      def hash = [3, 1.5].hash
      def cut(other) = (other.shift if other.is_a?(Array) && !other.empty?; false)
      def ==(other) = cut(other)
      def ===(other) = cut(other)
      def eql?(other) = cut(other)
    end
    class Grow
      def grow(other) = (other.push(1) if other.is_a?(Array); false)
      def ==(other) = grow(other)
    end
    class Q
      def each = yield(1).push(1)
      def hold = yield
      def run
        xs ||= "a b".split
        each { xs << "c" }
        xs.last
      end
    end
  RUBY
  ["shared: a range", <<~'RUBY', "Q.new.run", "Q#run"],
    class Cut
      def to_ary = [1]
      def hash = [3, 1.5].hash
      def cut(other) = (other.shift if other.is_a?(Array) && !other.empty?; false)
      def ==(other) = cut(other)
      def ===(other) = cut(other)
      def eql?(other) = cut(other)
    end
    class Grow
      def grow(other) = (other.push(1) if other.is_a?(Array); false)
      def ==(other) = grow(other)
    end
    class Q
      def cut_ys = @ys.last.shift
      def low(ys) = ys.last.shift
      def hold = yield
      def run
        xs ||= [7.5].map { |x| x.divmod(2) }
        ys ||= xs[0..]
        ys.last.shift
        xs.last&.first
      end
    end
  RUBY
  ["shared: a group", <<~'RUBY', "Q.new.run", "Q#run"],
    class Cut
      def to_ary = [1]
      def hash = [3, 1.5].hash
      def cut(other) = (other.shift if other.is_a?(Array) && !other.empty?; false)
      def ==(other) = cut(other)
      def ===(other) = cut(other)
      def eql?(other) = cut(other)
    end
    class Grow
      def grow(other) = (other.push(1) if other.is_a?(Array); false)
      def ==(other) = grow(other)
    end
    class Q
      def cut_ys = @ys.last.shift
      def low(ys) = ys.last.shift
      def hold = yield
      def run
        xs ||= [7.5].map { |x| x.divmod(2) }
        ys ||= xs.group_by { 1 }[1]
        ys.last.shift
        xs.last&.first
      end
    end
  RUBY
  ["shared: a slice", <<~'RUBY', "Q.new.run", "Q#run"],
    class Cut
      def to_ary = [1]
      def hash = [3, 1.5].hash
      def cut(other) = (other.shift if other.is_a?(Array) && !other.empty?; false)
      def ==(other) = cut(other)
      def ===(other) = cut(other)
      def eql?(other) = cut(other)
    end
    class Grow
      def grow(other) = (other.push(1) if other.is_a?(Array); false)
      def ==(other) = grow(other)
    end
    class Q
      def cut_ys = @ys.last.shift
      def low(ys) = ys.last.shift
      def hold = yield
      def run
        xs ||= [7.5].map { |x| x.divmod(2) }
        ys ||= xs.each_slice(1).first
        ys.last.shift
        xs.last&.first
      end
    end
  RUBY
  ["shared: a choice", <<~'RUBY', "Q.new.run", "Q#run"],
    class Cut
      def to_ary = [1]
      def hash = [3, 1.5].hash
      def cut(other) = (other.shift if other.is_a?(Array) && !other.empty?; false)
      def ==(other) = cut(other)
      def ===(other) = cut(other)
      def eql?(other) = cut(other)
    end
    class Grow
      def grow(other) = (other.push(1) if other.is_a?(Array); false)
      def ==(other) = grow(other)
    end
    class Q
      def cut_ys = @ys.last.shift
      def low(ys) = ys.last.shift
      def hold = yield
      def run
        xs ||= [7.5].map { |x| x.divmod(2) }
        (nil || xs[0..]).last.shift
        xs.last&.first
      end
    end
  RUBY
  ["or, ivar", <<~'RUBY', "q = Q.new; q.bad; q.go", "Q#go"],
    class Q
      attr_accessor :held
      def initialize = @l = [1]
      def go = @l.last
      def bad
        @m = @l
        y ||= (@m ||= +"s")
        y << "t"
        1
      end
    end
  RUBY
  ["a binding", <<~'RUBY', "Q.new.run", "Q#run"],
    class Q
      def pair = [1, "a"]
      def run
        a ||= pair
        binding.local_variable_get(:a).shift
        a.first
      end
    end
  RUBY
].freeze
