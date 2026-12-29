# frozen_string_literal: true

require_relative "origin_limits"

module Chain
  class JointSources
    def self.boundary(model,target,known)
      pending = [target]
      seen = Set.new
      until pending.empty?
        key = pending.pop
        next if known.include?(key) || !seen.add?(key)
        pending.concat(model.inputs.fetch(key)) unless model.forced.include?(key)
      end
      seen & model.forced
    end

    def self.rows(row,run,paid)
      graph,ids,extra,fees,missing = row
      model = Minimum.new(graph)
      known = model.close(paid)
      targets = (ids - missing).to_set & model.close(paid | extra | fees)
      joint = targets - model.close(paid | extra) - model.close(paid | fees)
      joint.map do |id|
        needs = boundary(model,id,known)
        sources = needs & extra
        checks = needs & fees
        raise "Bad boundary" if sources.empty? || checks.empty? || needs != sources | checks
        paths = checks.map do |key|
          next [nil,:memo] unless key.start_with?("review:[")
          target,index,step = JSON.parse(key.delete_prefix("review:"))
          request = run[5].fetch(target).fetch(index)
          [request.first,step]
        end
        block_given? ? yield(sources,paths,checks) : [sources,paths]
      end
    end

    def self.report(data,runs,projects)
      origins = OriginLimits.groups(data,projects)
      PaidLimits.measure(data,nil) do |keys|
        all = data.flat_map.with_index do |row,i|
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          rows(row,runs[i],paid).map do |sources,paths|
            linked = paths.select { |key,step| step == 0 && sources.include?(key) }
            kind = if linked.empty?
                     :none
                   elsif linked.size != paths.size
                     :partial
                   elsif linked.map(&:first).to_set != sources
                     :other_input
                   else
                     :paired
                   end
            [kind,sources.map { |key| origins[i].fetch(key) }.uniq.sort,paths.size,sources.size]
          end
        end
        p all.map(&:first).tally
        p all.select { |r| r.first == :paired }.map { |r| r[1] }.tally
        p all.map { |r| r[1] }.tally.sort_by { |_,n| -n }.take(10)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::JointSources.report(data,runs,pairs.map(&:last))
end
