# frozen_string_literal: true

# The history and the item change. A rule for blocks that run on self once
# took the packing list for its own self at the yield, whoever walks it.
PACKING = <<~'APP'
  class PackingList
    def initialize
      @items = {}
      @items[:one] = :parcel
      @empty = Hash.new { raise }
      @current = @empty
    end
    def pack
      history = [1]
      history << "box"
      @empty = history
    end
    def each
      @items.each do |key, item|
        @current = item
        yield self
        @current = @empty
      end
    end
    def label = "parcel"
  end

  class Ticket
    def label = 5
  end

  class Shipping
    def first_label
      list = PackingList.new
      list.pack
      list.each { |entry| return entry.label }
      nil
    end
  end
APP

# Both definitions start on the same line. The method that does not
# show its yields still counts when deciding which one the caller meant.
FIRST = "class P; def walk; def (yield 5).tap; end; end; end;"
SECOND = 'class Q; def walk; yield "box"; end; end'
def self.together(title, first, second, receiver = "Q.new")
  text = <<~RUBY
    #{first} #{second}
    class Route
      def first
        #{receiver}.walk { |item| return item }
        nil
      end
    end
  RUBY
  [title, text, "Route.new.first", "::Route#first"]
end

# A member is a method even when there is no def. A single argument to
# yield can then be two arguments to a block with two parameters.
def self.pair(title, header)
  source = <<~RUBY
    #{header}
      def initialize
        super([5, 6])
        @items = [1]
        @items << "parcel"
      end
      def walk
        @items.each { |item| @here = item; yield self; @here = nil }
      end
    end
    class Delivery
      def first
        PackingList.new.walk { |left, right| return left }
        nil
      end
    end
  RUBY
  [title, source, "Delivery.new.first", "::Delivery#first"]
end

CASES = [
  pair("An ordinary field leaves self whole", 'class PackingList < Struct.new(:labels)'),
  pair("An octal escape in a member", 'class PackingList < Struct.new(:"to_\141ry")'),
  pair("An inherited member takes self apart", 'Pair = Struct.new(:"to_\x61ry"); class PackingList < Pair'),
  pair("An inline parent takes self apart", 'class PackingList < Struct.new(:"to_\x61ry")'),
  pair("An inline parent builds the name", 'class PackingList < Struct.new([:to, :ary].join("_").to_sym)'),
  pair("An alias builds the parent", 'Maker = Struct; class PackingList < Maker.new([:to, :ary].join("_").to_sym)'),
  together("Separate owners share a line and a name", FIRST, SECOND),
  together("Read the first owner", "class P; def walk; yield 5; end; end;", SECOND, "P.new"),
  together("Both names stand for one class", "class P; def walk; yield 5; end; end; Q = P;", SECOND, "P.new"),
  together("One owner defines the method twice", "class Q; def walk; yield 5; end; end;", SECOND),
  together("The first gives the block a different value before its yield",
           'class P; def walk(&b); def (b.call("tag")).stamp; end; yield 5; nil; end; end;', SECOND, "P.new"),
  together("First is a singleton method", FIRST.sub("def walk", "def self.walk"), SECOND),
  together("Second is a singleton method", FIRST, SECOND.sub("def walk", "def self.walk"), "Q"),
  together("They yield different counts", FIRST, SECOND.sub('"box"', '"box", :label')),
  together("Only the first shows its yield", FIRST, SECOND.sub('walk; yield "box"') { 'walk(&b); b.call("box")' }),
  together("The second splats", FIRST, SECOND.sub('yield "box"', 'yield(*["box"])')),
  together("Only the second shows its yield",
           "class P; def walk(&b); def (b.call(5)).tap; end; yield 5; nil; end; end;", SECOND.sub('"box"', '"box"; nil'), "P.new"),
  together("Only the second has one yield arity",
           "class P; def walk; def (yield 5, 1).tap; end; yield 5; nil; end; end;", SECOND.sub('"box"', '"box"; nil'), "P.new"),
  together("Both end with nil", FIRST.sub("tap; end;", "stamp; end; nil;"), SECOND.sub('"box"', '"box"; nil')),
  ["Hash keeps the self of a yield", PACKING, "Shipping.new.first_label", "::Shipping#first_label"],
  ["An instance method installed on the hash runs on a ticket",
   PACKING.sub("@items = {}", "@items = {}; @items.define_singleton_method(:each) { |&b| Ticket.new.instance_exec(&b); self }"),
   "Shipping.new.first_label", "::Shipping#first_label"],
  ["The receiver of an inner def yields first",
   PACKING.sub("yield self", "def (yield Ticket.new).stamp; end; yield self"),
   "Shipping.new.first_label", "::Shipping#first_label"],
  ["The receiver of an inner def calls the outer block",
   PACKING.sub("def each", "def each(&b)").sub("yield self", "def (b.call(Ticket.new)).stamp; end; yield self"),
   "Shipping.new.first_label", "::Shipping#first_label"],
  ["An inner block changes self", PACKING.sub("yield self", "Ticket.new.instance_exec { yield self }"),
   "Shipping.new.first_label", "::Shipping#first_label"]
].freeze
