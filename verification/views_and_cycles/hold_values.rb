# frozen_string_literal: true

# Runs the classes that random_cycles.rb wrote in random orders of their methods, and holds each variable
# and each result to the type written for it.
require "json"
require "rbs"
require "rbs/test"
require "timeout"

folder, seed = ARGV
random = Random.new(Integer(seed) + 1)
loader = RBS::EnvironmentLoader.new
loader.add(path: Pathname("#{folder}/sig"))
env = RBS::Environment.from_loader(loader).resolve_type_names
builder = RBS::DefinitionBuilder.new(env: env)
Dir["#{folder}/lib/*.rb"].sort.each { load _1 }
checker = RBS::Test::TypeCheck.new(self_class: Object, builder: builder, sample_size: nil, unchecked_classes: [])
holes = {}
typed = {}
untyped = {}
JSON.parse(File.read("#{folder}/names.json")).each do |family|
  ["", "Low", "Side"].each do |end_name|
    name = "#{family}#{end_name}"
    klass = Object.const_get(name)
    definition = builder.build_instance(RBS::TypeName.parse("::#{name}"))
    names = klass.instance_methods.select { klass.instance_method(_1).owner.name.to_s.start_with?(family) && klass.instance_method(_1).arity.zero? }
    names.each do |m|
      types = definition.methods[m]&.method_types&.map { _1.type.return_type } || []
      (types.empty? || types.any?(RBS::Types::Bases::Any) ? untyped : typed)["#{klass.instance_method(m).owner}##{m}"] = types.join(" | ")
    end
    400.times do
      one = klass.new rescue next
      ran = []
      random.rand(1..9).times do
        m = names[random.rand(names.size)]
        ran << m
        value = begin
          Timeout.timeout(2) { one.public_send(m) }
        rescue StandardError, SystemStackError
          next
        end
        types = definition.methods[m]&.method_types&.map { _1.type.return_type } || []
        key = "#{klass.instance_method(m).owner}##{m}"
        holes[key] ||= "#{types.join(" | ")} gave #{value.inspect[0, 60]} after #{name}: #{ran.join(" ")}" if types.any? && types.none? { checker.value(value, _1) }
        one.instance_variables.each do |v|
          type = definition.instance_variables[v]&.type or next
          held = one.instance_variable_get(v)
          holes["#{name}#{v}"] ||= "#{type} holds #{held.inspect[0, 60]} after #{ran.join(" ")}" unless checker.value(held, type)
        end
      end
    end
  end
end
puts "seed #{seed}: typed #{typed.size}, untyped #{untyped.size}, wrong #{holes.size}"
holes.first(8).each { |k, v| puts "  HOLE #{k}: #{v}" }
