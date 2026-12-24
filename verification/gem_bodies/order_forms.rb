# frozen_string_literal: true

# Forms for order_run.rb: [name, source, the methods to ask, expression]. In each, a loop of a method that
# calls itself reads another method with a value that the next round no longer has.
[
 ["stale: top then one", <<~'S', [["Q","top"],["Q","one"]], "Q.new.one"],
  class Q
    def top = get(5)
    def get(n)
      v = 1
      i = 0
      while i < 3
        step(v, 5) if n > 9
        v = "s"
        i += 1
      end
      n > 0 ? "a" : 2.5
    end
    def step(v, n) = n == 0 ? nil : get(0)
    def one = step(1, 5)
  end
 S
 ["stale write", <<~'S', [["Q","top"],["Q","one"],["Q","seen"]], "Q.new.tap(&:one).seen"],
  class Q
    def top = get(5)
    def get(n)
      v = 1
      i = 0
      while i < 3
        step(v, 5) if n > 9
        v = "s"
        i += 1
      end
      n > 0 ? "a" : 2.5
    end
    def step(v, n)
      @seen = n == 0 ? nil : get(0)
      nil
    end
    def one = step(1, 5)
    def seen = @seen
  end
 S
 ["stale in a block", <<~'S', [["Q","top"],["Q","one"]], "Q.new.one"],
  class Q
    def top = get
    def get
      v = nil
      3.times do
        go(v) if v == 7
        v = v.nil? ? 1 : :b
      end
      "end"
    end
    def go(v) = v == 7 ? get : 2.5
    def one = go(7)
  end
 S
 ["stale receiver", <<~'S', [["Q","top"],["Q","one"]], "Q.new.one"],
  class A; def go(q) = q.get; end
  class B < A; end
  class C < A; end
  class Q
    def top = get
    def get
      v = B.new
      i = 0
      while i < 2
        v.go(self) if i > 5
        v = C.new
        i += 1
      end
      "end"
    end
    def one = B.new.go(self)
  end
 S
 ["stale tree walk", <<~'S', [["Node","all"],["Node","leaf_text"]], "Node.new(nil).leaf_text"],
  class Node
    def initialize(up) = @up = up
    def all = text
    def text
      part = 1
      [1, 2].each do |x|
        show(part) if x > 5
        part = "s"
      end
      @up ? 2.5 : "text"
    end
    def show(part) = part == 0 ? nil : text
    def leaf_text = show(1)
  end
 S
 ["control: no recursion", <<~'S', [["Q","top"],["Q","one"]], "Q.new.one"],
  class Q
    def top = get
    def get = go(1)
    def go(v) = v == 0 ? nil : "a"
    def one = go(2)
  end
 S
]
