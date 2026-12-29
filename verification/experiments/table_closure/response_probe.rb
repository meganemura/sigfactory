# frozen_string_literal: true

require_relative "response"

# Replace one direct message per selected expression without moving any
# subsequent source columns. This is checker input only.
module ResponseProbe
  module_function

  def edit(text)
    ast = Prism.parse(text)
    raise "Invalid original" unless ast.success?
    copy = text.b
    sites = []
    ResponseRoute.nodes(ast.value).grep(Prism::CallNode).each do |node|
      next unless node.receiver.is_a?(Prism::CallNode) && node.receiver.slice == "shopresp"
      next unless %i[body parsed_body headers status content_type media_type location].include?(node.name)
      next if node.arguments || node.block || node.safe_navigation?

      location = node.message_loc
      replacement = "z" * location.length
      raise "Collision" if text.include?(".#{replacement}")
      copy[location.start_offset...location.end_offset] = replacement
      sites << [location.start_line, location.start_character_column, replacement]
    end
    copy.force_encoding(text.encoding)
    raise "Invalid edited file" unless Prism.parse(copy).success?
    [copy, sites]
  end

  def run(project, edits, paths)
    sites = []
    probes = edits.to_h do |path, text|
      changed, picks = edit(text)
      picks.each { |pick| sites << [path, *pick] }
      [path, changed]
    end
    raise "No probes" if sites.empty?
    project.telling({}, in_place: probes) do
      files = project.call_files(paths)
      seen = files.flat_map do |f|
        f.fetch("diagnostics", []).filter_map do |d|
          next unless d["code"] == "Ruby::NoMethod"
          name = (d["header"] || d["message"]).to_s[/method `(z+)`/, 1]
          next unless name
          [f["path"], *d["start"].values_at("line", "column"), name]
        end
      end
      puts "Probes #{sites.size}, exact reports #{(sites & seen).size}, other probe reports #{(seen - sites).size}, partial files #{project.unchecked_sources(paths).size}"
    end
  end
end
