# frozen_string_literal: true

require "json"
require "open3"
require_relative "../../lib/sigfactory/call_shapes"

module ShapeBinding
  def self.scan(text)
    parsed = Prism.parse(text)
    return unless parsed.success?
    nodes = [parsed.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    defs = nodes.grep(Prism::DefNode).group_by { _1.location.start_line }
    calls = nodes.grep(Prism::CallNode).group_by { [_1.location.start_line, _1.name.to_s] }
    Sigfactory::CallShapes.scan(text, direct: true, bare: false).map do |shape|
      ds = defs.fetch(shape.line)
      cs = calls.fetch([shape.call, shape.name])
      [shape.name, ds, cs]
    end
  end

  def self.measure(root)
    git = lambda do |*args|
      out, status = Open3.capture2("git", "-C", root, *args)
      raise "git failed" unless status.success?
      out
    end
    rev = git.call("rev-parse", "HEAD").strip
    paths = git.call("ls-tree", "-rz", "--name-only", rev, "--", "app", "lib").split("\0").grep(/\.rb\z/)
    return {status: "unavailable"} if paths.empty?
    counts = Hash.new(0)
    failures = 0
    paths.each do |path|
      text = git.call("show", "#{rev}:#{path}").b
      matches = scan(text)
      unless matches
        failures += 1
        next
      end
      yield text, matches if block_given?
      matches.each do |name, ds, cs|
        reason = ds.size != 1 ? "def_collision" : cs.size != 1 ? "call_collision" : "unique"
        counts["#{name}/#{reason}"] += 1
      end
    end
    {revision: rev, files: paths.size, failures:, direct_shapes: counts.values.sum, reasons: counts}
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { puts JSON.generate(ShapeBinding.measure(_1)) }
end
