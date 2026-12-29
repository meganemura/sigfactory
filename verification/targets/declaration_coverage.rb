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

# Compare the same Ruby sources under two sets of signatures. The shape
# of a delegate comes from its signature, so even the denominator can move.
# Report only counts. The same spelling is no guarantee of the same proof.
class DeclarationCoverage::PlaceChanges < Sigfactory::TypeBreakdown
  def compare(before, after)
    first, before_void = snapshot(before)
    last, after_void = snapshot(after)
    shared = first.keys & last.keys
    typed = shared.select { first[_1] && last[_1] }
    changed = typed.reject { first[_1] == last[_1] }
    removed = first.keys - shared
    added = last.keys - shared
    {
      before: first.size, after: last.size,
      removed: removed.size, removed_typed: removed.count { first[_1] },
      added: added.size, added_typed: added.count { last[_1] },
      lost: shared.count { first[_1] && !last[_1] },
      gained: shared.count { !first[_1] && last[_1] },
      stayed_untyped: shared.count { !first[_1] && !last[_1] },
      same_spelling: typed.size - changed.size, changed_spelling: changed.size,
      changed_to_void: changed.count { after_void.include?(_1) && !before_void.include?(_1) }
    }
  end

  private

  # Let the production counter decide which places exist and which
  # lack a type, including ambiguous parameter lists and overloads.
  def snapshot(signatures)
    @places = @variables.map { |owner, name| [owner, ["ivar", name.to_s]] }
    missing = Set.new
    counts = measure(signatures) { |key, slot| missing << [key, slot] }
    raise ArgumentError, counts[:reason] unless counts[:total]

    rows = @places.to_h do |key, slot|
      place = [key, slot]
      [place, missing.include?(place) ? nil : spelling(key, slot)]
    end
    raise "inconsistent place inventory" unless rows.size == counts[:total][:total] && rows.values.count(nil) == missing.size

    # An untyped overload still contributes to the spelling, but only
    # concrete results determine whether callers are to ignore the value.
    ignored = rows.keys.select { |key, slot| !slot && void?(@functions.fetch(key, [])) }.to_set
    [rows, ignored]
  end

  def slots(key, shapes, mappings)
    @places << [key, nil]
    super.tap { |slots| slots.each { @places << [key, _1] } }
  end

  def collect(declarations, owner, methods, variables)
    super
    @functions = methods
    @stores = variables
  end

  def spelling(key, slot)
    return [@stores.fetch([key, slot.last.to_sym]).to_s] if slot&.first == "ivar"

    @functions.fetch(key).map do |function|
      (slot ? parameter_types(function).fetch(slot) : function.return_type).to_s
    end.uniq.sort
  end
end

if $PROGRAM_NAME == __FILE__
  changes = ARGV.first == "--changes" && ARGV.shift
  abort "usage: ruby #{$PROGRAM_NAME} [--changes] TARGET DEFAULT_SIG FULL_SIG" unless ARGV.size == 3
  root, *folders = ARGV
  files = DeclarationCoverage.sources(root)
  abort "no Ruby sources in #{root}" if files.empty?
  inputs = folders.map { |dir| Dir.glob("**/*.rbs", base: dir).sort.map { File.read(File.join(dir, _1)) } }
  if changes
    puts JSON.pretty_generate(DeclarationCoverage::PlaceChanges.new(files).compare(*inputs))
    exit
  end
  inventory = Sigfactory::TypeBreakdown.new(files)
  reports = %w[default full].zip(inputs).to_h { |setting, signatures| [setting, inventory.measure(signatures)] }
  puts JSON.pretty_generate({ files: files.size }.merge(reports))
end
