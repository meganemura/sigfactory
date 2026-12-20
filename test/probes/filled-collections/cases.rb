# Only scalar stores to a collection that never leaves the class count.
# Read the last element after each edit, including edits through aliases.
seed = <<~'RUBY'
  class Basket
    def initialize
      @items = []
    end
    def fill
      @items << 1
      @items.push("ready")
      nil
    end
    def sample = @items.last
  end
RUBY
read = "b = Basket.new; b.fill; b.sample"
table = seed.sub("@items.last", "@items[2]").sub("[]", "{}").sub("@items << 1", "@items[1] = 1").sub('@items.push("ready")', '@items[2] = "ready"')
CASES = [
  ["two element types", seed, read, "Basket#sample"],
  ["hash stores", table, read, "Basket#sample"],
  ["attribute reader", seed.sub("def sample", "attr_reader :items; def sample"),
   "b = Basket.new; b.items << :extra; b.sample", "Basket#sample"],
  ["returned mutator", seed.sub("    nil", ""), "b = Basket.new; b.fill << :extra; b.sample", "Basket#sample"],
  ["bare return", seed.sub("    nil", "    @items"), "b = Basket.new; b.fill << :extra; b.sample", "Basket#sample"],
  ["local alias", seed.sub("    nil", "    copy = @items; copy << :extra; nil"), read, "Basket#sample"],
  ["unknown value", seed.sub("def fill", "def fill(x)").sub('@items.push("ready")', "@items.push(x)"), read.sub("b.fill", "b.fill(:extra)"), "Basket#sample"],
  ["reflective read", seed + 'class Other; def change(b) = b.instance_variable_get(:@items) << :extra; end',
   "b = Basket.new; Other.new.change(b); b.sample", "Basket#sample"],
  ["send", seed.sub("    nil", "    @items.send(:push, :extra); nil"), read, "Basket#sample"],
  ["inherited write", seed + 'class Cart < Basket; def change = @items << :extra; end',
   "b = Cart.new; b.change; b.sample", "Basket#sample"],
  ["shared through Object", seed + 'def change = @items << :extra',
   "b = Basket.new; b.send(:change); b.sample", "Basket#sample"],
  ["singleton reader", seed + <<~'RUBY', "b = Basket.new; Other.new.edit(b); b.sample", "Basket#sample"],
    class Other
      def edit(box)
        class << box
          attr_reader :items
        end
        box.items << :extra
      end
    end
  RUBY
  ["class macro", seed + <<~'RUBY', "b = Basket.new; Other.new.edit(b); b.sample", "Basket#sample"],
    class Other
      def edit(box)
        box.class.attr_reader(:items)
        box.items << :extra
      end
    end
  RUBY
  ["anonymous subclass", seed + <<~'RUBY', "Other.new.make.sample", "Basket#sample"],
    class Other
      def make
        kind = Class.new(Basket) { attr_reader :items }
        box = kind.new
        box.items << :extra
        box
      end
    end
  RUBY
  ["nested hash edit", table.sub("    nil", "    @items[2] = []; nil"), read, "Basket#sample"]
].freeze
