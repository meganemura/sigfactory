# frozen_string_literal: true

# Asks each method that RBS's core signatures say gives `self` or `instance`
# whether it does: called on an object of a subclass, is the result an object
# of that subclass, and is it the receiver? A tuple stands on the same
# promise, since the checker keeps its places through a call that gives self.
#
#   bundle exec ruby verification/places/self_returns.rb
require "rbs"
require "set"
require "stringio"
require "pathname"
require "date"
require "time"

loader = RBS::EnvironmentLoader.new
%w[date time pathname stringio].each { loader.add(library: _1, version: nil) }
builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(loader).resolve_type_names)

SAMPLES = {
  "Array" => -> { Class.new(Array).new([3, 1, 2]) }, "Hash" => -> { Class.new(Hash).new.merge!(a: 1, b: 2) }, "String" => -> { Class.new(String).new("ab c") },
  "Set" => -> { Class.new(Set).new([3, 1]) }, "Range" => -> { Class.new(Range).new(1, 3) }, "Time" => -> { Class.new(Time).at(5) }, "Date" => -> { Class.new(Date).new(2026, 1, 2) },
  "DateTime" => -> { Class.new(DateTime).new(2026, 1, 2) }, "Pathname" => -> { Class.new(Pathname).new("/a/b.c") }, "StringIO" => -> { Class.new(StringIO).new(+"ab\nc") }, "Exception" => -> { Class.new(StandardError).new("a") },
  "Struct" => -> { Struct.new(:a, :b).new(1, 2) }, "Regexp" => -> { Class.new(Regexp).new("a") }, "Proc" => -> { Class.new(Proc).new { 1 } }, "Object" => -> { Class.new.new }, "Module" => -> { Class.new(Module).new }, "Enumerator" => -> { Class.new(Enumerator).new { |y| y << 1 } },
}.freeze
ARGUMENTS = [[], [1], [0, 1], [:a], ["a"], ["a", "b"], [[1, 2]], [{ a: 1 }], [/a/, "b"], [1, 1, 1], [5.5]].freeze
BLOCKS = [nil, ->(*) { true }, ->(*) { 1 }, ->(*) {}, ->(*) { "a" }].freeze

plain = lambda do |type|
  type = type.type if type.is_a?(RBS::Types::Optional)
  type.is_a?(RBS::Types::Bases::Self) || type.is_a?(RBS::Types::Bases::Instance)
end
counts = Hash.new(0)
SAMPLES.each do |name, make|
  definition = builder.build_instance(RBS::TypeName.parse("::#{name}"))
  definition.methods.each do |method, found|
    next unless method.match?(/\A[a-z_]|\A[+\-*<|&^%]/) && found.accessibility == :public
    next if %i[exit abort sleep loop fork exec].include?(method)
    next unless found.method_types.any? { plain.(_1.type.return_type) }

    wrong = Set.new
    ran = false
    BLOCKS.each do |block|
      # Only the overloads with, or without, a block.
      types = found.method_types.select { |type| block ? type.block : type.block.nil? || !type.block.required }
      next if types.empty? || !types.all? { plain.(_1.type.return_type) }

      ARGUMENTS.each do |arguments|
        receiver = make.call
        given = arguments.map { _1.is_a?(Integer) || _1.is_a?(Symbol) || _1.is_a?(Float) ? _1 : _1.dup }
        before = receiver.class
        result = block ? receiver.public_send(method, *given, &block) : receiver.public_send(method, *given)
        next if result.nil?

        ran = true
        wrong << [arguments, block ? "block" : "no block", result.class.name || "the subclass", result.equal?(receiver) ? "itself" : "another"] unless result.is_a?(before)
      rescue StandardError, NotImplementedError
        next
      end
    end
    word = wrong.any? ? "WRONG" : ran ? "right" : "not run"
    counts[word] += 1
    puts "#{word} #{name}##{method} #{wrong.first.inspect}  from #{found.defs.first.defined_in}, #{found.alias_of ? "alias of #{found.alias_of.defs.first.member.name}" : found.method_types.first}" if word != "right"
  end
end
puts counts.map { |word, count| "#{word} #{count}" }.join(", ")
