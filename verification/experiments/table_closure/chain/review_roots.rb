# frozen_string_literal: true

require_relative "joint_sources"
require_relative "receiver_limits"

module Chain
  class ReviewRoots
    def self.describe(fee,run,paid,known)
      return [:memo,:memo,0] unless fee.start_with?("review:[")
      id,index,step = JSON.parse(fee.delete_prefix("review:"))
      key = run[5].fetch(id).fetch(index).first
      state = if key.nil? then :expression
              elsif paid.include?(key) then :paid
              elsif known.include?(key) then :derived
              else :unresolved
              end
      [state,ReceiverLimits.family(key),step,run[5].fetch(id).fetch(index).last.take(step)]
    end

    def self.report(data,runs)
      PaidLimits.measure(data,nil) do |chosen|
        rows = data.flat_map.with_index do |(graph,ids,_,fees,missing),i|
          paid = chosen.filter_map { |app,key| key if app == i }.to_set
          model = Minimum.new(graph)
          known = model.close(paid)
          targets = ((ids - missing).to_set & model.close(paid | fees)) - known
          targets.map do |target|
            needs = JointSources.boundary(model,target,known)
            raise "Unexpected dependency" unless needs.subset?(fees)
            needs.map { |fee| describe(fee,runs[i],paid,known) }
          end
        end
        p rows.size,rows.map { |r| r.map(&:first).uniq.sort }.tally
        p rows.map { |r| r.map { |x| x[1] }.uniq.sort }.tally
        p rows.map { |r| r.map { |x| x[2] }.max }.tally
        prefixes = rows.map { |r| r.flat_map { |x| x[3] || [] }.uniq.sort }.reject(&:empty?)
        query = %w[where order not merge offset select joins left_joins includes preload eager_load group having limit distinct reorder references unscope rewhere extending none all]
        p prefixes.size, prefixes.flatten.tally.values.max, prefixes.select(&:one?).flatten.tally.values.max,
          prefixes.count { |names| (names - query).empty? }, prefixes.count { |names| !(names & query).empty? }
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ReviewRoots.report(data,runs)
end
