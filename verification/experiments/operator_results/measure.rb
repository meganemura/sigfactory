# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# All expressions below come from a fixed grammar of operators and literals.
INTEGERS = %w[+ - * / % << >> | & ^].freeze
LOGICAL = %w[| & ^].freeze
CASES = ((INTEGERS + ["**"]).product([-2, 0, 1, 2], [-1, 0, 2]) +
         LOGICAL.product([nil, :absent, true, false], [7, nil, false]) +
         [["**", -2, 0.5], ["+", 0.5, 2], ["*", "pear", 2], ["<<", "pear", 65]]).freeze

def source(expand)
  methods = CASES.each_with_index.map do |(op, seed, rhs), i|
    <<~SRC
      def read#{i}
        @x#{i}
      end
      def update#{i}
        #{seed == :absent ? "" : "@x#{i} = #{seed.inspect}"}
        @x#{i} #{expand ? "= @x#{i} #{op}" : "#{op}="} #{rhs.inspect}
      end
    SRC
  end
  "class Shop\n#{methods.join}end\n"
end

# Candidate result kinds for successful built-in calls in this grammar.
def candidate(op, left, right)
  return :int if INTEGERS.include?(op) && Integer === left && Integer === right
  return :bool if LOGICAL.include?(op) && [nil, true, false].include?(left)

  nil
end

def compare(types, kind)
  return :unknown unless types

  types.include?(kind) ? :covered : :missed
end

# Only the explicit spelling has the operator call as the write's RHS.
def contracts(text)
  sites = {}
  text.each_line.with_index(1) do |line, number|
    match = line.match(/(@x(\d+)) = @x/) or next
    op, seed, rhs = CASES.fetch(match[2].to_i)
    kind = candidate(op, seed == :absent ? nil : seed, rhs)
    sites["#{number}:#{match[1]}"] = kind.to_s if kind
  end
  sites
end

def measure(expand, assume: false)

  text = source(expand)
  gamma = assume ? ["H_checker_site"] : []
  sites = assume ? contracts(text) : {}
  translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma, site_types: sites)

  program = translator.translate(text)
  checker = Sigfactory::Semantics::IvarChecker.new
  writes = checker.check_program_lean(program, hypotheses: gamma)
  reads = checker.check_results_lean(program, translator: translator, hypotheses: gamma)
  scope = Module.new
  scope.module_eval(text)
  kinds = { Integer => :int, TrueClass => :bool, FalseClass => :bool, Float => :float, String => :str }
  counts = Hash.new(0)
  outcomes = CASES.each_with_index.map do |(op, seed, rhs), i|
    shop = scope.const_get(:Shop).new
    begin
      result = shop.public_send("update#{i}")
    rescue ZeroDivisionError
      counts[:raised] += 1
      next :raised
    end
    observed = shop.public_send("read#{i}")
    raise unless result.equal?(observed)

    kind = kinds.fetch(observed.class) { observed.class.name.to_sym }
    field = writes.fetch(["Shop", "@x#{i}"]).types
    reader = reads.fetch(["Shop", "read#{i}"])
    counts[[:field, compare(field, kind)]] += 1
    counts[[:reader, compare(reader, kind)]] += 1
    counts[[:miss, op, kind]] += 1 if compare(reader, kind) == :missed
    predicted = candidate(op, seed == :absent ? nil : seed, rhs)
    raise if predicted && predicted != kind

    counts[predicted ? :candidate : :deferred] += 1
    counts[[:comparison, compare(reader, kind), predicted ? :accepted : :deferred]] += 1
    [observed.class, observed]
  end
  puts "Assuming #{sites.size} operator result contracts" if assume
  puts expand ? "Explicit operator calls" : "Compound assignments"
  p counts
  outcomes
end

baseline = measure(false)
raise unless baseline == measure(true)
raise unless baseline == measure(true, assume: true)

# A custom dispatch can produce a value unrelated to either input.
class Credit
  def +(_amount) = "receipt"
end

credit = Credit.new
credit += 1
raise unless credit == "receipt"

# The left operand is captured before the right operand runs.
class Order
  def total
    @amount = 2
    @amount += begin
      @amount = 10
      1
    end
  end
end

raise unless Order.new.total == 3
