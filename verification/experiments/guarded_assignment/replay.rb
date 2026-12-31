# frozen_string_literal: true

class Shop
  def initialize(seed)
    @slot = seed unless seed == :absent
  end

  def fill = @slot ||= yield
  def fill_inner = (@slot || (@slot = yield))
  def fill_outer = (@slot = @slot || yield)
  def keep = @slot &&= yield
  def keep_inner = (@slot && (@slot = yield))
  def keep_outer = (@slot = @slot && yield)

  def observe(method, action, value)
    calls = 0
    result = begin
      public_send(method) do
        calls += 1
        case action
        when :fail then raise ArgumentError
        when :freeze then freeze
        when :replace then @slot = 9
        when :escape then break :early
        end
        value
      end
    rescue FrozenError, ArgumentError => e
      e.class
    end
    [result, calls, instance_variable_defined?(:@slot), @slot, frozen?]
  end
end

seeds = [:absent, nil, false, true, 0, "pear"]
plans = seeds.product([true, false], %i[fill keep], %i[plain fail freeze replace escape], seeds.drop(1))
differences = Hash.new(0)
plans.each do |seed, frozen, op, action, value|
  original, inner, outer = [op, :"#{op}_inner", :"#{op}_outer"].map do |method|
    shop = Shop.new(seed)
    shop.freeze if frozen
    shop.observe(method, action, value)
  end
  raise [seed, frozen, op, action, value].inspect unless original == inner
  next if original == outer

  raise unless original[1].zero?
  differences[frozen ? :frozen : :created] += 1
end
raise unless differences == { frozen: 150, created: 25 }
p [plans.size, differences]

raise unless defined?(@x ||= 7) == "assignment"
raise unless defined?(@x || (@x = 7)) == "expression"
raise unless (false && @x ||= 7) == false
raise if instance_variable_defined?(:@x)
raise unless (false && @x || (@x = 7)) == 7 && @x == 7
