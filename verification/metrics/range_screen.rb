# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require "open3"
require "json"

# Direct textual overlaps only. Neither a lookup proof nor a promotion gate.
module RangeScreen
  QUERIES = %w[Time.at Time.utc Range#each Range#map Enumerable#map].freeze

  HOOKS = %w[method_added singleton_method_added].freeze

  def self.counts(texts)
    sites = texts.sum do |_, source|
      parsed = Prism.parse(source)
      raise "parse failure" unless parsed.success?
      count = 0
      parsed.value.breadth_first_search do |node|
        count += 1 if node.is_a?(Prism::CallNode) && %i[define_method define_singleton_method].include?(node.name)
        false
      end
      count
    end
    rows = Sigfactory::Redefined.definitions(texts)
    dynamic = rows.select { |r| %w[define_method define_singleton_method].include?(r.label) }
    hook_rows = rows.group_by do |row|
      if !row.names
        :unbounded
      elsif row.names.any? { |pattern| HOOKS.any? { |name| pattern === name } }
        :possible_hook
      else
        :other
      end
    end.transform_values(&:size)
    hits = QUERIES.to_h do |q|
      owner, side, name = q.partition(/[.#]/)
      probe = Sigfactory::Redefined::Definition.new("", 0, 0, [owner], side == ".", [name], "def", true, true)
      [q, rows.count { |r| Sigfactory::Redefined.same?(probe, r) }]
    end
    { files: texts.size, rows: rows.size, direct_sites: sites, dynamic_rows: dynamic.size,
      with_owner: dynamic.count { _1.owners&.any? },
      with_string_names: dynamic.count { |r| r.names&.any? && r.names.all?(String) },
      hook_rows: hook_rows, overlaps: hits }
  end

  def self.measure(root)
    git = lambda do |*args|
      out, status = Open3.capture2("git", "-C", root, *args)
      raise unless status.success?
      out
    end
    revision = git.call("rev-parse", "HEAD").strip
    paths = git.call("ls-files", "-z", "--", "app", "lib").split("\0").grep(/\.rb\z/)
    raise "missing sources" if paths.empty?
    git.call("diff", "--quiet", revision, "--", "app", "lib")
    counts(paths.to_h { |path| [path, File.read(File.join(root, path))] }).merge(revision: revision)
  end
end

ARGV.each { |root| puts JSON.generate(RangeScreen.measure(root)) } if $PROGRAM_NAME == __FILE__
