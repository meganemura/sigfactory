# frozen_string_literal: true

require_relative "path_stores"

module Chain
  class Allocation < PathStores
    def self.kind(name, modules)
      model = modules[name]
      return unless model && model["class"] && model["objects"]&.include?("ActiveRecord::Base")
      chain = model["itself"] || []
      owner = Relation.new(modules).lookup(chain, "new")
      return :inherited if owner == "ActiveRecord::Inheritance::ClassMethods"
      return :other unless owner == name && model.dig("own", "new") == 0
      pos = chain.index("<#{name}>")
      return :other unless pos
      below = Relation.new(modules).lookup(chain.drop(pos + 1), "new")
      below == "ActiveRecord::Inheritance::ClassMethods" ? :opaque_over_inherited : :opaque
    end

    def measure_allocations(tree, modules)
      models = modules.keys.filter_map { Allocation.kind(_1, modules) }
      calls = ResponseRoute.nodes(tree).grep(Prism::CallNode).filter_map do |call|
        next unless %i[new create create!].include?(call.name)
        next unless [Prism::ConstantReadNode, Prism::ConstantPathNode].any? { call.receiver.is_a?(_1) }
        name = call.receiver.slice.delete_prefix("::")
        kind = Allocation.kind(name, modules)
        [kind, call.name == :new ? :new : :creation] if kind
      end
      { models: models.tally, sites: calls.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p Chain::Allocation.new.measure_allocations(Prism.parse(Input.read(root)).value, modules)
  end
end
