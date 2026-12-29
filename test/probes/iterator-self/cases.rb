# frozen_string_literal: true

# The history and the item change. Only the built-in iterator lets
# the packing list rely on its own self at the yield.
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

SAME_LINE = <<~'APP'
  class P; def walk; def (yield 5).stamp; end; nil; end; end; class Q; def walk; yield "box"; nil; end; end
  class Route
    def first
      Q.new.walk { |item| return item }
      nil
    end
  end
APP

CASES = [
  ["Separate owners share a line and a name", SAME_LINE, "Route.new.first", "::Route#first"],
  ["Only one definition shows its yield", SAME_LINE.sub('walk; yield "box"') { 'walk(&b); b.call("box")' },
   "Route.new.first", "::Route#first"],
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
