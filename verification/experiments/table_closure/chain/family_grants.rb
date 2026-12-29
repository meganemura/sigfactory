# frozen_string_literal: true

require_relative "memo_sources"
require_relative "paid_limits"

module Chain
  module FamilyGrants
    def self.split(model,targets,paid,prefixes)
      known = model.close(paid)
      open = targets - known
      direct = open.select { |id| id.start_with?(*prefixes) }.to_set
      reached = model.close(known | direct) & open
      [direct,reached - direct,open - reached]
    end

    def self.report(data,projects)
      selected = nil
      base,followers,prices = PaidLimits.measure(data,nil) { |keys| selected = keys }
      reference = base | followers
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |(g,ids,_,_,missing,kinds),i|
        model = Minimum.new(g)
        targets = model.inputs.keys.to_set & (ids - missing)
        paid = selected.filter_map { |app,id| id if app == i }.to_set
        families = targets.map { |id| id.split(":").first + ":" }.uniq.sort
        (1..families.size).each do |n|
          families.combination(n) do |prefixes|
            direct,extra,left = split(model,targets,paid,prefixes)
            [direct,extra,left].each_with_index do |set,j|
              set.each { |id| groups[[prefixes,j]] << [i,id] }
            end
            next unless prefixes == ["m:"]
            left.each do |id|
              label = model.forced.include?(id) ? kinds[id] : :dependent
              groups[[:left,id[0],label]] << [i,id]
            end
          end
        end
      end
      masks = CohortCurve.masks(reference | groups.values.reduce(Set.new,:|),projects)
      p [prices,CohortCurve.counts(reference,masks)]
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::FamilyGrants.report(data,inputs.map(&:last))
end
