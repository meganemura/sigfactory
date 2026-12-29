# frozen_string_literal: true

require "rbs"
require_relative "../../lib/sigfactory/ends/memo_ends"
require_relative "../../lib/sigfactory/results"
require_relative "../verified_changes/truthiness"

module MemoResult
  extend self

  def arms(type)
    case type
    when RBS::Types::Union then type.types.flat_map { arms(_1) }
    when RBS::Types::Optional then arms(type.type) + [:null]
    else
      { "::String" => [:str], "::Integer" => [:int], "bool" => %i[yes no],
        "true" => [:yes], "false" => [:no], "nil" => [:null] }.fetch(type.to_s)
    end
  end

  def literal(expr)
    case expr
    when Prism::StringNode then "::String"
    when Prism::IntegerNode then "::Integer"
    when Prism::FalseNode then "false"
    when Prism::TrueNode then "true"
    when Prism::NilNode then "nil"
    end
  end

  def unique(items)
    raise ArgumentError, "ambiguous or missing member" unless items.one?
    items.first
  end

  # The caller supplies one class and its complete generated declaration.
  def row(source, rbs, name)
    tree = Prism.parse(source)
    raise ArgumentError unless tree.success?
    klass = unique(tree.value.statements.body)
    decl = unique(RBS::Parser.parse_signature(rbs).last)
    raise ArgumentError unless klass.is_a?(Prism::ClassNode) && decl.is_a?(RBS::AST::Declarations::Class) &&
                               decl.name.to_s == "::#{klass.constant_path.slice}"
    method = unique(klass.body.body.grep(Prism::DefNode).select { _1.name == name })
    raise ArgumentError if method.receiver || method.parameters || !method.body.is_a?(Prism::StatementsNode)
    write = unique(method.body.body)
    raise ArgumentError unless write.is_a?(Prism::InstanceVariableOrWriteNode) && (rhs = literal(write.value))
    field = unique(decl.members.grep(RBS::AST::Members::InstanceVariable).select { _1.name == write.name })
    member = unique(decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == name })
    raise ArgumentError unless member.kind == :instance && !member.overloading?
    result = unique(member.overloads).method_type.type.return_type
    predicted = Sigfactory::Results.memo_type(field.type.to_s, rhs)
    raise ArgumentError unless predicted && arms(RBS::Parser.parse_type(predicted)).sort == arms(result).sort
    [arms(field.type), arms(RBS::Parser.parse_type(rhs)), arms(result)]
  end

  def verify(rows)
    raise ArgumentError if rows.empty?
    code = +"import MemoResult\nopen MemoResult\n"
    rows.each_with_index do |row, i|
      args = row.map do |xs|
        raise ArgumentError unless xs.any? && (xs - %i[null yes no int str]).empty?
        "[#{xs.map { ".#{_1}" }.join(', ')}]"
      end
      code << "def checked#{i} := sound #{args.join(' ')} (by decide)\n"
    end
    Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness", "MemoResult"])
  end

  def inventory(root)
    counts = Hash.new(0)
    Dir.glob("app/**/*.rb", base: root).each do |file|
      text = File.read(File.join(root, file))
      ast = Prism.parse(text)
      raise ArgumentError unless ast.success?
      nodes = [ast.value]
      nodes.each do |n|
        nodes.concat(n.compact_child_nodes)
        next unless n.is_a?(Prism::DefNode) && (ends = Sigfactory::MemoEnds.ends_of(n.body)) && ends.one?
        last = ends.first
        reason = if n.receiver || n.parameters || n.body.body != [last] then :context
                 elsif literal(last.value) then :literal
                 else last.value.type
                 end
        counts[reason] += 1
      end
    end
    { app: File.basename(root), endings: counts.values.sum, reasons: counts }
  end
end

puts JSON.pretty_generate(ARGV.map { MemoResult.inventory(_1) }) if $PROGRAM_NAME == __FILE__
