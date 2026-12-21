# frozen_string_literal: true

# Run in a standalone process with the reviewed Core revision on -I.
# Keep the app's source and names local. Count AST nodes, not lines.
require_relative "response_screen"

module ResponseFootprint
  WRITES = %i[instance_variable_write_node instance_variable_target_node
              instance_variable_and_write_node instance_variable_or_write_node
              instance_variable_operator_write_node].freeze

  def self.sites(texts, controllers, formats, released)
    found = {}
    texts.each do |path, text|
      result = Prism.parse(text)
      raise "invalid source" unless result.success?
      blocks = Sigfactory::Outline.responded_blocks(result.value, controllers, formats)
      queue = [[result.value, []]]
      queue.each do |node, context|
        if node.is_a?(Prism::CallNode) && blocks.include?(node.block)
          context = context + [node.name]
        end
        if WRITES.include?(node.type) && !context.empty?
          key = [path, node.location.start_offset]
          raise "duplicate write" if found.key?(key)
          found[key] = [context.last, released.include?(node.name.to_s)]
        end
        node.compact_child_nodes.each { |child| queue << [child, context] }
      end
    end
    found
  end

  def respond_to_formats(call, known)
    blocks = super(call, known & Thread.current.fetch(:approved))
    return unless blocks && blocks.size > 1
    return unless blocks.first.body.body.all? { |n| n.is_a?(Prism::CallNode) }
    if Thread.current[:flat]
      return if blocks.drop(1).any? do |arm|
        arm.body&.breadth_first_search { |n| n.is_a?(Prism::BlockNode) || n.is_a?(Prism::LambdaNode) }
      end
    end
    blocks
  end
end

abort "pass one target root" unless ARGV.one?
texts, controllers, formats = corpus(ARGV.first)
abort "no controllers" if controllers.empty?
outline = Sigfactory::Outline.singleton_class
original = Sigfactory::Workspace.variable_sets(texts, responders: controllers)
outline.prepend(ResponseEscape)
off = Sigfactory::Workspace.variable_sets(texts, responders: Set.new)
on = Sigfactory::Workspace.variable_sets(texts, responders: controllers)
abort "global veto" if off[1] || on[1]
released = off.first.keys - on.first.keys
sites = ResponseFootprint.sites(texts, controllers, formats, released)
p same_as_original: original == on, files: texts.size, unique_writes: sites.size, released_sites: sites.values.count(&:last),
  by_context: sites.values.map(&:first).tally, vetoes: [off.first.size, on.first.size]

outline.prepend(ResponseFootprint)
[%w[html json], %w[html rss], %w[html json rss]].each do |approved|
  Thread.current[:approved] = approved.to_set
  [true, false].each do |flat|
    Thread.current[:flat] = flat
    restricted = Sigfactory::Workspace.variable_sets(texts, responders: controllers)
    abort "global veto" if restricted[1]
    kept = ResponseFootprint.sites(texts, controllers, formats, released)
    p approved: approved, flat: flat, sites: kept.size, same_sites: kept == sites,
      released_names: (off.first.keys - restricted.first.keys).size, same_result: restricted == on
  end
end
