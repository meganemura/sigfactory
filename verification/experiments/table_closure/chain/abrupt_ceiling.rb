# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class AbruptCeiling < Source
    def self.shape(node)
      parts = ResponseRoute.nodes(node)
      return unless parts.any? { |part| Prism::CallNode === part && %i[raise fail].include?(part.name) }
      return :recovery if parts.any? { |part| %i[rescue_node rescue_modifier_node ensure_node].include?(part.type) }
      :ordinary
    end

    def groups(root,row)
      scan(Prism.parse(Input.read(root)).value)
      targets = (row[1]-row[4]).to_set
      defs.filter_map do |key,nodes|
        id = method_id(key)
        next unless targets.include?(id) && !id.end_with?("#initialize")
        kinds = nodes.filter_map { |node| AbruptCeiling.shape(node) }
        [id,kinds.include?(:recovery) ? :recovery : :ordinary] unless kinds.empty?
      end.to_h
    end

    def self.report(data,pairs)
      groups = data.map.with_index { |row,i| new.groups(pairs[i].first,row) }
      p groups.flat_map(&:values).tally
      PaidLimits.measure(data,nil) do |chosen|
        counts = Hash.new(0)
        data.each_with_index do |(g,ids,_,_,missing,_),i|
          model = Minimum.new(g)
          paid = chosen.filter_map { |j,key| key if i == j }.to_set
          known = model.close(paid)
          [:ordinary,:recovery,:all].each do |kind|
            grant = groups[i].select { |_,v| kind == :all || v == kind }.keys.to_set
            gain = (model.close(paid | grant) - known) & (ids-missing)
            counts[kind] += gain.size
            counts[[kind,:downstream]] += (gain-grant).size
          end
        end
        p counts
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::AbruptCeiling.report(data,pairs)
end
