# frozen_string_literal: true

require_relative "formal_tuples"
require_relative "view_limits"

module Chain
  class IndirectTuples
    def self.candidate(key,call)
      owner,_,name = key
      return :name if name == call.name.to_s
      return unless Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
      return unless call.receiver.slice.split("::").last == owner.split("::").last
      return :constructor if name == "initialize" && call.name == :new
      :job if name == "perform" && %i[perform_now perform_later].include?(call.name)
    end

    def self.report(data,pairs,projects)
      views = pairs.map do |root,_|
        Dir.glob(File.join(root,"app/views/**/*.erb")).flat_map do |path|
          next [] if File.symlink?(path) || path.include?("/vendor/")
          ViewLimits.calls(File.read(path))
        end
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      FormalTuples.report(data,pairs,projects) do |i,key,entries,rows,node,calls|
        next unless rows.empty?
        matches = (views[i] + calls).filter_map do |call|
          kind = candidate(key,call)
          next unless kind
          Hash === Binding.match(node.parameters,call) ? kind : :shape
        end
        status = %i[job constructor name shape].find { |kind| matches.include?(kind) }
        entries.each { |id,_| groups[status || :none] << [i,id] }
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::IndirectTuples.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs,pairs.map(&:last))
end
