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

  def self.additional(names, files, existing)
    names.filter_map do |name|
      path = Sigfactory::Signatures.path_of(name)
      next if File.exist?(File.join(existing, path))

      body = files[path] or next
      rows = RBS::Parser.parse_signature(body).last
      body if rows.one? && rows.first.is_a?(RBS::AST::Declarations::Module) && rows.first.name.to_s.delete_prefix("::") == name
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
    wanted = scripts.flat_map { names(File.read(_1)) }.uniq
    return if wanted.empty?

    declared = cli.send(:declarations, project)
    own = workspace.outlines(facts, project.checked_files - scripts).map(&:name)
    wanted.reject! { own.include?(_1) || facts.namespace(_1) || declared.declared?(_1) }
    return if wanted.empty?

    outlines = workspace.outlines(facts, project.checked_files)
    files = Sigfactory::Signatures.of(facts, declared, outlines, workspace.contracts)
    bodies = additional(wanted, files, File.join(copy, "sig", "sigfactory"))
    return if bodies.empty?

    File.open(File.join(copy, "sig", "rename_modules.rbs"), "wx") { |out| out.write(bodies.join("\n")) }
  end
end

if $PROGRAM_NAME == __FILE__
  require "sigfactory"
  require "sigfactory/cli"
  RenameModules.write(ARGV.fetch(0))
end
