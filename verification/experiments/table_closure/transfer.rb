# frozen_string_literal: true

require "prism"
require "rbs"

# Verify one syntactic route. The producer's contract, absence of mutation
# and actual method dispatch are separate obligations. Never infer a type
# from the consumer and then use it to justify the producer.
module Transfer
  module_function

  def direct(call, name)
    call.is_a?(Prism::CallNode) && call.name == name && !call.safe_navigation?
  end

  def one(nodes)
    nodes&.one? ? nodes.first : nil
  end

  def simple_block(call)
    block = call.block
    return unless block.is_a?(Prism::BlockNode)
    return unless block.parameters.is_a?(Prism::BlockParametersNode) && block.parameters.locals.empty?

    args = block.parameters.parameters
    return unless args && args.compact_child_nodes.one?
    arg = one(args.requireds)
    return unless arg.is_a?(Prism::RequiredParameterNode) && block.body.is_a?(Prism::StatementsNode)

    [arg.name, one(block.body.body)]
  end

  def local(node, name)
    node.is_a?(Prism::LocalVariableReadNode) && node.depth.zero? && node.name == name
  end

  def route(node, producer)
    return false unless direct(node, :map) && !node.arguments

    filter = node.receiver
    return false unless direct(filter, :filter_map) && !filter.arguments && filter.receiver
    input, make = simple_block(filter)
    return false unless direct(make, producer) && !make.receiver && !make.block
    return false unless local(one(make.arguments&.arguments), input)

    record, build = simple_block(node)
    return false unless direct(build, :new) && !build.receiver && !build.block
    keywords = one(build.arguments&.arguments)
    return false unless keywords.is_a?(Prism::KeywordHashNode)
    spread = one(keywords.elements)
    spread.is_a?(Prism::AssocSplatNode) && local(spread.value, record)
  end

  def same_record(signature)
    decl = one(RBS::Parser.parse_signature(signature).last)
    return unless decl.is_a?(RBS::AST::Declarations::Class) && decl.members.size == 2
    return unless decl.members.all? { _1.is_a?(RBS::AST::Members::MethodDefinition) && _1.overloads.one? }
    producer = one(decl.members.select { _1.kind == :singleton })
    init = one(decl.members.select { _1.kind == :instance && _1.name == :initialize })
    return unless producer && init
    return unless [producer, init].all? { _1.overloads.first.method_type.type_params.empty? }

    result = producer.overloads.first.method_type.type.return_type
    return unless result.is_a?(RBS::Types::Union) && result.types.size == 2
    return unless result.types.any? { _1.is_a?(RBS::Types::Bases::Nil) }

    record = one(result.types.grep(RBS::Types::Record))
    return unless record && record.optional_fields.empty? && !record.fields.empty?
    return if record.fields.values.any? { _1.to_s.match?(/\b(untyped|void|top|Object|bot|self|instance|class)\b/) }

    fn = init.overloads.first.method_type.type
    return unless fn.required_positionals.empty? && fn.trailing_positionals.empty? &&
                  fn.optional_positionals.empty? && !fn.rest_positionals && !fn.rest_keywords

    keys = fn.required_keywords.merge(fn.optional_keywords)
    return unless keys.transform_values(&:type) == record.fields

    [decl.name.to_s.delete_prefix("::"), producer.name, keys.size]
  end

  def check(source, signature)
    owner, name, size = same_record(signature)
    return [] unless owner
    parsed = Prism.parse(source)
    return [] unless parsed.success? && !parsed.data_loc

    klass = one(parsed.value.statements.body)
    return [] unless klass.is_a?(Prism::ClassNode) && klass.constant_path.slice.delete_prefix("::") == owner
    return [] unless klass.body.is_a?(Prism::StatementsNode)

    klass.body.body.grep(Prism::SingletonClassNode).flat_map do |group|
      next [] unless group.expression.is_a?(Prism::SelfNode) && group.body.is_a?(Prism::StatementsNode)

      group.body.body.grep(Prism::DefNode).filter_map do |method|
        next if method.receiver || !method.body.is_a?(Prism::StatementsNode)

        chain = one(method.body.body)
        chain = chain.receiver if direct(chain, :freeze) && !chain.arguments && !chain.block
        [chain.location.start_line, size] if route(chain, name)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  matches = Transfer.check(File.read(ARGV.fetch(0)), File.read(ARGV.fetch(1)))
  puts "matching routes #{matches.size}, keyword pairs #{matches.sum(&:last)}"
end
