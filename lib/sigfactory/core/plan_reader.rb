# frozen_string_literal: true

require_relative "../version"
require_relative "derived"

# Decode the same wire data as CoreRubyCheck. The generated module handles
# rule selection, inference and printing, including the initial nil.
module Sigfactory::PlanReader
  G = SigfactoryDerivedCore
  module_function

  def option(value)
    value.nil? ? G::None.new : G::Some.new(yield(value))
  end

  def ty(name)
    case name
    when "int" then G::TyInt.new
    when "str" then G::TyStr.new
    when "nil" then G::TyNil.new
    when "bool" then G::TyBool.new
    when "sym" then G::TySym.new
    else G::TyNamed.new(name)
    end
  end

  def expr(node)
    case node.fetch("tag")
    when "lit" then G::ExprLit.new(ty(node.fetch("ty")))
    when "ivar_read" then G::ExprIvarRead.new(node.fetch("name"))
    when "ivar_write" then G::ExprIvarWrite.new(node.fetch("name"), expr(node.fetch("rhs")))
    when "seq"
      node.fetch("exprs").reverse_each.map { expr(_1) }.reduce { |rest, e| G::ExprSeq.new(e, rest) } ||
        G::ExprLit.new(G::TyNil.new)
    when "branch"
      G::ExprBranch.new(*%w[cond then else].map { expr(node.fetch(_1)) })
    when "loop" then G::ExprLoop.new(expr(node.fetch("cond")), expr(node.fetch("body")))
    when "call", "ext"
      receiver = option(node["recv"]) { expr(_1) }
      args = node.fetch("args").map { expr(_1) }
      block = option(node["blk"]) { expr(_1) }
      if node["tag"] == "call"
        G::ExprCall.new(receiver, node.fetch("name"), args, block)
      else
        G::ExprExt.new(node.fetch("hyps"), receiver, args, block)
      end
    when "mixin" then G::ExprMixin.new(*node.fetch_values("host", "mod"))
    when "const_alias" then G::ExprConstAlias.new(*node.fetch_values("name", "target"))
    when "alias_method" then G::ExprAliasMethod.new(*node.fetch_values("target", "new_name", "old_name"))
    when "given" then G::ExprGiven.new(node.fetch("site"), ty(node.fetch("ty")), expr(node.fetch("inner")))
    when "havoc_at" then G::ExprHavocAt.new(node.fetch("host"), node.fetch("reason", "havoc_at"))
    when "havoc" then G::ExprHavoc.new(node.fetch("reason", "havoc"))
    else raise ArgumentError, "unknown expression"
    end
  end

  def reach(table)
    ->(reader, writer) { table.fetch(reader) { [reader] }.include?(writer) }
  end

  def run(plan)
    raw = plan.fetch("program")
    classes = raw.fetch("classes").map do |c|
      methods = c.fetch("methods").map { |m| G::MethodDef.new(m.fetch("name"), expr(m.fetch("body"))) }
      G::ClassDef.new(c.fetch("name"), option(c["superclass"]) { _1 }, methods)
    end
    program = G::Program.new(classes, raw.fetch("top_level").map { expr(_1) })
    rule = plan.fetch("rule", "ivar")
    if block_given?
      yield G.program_used_hyps(program).uniq, G.program_used_sites(program).uniq, G.program_has_havoc(program)
    end
    inputs = [rule, plan.fetch("hypotheses", []), reach(plan.fetch("reach")), reach(plan.fetch("sub", {})), program]
    plan.fetch("queries").map do |q|
      item = q.fetch(rule == "ivar" ? "ivar" : "method")
      answer = G.chain_dispatch(*inputs, q.fetch("canon"), item)
      answer.value if answer.is_a?(G::Some)
    end
  end
end
