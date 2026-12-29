# frozen_string_literal: true

require_relative "pilot"
require "tmpdir"

def inventory(text)
  parsed = Prism.parse(text)
  raise "invalid fixture" unless parsed.success?

  inv = Inventory.new
  inv.scan(parsed.value)
  inv
end

shop = <<~RUBY
  module Market
    class Shop
      def add(items)
        @count = nil
        @count = items.length
        @open = true
      end
    end
  end
RUBY

rows = inventory(shop).rows
raise unless rows.map(&:owner).uniq == ["Market::Shop"]
raise unless rows.map(&:name) == %i[@count @open]
raise unless rows.flat_map(&:sites) == [:length]

# A second owner or an actual competing write keeps the field out.
[
  "class Other; def set; @count = 0; end; end",
  "class Shop; attr_writer :count; end",
  "class Shop; def set; @count ||= 1; end; end",
  "class Shop; def set; instance_variable_set(:@count, 1); end; end",
  "class Shop; def length = false; end"
].each do |other|
  raise unless inventory(shop + other).rows.map(&:name) == [:@open]
end

raise unless inventory("class Shop; def set(x); @a = x&.length; end; end").rows.empty?
raise unless inventory("class Shop; def set; @a = 1; @a = false; end; end").rows.empty?
Dir.mktmpdir do |dir|
  path = File.join(dir, "shop.rbs")
  raise unless FieldEvidence.new(rows).write_rbs(path, rows) == 2
  raise unless File.read(path).include?("@count: ::Integer?")
end

# Source checks do not settle dynamic writers. Keep this premise visible.
class Shop
  def set = @count = 1
  def change(field) = instance_variable_set(field, "other")
  def count = @count
end

shop_instance = Shop.new
raise unless shop_instance.count.nil?
shop_instance.set
shop_instance.change(:@count)
raise unless shop_instance.count == "other"

# A library can mutably reach self even if no writer occurs in the app.
module Stock
  def self.refresh(shop) = shop.instance_variable_set(:@count, false)
end

Stock.refresh(shop_instance)
raise unless shop_instance.count == false
raise unless (1..).size.is_a?(Float)
puts "Shop checks and three counterexamples passed"
