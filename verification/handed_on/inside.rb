ENV.fetch("RBSLIB").split(":").each { $LOAD_PATH.unshift(_1) }
require "rbs"
types = JSON.parse(File.read(ARGV.fetch(0)))
FIT = lambda do |value, type|
  t = RBS::Types
  case type
  when t::Bases::Any, t::Bases::Top then true
  when t::Bases::Nil then value.nil?
  when t::Bases::Bool then value == true || value == false
  when t::Optional then value.nil? || FIT.(value, type.type)
  when t::Union then type.types.any? { FIT.(value, _1) }
  when t::Intersection then type.types.all? { FIT.(value, _1) }
  when t::Literal then value == type.literal
  when t::ClassInstance
    k = Object.const_get(type.name.to_s)
    next false unless k === value
    a = type.args
    next true if a.empty?
    case value
    when Array, Set then value.all? { FIT.(_1, a[0]) }
    when Hash then value.all? { |x, y| FIT.(x, a[0]) && FIT.(y, a[1]) }
    when Range then [value.begin, value.end].all? { FIT.(_1, a[0]) }
    else true
    end
  when t::Interface then true
  when t::Alias then type.name.to_s == "::bool" ? [true, false].include?(value) : true
  else raise "no reading of #{type.class} #{type}"
  end
end
parse = ->(text) { text.nil? || text =~ /\A\??untyped/ || text.start_with?("(") && text !~ /\A\(.*\)\??\z/ ? nil : RBS::Parser.parse_type(text.delete_prefix("?")) rescue nil }
P = types["places"].map(&parse)
F = types["forms"].map(&parse)
$reached = nil
$want = nil
module Spy
  NAMES = %i[create! where find_by new create exists? find rewhere not]
  NAMES.each do |name|
    define_method(name) do |*args, **more, &block|
      if $reached && $depth.zero?
        $depth += 1
        begin
          given = args + more.values + args.grep(Hash).flat_map(&:values)
          $reached << given.any? { |v| v.equal?($now) || v.eql?($now) } if false
          hit = more.values + args.grep(Hash).flat_map(&:values) + args.grep_v(Hash)
          $reached << hit.any? { |v| $want && FIT.(v, $want) } unless hit.empty?
          super(*args, **more, &block)
        ensure
          $depth -= 1
        end
      else
        super(*args, **more, &block)
      end
    end
  end
end
$depth = 0
[Customer, Order, Coupon].each { _1.singleton_class.prepend(Spy) }
Customer.create!(name: "a") if Customer.none?
values = {
  "text" => -> { +"a" }, "symbol" => -> { :pending }, "number" => -> { 7 }, "float" => -> { 1.5 }, "nil" => -> { nil }, "true" => -> { true }, "false" => -> { false },
  "texts" => -> { [+"a", +"b"] }, "symbols" => -> { %i[a b] }, "numbers" => -> { [1, 2] }, "mixed" => -> { ["a", 1, nil] }, "empty" => -> { [] }, "nested" => -> { [["a"]] },
  "set of texts" => -> { Set["a"] }, "set of numbers" => -> { Set[1] }, "range" => -> { 1..3 }, "text range" => -> { "a".."c" }, "hash" => -> { { a: 1 } }, "text hash" => -> { { "a" => "b" } },
  "customer" => -> { Customer.first! }, "relation" => -> { Customer.all }, "date" => -> { Date.new(2026, 1, 1) }, "time text" => -> { "2026-01-01" }, "object" => -> { Object.new }
}
F.each_with_index do |type, at|
  $want = P[types["place"][at]]
  values.each do |name, make|
    value = make.call
    fits = type && FIT.(value, type)
    $reached = []
    ended = false
    error = nil
    ApplicationRecord.transaction do
      begin
        Object.const_get("Case#{at}Giver").give(value)
        ended = true
      rescue Exception => e
        error = e.class.name
      end
      raise ActiveRecord::Rollback
    end
    puts "ROW #{JSON.generate({ at:, value: name, fits:, ended:, reached: $reached, error: })}"
  end
end
