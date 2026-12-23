# frozen_string_literal: true

# Writes one plain project (`ruby right_uses.rb FOLDER`): a class for each right use of a record, with one
# wrong call beside it. Ruby runs each use first. With SIGFACTORY_RECORD_RESULTS=1 `check` may report the
# wrong calls (`bad1`) alone.
USES = [
  "row[:id] + 1", "row[:name].upcase", "row.fetch(:id).succ", "row.dig(:name).to_s.size", "row => { id: Integer => n }\n    n + 1", "case row\n    in { id: 1 } then 1\n    else 2\n    end",
  "takes(**row)", "h = row\n    h[:id] + h.size", "row.key?(:zip)", "row[:zip].nil?", "row.any? { |k, v| k == v }", "row.size + 1", "row[:list].first.succ", "row[:list].map(&:succ).sum",
  "row[:maybe]&.upcase", "m = row[:maybe]\n    m.upcase if m", "row[:other].anything(1)", "row.is_a?(Hash)", "row.frozen?", "row.count { |k, _| k == :id }", "id, name = row[:id], row[:name]\n    name * id", "row.include?(:id) ? row[:id] : 0"
]
out = USES.each_with_index.map { |u,i| "class Use#{i}\n  def row = { id: 1, name: \"a\", list: [1], maybe: (@m ? \"b\" : nil), other: @o, k#{i}: 1 }\n  def initialize(o) = (@o = o; @m = o)\n  def takes(id:, name:, list:, maybe:, other:, k#{i}:) = id + name.size\n  def use\n    #{u}\n  end\n  def bad1 = row[:id].upcase\nend\n" }.join
File.write(File.join(ARGV.fetch(0), "lib/use.rb"), out)
USES.each_with_index { |u,i| Object.class_eval(out[/^class Use#{i}\n.*?^end\n/m]); begin; Object.const_get("Use#{i}").new(1).use; rescue => e; puts "raises #{i} #{u.inspect} #{e.class} #{e.message[0,60]}"; end }
