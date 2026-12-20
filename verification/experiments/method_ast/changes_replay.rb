# frozen_string_literal: true

require_relative "changes"

# Keep signatures unchanged to test whether stale evidence can be reused.
module ChangesReplay
  GENERATOR = "app/models/git_branchname_generator.rb"
  EDITS = {
    column: ["db/schema.rb", 't.string "github"', 't.integer "github"', "users.github"],
    getter: ["app/models/doc_method.rb", "class DocMethod < ActiveRecord::Base",
             "class DocMethod < ActiveRecord::Base\n  def path = 1", "DocMethod#path"],
    constructor: [GENERATOR, "@doc_path = doc_path", "@doc_path = username", "initialize"],
    destructive: [GENERATOR, ".gsub(", ".gsub!(", "substitution"]
  }.freeze

  def self.edit(root, path, from, to, *)
    file = File.join(root, path)
    original = File.read(file)
    raise "stale control" unless original.scan(from).length == 1
    File.write(file, original.sub(from) { to })
  end

  def self.run(base)
    checker = Changes.new(base)
    Dir.mktmpdir do |copy|
      %w[app lib config db/schema.rb sig/sigfactory].each do |relative|
        dest = File.join(copy, relative)
        FileUtils.mkdir_p(File.dirname(dest))
        FileUtils.cp_r(File.join(base, relative), dest)
      end
      EDITS.each do |name, spec|
        file = File.join(copy, spec.first)
        original = File.read(file)
        edit(copy, *spec)
        report = checker.compare(copy)
        expected = name == :destructive ? :verified_change : :invalidated
        raise "missed #{name}" unless report[:status] == expected && report[:changes].keys == [spec.last]
        puts JSON.generate(name => report)
        if name == :destructive
          edit(copy, GENERATOR, "-update-docs-", "update")
          raise "unexpected reuse" unless checker.compare(copy)[:status] == :invalidated
        end
        File.write(file, original)
      end
      edit(copy, GENERATOR, "@username = username\n    @doc_path = doc_path",
           "@doc_path = doc_path\n    @username = username")
      result = checker.compare(copy)
      raise "independent copies should reverify" unless result[:status] == :verified && result[:changes].key?("initialize")
      puts JSON.generate(reordered: result)
      EDITS.each_value { edit(copy, *_1) }
      result = checker.compare(copy)
      raise "lost simultaneous changes" unless result[:changes].keys.sort == EDITS.values.map(&:last).sort
      puts JSON.generate(combined: result)
    end
  end
end

ChangesReplay.run(ARGV.fetch(0)) if $PROGRAM_NAME == __FILE__
