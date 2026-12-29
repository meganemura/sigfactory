# frozen_string_literal: true

require_relative "joint_sources"

module Chain
  class DownstreamPaths
    def self.classify(sources,paths,checks)
      first = Set.new
      later = Set.new
      paths.zip(checks.to_a).each do |(root,step),key|
        return :other unless sources.include?(root) && Integer === step
        target,index, = JSON.parse(key.delete_prefix("review:"))
        (step.zero? ? first : later) << [target,index]
      end
      return :different_request unless later.subset?(first)
      return :extra_input unless paths.map(&:first).to_set == sources
      :same_request
    end

    def self.collect(data,runs)
      result = []
      PaidLimits.measure(data,nil) do |keys|
        data.each_with_index do |row,i|
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          JointSources.rows(row,runs[i],paid) do |sources,paths,checks|
            count = paths.count { |root,step| step == 0 && sources.include?(root) }
            next if count.zero? || count == paths.size
            kind = classify(sources,paths,checks)
            result << [kind,i,sources,paths,checks]
          end
        end
      end
      result
    end

    def self.report(data,runs,projects)
      origins = OriginLimits.groups(data,projects)
      rows = collect(data,runs)
      p rows.map(&:first).tally
      same = rows.select { |r| r.first == :same_request }
      p same.map { |_,_,_,paths,_| paths.map(&:last).max }.tally
      p same.map { |_,i,keys,| keys.map { |key| origins[i].fetch(key) }.uniq.sort }.tally
      p unique_checks: same.flat_map { |_,i,_,_,checks| checks.map { |key| [i,key] } }.uniq.size
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::DownstreamPaths.report(data,runs,pairs.map(&:last))
end
