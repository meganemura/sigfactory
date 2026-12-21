# frozen_string_literal: true

require_relative "format_scarp"
require "set"

# Paired research diagnostic, not a contract. Identify the same call
# independently of the overload chosen in the experimental run.
module FormatInput
  extend self

  def literal?(node, key)
    stack = [node]
    until stack.empty?
      n = stack.pop
      stack.concat(n.children.grep(Parser::AST::Node))
      next unless n.type == :send && FormatScarp::RULE.place(n) == key
      receiver, name, kw = n.children
      return false unless !receiver && name == :render && n.children.size == 3 && kw&.type == :kwargs
      pairs = kw.children
      return false unless pairs.all? { |p| p.type == :pair && p.children.first.type == :sym }
      keys = pairs.map { |p| p.children.first.children.first }
      return false unless keys.uniq == keys && keys.include?(:json) && (keys - %i[json status]).empty?
      arg = pairs.fetch(keys.index(:json)).children.last
      return arg.type == :hash && arg.children.all? { |p| p.type == :pair && p.children.first.type == :sym }
    end
    false
  end

  def lookup(file, key)
    rows = file.fetch("calls").select do |c|
      %w[start end].flat_map { |k| c.fetch(k).values_at("line", "column") } == key
    end
    rows.first if rows.one?
  end

  def snapshot(root, dir)
    rows = {}
    report = FormatScarp.run(root, dir) do |path, node, file, blocked, result|
      id = [path, FormatScarp::RULE.place(node)]
      raise "duplicate" if rows.key?(id)
      rows[id] = [node, file, blocked, result]
    end
    [report, rows]
  end

  def check(before, after)
    raise "unpaired" unless before.keys.to_set == after.keys.to_set
    before.filter_map do |id, (node, file, blocked, result)|
      current, changed, _, outcome = after.fetch(id)
      raise "source changed" unless current == node
      next unless result == "render" && %i[string_candidate other_candidate].include?(outcome)
      raise "empty" if blocked.empty?
      checks = blocked.map do |key, shape|
        a = lookup(file, key)
        b = lookup(changed, key)
        next :drift unless a && b && b["return_type"] == "::String" &&
          %w[method_name receiver_type method_decls].all? { |k| a[k] == b[k] }
        next :unknown if shape == :json_unknown
        next :other unless shape == :json_hash && a.dig("keywords", "json").start_with?("::Hash[::Symbol, ")
        literal?(node, key) ? :literal : :nonliteral
      end
      checks.uniq.sort.join("+")
    end.tally
  end
end
