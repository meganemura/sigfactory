# frozen_string_literal: true

require_relative "premise_loss"
require_relative "field_lookup"

module Chain
  class ExternalRoots
    def self.origin(table,token)
      owner = JSON.parse(token.delete_prefix("external:")).first
      kind,key,info = FieldLookup.first(table,owner)
      return [:unknown] unless key == owner && info.last == owner.last
      return [kind] unless kind == :gem
      [kind,owner,info.first.split("/gems/").last,info[1]]
    end

    def self.report(data,projects,tables)
      chosen = nil
      base,following,prices = PaidLimits.measure(data,nil) { |keys| chosen = keys }
      roots = {}
      targets = {}
      data.each_with_index do |(graph,_,extra),i|
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        (paid & extra).each { |key| roots[[i,key]] = origin(tables[i],key) }
        model = Minimum.new(graph)
        affected = PremiseLoss.losses(graph,paid).fetch(:external_coverage)
        affected.each do |id|
          next unless following.include?([i,id])
          queue = [id]
          seen = Set[id]
          queue.each do |key|
            next if paid.include?(key)
            model.inputs.fetch(key).each { |dep| queue << dep if seen.add?(dep) }
          end
          inputs = (seen & paid & extra).map { |key| [i,key] }
          raise "missing contract" if inputs.empty?
          targets[[i,id]] = inputs
        end
      end
      shared = roots.select { |_,v| v.first == :gem }.group_by(&:last).values.select { |group| group.size > 1 }
      repeated = shared.flatten(1).map(&:first).to_set
      masks = CohortCurve.masks(base | following,projects)
      p prices,roots.values.map(&:first).tally,shared.map(&:size).tally,targets.values.map(&:size).tally
      targets.group_by do |_,inputs|
        kinds = inputs.map { |key| roots.fetch(key).first }.uniq
        [kinds.one? ? kinds.first : :mixed,inputs.all? { |key| repeated.include?(key) }]
      end.each { |group,rows| p [group,CohortCurve.counts(rows.map(&:first).to_set,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ExternalRoots.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples.map { _1[1] },tables)
end
