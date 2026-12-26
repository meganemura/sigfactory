# frozen_string_literal: true

# Run with bundle exec ruby -Ilib verification/inference/review_evidence.rb
# and one argument. Use the lib directory of the revision under review.
# "claims" requires declaration-level evidence; "patch" and "heredocs"
# need a revision with PatchLeaks. These probes deliberately fail when
# a required link disappears. "rounds" checks a synthetic dependency.
require "tmpdir"

def report(rows, declarations = [])
  Dir.mktmpdir do |dir|
    reader = Sigfactory::PremiseRoots.new(dir)
    declarations.each { reader.declare(_1) } if reader.respond_to?(:declare)
    rows.each { reader.add(_1) }
    reader.lines(json: true).map { JSON.parse(_1) }
  end
end

def roots
  require "sigfactory/premise_roots"
  hand = { "of" => "A#price", "agree" => 0, "message" => "no value seen" }
  unread = { "subject" => "B#price", "kind" => "unread", "at" => "b.rb:1", "what" => "no reader" }
  inputs = [hand, unread, unread.merge("subject" => "C#price"), unread.merge("at" => "b.rb:2")]
  inputs.permutation.each do |rows|
    unknown = report(rows).select { _1["status"] == "unknown" }
    raise "uncovered claim lost" unless unknown.any? { _1.fetch("subjects").include?(hand["of"]) }
    inputs.drop(1).each do |item|
      raise "unread link lost: #{item}" unless unknown.any? do |root|
        root["site"] == item["at"] && root.fetch("subjects").include?(item["subject"])
      end
    end
  end
  puts "24 orders retain the uncovered claim and every unread link"
end

def claims
  require "sigfactory/premise_roots"
  require "sigfactory/hand_lines"
  text = "class X\n  def f: () -> String\n       | (untyped) -> Integer\nend\n"
  declarations = Sigfactory::HandLines.claims("x.rbs" => text)
  rows = declarations.map do |c|
    { "path" => c.path, "line" => c.line, "subject" => c.subject, "type" => c.type,
      "kind" => "unread", "what" => "a line of this form is not asked about" }
  end
  raise "expected two different return claims" unless rows.map { _1["type"] } == %w[String Integer]

  unknown = report(rows, declarations).select { _1["status"] == "unknown" }
  links = unknown.flat_map { _1.fetch("declarations", []) }
  declarations.each do |c|
    key = [c.path, c.line, c.column, c.type, c.subject]
    abort "missing declaration: #{key}" unless links.any? { _1.values_at("path", "line", "column", "type", "subject") == key }
  end
  puts "both overloaded return declarations retained"
end

def patch
  require "sigfactory/patch_leaks"
  leak = Sigfactory::Leaks::Leak.new(path: "x.rbs", line: 2, type: "String", subject: "X#f",
    kind: "result", at: "x.rb:1", what: "nil")
  same = Sigfactory::PatchLeaks::Entry.new(leak:, source: "nil", locals: {}, ending: nil, temporary: "value")
  rename = same.with(leak: leak.with(subject: "X#g"))
  (0..3).each do |old|
    (0..4).each do |size|
      [same, rename].repeated_permutation(size) do |current|
        fresh, removed = Sigfactory::PatchLeaks.compare([same] * old, current)
        raise "lost occurrence" unless fresh.size == [size - old, 0].max && removed == [old - size, 0].max
        raise "rename consumed a surviving subject" unless fresh.count(same) == [current.count(same) - old, 0].max
      end
    end
  end
  puts "124 comparisons conserve occurrences across exact matches and renames"
end

# Model successive cutoffs. The checker proposes a type for a again
# after the first pass. b reads a, while c is independent.
def rounds
  require "sigfactory"
  rows = %w[a b c].map do |name|
    Sigfactory::Results::Decision.new(owner: "X", name:, singleton: false, type: "::String", reason: nil, pure: false)
  end
  decisions = Sigfactory::Results::Decisions.new(methods: rows, variables: [], parameters: [])
  moving = Set.new
  history = []
  loop do
    a, b, c = decisions.methods
    proposed = history.empty? ? nil : "::String"
    found = decisions.with(methods: [a.with(type: proposed), b.with(type: a.type), c])
    found = Sigfactory::Workspace.without_moving(found, moving)
    more = Sigfactory::Workspace.moving(decisions, found) - moving
    decisions = Sigfactory::Workspace.without_moving(found, moving.merge(more))
    history << decisions.methods.map(&:type)
    break if more.empty?

    raise "too many fresh rows" if history.size > rows.size
  end
  cutoff, rechecked, settled = history
  raise "wrong cutoff" unless cutoff == [nil, "::String", "::String"]
  raise "dependent or independent row changed unexpectedly" unless rechecked == [nil, nil, "::String"]
  raise "did not settle on the next check" unless history.size == 3 && settled == rechecked

  p cutoff:, rechecked:, settled:
end

def heredocs
  require "sigfactory/patch_leaks"
  %w[<<DOC <<-DOC <<~DOC].each do |opener|
    ["", '#{1}'].each do |suffix|
      source = lambda do |name, body|
        { "x.rb" => "class X\n  def #{name} = #{opener}\n#{body}#{suffix}\nDOC\nend\n" }
      end
      old = source.call("old", "before")
      same = Sigfactory::PatchLeaks.renames(old, source.call("fresh", "before"))
      raise "missed pure rename" unless same == { "X#old" => "X#fresh" }

      changed = Sigfactory::PatchLeaks.renames(old, source.call("fresh", "after"))
      raise "missed changed #{opener} body" unless changed.empty?
    end
  end
  puts "six pure renames and six edited heredocs distinguished"
end

case ARGV
when ["rounds"] then rounds
when ["heredocs"] then heredocs
when ["roots"] then roots
when ["claims"] then claims
when ["patch"] then patch
else abort "choose roots, claims, patch, heredocs or rounds"
end
