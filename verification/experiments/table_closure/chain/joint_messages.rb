# frozen_string_literal: true

require_relative "joint_checks"

module Chain
  class JointMessages
    def self.family(name)
      case name
      when /\A(?:\w+|\[\])=\z/ then :writer
      when /\?\z/ then :predicate
      when /\Ato_/ then :conversion
      when "[]","fetch","dig" then :lookup
      when /\A\W+\z/ then :operator
      else :ordinary end
    end

    def self.report(data,runs,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      names = Hash.new(0)
      JointChecks.report(data,projects) do |i,id,category|
        next unless category == :empty
        calls = runs[i][5].fetch(id,[]).map { |r| r.last.last }.uniq
        calls.each { |name| names[name] += 1 }
        kinds = calls.map { |name| family(name) }.uniq
        yield i,id,calls if block_given? && kinds == [:ordinary]
        groups[kinds.empty? ? :indirect : kinds.one? ? kinds.first : :mixed] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p names.values.sort.reverse.first(12), names.keys.count { |name| family(name) == :writer }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::JointChecks.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
