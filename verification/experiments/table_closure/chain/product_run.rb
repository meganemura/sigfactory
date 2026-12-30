# frozen_string_literal: true

require_relative "case_strings"
require_relative "container_limits"
require_relative "direct_summary"
require_relative "contract_limits"
require_relative "deferred_actuals"
require_relative "late_names"
require_relative "product_ideals"

module Chain
  class ProductRun
    # Keep the structural lookup snapshot fixed while changing product versions.
    def self.graphs(inputs,with_a: true)
      runs = inputs.map { |root,lookup,*| MemoSources.gather(root,lookup,extend_contracts: true) }
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      data.zip(inputs).map do |row,(root,_,dir,gems,_)|
        tree = Prism.parse(Input.read(root)).value
        row = CaseStrings.extend_row(row,tree)
        next row unless with_a
        late = LateNames.new
        late.inventory(dir,gems)
        table = JSON.parse(File.read(File.join(dir,"out/table.json")))
        scan = DeferredActuals.new(table,late.named)
        scan.apply(row,tree,NominalArguments.locations(root),FixedContracts.load(root,gems))
      end
    end

    def self.report(before,after,projects,previous, &block)
      raise "four snapshots required" unless [before,after,projects,previous].all? { _1.size == 4 }
      inventories = projects.map { inventory(_1) }
      apps = after.zip(inventories).map { |row,inv| ProductBaseline.new(row,inv) }
      raise "target drift" unless apps.sum { |a| a.slots.size } == 3934
      changes = apps.zip(previous,before).flat_map do |app,path,row|
        raise "different IDs" unless app.slots == row[1].grep_v(/^m:.*#initialize$/).to_set
        old = inventory(path)
        app.status.filter_map do |id,now|
          prior = ProductBaseline.category(old[id])
          [id[0],prior,now] if prior != now
        end
      end
      p transitions: changes.tally
      [0,393].each do |budget|
        data = budget.zero? ? before : after
        ProductIdeals.table(data,inventories,budget,&block)
        ProductIdeals.table(data,inventories,budget,seed_product: false)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  Chain::ProductRun.report(Chain::ProductRun.graphs(inputs,with_a: false),
    Chain::ProductRun.graphs(inputs),inputs.map { _1[4] },inputs.map(&:last))
end
