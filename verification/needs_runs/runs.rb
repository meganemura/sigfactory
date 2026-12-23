# frozen_string_literal: true

# What `Needs` reads from a body, beside what a run of the body does. It
# makes small bodies from Ruby's syntax, asks Needs what each surely asks of
# its parameter `x`, and runs the body many times with a value that records
# the calls on it. Two claims are tested:
#
#   need   a run that ends without an exception has asked for every need
#   first  a need marked first comes before any call on something else
#
#   SIGFACTORY=<checkout> ruby verification/needs_runs/runs.rb [BODIES] [SEED]
#
# It prints the shortest body of each kind that breaks a claim. A kind is
# the set of node types in the body, so one fault may print a few times.
# KNOWN=flip_flop_node,... leaves out the bodies that hold a type.
# ONCE=1 also writes blocks that run once before their call returns (tap,
# then, synchronize, transaction) and, in a transaction, a raise of Rollback,
# for a checkout whose Needs takes `once:`.
$LOAD_PATH.unshift(File.join(ENV.fetch("SIGFACTORY", File.join(__dir__, "../..")), "lib"))
require "prism"
require "set"
require "timeout"
require "monitor"
require "sigfactory/needs"

NAMES = %w[a b].freeze
ONCE = ENV["ONCE"] == "1"
LOCK = Monitor.new
module ActiveRecord
  class Rollback < StandardError; end
end

# The run's record: the calls on the parameter, and whether another call
# came first. The choices come from a list, so a run can be made again.
module Tape
  # No rescue of a body takes it.
  class TooLong < Exception; end # rubocop:disable Lint/InheritException

  class << self
    attr_accessor :rng, :asked, :first, :other, :steps

    def start(seed)
      self.rng = Random.new(seed)
      self.asked = Set.new
      self.first = Set.new
      self.other = false
      self.steps = 0
    end

    def ask(name)
      first << name if !other && !asked.include?(name)
      asked << name
      step
    end

    def note
      self.other = true
      step
    end

    def step
      self.steps += 1
      raise TooLong if steps > 60
    end

    # What a call gives: something, or nothing. It is false where the
    # parameter is nil, and nil where it is false, so that no other value
    # of the run is taken for the parameter.
    def pick = rng.rand(2).zero? ? 7 : NOTHING_ELSE.fetch(reading)
    attr_accessor :reading
  end
  NOTHING_ELSE = { value: nil, null: false, falsy: nil }.freeze
end

# The methods that the parameter answers, for each value it may be.
module Asked
  define_method(:a) { |*| Tape.ask("a") && Tape.pick }
  define_method(:b) { |*| Tape.ask("b") && Tape.pick }
  define_method(:a=) { |*| Tape.ask("a=") }
  define_method(:[]) { |*| Tape.ask("[]") && Tape.pick }
  define_method(:[]=) { |*| Tape.ask("[]=") }
  define_method(:+) { |*| Tape.ask("+") && Tape.pick }
end
class Value
  include Asked
  def to_s = "7"
end
class NilClass
  include Asked
end
class FalseClass
  include Asked
end
GIVEN = { value: Value.new, null: nil, falsy: false }.freeze

# An object beside the parameter: it answers the same names and more, and
# none of its calls is one on the parameter.
class Other
  %i[a b push [] []= a= + === to_s to_a to_hash to_proc <=> call].each { |name| define_method(name) { |*| Tape.note && Tape.pick } }
end
OTHER = Other.new

