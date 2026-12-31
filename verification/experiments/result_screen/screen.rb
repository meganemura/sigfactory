# frozen_string_literal: true

require "set"

module Screen
  module_function

  def viable?(expr)
    case expr.fetch("tag")
    when "seq"
      items = expr.fetch("exprs")
      items.empty? || viable?(items.last)
    when "branch"
      viable?(expr.fetch("then")) && viable?(expr.fetch("else"))
    when "lit"
      expr.fetch("ty") != "unknown"
    when "ivar_read"
      true
    when "call"
      expr.fetch("recv").nil? && expr.fetch("args").empty? && expr.fetch("blk").nil?
    else
      false
    end
  end

  def candidates(plan)
    bodies = plan.fetch("program").fetch("classes").flat_map do |owner|
      owner.fetch("methods").filter_map do |method|
        [owner.fetch("name"), method.fetch("name")] if viable?(method.fetch("body"))
      end
    end.to_set
    plan.fetch("queries").filter_map do |query|
      query.values_at("klass", "method") if bodies.include?(query.values_at("canon", "method"))
    end.to_set
  end
end
