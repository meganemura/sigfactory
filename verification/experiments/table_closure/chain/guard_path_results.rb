# frozen_string_literal: true

require_relative "guard_path_residue"
require_relative "score_provenance"

module Chain
  module GuardPathResults
    def self.classify(trace,id)
      tags,types = trace.trace(id)
      return :no_conversion unless tags.include?(:conversion)
      return :no_tag if types.empty?
      types == Set["nil"] ? :nil_only : :alternative
    end

    def self.report(data,runs,scans,readers,projects)
      GuardPathResidue.report(data,runs,scans,readers,projects) do |targets,needs,paths,selected|
        groups = Hash.new { |h,k| h[k] = Set.new }
        names = Hash.new(0)
        data.each_with_index do |row,i|
          paid = selected.filter_map { |app,key| key if i == app }.to_set
          local = targets.select { |app,_| app == i }
          local.each { |target| needs.fetch(target).each { |app,_,key| raise unless app == i; paid << key } }
          trace = ScoreProvenance.new(row,paid)
          local.each do |target|
            id = target.last
            groups[classify(trace,id)] << target
            inputs = needs.fetch(target).filter_map { |input| paths[input] }
            terminal = inputs.map { |r| r.last.last }.uniq
            names[terminal.one? ? terminal.first : :mixed] += 1
            groups[inputs.all? { |r| r.last.one? } ? :single_step : :chain] << target
            direct = row.first.rows.fetch(id).any? { |e| e.requires.include?(:free_result) }
            groups[direct ? :direct : :indirect] << target
          end
        end
        masks = CohortCurve.masks(targets,projects)
        groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
        p names.values.sort.reverse
        yield names if block_given?
      end
    end
  end
end
