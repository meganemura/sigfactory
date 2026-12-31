# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# Only for the generated methods below. No target is read after assignment.
class LocalTrial < Sigfactory::Semantics::Translator
  def translate_node(node, nesting)
    return super unless Prism::MultiWriteNode === node

    targets = node.lefts + node.rights + [node.rest].compact
    local = targets.all? do |target|
      case target
      when Prism::LocalVariableTargetNode, Prism::ImplicitRestNode then true
      when Prism::SplatNode then Prism::LocalVariableTargetNode === target.expression
      else false
      end
    end
    return record_havoc("target", node) unless local

    case node.value
    when Prism::ArrayNode, Prism::StringNode, Prism::IntegerNode, Prism::NilNode
      translate_node(node.value, nesting)
    else
      record_havoc("conversion", node)
    end
  end
end

checker = Sigfactory::Semantics::IvarChecker.new
plans = []
expected = {}
forms = ["x,y", "x,", "x,*y", "*y,x", "x,*z,y", "x,@other"]
values = ['"pear"', '7', 'nil', '[1,2]', '1,2', 'self']
types = { String => "str", Integer => "int", NilClass => "nil", Array => "array" }

forms.product(values).each do |lhs, rhs|
  source = <<~SRC
    class Shop
      def to_ary
        [1,2]
      end
      def update
        @fruit = (#{lhs} = #{rhs})
      end
      def amount
        @fruit
      end
    end
  SRC
  scope = Module.new
  scope.module_eval(source)
  shop = scope.const_get(:Shop).new
  shop.update
  kind = types.fetch(shop.amount.class, "shop")
  group = lhs.include?("@") || rhs == "self" ? :boundary : :literal
  [[], %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]].each do |gamma|
    { stock: Sigfactory::Semantics::Translator, trial: LocalTrial }.each do |name, klass|
      t = klass.new(hypotheses: gamma)
      program = t.translate_files([source])
      id = plans.size.to_s
      plans << checker.build_result_plan(program, hypotheses: gamma, translator: t).merge("id" => id)
      expected[id] = [name, group, kind]
    end
  end
end

counts = Hash.new(0)
rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
rows.each do |row|
  name, group, kind = expected.delete(row.fetch("id")) { raise }
  result = row.fetch("results").find { |r| r["klass"] == "Shop" && r["method"] == "amount" }
  tags = result.fetch("types")
  status = if tags.nil? then :unknown
           elsif tags.include?(kind) then :covered
           else :missed
           end
  counts[[name, group, status]] += 1
end
raise unless expected.empty?
counts.sort.each { |key, count| puts "#{key.join(' ')} #{count}" }
