# frozen_string_literal: true

require_relative "lifetime"

module Branch
  module_function

  OWNER = "GitBranchnameGenerator"
  Unsupported = Lifetime::Unsupported

  def check_body(klass)
    methods = klass.body.body.select { _1.name == :branchname }
    node = methods.first
    unless methods.one? && !node.parameters && node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
      raise Unsupported, "expected one nullary branchname"
    end
    call = node.body.body.first
    unless call.is_a?(Prism::CallNode) && call.name == :gsub && !call.block && !call.safe_navigation? &&
           call.receiver.is_a?(Prism::InterpolatedStringNode) &&
           call.arguments&.arguments&.map(&:slice) == ['/[^a-zA-Z0-9_]/', '"-"'] &&
           call.arguments.arguments.first.is_a?(Prism::RegularExpressionNode) &&
           call.arguments.arguments.last.is_a?(Prism::StringNode)
      raise Unsupported, "unmodeled substitution"
    end
    parts = call.receiver.parts.map do |part|
      case part
      when Prism::StringNode then part.unescaped
      when Prism::EmbeddedStatementsNode
        seq = part.statements&.body
        seq.first.name if seq&.one? && seq.first.is_a?(Prism::InstanceVariableReadNode)
      end
    end
    unless parts == [:@username, "-update-docs-", :@doc_path, "-for-pr"]
      raise Unsupported, "unmodeled interpolation"
    end
  end

  def certificate(root)
    _, src, owners, sigs, ids = Lifetime.certificate(root)
    check_body(owners.fetch(OWNER))
    decls = sigs[OWNER]
    raise Unsupported, "missing or ambiguous class" unless decls&.one?
    methods = decls.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == :branchname }
    unless methods.one? && methods.first.location.source == "def branchname: () ?{ (?) -> untyped } -> ::String"
      raise Unsupported, "expected generated String result"
    end
    params = owners.fetch(OWNER).body.body.find { _1.name == :initialize }.parameters
    unless params && params.requireds.empty? && params.keywords.map(&:name).sort == %i[doc_path username]
      raise Unsupported, "expected two required keywords"
    end
    user, path = %i[username doc_path].map do |key|
      id, arg = ids[[OWNER, :"@#{key}"]]
      raise Unsupported, "missing field proof for #{key}" unless arg == key
      id
    end
    proof = <<~LEAN
      import Branch
      #{src}
      def checkedBranch := Branch.constructed stable#{user} stable#{path} (by decide)
      #print axioms checkedBranch
    LEAN
    [proof, user, path]
  end

  def report(root)
    proof, = certificate(root)
    Constructor.verify(proof, models: Constructor::MODELS + %w[Fields Lifetime Branch])
    { method: "#{OWNER}#branchname", result: "::String", status: "conditional" }
  end
end

puts JSON.pretty_generate(Branch.report(ARGV.fetch(0))) if $PROGRAM_NAME == __FILE__
