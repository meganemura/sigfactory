# frozen_string_literal: true

require_relative "singleton_inputs"
require_relative "abrupt_inputs"

module Chain
  class SingletonSends < AbruptInputs
    KINDS = %i[send_result receiver complex_call external_call].freeze

    def selectors(edges,requests)
      names = []
      position = 0
      edges.each do |edge|
        next if edge.kind == :gate
        if edge.requires.include?(:free_result) || edge.stop == :receiver
          request = requests[position]
          position += 1
          return unless request
          names << request.last.last
        else
          call = @origins[edge]
          return unless Prism::CallNode === call
          names << call.name.to_s
        end
      end
      names.uniq if position == requests.size && names.none?(&:nil?)
    end

    def self.report(data,runs,scans)
      counts = Hash.new(0)
      groups = Hash.new { |h,k| h[k] = [] }
      SingletonInputs.each(data) do |i,id,kind|
        next unless KINDS.include?(kind)
        names = scans[i].selectors(data[i].first.rows.fetch(id),runs[i][5].fetch(id,[]))
        counts[[kind,!names ? :missing : names.one? ? :single : :multiple]] += 1
        groups[names.first] << [i,kind] if names&.one?
      end
      sizes = groups.values.map(&:size)
      cross = groups.values.select { |items| items.map(&:last).uniq.size > 1 }
      p counts, names: sizes.size, singles: sizes.count(1), top: [1,10,50,100].map { |n| sizes.max(n).sum },
        cross_names: cross.size, cross_targets: cross.sum(&:size)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs,scans = ARGV.each_slice(2).map { Chain::SingletonSends.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::SingletonSends.report(data,runs,scans)
end
