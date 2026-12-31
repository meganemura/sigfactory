# frozen_string_literal: true

require "json"
require_relative "argument_inventory"

# Count definitions, including ambiguous ones. Never divide by the number
# of inventories that happened to have a usable literal.
root = File.expand_path("../../test/fixture/shop", __dir__)
texts = Dir.glob("{app,test}/**/*.rb", base: root).sort.to_h { |path| [path, File.read(File.join(root, path))] }
abort "missing Shop files" if texts.empty?
names = []
texts.each_value do |source|
  tree = Sigfactory::Trees.parse(source)
  abort "unreadable source" unless tree.success?
  pending = [tree.value]
  until pending.empty?
    node = pending.pop
    pending.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::DefNode) && !node.receiver

    params = node.parameters
    next unless params && params.requireds.size == 1 && params.compact_child_nodes.size == 1
    next unless params.requireds.first.is_a?(Prism::RequiredParameterNode)

    names << node.name
  end
end
abort "missing parameter controls" if names.empty?
[false, true].each do |conditional|
  counts = names.map do |name|
    hypotheses = conditional ? ["H_all_callers_covered:#{name}"] : []
    result = ArgumentInventory.compare(texts, name, hypotheses:)
    result.fetch(:refused) { result.fetch(:conditional) }
  end.tally
  puts JSON.generate(files: texts.size, definitions: names.size, conditional:, counts:)
end
