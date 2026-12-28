# frozen_string_literal: true

require_relative "graph"
require_relative "signatures"

source = File.join(__dir__, "Example.lean")
decls = LeanToRuby.extract(source, %w[Shop.remaining Shop.perBox Shop.label Shop.Not Shop.left Shop.basket Shop.count])
layouts = [["Shop.Array", [["Shop.Array.mk", ["Initialize"], [["Nat"]]]]]]
graph = LeanToRuby::Graph.new("Shop", layouts, decls)
ruby = graph.generate("Inventory")
raise "shadowed signature" unless graph.signatures("Inventory").include?("-> ::Array[::Integer]")
Dir.mktmpdir do |dir|
  path = File.join(dir, "inventory.rb")
  File.write(path, ruby)
  $LOAD_PATH.unshift(dir)
  begin
    require "inventory"
  ensure
    $LOAD_PATH.delete(dir)
  end
end

answers = LeanToRuby.run("lean", "--run", source).lines(chomp: true)
raise "constructor overwritten" unless Inventory.count(Inventory::Array.new(7)) == Integer(answers.pop)
raise "field signature" unless graph.signatures("Inventory").include?("attr_reader field_initialize: ::Integer")
raise "shadowed empty list" unless Inventory.basket == [] && Inventory.basket.inspect == answers.pop
raise "keyword call" unless Inventory.left(7) == Integer(answers.pop)
labels = answers.pop(2)
raise "missing samples" unless answers.length == 16
answers.each do |line|
  stock, amount, remaining, per_box = line.split.map { Integer(_1) }
  raise line unless Inventory.remaining(stock, amount) == remaining
  raise line unless Inventory.per_box(stock, amount) == per_box
end
raise "labels" unless [Inventory.label(false), Inventory.label(true)] == labels

begin
  LeanToRuby::Graph.new("Shop", [], [["bad", [], ["unsupported"]]]).generate("Broken")
  raise "unsupported instruction accepted"
rescue LeanToRuby::Unsupported
  puts "37 matches and one expected rejection"
end

# Two missing arguments used to shadow the supplied arg_1.
partial = [
  ["Shop.first", [[1, "x"], [2, "y"], [3, "z"]], ["return", 1]],
  ["Shop.bind", [[4, "arg"]], ["let", 5, "closure", ["call", "Shop.first", [4]], ["return", 5]]]
]
source = LeanToRuby::Graph.new("Shop", [], partial).generate("Capture")
scope = Module.new
scope.module_eval(source)
raise "partial application captured a local" unless scope::Capture.bind(9).call(1, 2) == 9

%w[Not Return Yield Next Super Defined].each do |name|
  decls = [
    ["Shop.#{name}", [[1, "x"]], ["return", 1]],
    ["Shop.label", [[2, "n"]], ["let", 3, "v", ["call", "Shop.#{name}", [2]], ["return", 3]]]
  ]
  scope = Module.new
  scope.module_eval(LeanToRuby::Graph.new("Shop", [], decls).generate("Keyword"))
  raise "misparsed #{name}" unless scope::Keyword.label(7) == 7
end

begin
  LeanToRuby::Graph.new("Shop", [], [["Shop.singletonMethodAdded", [], ["return", 1]]])
  raise "runtime hook accepted"
rescue LeanToRuby::Unsupported
  puts "rejected runtime hook"
end

begin
  LeanToRuby.extract(File.join(__dir__, "Example.lean"), ["Shop.save"])
  raise "partial local application accepted"
rescue LeanToRuby::Unsupported => error
  raise unless error.message.include?("unsupported function-valued local application")
end

(1..9).each do |index|
  begin
    LeanToRuby::Graph.new("Shop", [], [["Shop._#{index}", [], ["return", 1]]])
    raise "numbered parameter accepted"
  rescue LeanToRuby::Unsupported
    next
  end
end

decls = LeanToRuby.extract(File.join(__dir__, "Example.lean"), ["Shop.first"])
generic = LeanToRuby::Graph.new("Shop", [], decls)
signature = generic.signatures("Generic")
raise signature unless signature.include?("option[^(::Integer) -> T1]")
scope = Module.new
scope.module_eval(generic.generate("Generic"))
raise "wrong generic result" unless scope::Generic.first(nil, nil, 7, "red").value.call(0) == "red"

begin
  LeanToRuby.extract(File.join(__dir__, "Example.lean"), %w[Shop.keep Shop.saved])
  raise "polymorphic partial application accepted"
rescue LeanToRuby::Unsupported => error
  raise unless error.message.include?("unsupported function-valued local application")
end

decls = LeanToRuby.extract(File.join(__dir__, "Example.lean"), %w[Shop.pack Shop.packed])
begin
  LeanToRuby::Graph.new("Shop", [], decls).generate("Packed")
  raise "function type argument accepted"
rescue LeanToRuby::Unsupported => error
  raise unless error.message == "function type argument"
end

%w[BEGIN END].each do |name|
  graph = LeanToRuby::Graph.new("Shop", [], [])
  [-> { graph.generate(name) }, -> { graph.signatures(name) },
   -> { LeanToRuby::Graph.new("Shop", [["Shop.#{name}", [["Shop.#{name}.mk", [], []]]]], []) }].each do |attempt|
    begin
      attempt.call
      raise "reserved constant accepted"
    rescue LeanToRuby::Unsupported
      next
    end
  end
end
