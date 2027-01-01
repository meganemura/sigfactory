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

  # A command can declare a class and call it at top level. Only consider
  # a simple constant receiver after its own direct class statement.
  def self.called_classes(text)
    parsed = Prism.parse(text)
    return [] unless parsed.success?

    classes = []
    used = []
    parsed.value.statements.body.each do |node|
      if node.is_a?(Prism::ClassNode) && node.constant_path.is_a?(Prism::ConstantReadNode) && !node.superclass
        classes << node.name.to_s
      elsif node.is_a?(Prism::CallNode) && node.receiver.is_a?(Prism::ConstantReadNode)
        name = node.receiver.name.to_s
        used << name if classes.include?(name)
      end
    end
    used.uniq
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
      if node.is_a?(Prism::CallNode)
        args = node.arguments&.arguments || []
        # A visibility change names no writer. For a literal eval block,
        # the traversal checks the body itself, including nested sends.
        if %i[send __send__ public_send].include?(node.name)
          first = args.first
          next false if first.is_a?(Prism::SymbolNode) && %w[public private protected].include?(first.unescaped)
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
    classes = commands.flat_map { called_classes(File.read(_1)) }.uniq
    wanted = modules | classes
    return if wanted.empty?

    declared = cli.send(:declarations, project)
    own = workspace.outlines(facts, project.checked_files - scripts - commands).map(&:name)
    wanted.reject! { own.include?(_1) || facts.namespace(_1) || declared.declared?(_1) }
    return if wanted.empty?

    outlines = workspace.outlines(facts, project.checked_files)
    wanted = unambiguous(wanted, outlines, (commands + scripts).map { File.read(_1) })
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
