# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../version"
require_relative "derived"

# Decode the same wire data as CoreRubyCheck. The generated module handles
# rule selection, inference and printing, including the initial nil.
module Sigfactory::PlanReader

  #: [A < Object, B] (A?) { (A) -> B } -> SigfactoryDerivedCore::option[B]
  def self.option(value)
    value.nil? ? SigfactoryDerivedCore::None.new : SigfactoryDerivedCore::Some.new(yield(value))
  end

  #: (String) -> SigfactoryDerivedCore::layout_ty
  def self.ty(name)
    case name
    when "int" then SigfactoryDerivedCore::TyInt.new
    when "str" then SigfactoryDerivedCore::TyStr.new
    when "nil" then SigfactoryDerivedCore::TyNil.new
    when "bool" then SigfactoryDerivedCore::TyBool.new
    when "sym" then SigfactoryDerivedCore::TySym.new
    else SigfactoryDerivedCore::TyNamed.new(name)
    end
  end

  #: (Hash[String, untyped]) -> SigfactoryDerivedCore::layout_expr
  def self.expr(node)
    case node.fetch("tag")
    when "lit" then SigfactoryDerivedCore::ExprLit.new(ty(node.fetch("ty")))
    when "ivar_read" then SigfactoryDerivedCore::ExprIvarRead.new(node.fetch("name"))
    when "ivar_write" then SigfactoryDerivedCore::ExprIvarWrite.new(node.fetch("name"), expr(node.fetch("rhs")))
    when "seq"
      node.fetch("exprs").reverse_each.map { expr(_1) }.reduce { |rest, e| SigfactoryDerivedCore::ExprSeq.new(e, rest) } ||
        SigfactoryDerivedCore::ExprLit.new(SigfactoryDerivedCore::TyNil.new)
    when "branch"
      SigfactoryDerivedCore::ExprBranch.new(expr(node.fetch("cond")), expr(node.fetch("then")), expr(node.fetch("else")))
    when "loop" then SigfactoryDerivedCore::ExprLoop.new(expr(node.fetch("cond")), expr(node.fetch("body")))
    when "call", "ext"
      receiver = option(node["recv"]) { expr(_1) }
      args = node.fetch("args").map { expr(_1) }
      block = option(node["blk"]) { expr(_1) }
      if node["tag"] == "call"
        SigfactoryDerivedCore::ExprCall.new(receiver, node.fetch("name"), args, block)
      else
        SigfactoryDerivedCore::ExprExt.new(node.fetch("hyps"), receiver, args, block)
      end
    when "mixin" then SigfactoryDerivedCore::ExprMixin.new(node.fetch("host"), node.fetch("mod"))
    when "const_alias" then SigfactoryDerivedCore::ExprConstAlias.new(node.fetch("name"), node.fetch("target"))
    when "alias_method" then SigfactoryDerivedCore::ExprAliasMethod.new(node.fetch("target"), node.fetch("new_name"), node.fetch("old_name"))
    when "given" then SigfactoryDerivedCore::ExprGiven.new(node.fetch("site"), ty(node.fetch("ty")), expr(node.fetch("inner")))
    when "havoc_at" then SigfactoryDerivedCore::ExprHavocAt.new(node.fetch("host"), node.fetch("reason", "havoc_at"))
    when "havoc" then SigfactoryDerivedCore::ExprHavoc.new(node.fetch("reason", "havoc"))
    else raise ArgumentError, "unknown expression"
    end
  end

  #: (Hash[String, Array[String]]) -> ^(String, String) -> bool
  def self.reach(table)
    ->(reader, writer) { table.fetch(reader) { [reader] }.include?(writer) }
  end

  #: (Hash[String, untyped]) -> SigfactoryDerivedCore::Program
  def self.decode(plan)
    raw = plan.fetch("program")
    classes = raw.fetch("classes").map do |c|
      methods = c.fetch("methods").map { |m| SigfactoryDerivedCore::MethodDef.new(m.fetch("name"), expr(m.fetch("body"))) }
      SigfactoryDerivedCore::ClassDef.new(c.fetch("name"), option(c["superclass"]) { _1 }, methods)
    end
    SigfactoryDerivedCore::Program.new(classes, raw.fetch("top_level").map { expr(_1) })
  end

  #: (Hash[String, untyped]) ?{ (Array[String], Array[String], bool) -> void } -> Array[String?]
  def self.run(plan)
    program = decode(plan)
    rule = plan.fetch("rule", "ivar")
    hypotheses = plan.fetch("hypotheses", []) #: Array[String]
    # dispatch_havoc proves every query refuses on this same program.
    blocked = SigfactoryDerivedCore.program_has_havoc(program)
    if block_given?
      used = SigfactoryDerivedCore.program_used_hyps(program)
      used += hypotheses.select { _1.start_with?("H_read_from_write:") } if rule == "read"
      yield used.uniq, SigfactoryDerivedCore.program_used_sites(program).uniq, blocked
    end
    reachable = reach(plan.fetch("reach"))
    empty = {} #: Hash[String, Array[String]]
    sub = plan.fetch("sub", empty)
    descendants = reach(sub)
    plan.fetch("queries").map do |q|
      item = q.fetch((rule == "ivar" || rule == "read") ? "ivar" : "method")
      owner = q.fetch("canon")
      next if blocked

      answer = SigfactoryDerivedCore.chain_dispatch(rule, hypotheses, reachable, descendants, program, owner, item)
      answer.value if answer.is_a?(SigfactoryDerivedCore::Some)
    end
  end

  #: (Array[String], Array[String]) -> bool
  def self.same_arms?(left, right)
    SigfactoryDerivedCore.chain_same_arms(left, right)
  end
end
