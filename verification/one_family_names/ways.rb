# frozen_string_literal: true

# Asks a rule on paper about 13 small programs. The rule edits a call `x.m`
# on an untyped receiver where every definition of m is the target's. This
# file reads the rule's conditions as they are worded, renames where they
# hold, and runs the program before and after.
#
#   ruby ways.rb          one line a program
#   ONLY=text ruby ways.rb
require "prism"
require "open3"
require "tmpdir"
require "fileutils"

OLD = "vote_limit"
NEW = "ballot_cap"
STORY = "class Story\n  def vote_limit = 3\nend\n"
SHOWN = "def shown(x) = x.vote_limit\n"
RAILS = "require \"active_support/all\"\nrequire \"active_support/ordered_options\"\nrequire \"active_support/encrypted_configuration\"\n"

# boot: what the booted app holds. late: the app's other files. run: a value.
CASES = {
  "one def, one call" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, run: "shown(Story.new)" },
  "nil" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, run: "shown(nil)" },
  "a delegator" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, run: "require \"delegate\"; shown(SimpleDelegator.new(Story.new))" },
  "a stand-in class in a test" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, late: { "test/fake.rb" => "class FakeStory\n  def vote_limit = 1\nend\n" }, run: "shown(FakeStory.new)" },
  "Class.new in a test" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, late: { "test/fake.rb" => "FAKE = Class.new do\n  def vote_limit = 1\nend\n" }, run: "shown(FAKE.new)" },
  "def on one object in a test" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, late: { "test/fake.rb" => "FAKE = Object.new\ndef FAKE.vote_limit = 1\n" }, run: "shown(FAKE)" },
  "a def in a script" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, late: { "script/import.rb" => "class OldStory\n  def vote_limit = 1\nend\n" }, run: "shown(OldStory.new)" },
  "a setting written and read" => { boot: { "a_config.rb" => "#{RAILS}SETTINGS = ActiveSupport::InheritableOptions.new\nSETTINGS.vote_limit = 5\n", "story.rb" => STORY, "shown.rb" => SHOWN }, run: "shown(SETTINGS)" },
  "a key of the encrypted credentials" => { boot: { "a_config.rb" => <<~R, "story.rb" => STORY, "shown.rb" => SHOWN }, run: "shown(CREDENTIALS)" },
    #{RAILS}CREDENTIALS = ActiveSupport::EncryptedConfiguration.new(config_path: "credentials.yml.enc", key_path: "master.key", env_key: "NONE", raise_if_missing_key: true)
  R
  "a counter with += on it" => { boot: { "story.rb" => "class Story\n  def initialize = @limit = 3\n  def vote_limit = @limit\n  def vote_limit=(value)\n    @limit = value\n  end\nend\n", "shown.rb" => "def shown(x) = x.vote_limit += 1\n" }, run: "shown(Story.new)" },
  "a default with ||= on it" => { boot: { "story.rb" => "class Story\n  attr_accessor :limit\n  def vote_limit = limit\n  def vote_limit=(value)\n    self.limit = value\n  end\nend\n", "shown.rb" => "def shown(x) = x.vote_limit ||= 1\n" }, run: "shown(Story.new)" },
  "a column that structure.sql alone names" => { boot: { "a_db.rb" => <<~R, "story.rb" => STORY, "shown.rb" => SHOWN }, late: { "db/structure.sql" => "CREATE VIEW stats AS SELECT 7 AS vote_limit;\n" }, run: "shown(Report.find_by_sql(\"SELECT * FROM stats\").first)" },
    require "active_record"
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
    ActiveRecord::Base.connection.execute("CREATE TABLE reports (id INTEGER)")
    ActiveRecord::Base.connection.execute(File.read("db/structure.sql"))
    class Report < ActiveRecord::Base; end
  R
  "a key of a JSON file" => { boot: { "story.rb" => STORY, "shown.rb" => SHOWN }, late: { "test/fixtures/payload.json" => "{\"vote_limit\": 7}\n" }, run: "require \"json\"; require \"ostruct\"; shown(JSON.parse(File.read(\"test/fixtures/payload.json\"), object_class: OpenStruct))" }
}.freeze

