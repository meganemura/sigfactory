# frozen_string_literal: true

# Execute only this local Shop witness. Never eval measured inputs.
require_relative "measure"
source = <<~SHOP
  class Shop
    def label(x)
      return "missing" unless x
      name = "sale"
      name
    end
    def choice(x) = x && 1
    def default = nil || "label"
    def guard(x)
      if String === x
        x
      end
    end
    def width = "sale".length
    def block = [1].map { break 3 }
    def ensure_exit
      1
    ensure
      return "later"
    end
    def copy(x) = x
    def invoke = copy(5)
    def assign(obj) = (obj.price = 12)
    class Item
    end
    def item = Item.new
    def missing = external_method
    def cycle = cycle
  end
SHOP
eval(source)
shop = Shop.new
writer = Object.new
def writer.price=(_x)
  nil
end
uri = Library.new([RBS::Repository::DEFAULT_STDLIB_ROOT.join("uri")])
raise unless uri.lookup("::URI", true, :parse, {}).first.include?("URI::File")
lib = Library.for(".")
[false, true].each do |rich|
  flow = Flow.new.prepare(source, rich)
  [nil, lib].each do |library|
    flow.solve(library)
    fetch = ->(name) { flow.answers["m:::Shop##{name}"] }
    raise unless !!fetch.call(:width) == !!library
    raise unless fetch.call(:item) == Set["Shop::Item"]
    raise unless !!fetch.call(:label) == rich
    raise unless !!fetch.call(:invoke) == rich
    %i[cycle block ensure_exit missing].each { raise if fetch.call(_1) }
    { label: [[false], [true]], choice: [[false], [true], [nil]], default: [[]],
      guard: [["s"], [nil]], width: [[]], invoke: [[]], assign: [[writer]] }.each do |name, calls|
      next unless (types = fetch.call(name))
      calls.each do |args|
        v = shop.public_send(name, *args)
        tag = [nil, true, false].include?(v) ? v.inspect : v.class.name
        raise "#{name} #{types} missed #{tag}" unless types.include?(tag)
      end
    end
  end
end
puts "Shop checks passed"
