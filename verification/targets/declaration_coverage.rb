# frozen_string_literal: true

# Compare two generated signature directories against a single inventory
# of application Ruby. This reads the target statically, including when
# default init has no results.json. It neither executes the target nor
# estimates which calls or contracts have been verified. The counting is
# lib/sigfactory/type_breakdown.rb, which the command prints from too.
require_relative "../../lib/sigfactory"
require "json"

module DeclarationCoverage
  # The Ruby files that init has the checker read, with their text: app/,
  # lib/, and the folders the booted app autoloads from beside them.
  # pages_sample.rb asks stats for the same folders, since a sample that
  # counts over others cannot be compared with it. A folder with no facts has app/ and lib/ alone.
  def self.sources(root)
    Dir.glob(folders(root).map { "#{_1}/**/*.rb" }, base: root).uniq.sort.to_h do |path|
      text = File.read(File.join(root, path))
      raise ArgumentError, "invalid Ruby in #{path}" unless Prism.parse(text).success?

      [path, text]
    end
  end

  # Those folders, as far as the app has them.
  def self.folders(root)
    facts = File.join(root, Sigfactory::Workspace::FACTS)
    patterns = File.file?(facts) ? JSON.parse(File.read(facts)).dig("inputs", "patterns") : []
    Sigfactory::TypeBreakdown.folders(patterns || []).select { File.directory?(File.join(root, _1)) }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby #{$PROGRAM_NAME} TARGET DEFAULT_SIG FULL_SIG" unless ARGV.size == 3
  root, *folders = ARGV
  files = DeclarationCoverage.sources(root)
  abort "no Ruby sources in #{root}" if files.empty?
  inventory = Sigfactory::TypeBreakdown.new(files)
  reports = %w[default full].zip(folders).to_h do |setting, folder|
    signatures = Dir.glob(File.join(folder, "**/*.rbs")).sort.map { File.read(_1) }
    [setting, inventory.measure(signatures)]
  end
  puts JSON.pretty_generate({ files: files.size }.merge(reports))
end
