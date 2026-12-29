# frozen_string_literal: true

require_relative "result_obligations"
require_relative "auxiliary_guards"

module Chain
  module TerminalProposals
    def self.terminal(edge,requests)
      matches = requests.select { |request| request.first == edge.source }
      names = matches.map { |request| request.last.last }.uniq
      names.first if names.one?
    end

    def self.proposal(name)
      return :unmapped unless name
      return :scalar if AuxiliaryGuards::PROPOSALS.key?(name)
      return :boolean if name.end_with?("?") || %w[== != === < <= > >= !].include?(name)
      :other
    end

    def self.report(data,runs,projects)
      ResultObligations.report(data,projects) do |conversions,slack|
        names = conversions.keys.to_h do |key|
          i,_,id,j = key
          edge = data[i].first.rows.fetch(id).fetch(j)
          [key,terminal(edge,runs[i][5].fetch(id,[]))]
        end
        all = conversions.values.reduce(Set.new,:|)
        residual = conversions.reject { |key,_| %i[scalar boolean].include?(proposal(names[key])) }
        ids,required,_,floor = JointInputFloor.floor(residual,slack)
        masks = CohortCurve.masks(all,projects)
        names.keys.group_by { |key| proposal(names[key]) }.each do |kind,keys|
          touched = conversions.slice(*keys).values.reduce(Set.new,:|)
          others = conversions.except(*keys).values.reduce(Set.new,:|)
          p [kind,keys.size,CohortCurve.counts(touched,masks),CohortCurve.counts(all-others,masks)]
        end
        p [:combined,CohortCurve.counts(all-ids,masks),required,floor]
        support = names.values.compact.uniq.map do |name|
          targets = conversions.select { |key,_| names[key] == name }.values.reduce(Set.new,:|)
          targets.size
        end
        yield names.values.compact.uniq.zip(support).to_h if block_given?
        p [support.size,support.sort.reverse.take(10)]
      end
    end
  end
end
