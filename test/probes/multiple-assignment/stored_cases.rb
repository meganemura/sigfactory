# A multiple assignment writes an instance variable as a plain write does:
# a list it stores changes in another method, and a value the checkers read
# in another way than Ruby is as wrong there. `|(key)|` takes the first
# element of the Array, and the checkers read the Array.
CASES = [
  ["stored", <<~RUBY, 'b = Mw1.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw1@xs"],
    class Mw1
      def initialize
        @xs, @n = [1], 2
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored, read by a method", <<~RUBY, 'b = Mw2.new; b.add("a"); b.xs', "Mw2#xs"],
    class Mw2
      def initialize
        @xs, @n = [1], 2
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored, the last of three", <<~RUBY, 'b = Mw3.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw3@xs"],
    class Mw3
      def initialize
        @n, @m, @xs = 1, 2, [1]
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored, in a nested target", <<~RUBY, 'b = Mw4.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw4@xs"],
    class Mw4
      def initialize
        @n, (@xs, @m) = 1, [[1], 2]
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored, in a nested splat", <<~RUBY, 'b = Mw5.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw5@xs"],
    class Mw5
      def initialize
        @n, (@m, *@xs) = 1, [1, 2, 3]
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored by a splat", <<~RUBY, 'b = Mw6.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw6@xs"],
    class Mw6
      def initialize
        @n, *@xs = 1, 2, 3
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored before a splat", <<~RUBY, 'b = Mw7.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw7@xs"],
    class Mw7
      def initialize
        @xs, *@n = [1], 2, 3
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["stored, a hash", <<~RUBY, 'b = Mw8.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw8@xs"],
    class Mw8
      def initialize
        @xs, @n = { a: 1 }, 2
      end

      def add(x) = @xs.store(:b, x)

      def xs = @xs
    end
  RUBY
  ["stored, handed out by a reader", <<~RUBY, 'b = Mw9.new; b.xs << "a"; b.instance_variable_get(:@xs)', "Mw9@xs"],
    class Mw9
      attr_reader :xs

      def initialize
        @xs, @n = [1], 2
      end
    end
  RUBY
  ["stored, from a local", <<~RUBY, 'b = Mw10.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw10@xs"],
    class Mw10
      def initialize
        list = [1]
        @xs, @n = list, 2
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["shared by two names", <<~RUBY, 'b = Mw11.new; b.add("a"); b.held', "Mw11#held"],
    class Mw11
      def held = @ys

      def initialize
        @ys = [1]
        @xs, @n = @ys, 2
      end

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["shared, from a method", <<~RUBY, 'b = Mw12.new; b.add("a"); b.held', "Mw12#held"],
    class Mw12
      def held = @ys

      def initialize
        @ys, @n = list, 2
      end

      def list = [1]

      def add(x) = @ys << x

      def xs = @ys
    end
  RUBY
  ["stored, a pair from a method", <<~RUBY, 'b = Mw13.new; b.add("a"); b.instance_variable_get(:@xs)', "Mw13@xs"],
    class Mw13
      def initialize
        @xs, @n = pair
      end

      def pair = [[1], [2]]

      def add(x) = @xs << x

      def xs = @xs
    end
  RUBY
  ["a local handed on", <<~RUBY, "Mw14.new.run", "Mw14#run"],
    class Mw14
      def run
        xs, n = [1], 2
        push(xs)
        xs
      end

      def push(list) = list << "a"
    end
  RUBY
  ["swapped", <<~RUBY, 'b = Mw15.new; b.swap; b.add("a"); b.held', "Mw15#held"],
    class Mw15
      def held = @xs

      def initialize
        @xs, @ys = [1], [:a]
      end

      def swap
        @xs, @ys = @ys, @xs
        nil
      end

      def add(x) = @xs << x
    end
  RUBY
  ["the first of a pair, stored", <<~RUBY, "Mw16.new.go", "Mw16#go"],
    class Mw16
      def go
        [[1, nil]].each { |(k)| @last, zz = k, :zz }
        @last
      end
    end
  RUBY
  ["the first of a pair, stored, the variable", <<~RUBY, "b = Mw17.new; b.go; b.held", "Mw17#held"],
    class Mw17
      def held = @last

      def go
        [[1, nil]].each { |(k)| @last, zz = k, :zz }
        nil
      end
    end
  RUBY
  ["the first of a pair, given back", <<~RUBY, "Mw18.new.go", "Mw18#go"],
    class Mw18
      def go = [[1, nil]].map { |(k)| k }
    end
  RUBY
  ["the first of a pair, beside a block local", <<~RUBY, "Mw19.new.go", "Mw19#go"],
    class Mw19
      def go = [[1, nil]].map { |(k); x| k }
    end
  RUBY
  ["the first of a pair, over lines", <<~RUBY, "Mw20.new.go", "Mw20#go"],
    class Mw20
      def go
        [[1, nil]].map do |
          (k)
        |
          k
        end
      end
    end
  RUBY
  ["the first of a pair, handed on", <<~RUBY, "b = Mw21.new; b.go; b.held", "Mw21#held"],
    class Mw21
      def held = @kept

      def go
        [[1, nil]].each { |(k)| keep(k) }
        nil
      end

      private

      def keep(x) = @kept = x
    end
  RUBY
  ["the first of a pair, by a yield", <<~RUBY, "Mw22.new.go", "Mw22#go"],
    class Mw22
      def go = each_pair { |(k)| return k }

      def each_pair = yield([1, nil])
    end
  RUBY
  ["a local written in a block, over lines", <<~RUBY, "b = Mw23.new; b.go([1]); b.held", "Mw23#held"],
    class Mw23
      def held = @four

      def go(list)
        y = nil
        list.each { |i| y = i }
        @four,
          @five = y, 1
        nil
      end
    end
  RUBY
  ["a local written in a block", <<~RUBY, "b = Mw24.new; b.go; b.instance_variable_get(:@four)", "Mw24@four"],
    class Mw24
      def go
        y = nil
        [1].each { |i| y = i }
        @five, @four = 1, y
        nil
      end
    end
  RUBY
  ["a for loop's variable", <<~RUBY, 'b = Mw25.new; b.go; b.add("a"); b.held', "Mw25#held"],
    class Mw25
      def held = @xs

      def go
        for @xs in [[1]] do nil end
        nil
      end

      def add(x) = @xs << x
    end
  RUBY
  ["never changed", <<~RUBY, "b = Mw26.new; b.instance_variable_get(:@xs)", "Mw26@xs"],
    class Mw26
      def initialize
        @xs, @n = [1], 2
      end

      def count = @n + @xs.size
    end
  RUBY
  ["one value and its count", <<~RUBY, "Mw27.new.name", "Mw27#name"],
    class Mw27
      def initialize
        @name, @n = "ann", 2
      end

      def name = @name
    end
  RUBY
  ["parted, then changed", <<~RUBY, 'b = Mw28.new; b.add("a"); b.held', "Mw28#held"],
    class Mw28
      def initialize
        @odd, @even = [1, 2].partition(&:odd?)
      end

      def add(x) = @odd << x

      def held = @odd
    end
  RUBY
  ["one target and a comma", <<~RUBY, "Mw29.new.go", "Mw29#go"],
    class Mw29
      def go
        a, = [[1]]
        push(a)
        a
      end

      def push(list) = list << "a"
    end
  RUBY
  ["the rest", <<~RUBY, "Mw30.new.go", "Mw30#go"],
    class Mw30
      def go
        a, *b = 2, 1
        push(b)
        b
      end

      def push(list) = list << "a"
    end
  RUBY
  ["a list of lists in a local", <<~RUBY, "Mw31.new.go", "Mw31#go"],
    class Mw31
      def go
        list = [[1], 2]
        a, b = list
        push(a)
        list
      end

      def push(list) = list << "a"
    end
  RUBY
  ["a hash taken whole", <<~RUBY, "Mw32.new.held", "Mw32#held"],
    class Mw32
      def initialize
        @a, @b = { x: 1 }
      end

      def held = @a
    end
  RUBY
  ["a range taken whole", <<~RUBY, "Mw33.new.held", "Mw33#held"],
    class Mw33
      def initialize
        @a, @b = 1..2
      end

      def held = @a
    end
  RUBY
  ["a nil taken by a rest", <<~RUBY, "Mw34.new.held", "Mw34#held"],
    class Mw34
      def initialize
        *@a = nil
      end

      def held = @a
    end
  RUBY
  ["a range a method gives", <<~RUBY, "Mw35.new.held", "Mw35#held"],
    class Mw35
      def initialize
        @a, @b = span
      end

      def span = 1..2

      def held = @a
    end
  RUBY
  ["a hash in a nested target", <<~RUBY, "Mw36.new.held", "Mw36#held"],
    class Mw36
      def initialize
        @n, (@a, @b) = 1, { x: 1 }
      end

      def held = @a
    end
  RUBY
  ["a copy handed on", <<~RUBY, "Mw37.new.go", "Mw37#go"],
    class Mw37
      def go
        a, b = [1].dup, 2
        push(a)
        a
      end

      def push(list) = list << "a"
    end
  RUBY
  ["a list of a branch handed on", <<~RUBY, "Mw38.new.go(true)", "Mw38#go"],
    class Mw38
      def go(one)
        a, b = (one ? [1] : [2]), 2
        push(a)
        a
      end

      def push(list) = list << "a"
    end
  RUBY
  ["a text handed on", <<~RUBY, "Mw39.new.go", "Mw39#go"],
    class Mw39
      def go
        a, b = "x".upcase, 2
        push(a)
        a
      end

      def push(text) = nil
    end
  RUBY
]
