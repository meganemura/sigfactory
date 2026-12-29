# frozen_string_literal: true

require "fileutils"
require "prism"
require_relative "../../lean_to_ruby/graph"
require_relative "../../lean_to_ruby/signatures"

root = File.expand_path("../..", __dir__)
output = ARGV.fetch(0, File.join(root, "lib/sigfactory/core/derived.rb"))
Dir.mktmpdir do |dir|
  %w[CoreRuby CoreRubyCheck DeriveRbs ExpressionRules DerivePlan DeriveArgument DeriveLibrary DeriveArms].each do |name|
    FileUtils.cp("#{root}/verification/lean/#{name}.lean", dir)
  end
  driver = File.join(dir, "Generate.lean")
  File.write(driver, <<~LEAN)
    import DeriveLibrary
    import DeriveArms
    #{File.read("#{root}/lean_to_ruby/Export.lean")}
    run_cmd Lean.Elab.Command.liftCoreM do
      for n in ["Program", "ClassDef", "MethodDef", "Ty", "Expr", "Chain.Rbs"] do
        let layout ← ExportRuby.layout ("Sigfactory.CoreRuby." ++ n).toName
        IO.println ("LAYOUT " ++ layout.compress)
      let roots := #[`Sigfactory.CoreRuby.Chain.dispatch, `Sigfactory.CoreRuby.Chain.writeArgument, `Sigfactory.CoreRuby.Chain.writeLibrary, `Sigfactory.CoreRuby.Chain.sameArms, `Sigfactory.CoreRuby.Program.usedSites,
                     `Sigfactory.CoreRuby.Program.usedHyps]
      for d in ← ExportRuby.graph roots `Sigfactory do
        IO.println ("DECL " ++ d.compress)
  LEAN
  out = LeanToRuby.run("#{root}/bin/lean-run", "--check", driver)
  raise "Incomplete proof" if out.include?("sorryAx")
  layouts = out.lines.grep(/^LAYOUT /) { JSON.parse(_1.delete_prefix("LAYOUT ")) }
  decls = out.lines.grep(/^DECL /) { JSON.parse(_1.delete_prefix("DECL ")) }
  raise "Incomplete export" unless layouts.size == 6 && decls.any? { _1.first == "Sigfactory.CoreRuby.Chain.dispatch" }
  graph = LeanToRuby::Graph.new("Sigfactory.CoreRuby", layouts, decls)
  ruby = graph.generate("SigfactoryDerivedCore")
  aliases = %w[ClassId MethodName IvarName].to_h { |name| ["Sigfactory.CoreRuby.#{name}", "::String"] }
  rbs = graph.signatures("SigfactoryDerivedCore", aliases: aliases)
  raise "Expected a Ruby output path" unless output.end_with?(".rb")
  File.write(ARGV.empty? ? File.join(root, "sig/derived.rbs") : output.delete_suffix(".rb") + ".rbs", rbs)
  raise "Invalid output" unless Prism.parse(ruby).success?
  File.write(output, ruby)
end
