# frozen_string_literal: true

require_relative "joint_sources"

module Chain
  # Opportunity counts only. An owner match does not verify a contract's
  # premises or prove a generated method is still the active definition.
  class ReflectedRoots
    def self.bundled(dir)
      Dir.glob(File.join(dir,"**/*.json")).flat_map do |path|
        JSON.parse(File.read(path)).fetch("contracts").flat_map do |entry|
          entry.fetch("typed").flat_map do |t|
            [t["owner"],t["answered_by"]].compact.map { |owner| [owner,t["name"]] }
          end
        end
      end.to_set
    end

    def initialize(models,contracts)
      @models = models.group_by { |m| m.fetch("name").delete_prefix("::") }
      @contracts = contracts
    end

    def classify(token)
      (owner,eigen,name), = JSON.parse(token.delete_prefix("external:"))
      owner = owner.delete_prefix("::")
      bundled = @contracts.include?([eigen ? "#{owner}::<<self" : owner,name])
      base = owner.sub(/::Generated(Association|Attribute)Methods$/,"")
      model = @models[base]&.one? && @models[base].first
      kind = if owner == "ActiveRecord::Querying"
               :query_owner_only
             elsif model && eigen && model.fetch("scopes",[]).include?(name)
               :scope
             elsif model && !eigen && owner.end_with?("::GeneratedAssociationMethods")
               entry = model.fetch("associations",[]).select { |a| a["name"] == name }
               :association if entry.one? && entry.first["model"] && !entry.first["polymorphic"]
             elsif model && !eigen && owner.end_with?("::GeneratedAttributeMethods")
               column = name.delete_suffix("=")
               :column if model.fetch("attributes",[]).one? { |a| a["name"] == column }
             end
      [kind,bundled]
    end

    def receiver(fee,requests,facts)
      return unless fee.start_with?("review:[")
      id,index,step = JSON.parse(fee.delete_prefix("review:"))
      return unless step.zero?
      root = requests.fetch(id).fetch(index).first
      return unless root
      types = facts[root]
      return :known_model if types && !types.empty? && types.all? { |t| @models.key?(t.delete_prefix("::")) }
      return unless root.start_with?("external:")
      kind, = classify(root)
      kind if %i[association scope query_owner_only].include?(kind)
    end

    def self.measure(data,selected,facts,demands,projects,dir)
      contracts = bundled(dir)
      checks = []
      groups = data.each_with_index.map do |row,i|
        models = JSON.parse(File.read(File.join(projects[i],".sigfactory","facts.json"))).fetch("models")
        scan = new(models,contracts)
        paid = selected.filter_map { |app,key| key if app == i }
        group = {}
        scan.boundary(row,paid).each do |external,fees|
          external.each { |token| group[token] = scan.classify(token) }
          next if fees.empty?
          checks << fees.filter_map { |fee| scan.receiver(fee,demands[i],facts[i]) }.uniq.sort
        end
        group
      end
      trials = {reflect: ->(k,b) { k && k != :query_owner_only },
        bundle: ->(k,b) { b }, broad: ->(k,b) { k || b }}
      counts = trials.transform_values do |accept|
        sets = groups.map { |h| h.select { |_,(k,b)| accept.call(k,b) }.transform_values { :candidate } }
        granted = OriginLimits.grant(data,sets,[:candidate])
        base,followers,prices = PaidLimits.measure(granted,nil,reserved: 4)
        [sets.sum(&:size),base.size,followers.size,prices]
      end
      {external: groups.flat_map(&:values).tally,checks: checks.tally,optimistic: counts}
    end

    def boundary(row,paid)

      graph,ids,extra,fees,missing = row
      m = Minimum.new(graph)
      known = m.close(paid)
      targets = (m.inputs.keys.to_set & (ids - missing)) - known - m.forced
      targets.map do |id|
        leaves = JointSources.boundary(m,id,known)
        [leaves & extra,leaves & fees]
      end
    end
  end
end
