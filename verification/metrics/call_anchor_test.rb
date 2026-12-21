# frozen_string_literal: true
require "tmpdir"
require_relative "../../lib/sigfactory"
require_relative "shape_binding"

source = <<~RUBY
  class Probe
    def sample(params, other)
      other.require(:k); params.require(:item).permit(:x)
    end
    def multiline(params)
      params
        .require(:item).permit(:x)
    end
    def unicode(params)
      "🍎"; params.require(:item).permit(:x)
    end
  end
RUBY
Dir.mktmpdir do |dir|
  File.write(File.join(dir, "Steepfile"), "target :app do\n  check 'a.rb'\n  signature 'a.rbs'\nend\n")
  File.write(File.join(dir, "a.rb"), source)
  File.write(File.join(dir, "a.rbs"), <<~RBS)
    class ParamsProbe
      def require: (Symbol) -> ParamsProbe
      def permit: (Symbol) -> ParamsProbe
    end
    class OtherProbe
      def require: (Symbol) -> Integer
    end
    class Probe
      def sample: (ParamsProbe, OtherProbe) -> ParamsProbe
      def multiline: (ParamsProbe) -> ParamsProbe
      def unicode: (ParamsProbe) -> ParamsProbe
    end
  RBS
  [Sigfactory::Project, Sigfactory::ScarpProject].each do |checker|
    project = checker.new(dir)
    project.reading([])
    calls = project.calls(["a.rb"]).select { _1.name == "require" }
    raise unless calls.select { _1.line == 3 }.map(&:receiver_type).sort == %w[::OtherProbe ::ParamsProbe]
    file = project.call_files(["a.rb"]).first
    raise unless file.fetch("path") == "a.rb"
    observed = file.fetch("calls").select { !_1["built"] && _1["method_name"] == "require" }
    # Within this one path and selector, only the expression range varies.
    sites = ShapeBinding.scan(source).flat_map(&:last)
    spans = sites.map do |site|
      loc = site.location
      [loc.start_line, loc.start_character_column, loc.end_line, loc.end_character_column]
    end
    raise unless spans.uniq.size == 4 && sites.last.location.start_column != spans.last[1]
    rows = observed.map do |entry|
      span = %w[start end].flat_map { entry.fetch(_1).fetch_values("line", "column") }
      index = spans.index(span) or raise span.inspect
      raise unless entry["kind"] == "typed"
      "(#{index},#{entry["receiver_type"] == "::ParamsProbe" ? 1 : 0})"
    end
    raise unless rows.sort == sites.each_with_index.map { |s,i| "(#{i},#{s.receiver.name == :params ? 1 : 0})" }.sort
    syntax = spans.each_index.map { "(#{_1},0)" }
    lines = ["import CallAnchor", "open Sigfactory.CallAnchor"]
    sites.each_with_index do |site, i|
      expected = site.receiver.name == :params
      lines << "#guard accepts [#{syntax.join(',')}] [#{rows.join(',')}] #{i} 1 == #{expected}"
    end
    lines << "#guard accepts [(1,0)] [(1,1),(1,1)] 1 1"
    ["[]", "[(1,1),(1,0)]"].each { lines << "#guard !(accepts [(1,0)] #{_1} 1 1)" }
    lines << "#guard !(accepts [(1,0),(1,0)] [(1,1)] 1 1)"
    require "fileutils"
    %w[EvidenceBinding CallAnchor].each do |name|
      FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
    end
    replay = File.join(dir, "Replay.lean")
    File.write(replay, lines.join("\n"))
    raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", replay)
    puts "#{checker}: #{rows.size} raw observations checked"
  end
end
