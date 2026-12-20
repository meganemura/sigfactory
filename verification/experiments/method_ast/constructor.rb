# frozen_string_literal: true

require "rbs"
require "fileutils"
require "tmpdir"
require "open3"
require_relative "source_lookup"

# Check one direct class pair, without loading application code.
module Constructor
  module_function

  Unsupported = SourceLookup::Unsupported
  CORE = { "String" => :str, "Integer" => :int }.freeze
  MODELS = %w[Lookup Super Forward Defaults Dependent Constructor].freeze

  def domain(type)
    case type
    when RBS::Types::Bases::Nil then [:nil]
    when RBS::Types::Bases::Bool then [:bool]
    when RBS::Types::ClassInstance
      key = type.name.to_s.delete_prefix("::")
      raise Unsupported, "unsupported class type" unless type.args.empty? && CORE.key?(key)
      [CORE.fetch(key)]
    when RBS::Types::Optional then (domain(type.type) + [:nil]).uniq
    when RBS::Types::Union then type.types.flat_map { domain(_1) }.uniq
    else raise Unsupported, "unsupported RBS type #{type}"
    end
  end

  def signature(decl, child:)
    members = decl.members
    member = members.first
    unless decl.type_params.empty? && members.one? &&
           member.is_a?(RBS::AST::Members::MethodDefinition) && member.kind == :instance &&
           member.name == :initialize && member.overloads.one? && !member.overloading?
      raise Unsupported, "expected one initialize declaration per class"
    end
    mt = member.overloads.first.method_type
    fn = mt.type
    unless mt.type_params.empty? && !mt.block && fn.is_a?(RBS::Types::Function) &&
           !fn.rest_positionals && fn.trailing_positionals.empty? && !fn.has_keyword? &&
           fn.required_positionals.size == (child ? 1 : 2) && fn.optional_positionals.size == (child ? 1 : 0) &&
           fn.return_type.is_a?(RBS::Types::Bases::Void)
      raise Unsupported, "unsupported initialize signature"
    end
    (fn.required_positionals + fn.optional_positionals).map(&:type)
  end

  def source_pair(source)
    parsed = Prism.parse(source)
    classes = parsed.value.statements.body
    unless parsed.success? && classes.size == 2 && classes.all? { _1.is_a?(Prism::ClassNode) }
      raise Unsupported, "expected two class definitions"
    end
    parent, child = classes
    names = classes.map do |klass|
      body = klass.body
      unless klass.constant_path.is_a?(Prism::ConstantReadNode) && body.is_a?(Prism::StatementsNode) &&
             body.body.one? && body.body.first.is_a?(Prism::DefNode) && !body.body.first.receiver &&
             body.body.first.name == :initialize
        raise Unsupported, "expected only an instance initializer"
      end
      klass.constant_path.name.to_s
    end
    params = parent.body.body.first.parameters
    unless !parent.superclass && child.superclass.is_a?(Prism::ConstantReadNode) &&
           child.superclass.name.to_s == names.first && params && params.requireds.size == 2 &&
           params.compact_child_nodes.all?(Prism::RequiredParameterNode)
      raise Unsupported, "expected direct parent with two required parameters"
    end
    lookup = SourceLookup.read(source, names.last, :initialize)
    unless lookup.slots.map(&:owner) == names.reverse && lookup.slots.all? { _1.kind == :body }
      raise Unsupported, "unexpected lookup"
    end
    node = child.body.body.first
    p = node.parameters
    call = node.body.body.first if node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
    unless p && p.compact_child_nodes.size == 2 && p.requireds.one? && p.optionals.one? &&
           p.requireds.first.is_a?(Prism::RequiredParameterNode) &&
           p.optionals.first.value.is_a?(Prism::LocalVariableReadNode) &&
           p.optionals.first.value.name == p.requireds.first.name &&
           p.optionals.first.name != p.requireds.first.name &&
           call.is_a?(Prism::ForwardingSuperNode) && !call.block
      raise Unsupported, "expected initialize(x, y = x) with bare super"
    end
    names
  end

  def project(source, rbs)
    parent, child = source_pair(source)
    _, directives, decls = RBS::Parser.parse_signature(rbs)
    unless directives.empty? && decls.size == 2 && decls.all? { _1.is_a?(RBS::AST::Declarations::Class) }
      raise Unsupported, "expected two RBS classes"
    end
    by_name = decls.to_h { [_1.name.to_s.delete_prefix("::"), _1] }
    sup = by_name[child]&.super_class
    unless by_name[parent] && !by_name[parent].super_class && sup &&
           sup.name.to_s.delete_prefix("::") == parent && sup.args.empty?
      raise Unsupported, "Ruby and RBS inheritance differ"
    end
    signature(by_name[child], child: true) + signature(by_name[parent], child: false)
  end

  def certificate(types)
    x, y, a, b = types.map { domain(_1) }
    failures = { first: x - a, omitted: x - b, supplied: y - b }.reject { |_, tags| tags.empty? }
    fields = [x, y, a, b].map do |first, *rest|
      "⟨.#{first}, [#{rest.map { ".#{_1}" }.join(', ')}]⟩"
    end
    theorem = if failures.empty?
                "Safe contract := sound (by decide)"
              else
                "¬ Safe contract := fun h => (by decide : check contract ≠ true) (complete h)"
              end
    src = <<~LEAN
      import Constructor
      open Constructor
      def contract : Contract := ⟨#{fields.join(', ')}⟩
      theorem checked : #{theorem}
      #print axioms checked
    LEAN
    [src, failures]
  end

  def check(source, rbs)
    types = project(source, rbs)
    src, failures = certificate(types)
    verify(src)
    { status: failures.empty? ? "verified" : "incompatible", types: types.map(&:to_s), failures: failures }
  end

  def verify(src, models: MODELS)
    Dir.mktmpdir do |dir|
      models.each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
      path = File.join(dir, "Certificate.lean")
      File.write(path, src)
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", path)
      raise "Lean rejected certificate: #{log[-1500..] || log}" unless status.success? && !log.include?("sorryAx")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "json"
  abort "Usage: ruby constructor.rb SOURCE.rb TYPES.rbs" unless ARGV.size == 2
  result = Constructor.check(*ARGV.map { File.read(_1) })
  puts JSON.pretty_generate(result)
  exit 1 unless result[:status] == "verified"
end
