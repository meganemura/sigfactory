# frozen_string_literal: true

require "digest"
require_relative "columns"

# Conditional dependency paths for this one certificate. A path is a
# reason to recheck its conclusion, not a runtime counterexample.
class Changes
  NEXT = {
    "users.github" => "User#github",
    "doc_methods.path" => "DocMethod#path",
    "User#github" => "username keyword",
    "DocMethod#path" => "doc_path keyword",
    "username keyword" => "show call",
    "doc_path keyword" => "show call",
    "initialize" => "stored fields",
    "stored fields" => "field stability",
    "field stability" => "branchname result",
    "substitution" => "branchname result",
    "branchname result" => "show call",
    "show call" => "@branch",
    "snapshot" => "@branch"
  }.freeze

  def initialize(root)
    @original = self.class.methods_for(root)
    @expected = self.class.bang_snapshot(root, @original)
    Columns.report(root, destructive: true) # Check both the baseline and the conditional rewrite.
  end

  GENERATOR = "app/models/git_branchname_generator.rb"

  # Bind the theorem to one token edit and every input read by the checker.
  # No candidate code is executed or rewritten on disk.
  def self.snapshot(root)
    files = Dir.glob(["{app,lib,config}/**/*.rb", "sig/sigfactory/**/*.rbs", "db/schema.rb"], base: root)
    files.to_h do |relative|
      bytes = File.binread(File.join(root, relative))
      bytes = yield(bytes) if block_given? && relative == GENERATOR
      [relative, Digest::SHA256.hexdigest(bytes)]
    end
  end

  def self.bang_snapshot(root, methods)
    call = methods.fetch(:branchname).first.body.body.first
    unless call.is_a?(Prism::CallNode) && call.name == :gsub && call.message_loc.slice == "gsub"
      raise Lifetime::Unsupported, "expected baseline gsub"
    end
    snapshot(root) { |bytes| bytes.insert(call.message_loc.end_offset, "!") }
  end

  def self.methods_for(root)
    file = File.join(root, GENERATOR)
    parsed = Prism.parse_file(file)
    raise Lifetime::Unsupported, "generator parse failure" unless parsed.success?
    owners = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == Branch::OWNER }
    raise Lifetime::Unsupported, "missing generator" unless owners.one? && owners.first.body.is_a?(Prism::StatementsNode)
    owners.first.body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
  end

  def roots(root, out)
    schema = File.read(File.join(root, "db/schema.rb"))
    Columns::TARGETS.each do |table, column|
      Columns.declarations(schema, targets: { table => column })
    rescue Columns::Unsupported => e
      out["#{table}.#{column}"] = e.message
    end
    out.merge!(ReaderAudit.issues(root))
    methods = self.class.methods_for(root)
    { initialize: "initialize", branchname: "substitution" }.each do |name, key|
      nodes = methods[name]
      next if nodes&.one? && @original.fetch(name).first === nodes.first
      out[key] = if name == :branchname && nodes&.one? && nodes.first.body.is_a?(Prism::StatementsNode) &&
                    nodes.first.body.body.last.is_a?(Prism::CallNode) && nodes.first.body.body.last.name == :gsub!
                   "gsub! requires a destructive substitution contract"
                 else
                   "#{name} definition changed"
                 end
    end
    out
  end

  def self.result(status, causes)
    paths = causes.keys.map do |key|
      path = [key]
      path << NEXT.fetch(path.last) until path.last == "@branch"
      path
    end
    { status: status, changes: causes, recheck_paths: paths }
  end

  def compare(root)
    causes = {}
    roots(root, causes)
    if causes.keys == ["substitution"] && self.class.snapshot(root) == @expected
      causes["substitution"] = "gsub! on fresh interpolation with mandatory match"
      return self.class.result(:verified_change, causes).merge(
        theorem: "Bang.verified_change", preserved: "@branch String contents",
        assumptions: ["fresh mutable interpolation", "standard Ruby substitution", "baseline premises"]
      )
    end
    Columns.report(root)
    self.class.result(:verified, causes)
  rescue Lifetime::Unsupported, SourceLookup::Unsupported, RBS::ParsingError, Errno::ENOENT => e
    causes["snapshot"] = e.message if causes.empty?
    self.class.result(:invalidated, causes).merge(blocker: e.message)
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby changes.rb BASELINE CANDIDATE" unless ARGV.length == 2
  report = Changes.new(ARGV.first).compare(ARGV.last)
  puts JSON.pretty_generate(report)
  exit 1 unless %i[verified verified_change].include?(report[:status])
end
