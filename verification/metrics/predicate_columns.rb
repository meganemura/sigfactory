# frozen_string_literal: true

require "active_support/inflector"
require_relative "predicate_local"

module PredicateColumns
  def self.count(sources, schema)
    parsed = Prism.parse(schema)
    raise "invalid schema" unless parsed.success?
    tables = ConstructorParent.walk([parsed.value]).grep(Prism::CallNode).select do |call|
      call.name == :create_table && !call.receiver && call.block.is_a?(Prism::BlockNode)
    end
    matches = []
    PredicateLocal.count(sources) do |leaf, reason, owner|
      next unless reason == :no_def_name
      matches << classify(leaf, owner, tables)
    end
    matches.tally
  end

  # Candidate discovery only. Inflection, model ancestry, actual table and
  # generated method lookup all need separate evidence.
  def self.classify(leaf, owner, tables)
    return :not_query unless leaf.name.to_s.end_with?("?")
    return :unknown_owner unless owner.is_a?(Prism::ClassNode)
    expected = ActiveSupport::Inflector.tableize(owner.name.to_s)
    found = tables.select do |table|
      arg = table.arguments&.arguments&.first
      arg.is_a?(Prism::StringNode) && arg.unescaped == expected
    end
    return :unknown_table unless found.one?
    block = found.first.block
    return :unknown_table unless block.parameters&.slice == "|t|" && block.body.is_a?(Prism::StatementsNode)
    candidates = block.body.body.select do |stmt|
      next unless stmt.is_a?(Prism::CallNode) && stmt.receiver.is_a?(Prism::LocalVariableReadNode) &&
                  stmt.receiver.name == :t && !stmt.block && stmt.name != :index
      name = stmt.arguments&.arguments&.first
      name.is_a?(Prism::StringNode) && name.unescaped == leaf.name.to_s.delete_suffix("?")
    end
    return :unknown_column unless candidates.one?
    candidates.first.name == :boolean ? :boolean_candidate : :other
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    ConstructorParent.run([root]) do |sources|
      schema, status = Open3.capture2("git", "-C", root, "show", "HEAD:db/schema.rb")
      raise "missing schema" unless status.success?
      PredicateColumns.count(sources, schema)
    end
  end
end
