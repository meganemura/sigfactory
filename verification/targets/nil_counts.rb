# frozen_string_literal: true

# Only aggregate counts leave the checked project.
require "tydy"
require "json"

root, input, output = ARGV
calls = Tydy::Calls.read(input)
hierarchy = Tydy::Hierarchy.load(calls, root)
source = Tydy::Source.new(root, calls.ruby_paths)
scripts = Tydy::OwnScripts.new(source)
nil_texts = Tydy::NilTexts.new(source, hierarchy)
paths = source.ruby_paths
bins, others = paths.partition { File.extname(_1).empty? && source.text(_1).b.match?(Tydy::OwnScripts::FIRST) }
loaded = []
computed = others.select { scripts.send(:loads_computed?, _1, loaded) }
guards = paths.flat_map do |path|
  text = source.text(path).b
  reasons = []
  reasons << "eval" if text.match?(/\beval\b/n)
  reasons << "root" if text.match?(/\broot\s*=/n)
  reasons << "definitions" if text.match?(/\bdef\s+(?:[\w:]+\s*\.\s*)?(?:root|join|to_s)\b/n)
  reasons << "load" if scripts.send(:replaces_load?, path)
  reasons << "class" if text.match?(/\b(?:Rails|Pathname)\b/n) && scripts.send(:opened, path).intersect?(%i[Rails Pathname])
  reasons
end
entries = nil_texts.send(:found).select { |name, _, _| !name || name == "method_missing" }
def folder(path)
  return "script" if File.extname(path).empty?
  return "task" if path.end_with?(".rake")
  return "test" if path.start_with?("test/", "spec/")
  return "app" if path.start_with?("app/", "config/", "lib/")
  return "data" if path.start_with?("db/")
  return "hidden" if path.start_with?(".")

  "other"
end

reasons = entries.map do |name, file, point|
  parts = [folder(file)]
  parts << "missing" if name
  parts << "own" if scripts.include?(file)
  parts << "spelled" if scripts.send(:spelled_elsewhere?, file)
  parts << "named" if scripts.send(:names?, file, (others + loaded).flat_map { scripts.send(:opened, _1) }.uniq)
  parts << "linked" unless scripts.send(:alone?, file, (paths - [file]).flat_map { scripts.send(:endings, _1) })
  line = point.rpartition(":").last.to_i
  source.each_visit(file) do |v|
    node = v.node
    next unless node.is_a?(Prism::CallNode) && node.location.start_line == line
    next unless Tydy::NilTexts::MAKES.include?(node.name)

    parts << node.name.to_s
    arg = node.arguments&.arguments&.first
    if arg && (constant = nil_texts.send(:constant, arg))
      parts << (hierarchy.module_names(constant) ? "declared" : "unknown")
    end
  end
  parts.join(" ")
end
result = { scripts: bins.size, isolated: bins.count { scripts.include?(_1) }, loaded: loaded.size, computed: computed.map { folder(_1) }.tally,
           guards: guards.tally, risks: reasons.tally }
File.write(output, JSON.generate(result))
