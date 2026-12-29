# frozen_string_literal: true

require_relative "declaration_coverage"

# Compare the same Ruby sources under two sets of signatures. The shape
# of a delegate comes from its signature, so even the denominator can move.
# Report only counts. The same spelling is no guarantee of the same proof.
class PlaceChanges < Sigfactory::TypeBreakdown
  def compare(before, after)
    first = snapshot(before)
    last = snapshot(after)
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
      changed_to_void: changed.count { last[_1] == ["void"] }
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

    rows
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
  abort "usage: ruby #{$PROGRAM_NAME} TARGET BEFORE_SIG AFTER_SIG" unless ARGV.size == 3
  root, *folders = ARGV
  files = DeclarationCoverage.sources(root)
  abort "no Ruby sources" if files.empty?
  signatures = folders.map { |dir| Dir.glob("**/*.rbs", base: dir).sort.map { File.read(File.join(dir, _1)) } }
  puts JSON.pretty_generate(PlaceChanges.new(files).compare(*signatures))
end
