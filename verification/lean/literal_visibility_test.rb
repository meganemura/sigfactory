# frozen_string_literal: true

require "tmpdir"
require_relative "literal_visibility"

# Compare lexical extraction with effective lookup for simple classes.
# Inheritance and prepend are deliberate boundaries of the local check.
text = <<~RBS
  class Parent
    def probe: () -> true
  end
  class Hidden < Parent
    private
    def probe: () -> true
  end
  class Inline
    private def probe: () -> true
  end
  class Reopened
    private
  end
  class Reopened
    def probe: () -> true
  end
  class Local
    private
    public def probe: () -> true
    def second: () -> true
  end
  class Child < Parent
  end
  module Shadow
    private
    def probe: () -> false
  end
  class Wrapped
    prepend Shadow
    def probe: () -> true
  end
RBS

visibility = LiteralVisibility.index(text)
decls = RBS::Parser.parse_signature(text).last
Dir.mktmpdir do |dir|
  File.write(File.join(dir, "fixture.rbs"), text)
  loader = RBS::EnvironmentLoader.new
  loader.add(path: Pathname(dir))
  env = RBS::Environment.from_loader(loader).resolve_type_names
  builder = RBS::DefinitionBuilder.new(env: env)
  %w[Parent Hidden Inline Reopened Local Child Wrapped].each do |name|
    definition = builder.build_instance(RBS::TypeName.parse("::#{name}"))
    (name == "Local" ? %i[probe second] : [:probe]).each do |key|
      method = definition.methods.fetch(key)
      local = decls.select { _1.name.to_s == name }.flat_map(&:members)
                   .grep(RBS::AST::Members::MethodDefinition).find { _1.name == key }
      owner = { "Child" => "Parent", "Wrapped" => "Shadow" }.fetch(name, name)
      raise name unless method.defined_in.to_s == "::#{owner}"
      if name == "Child"
        raise name unless !local && method.public?
      elsif name == "Wrapped"
        raise name unless visibility.fetch(local.location.start_pos) && !method.public?
      else
        raise name unless visibility.fetch(local.location.start_pos) == method.public?
      end
    end
  end
end
puts "Eight RBS lookups passed"
