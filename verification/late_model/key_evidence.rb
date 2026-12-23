require "rbs"

# Compare these Shop observations with the narrow RBS forms expected in
# KeyReader. Other shapes need review and are not necessarily incorrect.
module KeyEvidence
  def classify(sig, expected_types)
    declarations = RBS::Parser.parse_signature(sig).last
    methods = declarations.grep(RBS::AST::Declarations::Class)
      .select { |decl| decl.name.to_s.delete_prefix("::") == "KeyReader" }
      .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      .select { |member| member.kind == :instance }.group_by(&:name)
    expected_types.to_h do |slot, expected|
      name, position = Array(slot)
      entries = methods.fetch(name, [])
      status = if entries.empty?
        :missing
      elsif entries.size != 1 || entries.first.overloads.size != 1
        :ambiguous
      else
        fn = entries.first.overloads.first.method_type.type
        type = position ? fn.required_positionals[position]&.type : fn.return_type
        key_status(type, expected)
      end
      [slot, status]
    end
  end

  def key_status(type, expected)
    return :missing unless type
    return :untyped if type.is_a?(RBS::Types::Bases::Any)
    if expected.is_a?(Array)
      return [:unexpected, type.to_s] unless type.is_a?(RBS::Types::Union)
      observed = type.types.map(&:to_s).sort
      return :exact if observed == expected.map { "::#{_1}" }.sort
    elsif type.to_s == "::#{expected}"
      return :exact
    end
    [:unexpected, type.to_s]
  end

  def assert_key_evidence(sig, expected)
    report = classify(sig, expected)
    p report
    assert_empty report.reject { |_, status| [:exact, :untyped].include?(status) }
  end
end
