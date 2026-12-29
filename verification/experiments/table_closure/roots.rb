# frozen_string_literal: true

require "json"
require "set"
require "prism"
require_relative "../../../lib/sigfactory/closed_world"
require_relative "../../../lib/sigfactory/names/app_paths"

# Return a target only for the checked checkout. The stable location,
# standard File operations and dispatch of require remain conditions.
module BootPaths
  module_function

  def regular(root, relative)
    return false unless relative.match?(%r{\A[\w./-]+\z}) && !relative.start_with?("/")
    return false unless relative.split("/").none? { %w[. ..].include?(_1) }
    path = File.join(root, relative)
    File.file?(path) && File.realpath(path) == path
  end

  def target(root, site, owned)
    path, line = site.split(":")
    return unless regular(root, path)

    parsed = Prism.parse_file(File.join(root, path))
    return unless parsed.success?
    matches = parsed.value.statements.body.select do |node|
      node.is_a?(Prism::CallNode) && node.name == :require && node.location.start_line == line.to_i
    end
    return unless matches.one?
    call = matches.first
    return if call.receiver || call.block || call.arguments&.arguments&.size != 1
    return unless call.location.slice.strip == File.readlines(File.join(root, path)).fetch(line.to_i - 1).strip
    arg = call.arguments.arguments.first
    return unless arg.slice.match?(%r{\AFile\.expand_path\("([\w./-]+)", File\.dirname\(__FILE__\)\)\z})
    literal = arg.arguments.arguments.first.unescaped
    expected = File.expand_path(literal, File.dirname(File.join(root, path)))
    reader = Sigfactory::AppPaths.new(path, parsed.value, linked: false, own: owned.method(:include?))
    found = reader.placed(arg)
    return unless found && expected == File.join(root, found)
    file = "#{found}.rb"
    return unless regular(root, file) && Prism.parse_file(File.join(root, file)).success?

    file
  end

  def report(root, log)
    rows = File.readlines(log).map { JSON.parse(_1) }
    raise "Missing or duplicate roots" if rows.empty? || rows.map { _1.fetch("id") }.uniq.size != rows.size
    puts "roots #{rows.size} #{rows.map { _1.fetch("source") }.tally} #{rows.map { _1.fetch("status") }.tally}"
    sites = rows.select { _1["premise"].start_with?("outside code") && !_1["site"].empty? }
    trees = Dir.glob("**/*.rb", base: root).map { Prism.parse_file(File.join(root, _1)).value }
    owned = Sigfactory::AppPaths.defined(trees)
    names = sites.filter_map { target(root, _1.fetch("site"), owned) }
    puts "computed sites #{sites.size}, located #{names.size}, distinct targets #{names.uniq.size}"
    rows.select { _1["source"] == "library" }.map { _1.fetch("premise") }.to_set
  end
end

if $PROGRAM_NAME == __FILE__
  groups = ARGV.each_slice(2).map { |root, log| BootPaths.report(File.realpath(root), log) }
  puts "common library sentences #{groups.reduce(:&).size}" if groups.size > 1
end
