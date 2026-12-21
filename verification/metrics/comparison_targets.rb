# frozen_string_literal: true

require "active_support/inflector"
require_relative "comparison_use"

module ComparisonTargets
  def self.count(sources, schema)
    parsed = Prism.parse(schema)
    raise "invalid schema" unless parsed.success?
    tables = ConstructorParent.walk([parsed.value]).grep(Prism::CallNode).select do |c|
      c.name == :create_table && !c.receiver && c.block.is_a?(Prism::BlockNode)
    end
    rows = []
    SafeArgument.count(sources) do |nodes, parents|
      names = parents.keys.grep(Prism::DefNode).reject(&:receiver).map(&:name)
      nodes.each do |node|
        next unless node.name == :== && node.arguments&.arguments&.one? && !node.block
        x = node.arguments.arguments.first
        next unless x.is_a?(Prism::CallNode)
        rows << classify(x, parents, names, tables)
      end
    end
    rows.tally
  end

  def self.classify(x, parents, names, tables)
    return :explicit if x.receiver
    return :named_definition if names.include?(x.name)
    owner = parents[x]
    owner = parents[owner] until !owner || %i[class_node module_node singleton_class_node block_node lambda_node].include?(owner.type)
    return :unknown_owner unless owner.is_a?(Prism::ClassNode)
    expected = ActiveSupport::Inflector.tableize(owner.name.to_s)
    found = tables.select do |t|
      key = t.arguments&.arguments&.first
      key.is_a?(Prism::StringNode) && key.unescaped == expected
    end
    return :unknown_table unless found.one?
    block = found.first.block
    return :unknown_table unless block.parameters&.slice == "|t|" && block.body.is_a?(Prism::StatementsNode)
    cols = block.body.body.grep(Prism::CallNode).select do |c|
      key = c.arguments&.arguments&.first
      c.receiver.is_a?(Prism::LocalVariableReadNode) && c.receiver.name == :t &&
        c.name != :index && key.is_a?(Prism::StringNode) && key.unescaped == x.name.to_s
    end
    return :unknown_column unless cols.one?
    col = cols.first
    opts = col.arguments.arguments.grep(Prism::KeywordHashNode).flat_map(&:elements)
    required = opts.any? { |o| o.is_a?(Prism::AssocNode) && o.key.is_a?(Prism::SymbolNode) && o.key.unescaped == "null" && o.value.is_a?(Prism::FalseNode) }
    [col.name, required ? :literal_not_null : :unspecified_or_nullable].join("/")
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    ConstructorParent.run([root]) do |sources|
      schema, status = Open3.capture2("git", "-C", root, "show", "HEAD:db/schema.rb")
      raise "missing schema" unless status.success?
      ComparisonTargets.count(sources, schema)
    end
  end
end