# Makes a body. Each rule is a way to write a statement or a value; the
# depth bounds how far one holds another.
class Maker
  def initialize(rng) = @rng = rng

  def body(depth) = Array.new(1 + @rng.rand(3)) { statement(depth, []) }.join("\n")

  def one(list) = list[@rng.rand(list.size)]
  def name = one(%w[x x x y])
  def ask = one(%w[a b])

  # What an expression may be. inside says which jumps have a target.
  def value(depth, inside)
    return one(["x", "x.a", "x.b", "y", "pick", "nil", "true", "7", "x&.a", "@i", "other"] + (ONCE && inside.include?("transaction") ? ["(raise ActiveRecord::Rollback if pick)"] * 3 : [])) if depth <= 0

    e = -> { value(depth - 1, inside) }
    s = -> { statement(depth - 1, inside) }
    case @rng.rand(ONCE ? 76 : 64)
    when 0..5 then "x.#{ask}"
    when 6 then "x.#{ask}(#{e.()})"
    when 7 then "x&.#{ask}(#{e.()})"
    when 8 then "(#{e.()} && #{e.()})"
    when 9 then "(#{e.()} || #{e.()})"
    when 10 then "(#{e.()} ? #{e.()} : #{e.()})"
    when 11 then "(#{e.()} rescue #{e.()})"
    when 12 then "!#{e.()}"
    when 13 then "\"\#{#{e.()}}\""
    when 14 then "[#{e.()}, #{e.()}]"
    when 15 then "{ k: #{e.()} }"
    when 16 then "(#{s.()}; #{e.()})"
    when 17 then "other.push(#{e.()})"
    when 18 then "maybe&.push(#{e.()})"
    when 19 then "(y = #{e.()})"
    when 20 then "(x = #{e.()})"
    when 21 then "(y ||= #{e.()})"
    when 22 then "(y &&= #{e.()})"
    when 23 then "(x ||= #{e.()})"
    when 24 then "(x &&= #{e.()})"
    when 25 then "(@i = #{e.()})"
    when 26 then "x[#{e.()}]"
    when 27 then "(x[#{e.()}] #{one(["=", "+=", "||=", "&&="])} #{e.()})"
    when 28 then "(x#{one([".", "&."])}a #{one(["=", "+=", "||=", "&&="])} #{e.()})"
    when 29 then "(other#{one([".a", "[0]"])} #{one(["=", "+=", "||=", "&&="])} #{e.()})"
    when 30 then "(maybe&.a #{one(["=", "||="])} #{e.()})"
    when 31 then "times { #{jumping(depth - 1, inside, "block")} }"
    when 32 then "-> { #{jumping(depth - 1, kept(inside), "lambda")} }#{one(["", ".call"])}"
    when 33 then "defined?(#{e.()})"
    when 34 then "(y += #{e.()} rescue 0)"
    when 35 then "((y, z = #{e.()}, #{e.()}); #{one(%w[y z x])})"
    when 36 then "((x, y = #{e.()}, #{e.()}); #{one(%w[x y])})"
    when 37 then "(#{e.()} in #{pattern(depth - 1)})"
    when 38 then "x.nil?"
    when 39 then "(not #{e.()})"
    when 40 then "hand(#{e.()})"
    when 41 then "hand(#{e.()}, #{e.()})"
    when 42 then "(yield #{e.()})"
    when 43 then "x.a(&#{one(["nil", "maybe_block", ":a"])})"
    when 44 then "[#{one(["*pair", "x.a", "*[#{e.()}]"])}]"
    when 45 then "/\#{#{e.()}}/#{one(["", "o"])}"
    when 46 then "(@l = -> { #{jumping(depth - 1, kept(inside), "lambda")} })"
    when 47, 48 then "@l&.call"
    when 49 then "(/(?<#{one(%w[x y])}>7)/ =~ #{e.()})"
    when 50 then "((x, y), z = [#{e.()}, 7], #{e.()})"
    when 51 then "(*#{one(%w[x y])}, z = #{e.()}, 7)"
    when 52 then "[7].each { |#{one(["x", "z", "z; x", "z = x.a"])}| #{jumping(depth - 1, inside, "block")} }"
    when 53 then "[7].each { #{one(%w[_1 it])}; #{jumping(depth - 1, inside, "block")} }"
    when 54 then one(["super(#{e.()})", "super"])
    when 55 then "(@i += #{e.()} rescue 0)"
    when 56 then one(["{ x: }", "{ **@i }", "{ **{ k: #{e.()} } }", "[*@i]", "(@i..#{e.()})", "\"\#@i\"", "(\"\" \"\#@i\")"])
    when 57 then "times(&#{one(["@i", "@l", "x", "nil"])})"
    when 58 then "(other.a, other[#{e.()}] = #{e.()}, 7)"
    when 59 then "other.push(#{e.()}, k: #{e.()}, **{ j: #{e.()} })"
    when 60 then "(x.a, y = #{e.()}, 7)"
    when 61 then "(class << self; other; end)"
    when 62 then "(y = x)"
    when 64..66 then "7.#{one(%w[tap then])} { #{one(["", "", "|x| ", "|z| "])}#{jumping(depth - 1, inside, "block")} }"
    when 67, 68 then "LOCK.synchronize { #{jumping(depth - 1, inside, "block")} }"
    when 69..75
      within = inside + ["transaction"]
      ways = ["7.tap { UNDO }", "LOCK.synchronize { UNDO }", "7.then { |z| UNDO }", "times { UNDO }", "-> { UNDO }.call", "@l = -> { UNDO }", "transaction { UNDO }", "(UNDO rescue 7)", "UNDO", e.(), jumping(depth - 1, within, "block")]
      "transaction { #{one(["", "", "|x| "])}#{one(ways).sub("UNDO", "raise ActiveRecord::Rollback#{one(["", " if pick", " if #{e.()}"])}")}; #{jumping(depth - 1, within, "block")} }"
    else "x.a { #{jumping(depth - 1, inside, "block")} }"
    end
  end

  # A lambda has no jump target around it, but its text stands in the
  # transaction.
  def kept(inside) = (inside & ["transaction"]) + ["lambda"]

  def pattern(depth)
    one(["Integer", "nil", "y", "[y]", "Integer => y", "7 | nil", "_ if #{value(depth, [])}", "^y"])
  end

  # A body in a loop or a block, where next and break have a target.
  def jumping(depth, inside, kind) = "Tape.step; #{statement(depth, inside + [kind])}"

  def statement(depth, inside)
    return value(0, inside) if depth <= 0

    e = -> { value(depth - 1, inside) }
    s = -> { statement(depth - 1, inside) }
    case @rng.rand(37)
    when 0..5 then value(depth, inside)
    when 6 then "if #{e.()}\n#{s.()}\nend"
    when 7 then "if #{e.()}\n#{s.()}\nelse\n#{s.()}\nend"
    when 8 then "unless #{e.()}\n#{s.()}\nelse\n#{s.()}\nend"
    when 9 then "if #{e.()} then #{s.()}\nelsif #{e.()} then #{s.()}\nend"
    when 10, 11 then "return #{e.()}#{one([" if #{e.()}", " unless #{e.()}", ""])}"
    when 12 then "while #{one(["pick", e.()])}\n#{jumping(depth - 1, inside, "loop")}\nend"
    when 13 then "until #{one(["pick", e.()])}\n#{jumping(depth - 1, inside, "loop")}\nend"
    when 14 then "begin\n#{jumping(depth - 1, inside, "loop")}\nend while #{e.()}"
    when 15 then "for #{one(%w[z y x @i])} in [#{e.()}, 7]\n#{jumping(depth - 1, inside, "loop")}\nend"
    when 16 then "begin\n#{s.()}\nrescue#{one(["", " => y", " => x", " ArgumentError, #{one(%w[StandardError])}"])}\n#{s.()}\nend"
    when 17 then "begin\n#{s.()}\nrescue\n#{s.()}\nelse\n#{s.()}\nend"
    when 18 then "begin\n#{s.()}\nensure\n#{s.()}\nend"
    when 19 then "begin\n#{s.()}\nrescue\n#{s.()}\nensure\n#{s.()}\nend"
    when 20 then "case #{e.()}\nwhen #{e.()} then #{s.()}\nwhen #{e.()}, #{e.()} then #{s.()}\nelse #{s.()}\nend"
    when 21 then "case #{e.()}\nwhen #{e.()} then #{s.()}\nend"
    when 22 then "case\nwhen #{e.()} then #{s.()}\nwhen #{e.()} then #{s.()}\nend"
    when 23 then "case #{e.()}\nin #{pattern(0)} then #{s.()}\nin _ then #{s.()}\nend"
    when 24 then "case #{e.()}\nin #{pattern(0)} then #{s.()}\nend"
    when 25 then one(["raise \"no\"", "throw :out", "raise(\"no\") if #{one(["y", "@i", e.()])}", "stop"])
    when 26 then jump(inside)
    when 27 then "#{jump(inside)} if #{e.()}"
    when 28 then "#{one(%w[@j $j @@j J])} #{one(["||=", "&&="])} #{e.()}".then { _1.start_with?("J") ? "@k ||= #{e.()}" : _1 }
    when 29 then "#{e.()} => #{pattern(0)}"
    when 30 then "pick if (#{e.()})..(#{e.()})"
    when 31 then "loop { #{jumping(depth - 1, inside, "block")}; break }"
    when 32 then "x, y = y, x"
    when 33 then "begin\n#{s.()}\nrescue\nTape.step; #{one(["retry", "retry if #{e.()}"])}\nend"
    when 34 then "case #{e.()}\nin #{one(["{ k: }", "[*, 7 => y, *]", "{ k: x }", "8 | ^(#{e.()})", "[x, *]"])} then #{s.()}\nelse #{s.()}\nend"
    when 35 then "if /#{"\#{#{e.()}}"}/ then #{s.()}\nend"
    else "#{e.()}\n#{s.()}"
    end
  end

  def jump(inside)
    return "x.a" if inside.empty?

    one(["next", "break", "next #{value(0, [])}", "break #{value(0, [])}", "(Tape.step; redo if pick)"].reject { inside.last == "lambda" && _1.match?(/\Abreak|redo/) })
  end
end

# The object whose method the body is.
class Above
  def go(*) = Tape.note && Tape.pick
end
class Host < Above
  @@j = nil
  def other = Tape.note && OTHER
  def maybe = Tape.note && [OTHER, nil][Tape.rng.rand(2)]
  def maybe_block = Tape.note && [proc { |*| Tape.pick }, nil][Tape.rng.rand(2)]
  def pair = Tape.note && [1, 2]
  def pick = Tape.note && Tape.pick
  def stop = Tape.note && raise("stopped")

  # As Active Record's: it takes a Rollback and goes on after the block.
  def transaction
    Tape.note
    yield 7
  rescue ActiveRecord::Rollback
    nil
  end

  # Runs its block no time, once, or twice.
  def times
    Tape.note
    Tape.rng.rand(3).times { yield }
    Tape.pick
  end
end

bodies = Integer(ARGV.fetch(0, "20000"))
seed = Integer(ARGV.fetch(1, "1"))
rng = Random.new(seed)
maker = Maker.new(rng)
$VERBOSE = nil
found = {}
# Node types whose fault is known, left out to see what is behind them.
KNOWN = ENV.fetch("KNOWN", "").split(",").map(&:to_sym)
needed = Hash.new(0)
read = 0
kinds = lambda do |node|
  types = Set.new
  queue = [node]
  while (current = queue.pop)
    types << current.type
    # A Rollback whose nearest block is not the transaction's.
    if current.is_a?(Prism::CallNode) && (block = current.block).is_a?(Prism::BlockNode) && current.name != :transaction && block.slice.include?("Rollback")
      types << :rollback_in_a_block
    end
    types << :rollback_in_a_lambda if current.is_a?(Prism::LambdaNode) && current.slice.include?("Rollback")
    types << :raise if current.is_a?(Prism::CallNode) && current.name == :raise
    types << :once if current.is_a?(Prism::InterpolatedRegularExpressionNode) && current.once?
    types << :do_while if (current.is_a?(Prism::WhileNode) || current.is_a?(Prism::UntilNode)) && current.begin_modifier?
    queue.concat(current.compact_child_nodes)
  end
  types - %i[program_node statements_node def_node parameters_node required_parameter_node arguments_node class_node constant_read_node parentheses_node integer_node]
end

# A throw in a method that the body calls ends the body too, and Needs says so
# by "first" alone, so the method that the body calls has none.
bodies.times do |index|
  text = maker.body(1 + (index % 3))
  handed = "def hand(p, q = 7)\n#{maker.body(1).gsub(/\bx\b/, "p").gsub(/\bhand\(/, "[].push(").gsub(/\byield /, "pick; ").gsub(/\bthrow :out/, "stop")}\nend"
  source = "class Host\ndef go(x)\ny = 7\n#{text}\nend\n#{handed}\nend"
  parsed = Prism.parse(source)
  next unless parsed.success?

  begin
    # The compiler of CRuby 3.4 refuses some of them, and says so at length.
    Host.class_eval(source.delete_prefix("class Host\n").delete_suffix("\nend"), "body.rb")
  rescue SyntaxError
    next
  end
  begin
    once = ONCE ? { once: ->(_, call) { %i[tap then synchronize transaction].include?(call.name) } } : {}
    needs = Sigfactory::Needs.new({ "a.rb" => source }, ->(_, call) { call.receiver.nil? && call.name == :hand ? ["::Host#hand"] : [] }, **once).of("::Host#go", 0)
  rescue StandardError => e
    found["stopped: #{e.class} #{e.message[0, 60]}"] ||= [text, "Needs raised"]
    next
  end
  read += 1
  of_body = kinds.call(parsed.value.statements.body[0].body.body[0].body)
  of_body |= kinds.call(parsed.value.statements.body[0].body.body[1].body) if text.include?("hand(")
  GIVEN.each do |reading, given|
    names = needs.fetch(reading).select { |name, _| %w[a b a= [] []= +].include?(name) }
    next if names.empty?

    needed[reading] += 1
    24.times do |turn|
      Tape.reading = reading
      Tape.start((index * 100) + turn)
      host = Host.new
      host.instance_variable_set(:@i, Tape.rng.rand(2).zero? ? 7 : OTHER)
      host.instance_variable_set(:@j, Tape.pick)
      $j = Tape.pick
      Host.class_variable_set(:@@j, Tape.pick)
      ended = true
      catch(:out) do
        host.go(given) { |*| Tape.note && Tape.pick }
      rescue StandardError, NoMatchingPatternError
        ended = false
      rescue Tape::TooLong, SystemStackError
        ended = nil
      end
      next if ended.nil?

      missed = ended ? names.keys.reject { Tape.asked.include?(_1) } : []
      early = names.select { |name, first| first && Tape.asked.include?(name) && !Tape.first.include?(name) }.keys
      # A run that something else ended ahead of a need marked first.
      cut = !ended ? names.select { |name, first| first && !Tape.asked.include?(name) }.keys : []
      [["need", missed], ["first", early | cut]].each do |claim, broken|
        next if broken.empty?

        next if KNOWN.any? { |type| of_body.include?(type) }

        key = [claim, of_body]
        said = "#{claim} #{broken.join(", ")} for #{reading}"
        whole = text.include?("hand(") ? "#{text}\n#{handed}" : text
        found[key] = [whole, said] if !found.key?(key) || found[key][0].length > whole.length
      end
    end
  end
end

puts "#{read} bodies read, with a need for a value #{needed[:value]}, for nil #{needed[:null]}, for false #{needed[:falsy]}"
shortest = found.sort_by { |_, (text, _)| text.length }
puts "#{shortest.size} kinds break a claim"
shortest.first(Integer(ENV.fetch("SHOW", "25"))).each { |_, (text, said)| puts "--- #{said}", text }
