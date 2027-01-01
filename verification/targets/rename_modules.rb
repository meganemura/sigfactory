# frozen_string_literal: true

require "prism"
require "rbs"

# A rename reads scripts the ordinary check omits. Recover declarations
# from those scripts in the search copy only. A declaration says nothing
# about whether a prepend runs or which implementation wins.
module RenameModules
  def self.names(text)
    return [] unless text.include?("prepend")

    parsed = Prism.parse(text)
    return [] unless parsed.success?

    defined = parsed.value.statements.body.filter_map do |node|
      node.name.to_s if node.is_a?(Prism::ModuleNode) && node.constant_path.is_a?(Prism::ConstantReadNode)
    end
    used = []
    parsed.value.breadth_first_search do |node|
      if node.is_a?(Prism::CallNode) && node.name == :prepend && node.receiver && node.arguments
        node.arguments.arguments.each { |arg| used << arg.name.to_s if arg.is_a?(Prism::ConstantReadNode) }
      end
      false
    end
    defined & used
  end

  # A command can call a method immediately after defining it. No load,
  # callback or argument expression may run between the two statements.
  def self.called_classes(text)
    parsed = Prism.parse(text)
    return [] unless parsed.success?

    body = parsed.value.statements.body
    body = body.drop(1) if body.first && environment?(body.first)
    return [] unless body.size == 2

    klass, call = body
    return [] unless klass.is_a?(Prism::ClassNode) && klass.constant_path.is_a?(Prism::ConstantReadNode) && !klass.superclass
    return [] unless call.is_a?(Prism::CallNode) && call.receiver.is_a?(Prism::ConstantReadNode) && call.receiver.name == klass.name
    return [] if call.arguments || call.block

    return [] unless klass.body.is_a?(Prism::StatementsNode)

    definitions = klass.body.body
    if definitions.one? && definitions.first.is_a?(Prism::SingletonClassNode)
      singleton = definitions.first
      return [] unless singleton.expression.is_a?(Prism::SelfNode)

      return [] unless singleton.body.is_a?(Prism::StatementsNode)

      definitions = singleton.body.body
      public_part = definitions.take_while { !visibility?(_1) }
      return [] unless definitions.all? { visibility?(_1) || (_1.is_a?(Prism::DefNode) && !_1.receiver) }
    else
      return [] unless definitions.all? { _1.is_a?(Prism::DefNode) && _1.receiver.is_a?(Prism::SelfNode) }

      public_part = definitions
    end
    return [] unless public_part.any? { _1.name == call.name }
    return [] unless definitions.count { _1.is_a?(Prism::DefNode) && _1.name == call.name } == 1

    [klass.name.to_s]
  end

  def self.visibility?(node)
    node.is_a?(Prism::CallNode) && !node.receiver && !node.arguments && !node.block && %i[private protected].include?(node.name)
  end

  def self.environment?(node)
    node.is_a?(Prism::CallNode) && node.slice.match?(%r{\Arequire File\.expand_path\(["'](?:\.\./)+config/environment["'], File\.dirname\(__FILE__\)\)\z})
  end

  # Scripts can compute both a selector and a constant name, or save a
  # writer to invoke elsewhere. A direct assignment check cannot rule
  # those out. Skip the extra declarations for the entire set of scripts.
  INDIRECT = %i[
    send __send__ public_send method public_method instance_method public_instance_method
    const_set remove_const autoload stub_const alias_method eval class_eval module_eval instance_eval
  ].freeze

  def self.indirect?(text)
    parsed = Prism.parse(text)
    return true unless parsed.success?

    parsed.value.breadth_first_search do |node|
      # A block converted from a value can itself be a constant writer.
      if node.is_a?(Prism::BlockArgumentNode)
        next true unless node.expression.is_a?(Prism::SymbolNode)
      end
      if node.is_a?(Prism::CallNode)
        args = node.arguments&.arguments || []
        # A fixed zero-argument call names its method just like a direct
        # call. Keep rejecting writers and dispatchers. For a literal eval block,
        # the traversal checks the body itself, including nested sends.
        if %i[send __send__ public_send].include?(node.name)
          first = args.first
          if first.is_a?(Prism::SymbolNode)
            next false if %w[public private protected].include?(first.unescaped)
            next false if args.one? && !node.block && first.unescaped.match?(/\A[a-z_]\w*[?!]?\z/) && !INDIRECT.include?(first.unescaped.to_sym)
          end
        end
        next false if %i[class_eval module_eval instance_eval].include?(node.name) && args.empty? && node.block.is_a?(Prism::BlockNode)
      end
      node.is_a?(Prism::AliasMethodNode) ||
        (node.is_a?(Prism::CallNode) && INDIRECT.include?(node.name)) ||
        (node.is_a?(Prism::SymbolNode) && INDIRECT.any? { _1.to_s == node.unescaped })
    end
  end

  # The writer combines openings of a name. Two commands may instead
  # define unrelated classes, even if only one calls its class by name.
  def self.unambiguous(names, outlines, texts)
    return [] if texts.any? { indirect?(_1) }

    counts = outlines.map(&:name).tally
    unique = names.select { counts[_1] == 1 }
    unique - Sigfactory::ClosedWorld.constants_given(texts, unique, beside: true)
  end

  def self.additional(names, files, existing, kind = RBS::AST::Declarations::Module)
    names.filter_map do |name|
      path = Sigfactory::Signatures.path_of(name)
      next if File.exist?(File.join(existing, path))

      body = files[path] or next
      rows = RBS::Parser.parse_signature(body).last
      body if rows.one? && rows.first.is_a?(kind) && rows.first.name.to_s.delete_prefix("::") == name
    end
  end

  # Read the same facts that checked --frozen just validated. Only the
  # skeletons are needed here, without any inferred method results.
  def self.write(copy)
    workspace = Sigfactory::Workspace.new(Dir.pwd)
    facts = workspace.facts or abort "missing facts for rename"
    cli = Sigfactory::CLI.new
    project = Sigfactory::Project.open(Dir.pwd)
    cli.send(:read_as, project, facts)
    scripts = project.only_read.select { _1.end_with?(".rake", ".rb") && !_1.start_with?("test/", "spec/") }
    commands = project.only_read.select { _1.start_with?("script/", "bin/") && File.extname(_1).empty? }
    modules = scripts.flat_map { names(File.read(_1)) }.uniq
    inputs = project.only_read.to_h { |path| [path, File.read(path)] }
    classes = commands.flat_map do |command|
      called_classes(inputs.fetch(command)).reject do |name|
        inputs.any? { |path, text| path != command && text.match?(/\b#{Regexp.escape(name)}\b/) }
      end
    end
    wanted = modules | classes
    return if wanted.empty?

    declared = cli.send(:declarations, project)
    own = workspace.outlines(facts, project.checked_files - scripts - commands).map(&:name)
    wanted.reject! { own.include?(_1) || facts.namespace(_1) || declared.declared?(_1) }
    return if wanted.empty?

    outlines = workspace.outlines(facts, project.checked_files)
    wanted = unambiguous(wanted, outlines, inputs.values)
    return if wanted.empty?

    files = Sigfactory::Signatures.of(facts, declared, outlines, workspace.contracts)
    existing = File.join(copy, "sig", "sigfactory")
    bodies = additional(wanted & modules, files, existing)
    bodies.concat(additional(wanted & classes, files, existing, RBS::AST::Declarations::Class))
    return if bodies.empty?

    File.open(File.join(copy, "sig", "rename_modules.rbs"), "wx") { |out| out.write(bodies.join("\n")) }
  end
end

if $PROGRAM_NAME == __FILE__
  require "sigfactory"
  require "sigfactory/cli"
  RenameModules.write(ARGV.fetch(0))
end
