# frozen_string_literal: true

require "digest"
require "rbs"

# Read the installed RBS core declarations. A declaration is evidence for
# the spelling of a premise. No Ruby method is invoked to infer its type.
module CoreSignatures
  extend self

  def integer_result(owner, name)
    definition = builder.build_instance(RBS::TypeName.parse(owner))
    member = definition.methods[name]
    return unless member && member.defined_in.to_s == owner
    return unless member.method_types.map(&:to_s) == ["() -> ::Integer"]

    location = member.method_types.first.location
    return unless location

    file = Pathname(location.buffer.name).realpath
    root = RBS::EnvironmentLoader::DEFAULT_CORE_ROOT.realpath
    return unless file.to_s.start_with?("#{root}/")

    path = file.relative_path_from(root).to_s
    digest = Digest::SHA256.file(file).hexdigest
    key = "rbs-#{RBS::VERSION}:#{path}:#{location.start_line}:#{digest}:#{owner}##{name}/0"
    { key:, path:, line: location.start_line, owner:, name: }
  end

  def builder
    @builder ||= begin
      environment = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      RBS::DefinitionBuilder.new(env: environment)
    end
  end
end
