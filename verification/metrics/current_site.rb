# frozen_string_literal: true

require "sigfactory"

# Compare the line exemption with a strict subset of the original screen.
def screen(path, text)
  parsed = Prism.parse(text)
  raise "parse error" unless parsed.success?
  nodes = [parsed.value]
  parents = {}
  nodes.each do |node|
    node.compact_child_nodes.each do |child|
      parents[child] = node
      nodes << child
    end
  end
  calls = nodes.grep(Prism::CallNode).select { |n| n.name == :attributes }
  groups = calls.group_by { |n| n.location.start_line }
  Sigfactory::CurrentAttributes.read_only_lines(path, text).map do |_, line|
    sites = groups.fetch(line)
    next :collision unless sites.one?

    site = sites.first
    parent = parents.fetch(site)
    next :other unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(site) &&
                       parent.name == :[] && !parent.block && parent.arguments&.arguments&.one?

    key = parent.arguments.arguments.first
    key.is_a?(Prism::StringNode) ? :literal_string : :other_key
  end
end

["n.attributes { 1 }.clear", "attributes.clear"].each do |extra|
  raise unless screen("x", "def f(n); n.attributes[:x]; #{extra}; end") == [:collision]
end

store = Hash.new { |live, _| live.clear }
store[:user] = 1
store["content"]
raise unless store.empty?

ARGV.each do |root|
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
  raise if files.empty?
  p files: files.size, categories: files.flat_map { |f| screen(f, File.read(f)) }.tally
end
