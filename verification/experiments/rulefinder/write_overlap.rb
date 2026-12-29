# frozen_string_literal: true

require_relative "write_rank"
require_relative "constructor_rank"

class LookupWrites < WriteSites
  def path(node, target)
    return [] if node == target
    node.compact_child_nodes.each do |child|
      steps = path(child, target)
      next unless steps
      step = if node.is_a?(Prism::CallNode)
        node.receiver == child ? :receiver : :argument
      else
        node.type
      end
      return steps + [step]
    end
    nil
  end

  def route(field, reasons)
    results = []
    locate(field, reasons) do |root, hit, calls|
      calls.each do |node|
        next unless node.name == :[] && node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :params
        next unless node == hit || node.receiver == hit
        results << path(root, node)
      end
    end
    results.uniq
  end
end

if __FILE__ == $PROGRAM_NAME
  sites = Hash.new { |h, k| h[k] = LookupWrites.new }
  files(ARGV.first) { |f, s, a| sites[a].index(f, s) if f.start_with?("app/", "lib/") }
  totals = Hash.new(0)
  sizes = Hash.new(0)
  competing = Hash.new(0)
  key = %i[params []]
  rank_slots(ARGV, graph_class: ConstructorRank) do |g, pool, unknown, app|
    next unless unknown
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    _, extra = g.destinations(pool)
    old = (g.edges[key] | g.expanded[key] | extra[key]) & pool.select { _1.first == :f }.to_set
    fresh = Set.new
    pool.each do |id|
      next unless id.first == :f
      reasons = rows.fetch(id)
      next unless reasons.all? { diagnostic(_1) == :first_write }
      paths = sites[app].route(id.last, reasons)
      next if paths.empty?
      fresh << id
      values = g.single.fetch(id)
      if values.size > 1
        kinds = values.map do |v|
          lookup = v.breadth_first_search { |q| q.is_a?(Prism::CallNode) && q.name == :[] && q.receiver.is_a?(Prism::CallNode) && q.receiver.name == :params }
          lookup ? :lookup : v.type
        end
        competing[kinds.sort] += 1
      end
      totals[[old.include?(id), g.single.fetch(id).size, paths]] += 1
    end
    { old: old, diagnostic: fresh, common: old & fresh, union: old | fresh }.each { |k,v| sizes[k] += v.size }
  end
  p competing
  p sizes
  p totals
end