# The conditions 1, 3, 4, and 6 as worded. The gems' texts of condition 2 do
# not hold the name, which was made up.
module Rule
  module_function

  def walk(node, &) = (yield node; node.compact_child_nodes.each { walk(_1, &) })

  # Why the rule does not hold, or nil.
  def refused(boot, late)
    defs = boot.values.flat_map { |text| definers(text) }
    return "1 another def in the booted app" unless defs.uniq == ["Story"]

    boot.merge(late).each do |path, text|
      # Its own texts are Ruby, templates, and YAML.
      next unless path.end_with?(".rb", ".erb", ".yml")

      walk(Prism.parse(text).value) do |node|
        return "3 #{path} spells it" if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.match?(/\b#{OLD}\b/)
        return "4 #{path} has a method_missing" if node.is_a?(Prism::DefNode) && node.name == :method_missing
      end
      return "6 the new name stands in #{path}" if text.include?(NEW)
    end
    nil
  end

  # The classes whose body has a def of the name, "(other)" outside one.
  def definers(text, node = Prism.parse(text).value, owner = "(other)", found = [])
    owner = node.constant_path.slice if node.is_a?(Prism::ClassNode)
    found << (node.receiver ? "(other)" : owner) if node.is_a?(Prism::DefNode) && node.name.to_s == OLD
    node.compact_child_nodes.each { definers(text, _1, owner, found) }
    found
  end

  # The edits of a rename: the family's defs, and every call by the name.
  def renamed(text, node = Prism.parse(text).value, owner = nil, places = [])
    top = owner.nil?
    owner = node.constant_path.slice if node.is_a?(Prism::ClassNode)
    places << node.name_loc if node.is_a?(Prism::DefNode) && node.name.to_s == OLD && owner == "Story" && !node.receiver
    places << node.message_loc if node.is_a?(Prism::CallNode) && node.name.to_s == OLD
    places << node.message_loc if [Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode].any? { _1 === node } && node.read_name.to_s == OLD
    node.compact_child_nodes.each { renamed(text, _1, owner || "(other)", places) }
    return places unless top

    places.sort_by { -_1.start_offset }.each_with_object(text.dup) { |at, out| out[at.start_offset...at.end_offset] = NEW }
  end
end

def value(boot, late, run)
  Dir.mktmpdir do |dir|
    boot.merge(late).each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")); File.write("#{dir}/#{path}", text) }
    if boot.values.any? { _1.include?("credentials.yml.enc") }
      File.write("#{dir}/master.key", "a" * 32)
      Open3.capture2e("ruby", "-W0", "-e", "#{RAILS}ActiveSupport::EncryptedConfiguration.new(config_path: \"credentials.yml.enc\", key_path: \"master.key\", env_key: \"NONE\", raise_if_missing_key: true).write(\"vote_limit: 9\\n\")", chdir: dir)
    end
    files = [*boot.keys.sort, *late.keys.grep(/\.rb\z/)]
    code = "#{files.inspect}.each { load \"./\#{_1}\" }; print((begin; #{run}; rescue NoMethodError; \"NoMethodError\"; end).inspect)"
    out, err, = Open3.capture3("ruby", "-W0", "-e", code, chdir: dir)
    out.empty? ? err.lines.first.to_s.strip : out
  end
end

rows = CASES.select { |name, _| !ENV["ONLY"] || name.include?(ENV["ONLY"]) }.map do |name, given|
  Thread.new do
    boot, late, run = given.values_at(:boot, :late, :run)
    late ||= {}
    why = Rule.refused(boot, late)
    before = value(boot, late, run)
    next "refused #{name}: #{why}" if why

    after = value(boot.transform_values { Rule.renamed(_1) }, late.to_h { |path, text| [path, path.end_with?(".rb") ? Rule.renamed(text) : text] }, run)
    "#{before == after ? "same   " : "CHANGED"} #{name}: #{before}, then #{after}"
  end
end.map(&:value)
puts rows, "#{rows.count { _1.start_with?("CHANGED") }} of #{rows.size} changed"
