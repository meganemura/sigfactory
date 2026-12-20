# frozen_string_literal: true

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
    Columns.report(root) # No comparison against an unverified baseline.
    @original = methods_for(root)
  end

  def methods_for(root)
    file = File.join(root, "app/models/git_branchname_generator.rb")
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
    methods = methods_for(root)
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
  exit 1 unless report[:status] == :verified
end
