# frozen_string_literal: true

require_relative "memo_result"

module MemoConstructor
  extend self

  def shape(method)
    return if method.receiver || !method.body.is_a?(Prism::StatementsNode)
    if method.parameters
      params = method.parameters.compact_child_nodes
      return unless params.one? && params.first.is_a?(Prism::OptionalParameterNode) &&
                    params.first.value.is_a?(Prism::NilNode)
    end
    return unless method.body.body.one?
    write = method.body.body.first
    return unless write.is_a?(Prism::InstanceVariableOrWriteNode)
    call = write.value
    return unless call.is_a?(Prism::CallNode) && call.name == :new && !call.block && !call.safe_navigation?
    return unless call.receiver.is_a?(Prism::ConstantReadNode) || call.receiver.is_a?(Prism::ConstantPathNode)
    return unless /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(call.receiver.slice)
    return if nodes(call).any? { |n| %i[return_node break_node next_node redo_node retry_node].include?(n.type) }
    write
  end

  def nodes(root)
    all = [root]
    all.each { all.concat(_1.compact_child_nodes) }
    all
  end

  def single_write?(tree, write)
    nodes(tree).select do |n|
      n.respond_to?(:name) && n.name == write.name && n.type.to_s.start_with?("instance_variable_") &&
        !n.is_a?(Prism::InstanceVariableReadNode)
    end == [write]
  end

  # Evidence is from the final completed round in the same run.
  def check(source, path, rbs, name, assignments)
    tree = Prism.parse(source)
    raise ArgumentError unless tree.success?
    statements = tree.value.statements.body
    # A literal require is a trusted dependency, not a declaration.
    statements = statements.drop_while do |n|
      n.is_a?(Prism::CallNode) && n.name == :require && !n.receiver && !n.block &&
        n.arguments&.arguments&.one? && n.arguments.arguments.first.is_a?(Prism::StringNode)
    end
    klass = MemoResult.unique(statements)
    decl = MemoResult.unique(RBS::Parser.parse_signature(rbs).last)
    raise ArgumentError unless klass.is_a?(Prism::ClassNode) && decl.is_a?(RBS::AST::Declarations::Class) &&
                               decl.name.to_s == "::#{klass.constant_path.slice}"
    method = MemoResult.unique(klass.body.body.grep(Prism::DefNode).select { _1.name == name })
    write = shape(method)
    raise ArgumentError unless write && single_write?(klass, write)
    at = write.location.start_line
    row = MemoResult.unique(assignments.select { _1.path == path && _1.line == at && _1.name == write.name.to_s })
    raise ArgumentError unless row.owner == decl.name.to_s && !row.singleton && row.within == name.to_s
    model = "::#{write.value.receiver.slice}"
    raise ArgumentError unless row.type == model
    field = MemoResult.unique(decl.members.grep(RBS::AST::Members::InstanceVariable).select { _1.name == write.name })
    member = MemoResult.unique(decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == name })
    raise ArgumentError unless member.kind == :instance && !member.overloading?
    function = MemoResult.unique(member.overloads).method_type.type
    raise ArgumentError unless function.is_a?(RBS::Types::Function) && !function.has_keyword? &&
                               function.required_positionals.empty? && function.trailing_positionals.empty? &&
                               !function.rest_positionals && function.optional_positionals.size == (method.parameters ? 1 : 0)
    result = function.return_type
    raise ArgumentError unless field.type.to_s == model && result.to_s == Sigfactory::Results.memo_type(model, row.type)
    ids = [model, row.type, result.to_s]
    args = ids.map { ids.index(_1) }
    code = "import MemoConstructor\ndef witness := MemoConstructor.emitted #{args.join(' ')} (by decide)\n"
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness", "MemoResult", "MemoConstructor"]
    if method.parameters
      code = "import MemoOptional\ndef witness := MemoOptional.normal #{args.join(' ')} (by decide) [.cached, .reset] (by decide)\n"
      models += %w[MemoWrites MemoOptional]
    end
    Constructor.verify(code, models: models)
    true
  end

  def inventory(root)
    total = unique = 0
    Dir.glob("app/**/*.rb", base: root).each do |file|
      tree = Prism.parse_file(File.join(root, file))
      raise ArgumentError unless tree.success?
      nodes(tree.value).grep(Prism::DefNode).each do |method|
        write = shape(method)
        next unless write
        total += 1
        unique += 1 if single_write?(tree.value, write)
      end
    end
    { app: File.basename(root), constructors: total, single_file_write: unique }
  end
end

puts JSON.pretty_generate(ARGV.map { MemoConstructor.inventory(_1) }) if $PROGRAM_NAME == __FILE__
