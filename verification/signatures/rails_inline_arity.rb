# frozen_string_literal: true

# Parsing accepts Class[T] even when core declares Class with no parameters.
# This checks the spelling against core, without assuming Rails name lookup.
require "rbs"

module RailsInline
  class CoreArity
    def initialize
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      @parameters = env.class_decls.transform_values(&:type_params)
      [env.interface_decls, env.type_alias_decls].each do |table|
        @parameters.merge!(table.transform_values { _1.decl.type_params })
      end
    end

    def report(types)
      issues = []
      checked = unknown = skipped = 0
      types.each_with_index do |text, index|
        method = RBS::Parser.parse_method_type(text, require_eof: true)
        visit = lambda do |type|
          case type
          when RBS::Types::ClassInstance, RBS::Types::Interface, RBS::Types::Alias
            name = type.name.absolute!
            if (params = @parameters[name])
              checked += 1
              min = params.count { _1.default_type.nil? }
              max = params.size
              unless (min..max).cover?(type.args.size)
                issues << {index:, name: name.to_s, given: type.args.size, min:, max:}
              end
            else
              unknown += 1
            end
          end
          type.each_type(&visit)
        end
        method.each_type(&visit)
        method.type_params.each do |param|
          [param.upper_bound, param.lower_bound, param.default_type].compact.each(&visit)
        end
      rescue RBS::ParsingError
        skipped += 1
      end
      {checked:, unknown:, skipped:, issues:}
    end
  end
end
