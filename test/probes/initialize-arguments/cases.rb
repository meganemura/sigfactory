# A call with unrelated keywords cannot construct the crate. Indirect
# calls in another class can still supply a size the direct call never did.
seed = <<~'RUBY'
  class Crate
    def initialize(label:, size:)
      @size = size
    end
    attr_reader :size
  end
  class Factory
    def known = Crate.new(label: "box", size: 3)
    def loose(klass) = klass.new(key: 1)
  end
RUBY

CASES = [
  ["unrelated keyword", seed, "Factory.new.known.size", "Crate#size"],
  ["inherited constructor", seed + <<~'RUBY', "Parcel.new.size", "Crate#size"],
    class Parcel < Crate
      def self.new = super(label: "box", size: "wide")
    end
  RUBY
  ["keyword spread", seed + <<~'RUBY', 'Other.new.make(Crate, { label: "bag", size: "wide" }).size', "Crate#size"],
    class Other
      def make(k, options) = k.new(**options)
    end
  RUBY
  *[
    ["literal send", 'Crate.send(:new, label: 1, size: "wide")'],
    ["public send", 'Crate.public_send("new", label: 1, size: "wide")'],
    ["computed name", 'Crate.__send__(["n","ew"].join, label: 1, size: "wide")'],
    ["nested send", 'Crate.send(:send, ["n","ew"].join, label: 1, size: "wide")'],
    ["method object", 'Crate.method(:new).call(label: 1, size: "wide")'],
    ["allocation", "Crate.allocate"],
    ["revival", 'Marshal.load(Marshal.dump(Factory.new.known))']
  ].map do |name, call|
    [name, seed + "class Other\n  def make = #{call}\nend\n", "Other.new.make.size", "Crate#size"]
  end
].freeze
