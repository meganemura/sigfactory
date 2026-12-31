# frozen_string_literal: true

require "prism"
require "digest"

# Count syntax, without evaluating gems or assuming that a definition survives.
class Census < Prism::Visitor
  def initialize
    super
    @counts = Hash.new(0)
  end

  attr_reader :counts

  def visit_module_node(node)
    defs = {}
    mode = false
    statements = node.body.is_a?(Prism::StatementsNode) ? node.body.body : []
    statements.each do |stmt|
      if stmt.is_a?(Prism::DefNode) && !stmt.receiver
        defs[stmt.name] = stmt
        count(stmt, :mode) if mode
      elsif stmt.is_a?(Prism::CallNode) && !stmt.receiver && !stmt.block
        args = stmt.arguments&.arguments || []
        if stmt.name == :module_function
          mode = true if args.empty?
          args.each do |arg|
            if arg.is_a?(Prism::DefNode) && !arg.receiver
              defs[arg.name] = arg
              count(arg, :inline)
            elsif arg.is_a?(Prism::SymbolNode) && (target = defs[arg.unescaped.to_sym])
              count(target, :named)
            else
              counts[:unresolved] += 1
            end
          end
        elsif args.empty? && %i[public private protected].include?(stmt.name)
          mode = false
        end
      end
    end
    super
  end

  def count(method, form)
    counts[form] += 1
    params = method.parameters
    return unless params && params.child_nodes.compact.size == 1 &&
                  params.requireds.first.is_a?(Prism::RequiredParameterNode)

    counts[:one_required] += 1
    expr = method.body
    tail = expr.is_a?(Prism::StatementsNode) ? expr.body.last : expr
    if tail.is_a?(Prism::CallNode)
      counts[:last_call] += 1
      counts[:implicit_receiver] += 1 unless tail.receiver
      receiver = tail.receiver
      if receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == params.requireds.first.name
        counts[:receiver_named_like_arg] += 1
      end
    end
    expr = expr.body.first if expr.is_a?(Prism::StatementsNode) && expr.body.one?
    counts[:simple] += 1 if simple?(expr, params.requireds.first.name)
  end

  def simple?(node, arg)
    case node
    when Prism::LocalVariableReadNode then node.name == arg
    when Prism::IntegerNode, Prism::StringNode, Prism::SymbolNode,
         Prism::NilNode, Prism::TrueNode, Prism::FalseNode then true
    when Prism::StatementsNode then node.body.one? && simple?(node.body.first, arg)
    when Prism::ElseNode then simple?(node.statements, arg)
    when Prism::IfNode
      simple?(node.predicate, arg) && simple?(node.statements, arg) &&
        simple?(node.subsequent, arg)
    else false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby census.rb GEMS_DIRECTORY" unless ARGV.size == 1 && File.directory?(ARGV.first)
  scan = Census.new
  digest = Digest::SHA256.new
  Dir.glob("*/lib/**/*.rb", base: ARGV.first).each do |path|
    scan.counts[:files] += 1
    file = File.join(ARGV.first, path)
    bytes = File.binread(file)
    digest.update(path).update(0.chr).update(Digest::SHA256.digest(bytes))
    next unless bytes.include?("module_function")

    scan.counts[:matching] += 1
    result = Prism.parse_file(file)
    if result.success?
      scan.visit(result.value)
    else
      scan.counts[:parse_errors] += 1
    end
  end
  puts digest.hexdigest
  p scan.counts.sort.to_h
end
