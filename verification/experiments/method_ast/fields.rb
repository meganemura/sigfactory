# frozen_string_literal: true

require_relative "generated_constructors"

module Fields
  module_function

  def bindings(method, member)
    p = method.parameters
    return unless p && member && member.overloads.one? && !member.overloading?
    mt = member.overloads.first.method_type
    fn = mt.type
    return unless mt.type_params.empty? && fn.is_a?(RBS::Types::Function) && !mt.block&.required
    return unless p.compact_child_nodes == p.requireds + p.keywords &&
                  p.requireds.all?(Prism::RequiredParameterNode) && p.keywords.all?(Prism::RequiredKeywordParameterNode)
    return unless fn.required_positionals.size == p.requireds.size && fn.optional_positionals.empty? &&
                  fn.trailing_positionals.empty? && !fn.rest_positionals && !fn.rest_keywords &&
                  fn.optional_keywords.empty? && fn.required_keywords.keys.sort == p.keywords.map(&:name).sort
    pairs = p.requireds.map(&:name).zip(fn.required_positionals) + fn.required_keywords.to_a
    pairs.to_h.transform_values(&:type) if pairs.to_h.length == pairs.length
  end

  def lean_type(tags)
    "⟨.#{tags.first}, [#{tags.drop(1).map { ".#{_1}" }.join(', ')}]⟩"
  end

  def collect(name, method, decls, proofs, rows)
    return unless method.body.is_a?(Prism::StatementsNode) && decls&.one? && decls.first.type_params.empty?
    args = bindings(method, GeneratedConstructors.initializer(decls))
    return unless args
    writes = method.body.body.map do |s|
      return unless s.is_a?(Prism::InstanceVariableWriteNode) && s.value.is_a?(Prism::LocalVariableReadNode) &&
                    args.key?(s.value.name)
      [s.name, s.value.name]
    end
    fields = decls.first.members.grep(RBS::AST::Members::InstanceVariable).group_by(&:name)
    destinations = writes.map(&:first).uniq
    body = writes.map { |dst, src| "(#{destinations.index(dst)}, #{args.keys.index(src)})" }.join(", ")
    writes.to_h.each do |dst, src|
      row = { owner: name, field: dst, argument: src, input: args.fetch(src).to_s }
      rows << row
      if args.fetch(src).is_a?(RBS::Types::Bases::Any)
        row[:result] = :untyped
        next
      end
      unless fields[dst]&.one?
        row[:result] = :missing_field
        next
      end
      output = fields[dst].first.type
      row[:output] = output.to_s
      from = Constructor.domain(args.fetch(src))
      to = Constructor.domain(output)
      unless (from - to).empty?
        row[:result] = :not_included
        next
      end
      id = proofs.size
      proofs << <<~LEAN
        theorem field#{id} : Stored [#{body}] #{destinations.index(dst)} #{args.keys.index(src)}
            #{lean_type(from)} #{lean_type(to)} := preserves (by decide)
        #print axioms field#{id}
      LEAN
      yield id, row, destinations if block_given?
      row[:result] = :verified
    rescue Constructor::Unsupported
      row[:result] = :unsupported
    end
  end

  def report(root)
    sigs = GeneratedConstructors.signatures(root)
    owners = Hash.new { |h, k| h[k] = [] }
    files = Dir.glob("#{root}/{app,lib}/**/*.rb")
    raise "missing source" if files.empty?
    files.each do |file|
      parsed = Prism.parse_file(file)
      raise "cannot parse #{file}" unless parsed.success?
      GeneratedConstructors.walk(parsed.value) do |node, ancestors|
        next unless node.is_a?(Prism::ClassNode)
        top = ancestors.size == 2 && node.constant_path.is_a?(Prism::ConstantReadNode)
        owners[GeneratedConstructors.owner(ancestors + [node])] << (top ? node : nil)
      end
    end
    proofs = []
    rows = []
    owners.each do |name, nodes|
      next unless nodes.length == 1 && nodes.first&.body.is_a?(Prism::StatementsNode)
      methods = nodes.first.body.body.grep(Prism::DefNode).select { _1.name == :initialize && !_1.receiver }
      collect(name, methods.first, sigs[name], proofs, rows) if methods.one?
    end
    unless proofs.empty?
      Constructor.verify("import Fields\nopen Fields\n" + proofs.join, models: Constructor::MODELS + ["Fields"])
    end
    { checked: proofs.size, fields: rows }
  end
end

puts JSON.pretty_generate(Fields.report(ARGV.fetch(0))) if $PROGRAM_NAME == __FILE__
