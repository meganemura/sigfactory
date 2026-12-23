# frozen_string_literal: true

# Lists the places of Ruby's own methods that conformance.rb tries:
#   bundle exec ruby verification/library_places/candidates.rb > candidates.json
# A row is a method of a class whose objects samples.rb holds, a positional
# place, and the type that RBS declares there, with the aliases of RBS
# written out. That type is a candidate and never a premise: a row is kept
# only where every value that comes back from the real method is one of it.
#
# A call may give each number of arguments that some overload takes, and
# what an overload declares at a place is a part of the candidate there.

require "json"
require "rbs"
require_relative "samples"

loader = RBS::EnvironmentLoader.new
environment = RBS::Environment.from_loader(loader).resolve_type_names
builder = RBS::DefinitionBuilder.new(env: environment)

# A name with nothing said about what it holds, since a sample is held to
# the class alone.
open = ->(name, args) { args.empty? ? name.to_s : "#{name}[#{args.map { "untyped" }.join(", ")}]" }

# The parts of a type that a value can be held to: the type as RBS writes
# it, with the class a value is of or the methods it answers. nil where one
# part takes any value.
parts = lambda do |type|
  case type
  when RBS::Types::Optional then parts.call(type.type)&.+([{ type: "nil" }])
  when RBS::Types::Union then type.types.map(&parts).then { |all| all.any?(&:nil?) ? nil : all.flatten.uniq }
  when RBS::Types::Bases::Nil then [{ type: "nil" }]
  when RBS::Types::Bases::Bool then [{ type: "true" }, { type: "false" }]
  when RBS::Types::Literal then [{ type: type.literal.inspect, literal: type.literal.inspect }]
  when RBS::Types::ClassInstance then [{ type: open.call(type.name, type.args), class: type.name.to_s }]
  when RBS::Types::ClassSingleton then [{ type: "::Module", class: "::Module" }]
  when RBS::Types::Tuple then [{ type: "::Array[untyped]", class: "::Array" }]
  when RBS::Types::Record then [{ type: "::Hash[untyped, untyped]", class: "::Hash" }]
  when RBS::Types::Interface then [{ type: open.call(type.name, type.args), answers: builder.build_interface(type.name).methods.keys.sort }]
  when RBS::Types::Alias then parts.call(builder.expand_alias2(type.name, type.args))
  end
end

rows = []
Samples::OWNERS.each do |owner, singleton|
  name = RBS::TypeName.parse("::#{owner}")
  definition = singleton ? builder.build_singleton(name) : builder.build_instance(name)
  definition.methods.each do |method, found|
    at = found.defs.last.implemented_in.to_s
    next unless (found.public? || method == :initialize) && found.defs.last.member.location.buffer.name.to_s.include?("/core/") && Samples.tried?(owner, singleton, method, at)

    functions = found.method_types.map(&:type)
    next unless functions.all?(RBS::Types::Function)

    most = functions.map { _1.required_positionals.size + _1.optional_positionals.size + _1.trailing_positionals.size + (_1.rest_positionals ? 1 : 0) }.max.to_i
    calls = 1.upto([most, 4].min).filter_map do |count|
      fitting = functions.filter_map do |function|
        next if function.required_keywords.any?

        lead, trail = function.required_positionals, function.trailing_positionals
        extra = count - lead.size - trail.size
        next if extra.negative? || (function.rest_positionals.nil? && extra > function.optional_positionals.size)

        middle = function.optional_positionals.first(extra)
        lead + middle + Array.new(extra - middle.size) { function.rest_positionals } + trail
      end
      next if fitting.empty?

      count.times.map { |place| fitting.map { parts.call(_1.fetch(place).type) }.then { |all| all.any?(&:nil?) ? nil : all.flatten.uniq } }
    end
    rows << { owner:, singleton:, name: "#{at}#{singleton && at != "::Kernel" ? "." : "#"}#{method}", method:, calls: } unless calls.empty?
  end
end
puts JSON.pretty_generate(rows)
