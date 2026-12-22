# frozen_string_literal: true

# Says, for each call of the app on a receiver of unknown type, every gap
# that stands between it and an exact type. graph.rb asks the question of
# a slot; this file asks it of a call that the app's author writes, so a
# ranking can count what the author would notice.
#
#   bundle exec ruby waiting.rb <record.rec> <checker.json> <waiting.json> [<map.json>]
#
# Run it as graph.rb, on the same three files. <map.json> is the checker's
# document of another run of the same app: a call whose receiver has a type
# there is marked. It points at a place and is no evidence for a type.
#
# Boundary: as graph.rb, it follows text and proves nothing. What a call on
# an unknown receiver gives stays unknown until that receiver has a type,
# so `after` is kept among the gaps and a count without it is too high.
require_relative "graph"

record, checker, target, map = ARGV
abort "waiting.rb <record.rec> <checker.json> <waiting.json> [<map.json>]" unless target

module OpportunityWaiting
  module_function

  def place(call) = [call["start"].values_at("line", "column"), call["end"].values_at("line", "column"), call["method_name"]]
  def unknown?(call) = call["receiver"] && !%w[const self].include?(call["receiver"]["node"]) && call["receiver"]["type"] == "untyped"

  def calls(build, document, mapped)
    pages = build.instance_variable_get(:@pages)
    trace = build.instance_variable_get(:@trace)
    document.fetch("files").flat_map do |file|
      path = file.fetch("path")
      next [] unless file["kind"] == "ruby" && path.match?(%r{\A(app|lib)/}) && (page = pages[path])

      waiting = (file["calls"] || []).select { unknown?(_1) }.uniq { place(_1) }
      nodes = page.within(page.root).grep(Prism::CallNode).select(&:receiver).to_h { [page.entry(_1), _1] }
      waiting.filter_map do |call|
        node = nodes[call] or next { "path" => path, "line" => call["start"]["line"], "name" => call["method_name"], "needs" => ["core:a call this trace does not find"], "mapped" => mapped.include?([path, *place(call)]) }
        needs = trace.ask(page, node.receiver)
        needs = Set["core:an untyped receiver this trace does not explain"] if needs.empty?
        { "path" => path, "line" => call["start"]["line"], "name" => call["method_name"], "needs" => needs.to_a.sort, "mapped" => mapped.include?([path, *place(call)]) }
      end
    end
  end
end

document = JSON.parse(File.read(checker))
build = OpportunityGraph::Build.new(Dir.pwd, Marshal.load(File.binread(record)), document) # rubocop:disable Security/MarshalLoad
mapped = Set.new
if map
  JSON.parse(File.read(map)).fetch("files").each do |file|
    (file["calls"] || []).each { mapped << [file["path"], *OpportunityWaiting.place(_1)] if _1["receiver"] && _1["receiver"]["type"] != "untyped" }
  end
end
rows = OpportunityWaiting.calls(build, document, mapped)
File.write(target, JSON.pretty_generate({ "version" => 1, "slots" => build.rows, "calls" => rows }))
puts "#{rows.size} calls wait, #{rows.count { _1["mapped"] }} of them marked"
