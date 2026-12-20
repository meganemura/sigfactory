# frozen_string_literal: true

# Measure a fresh base Writer run from an already prepared application.
# Read its facts and checked sources without booting it or writing signatures.
require_relative "../lean/selection"

if $PROGRAM_NAME == __FILE__
  abort "Usage: bundle exec ruby verification/metrics/verified_rbs.rb [APP]" if ARGV.size > 1
  root = File.expand_path(ARGV.first || File.join(__dir__, "../../test/fixture/shop"))
  workspace = Sigfactory::Workspace.new(root)
  facts = workspace.facts or abort "Prepare the application with sigfactory rbs first"
  project = Sigfactory::Project.open(root)
  project.reading(facts.libraries&.loaded || [])
  checked = project.checked_files
  declarations = Sigfactory::Declarations.read(root, project.libraries(Sigfactory::CLI::SIGNATURE))
  writer = VerifiedGeneration::Observed.new(facts, declarations, workspace.outlines(facts, checked),
                                             workspace.contracts, written: workspace.written_variables(checked, facts))
  puts JSON.pretty_generate(VerifiedGeneration.compare(writer))
end
