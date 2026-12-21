# frozen_string_literal: true

require "prism"
require "json"

# Structural candidates only. This does not establish the receiver,
# collector methods, exits, or the contracts of calls inside an arm.
module FormatCandidates
  FORMATS = %i[html json rss].freeze

  def self.nodes(node, &visit)
    yield node
    node.compact_child_nodes.each { nodes(_1, &visit) }
  end

  def self.registration?(call, name)
    return false unless call.is_a?(Prism::CallNode) && FORMATS.include?(call.name)
    return false unless call.receiver.is_a?(Prism::LocalVariableReadNode) && call.receiver.name == name
    return false if call.safe_navigation? || call.arguments
    return true unless call.block
    return false unless call.block.is_a?(Prism::BlockNode) && !call.block.parameters

    nodes(call.block) do |node|
      return false if node.respond_to?(:name) && node.name == name
      return false if node.is_a?(Prism::BreakNode) || node.is_a?(Prism::NextNode) || node.is_a?(Prism::RedoNode)
    end
    true
  end

  def self.classify(method)
    return unless method.body.is_a?(Prism::StatementsNode)
    call = method.body.body.last
    return unless call.is_a?(Prism::CallNode) && call.name == :respond_to && !call.receiver
    block = call.block
    return unless block.is_a?(Prism::BlockNode)

    params = block.parameters
    return :other if call.arguments || !params.is_a?(Prism::BlockParametersNode)
    args = params.parameters&.compact_child_nodes
    return :other unless args&.size == 1 && args.first.is_a?(Prism::RequiredParameterNode) && params.locals.empty?
    return :other unless block.body.is_a?(Prism::StatementsNode)
    return :other unless block.body.body.all? { registration?(_1, args.first.name) }

    category = :without_render
    nodes(block.body) do |node|
      next unless node.is_a?(Prism::CallNode) && node.name == :render
      category = :with_render
      node.arguments&.arguments&.each do |arg|
        next unless arg.is_a?(Prism::KeywordHashNode)
        arg.elements.each do |pair|
          return :fallback if pair.is_a?(Prism::AssocSplatNode)
          key = pair.key
          return :fallback if key.is_a?(Prism::SymbolNode) && %w[json stream inline js xml].include?(key.value)
        end
      end
    end
    category
  end

  def self.count(sources)
    counts = { other: 0, fallback: 0, with_render: 0, without_render: 0 }
    sources.each do |source|
      tree = Prism.parse(source)
      raise "Controller parse failed" unless tree.success?
      nodes(tree.value) do |node|
        next unless node.is_a?(Prism::DefNode)
        category = classify(node)
        counts[category] += 1 if category
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |app|
    sources = Dir.glob("app/controllers/**/*.rb", base: app).lazy.map { File.binread(File.join(app, _1)) }
    puts JSON.generate(app: File.basename(app), **FormatCandidates.count(sources))
  end
end
