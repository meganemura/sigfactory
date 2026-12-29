# frozen_string_literal: true

require_relative "reach"

def param_key(n)
  return unless n.is_a?(Prism::CallNode) && n.name == :[] && !n.safe_navigation? && !n.block
  p = n.receiver
  return unless p.is_a?(Prism::CallNode) && p.name == :params && !p.receiver && !p.block && args(p).empty?
  a = args(n)
  return unless a.one? && [Prism::StringNode, Prism::SymbolNode].include?(a.first.class)
  a.first.unescaped
end

def guard_key(n)
  return [param_key(n), true] if param_key(n)
  return unless n.is_a?(Prism::CallNode) && args(n).empty? && !n.block && !n.safe_navigation?
  outcome = { present?: true, blank?: false, nil?: false, :! => false }[n.name]
  [param_key(n.receiver), outcome] unless outcome.nil?
end

# Only descend through nodes whose first evaluation is unambiguous.
def first_eval(n)
  case n
  when Prism::StatementsNode
    first_eval(n.body.first)
  when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
    first_eval(n.value)
  when Prism::CallNode
    return n if param_key(n)
    first_eval(n.receiver || args(n).first)
  when Prism::KeywordHashNode
    first_eval(n.elements.first)
  when Prism::AssocNode
    first_eval(n.value) if n.key.is_a?(Prism::SymbolNode)
  when Prism::BeginNode
    first_eval(n.statements)
  end
end

def param_visit(n, context = [], &emit)
  if n.is_a?(Prism::CallNode) && n.name == :[] && n.receiver.is_a?(Prism::CallNode) && n.receiver.name == :params
    key = param_key(n)
    level = if !key
              :unresolved_key
            elsif (pair = context.reverse.find { |k, _| k == key })
              pair.last == n.location.start_offset ? :immediate : :needs_flow
            else
              :no_simple_guard
            end
    emit.call(level)
  end
  if n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode)
    key, outcome = guard_key(n.predicate)
    n.compact_child_nodes.each do |child|
      extra = context
      if key && child != n.predicate
        truth = (child == n.statements) == n.is_a?(Prism::IfNode)
        body = child.is_a?(Prism::ElseNode) ? child.statements : child
        extra = context + [[key, first_eval(body)&.location&.start_offset]] if outcome == truth && body
      end
      param_visit(child, extra, &emit)
    end
  else
    context = [] if %i[def_node class_node module_node block_node lambda_node].include?(n.type)
    n.compact_child_nodes.each { param_visit(_1, context, &emit) }
  end
end

def levels(src)
  parsed = Prism.parse(src)
  raise unless parsed.success?
  out = []
  param_visit(parsed.value) { out << _1 }
  out
end

raise unless levels('if params[:tea]; params["tea"]; end') == %i[no_simple_guard immediate]
raise unless levels('unless params[:tea].nil?; mutate; params[:tea]; end').last == :needs_flow
raise unless levels('if params[:tea]; params[:coffee]; end').last == :no_simple_guard
raise unless levels('if params[:tea]; f { params[:tea] }; end').last == :no_simple_guard
raise unless levels('if params[:tea].blank?; params[:tea]; else; params[:tea]; end') == %i[no_simple_guard no_simple_guard immediate]

raise unless levels('if params[:tea]; v = f(params[:tea]); end').last == :immediate
raise unless levels('if params[:tea]; g.f(params[:tea]); end').last == :needs_flow
raise unless levels('if params[:tea]; f(mutate, params[:tea]); end').last == :needs_flow
counts = []
files(ARGV.fetch(0)) { |f, s| counts.concat(levels(s)) if f.start_with?("app/", "lib/") }
puts counts.tally.inspect
