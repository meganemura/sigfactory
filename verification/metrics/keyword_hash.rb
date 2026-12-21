# frozen_string_literal: true

require "rbs"
require_relative "super_reach"
require_relative "../lean/selector_replay"

module KeywordHash
  class Parent
    def read(options) = options
  end

  class Child < Parent
    def read(x:, y:)
      x = nil if x == false
      super
    end
  end

  module_function

  def replay
    lines = ["import KeywordHash", "open Sigfactory.KeywordHash",
             "#guard (pack [] (fun _ => 0) (fun _ => [])).isNone",
             "#guard !ArgumentBinding.takes [.req, .nokey] ⟨0, [1,2]⟩"]
    values = {nil => 0, false => 1, true => 2, "s" => 3}
    values.keys.repeated_permutation(2) do |x, y|
      [{x: x, y: y}, {y: y, x: x}].each do |args|
        result = Child.new.read(**args)
        raise unless result.is_a?(Hash) && result.keys.sort == [:x, :y]
        initial = "(fun k => if k == 1 then #{values.fetch(x)} else #{values.fetch(y)})"
        writes = x == false ? "(fun k => if k == 1 then [0] else [])" : "(fun _ => [])"
        [:x, :y, :z].each_with_index do |key, i|
          expected = result.key?(key) ? "some #{values.fetch(result[key])}" : "none"
          lines << "#guard ((pack [1,2] #{initial} #{writes}).bind (fun es => es.lookup #{i+1})) == #{expected}"
        end
      end
    end
    SelectorReplay.verify(lines)
    puts "32 calls, 96 lookups, two shape controls passed"
  end

  # Inventory only. Match direct lexical class declarations in supplied
  # files, without booting a target or inferring the runtime ancestor chain.
  def definitions(file)
    result = Prism.parse_file(file)
    raise "parse failed" unless result.success?
    rows = []
    walk = lambda do |body, scope|
      next unless body.is_a?(Prism::StatementsNode)
      body.body.each do |node|
        case node
        when Prism::ModuleNode, Prism::ClassNode
          next unless node.constant_path.is_a?(Prism::ConstantReadNode)
          walk.call(node.body, scope + [node])
        when Prism::DefNode
          next if node.receiver || !scope.last.is_a?(Prism::ClassNode)
          rows << [scope.map { _1.constant_path.name }.join("::"), scope.last, node]
        end
      end
    end
    walk.call(result.value.statements, [])
    rows
  end

  def audit(source, snapshot, parent, signature)
    raise "source drift" unless File.binread(source) == File.binread(snapshot)
    children = definitions(source).select { |_, _, n| SuperReach.reason(n) == :formal_write }
    raise "ambiguous candidate" unless children.one?
    name, klass, method = children.first
    keys = method.parameters.compact_child_nodes
    raise "shape" unless keys.all? { _1.is_a?(Prism::RequiredKeywordParameterNode) }
    parents = definitions(parent).select { |owner, _, n| owner == klass.superclass.slice && n.name == method.name }
    raise "parent evidence missing" unless parents.one?
    params = parents.first.last.parameters
    raise "parent shape" unless params.compact_child_nodes.one? && params.requireds.first.is_a?(Prism::RequiredParameterNode)
    decls = RBS::Parser.parse_signature(File.read(signature)).last.select { _1.name.to_s == "::#{name}" }
    raise "declaration" unless decls.one?
    members = decls.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind == :instance && _1.name == method.name }
    raise "overloads" unless members.one? && members.first.overloads.one?
    fn = members.first.overloads.first.method_type.type
    raise "keys" unless fn.required_keywords.keys.sort == keys.map(&:name).sort
    unknown = fn.required_keywords.values.count { _1.type.is_a?(RBS::Types::Bases::Any) }
    p required: keys.size, untyped: unknown, parent_positional: 1, dispatch: :unverified
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.empty? ? KeywordHash.replay : KeywordHash.audit(*ARGV)
end
