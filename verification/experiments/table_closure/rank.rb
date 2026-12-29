require_relative "input"
require "set"
require "#{Dir.pwd}/verification/semantics/ivar_checker"
include Sigfactory::Semantics
H = %w[H_lib_ivar_frame H_rails_generated H_lib_block_self].freeze
SETS = ARGV.to_h { |root| [root, "app/**/*.rb"] }.freeze

class Sigfactory::Semantics::Translator
  alias plain_translate translate
  alias plain_node translate_node

  def translate(source)
    @params = Set.new
    mark(Prism.parse(source).value, Set.new)
    plain_translate(source)
  end

  def mark(node, names)
    return unless node
    names = (node.parameters&.compact_child_nodes || []).filter_map { _1.name if _1.respond_to?(:name) }.to_set if node.is_a?(Prism::DefNode)
    @params << node.location.start_offset if node.is_a?(Prism::LocalVariableReadNode) && names.include?(node.name)
    node.compact_child_nodes.each { mark(_1, names) }
  end

  # Says which read an `unknown` stands for.
  def translate_node(node, nesting)
    got = plain_node(node, nesting)
    return got unless got.is_a?(Lit) && got.ty == :unknown
    return Lit.new(ty: :"unknown other") unless node.is_a?(Prism::LocalVariableReadNode)
    Lit.new(ty: @params.include?(node.location.start_offset) ? :"unknown parameter" : :"unknown local")
  end

  def forms_of(node, found = Set.new)
    if !VALUE_EXACT_NODES.include?(node.class) then found << node.class.name.split("::").last
    elsif node.is_a?(Prism::CallNode) && node.block then found << "call with a block"
    else node.compact_child_nodes.each { forms_of(_1, found) } end
    found
  end
end

def opened(x)
  case x
  when Hash
    return { "tag" => "ext", "hyps" => ["line"], "args" => [] } if %w[havoc havoc_at].include?(x["tag"])
    x.transform_values { opened(_1) }
  when Array then x.map { opened(_1) }
  else x end
end

def writes(x, into)
  case x
  when Hash
    return if x["tag"] == "singleton_def"
    into[x["name"]] << x["rhs"] if x["tag"] == "ivar_write"
    x.each_value { writes(_1, into) }
  when Array then x.each { writes(_1, into) } end
end

def stop(e)
  case e["tag"]
  when "lit" then e["ty"] if e["ty"].start_with?("unknown")
  when "seq" then e["exprs"].empty? ? nil : stop(e["exprs"].last)
  when "call" then e["name"] == "new" ? "new" : "call of a known name"
  when "ext" then "library call"
  else e["tag"] end
end

table = -> { Hash.new { |h, k| h[k] = [] } }
SETS.each_key do |target|
  puts File.basename(target)
  vars = free = defs = 0
  any, alone, form, form_alone = Array.new(4) { Hash.new(0) }
  exact = 0
  root, glob = target, SETS.fetch(target)
  source = Input.read(root)
  t = Translator.new(hypotheses: H)
  program = t.translate(source)
  plan = opened(IvarChecker.new.build_plan(program, hypotheses: H))
  own = Hash.new { |h, k| h[k] = table.() }
  plan["program"]["classes"].each { |c| c["methods"].each { writes(_1["body"], own[c["name"]]) } }
  top = table.()
  writes(plan["program"]["top_level"], top)
  plan["queries"].each do |q|
    vars += 1
    all = plan["reach"][q["canon"]].uniq.flat_map { own.key?(_1) ? own[_1][q["ivar"]] : [] } + top[q["ivar"]]
    stops = all.filter_map { stop(_1) }.uniq
    next free += 1 if stops.empty?
    stops.each { any[_1] += 1 }
    alone[stops.first] += 1 if stops.one?
  end
  seen = program.classes.flat_map { |c| c.methods.map { [c.name, _1.name.to_s] } }.uniq
  defs += seen.size
  exact += seen.count { t.exact_results.include?(_1) }
  walk = lambda do |node|
    if node.is_a?(Prism::ClassNode) && node.body
      (node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body]).each do |d|
        next unless d.is_a?(Prism::DefNode) && d.receiver.nil? && d.body
        found = t.forms_of(d.body)
        found.each { form[_1] += 1 }
        form_alone[found.first] += 1 if found.one?
      end
    end
    node.compact_child_nodes.each { walk.(_1) }
  end
  walk.(Prism.parse(source).value)
  top_of = ->(h) { h.sort_by { -_2 }.first(9).map { |k, n| "#{k} #{n}" }.join(", ") }
  puts "variables #{vars}, literals only #{free}", "  stopped by: #{top_of.(any)}", "  by this alone: #{top_of.(alone)}"
  puts "results #{defs}, body in a form whose value is kept #{exact}", "  other forms: #{top_of.(form)}", "  alone: #{top_of.(form_alone)}"

end
