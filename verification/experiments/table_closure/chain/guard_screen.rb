# frozen_string_literal: true

require_relative "terminal_exits"

module Chain
  class GuardScreen
    def self.kind(id,types,bodies)
      return :nil_only if types == Set["nil"]
      return :entry if id.start_with?("p:")
      return :write if id.start_with?("v:")
      nodes = bodies.fetch(id,[])
      return :unknown unless nodes.one?
      TerminalExits.screen(nodes.first,types)
    end

    def self.report(data,projects,pairs)
      known = [0,4].map do |reserved|
        selected = nil
        base,followers, = PaidLimits.measure(data,nil,reserved: reserved) { |keys| selected = keys }
        base | followers | selected.to_set
      end
      counts = Hash.new(0)
      groups = Hash.new { |h,k| h[k] = Set.new }
      levels = {all: [], nonnil: [:nil_only], screened: %i[nil_only outside falsey_risk],
                simple: %i[nil_only outside falsey_risk nonlinear unknown write entry],
                covered: %i[nil_only outside falsey_risk nonlinear unknown write entry open]}
      data.each_with_index do |row,i|
        scan = Source.new
        scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
        bodies = scan.defs.to_h { |key,nodes| [scan.method_id(key),nodes] }
        table = GuardTable.new(row).solve
        kinds = table.guards.to_h { |id| [id,kind(id,table.values.fetch(id),bodies)] }
        kinds.each_value { |status| counts[status] += 1 }
        levels.each do |level,excluded|
          allowed = kinds.reject { |_,status| excluded.include?(status) }.keys.to_set
          targets = TerminalSupport.supported(table,allowed)
          targets.each { |id| groups[level] << [i,id] }
          counts[[:used,level]] += table.support.count { |_,users| users.intersect?(targets) }
        end
      end
      masks = CohortCurve.masks(groups[:all],projects)
      p counts
      levels.each_key do |level|
        ids = groups[level]
        p [level,CohortCurve.counts(ids,masks),*known.map { |set| CohortCurve.counts(ids-set,masks) }]
      end
    end
  end
end
