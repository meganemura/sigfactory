# frozen_string_literal: true

require "rbs"
require "json"

# Core library evidence only. Caller supplies an independently checked
# all-Integer positional domain and the candidate result from the checker.
module RangeOverloads
  def self.integer?(type)
    case type
    when RBS::Types::Union
      type.types.any? { |member| integer?(member) }
    when RBS::Types::ClassInstance
      type.args.empty? && %w[::Integer ::Numeric].include?(type.name.to_s)
    else
      false
    end
  end

  def self.alternative(method)
    f = method.type
    raise "unsupported shape" unless f.is_a?(RBS::Types::Function) && method.type_params.empty? &&
      !method.block && !f.rest_positionals && f.trailing_positionals.empty? &&
      f.required_keywords.empty? && f.optional_keywords.empty? && !f.rest_keywords

    { req: f.required_positionals.map { |arg| integer?(arg.type) },
      opt: f.optional_positionals.map { |arg| integer?(arg.type) },
      result: f.return_type.to_s }
  end

  def self.core(owner, name)
    env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
    definition = RBS::DefinitionBuilder.new(env: env).build_singleton(RBS::TypeName.parse(owner))
    definition.methods.fetch(name.to_sym).method_types.map { |method| alternative(method) }
  end
end

if $PROGRAM_NAME == __FILE__
  owner, name, count, target = ARGV
  raise "expected nominal target" unless /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(target.to_s)

  puts JSON.generate(alts: RangeOverloads.core(owner, name), count: Integer(count), target: target)
end
