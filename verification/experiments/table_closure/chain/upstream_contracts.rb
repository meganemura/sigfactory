# frozen_string_literal: true

require_relative "joint_roots"

module Chain
  class UpstreamContracts
    def self.route(root,model,known,contracts)
      return :direct if contracts.include?(root)
      return :outside unless model.inputs.key?(root) && !known.include?(root)
      queue = [root]
      seen = Set[root]
      queue.each do |key|
        model.inputs.fetch(key).each do |dep|
          return :upstream if contracts.include?(dep)
          queue << dep if !known.include?(dep) && seen.add?(dep)
        end
      end
      :outside
    end

    def self.report(data,runs,projects, on_routes: nil)
      groups = Hash.new { |h,k| h[k] = Set.new }
      direct = Hash.new { |h,k| h[k] = Set.new }
      JointRoots.report(data,runs,projects) do |i,id,seen,model,known|
        _,_,extra,fees = data[i]
        contracts = seen & extra
        routes = (seen & fees).map do |token|
          next :outside if token.start_with?("review:memo:")
          owner,index,step = JSON.parse(token.delete_prefix("review:"))
          root = runs[i][5].fetch(owner).fetch(index).first
          [route(root,model,known,contracts),step]
        end
        linked = routes.reject { |r| r == :outside || r.first == :outside }
        group = if linked.empty? then :none
                elsif linked.size < routes.size then :partial
                elsif linked.any? { |_,step| step > 0 } then :chain
                elsif linked.all? { |kind,_| kind == :direct } then :direct
                else :upstream end
        on_routes&.call(i,id,group,seen & fees)
        groups[group] << [i,id]
        if group == :direct
          roots = (seen & fees).map do |token|
            owner,index, = JSON.parse(token.delete_prefix("review:"))
            runs[i][5].fetch(owner).fetch(index).first
          end
          yield i,id,roots.uniq,contracts if block_given?
          direct[roots.uniq.one? ? JSON.parse(roots.first.delete_prefix("external:")).first.last : :mixed] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p direct.values.map(&:size).sort.reverse.first(5)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::UpstreamContracts.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,pairs.map(&:last))
end
