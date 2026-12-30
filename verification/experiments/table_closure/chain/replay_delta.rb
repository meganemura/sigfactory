# frozen_string_literal: true

require_relative "diagnostic_capacity"

module Chain
  module ReplayDelta
    def self.inputs(proofs)
      proofs.filter_map do |id,proof|
        next if proof.types.empty? || !proof.types.all?(String)
        [id,proof.types.map { |t| "(#{t})" }.join(" | ")]
      end.to_h
    end

    # A new checker answer is only a candidate. It does not certify a
    # receiver, a dispatch, or the absence of another value at a join.
    def self.compare(original,control,trial,targets:,seeds:,paid:,reached:,named:)
      raise "control drift" unless original == control
      raise "unexpected input" unless (seeds - targets).empty?
      targets.to_h do |id|
        raise "population drift" unless original.fetch(id).first == :untyped
        entry = trial[id]
        status = ProductBaseline.category(entry)
        label = if seeds.include?(id)
          :input
        elsif status != :product
          status
        elsif paid.include?(id)
          :paid
        elsif reached.include?(id)
          :already
        elsif named.include?(id)
          :candidate
        else
          :outside
        end
        [id,label]
      end
    end

    def self.audit(models,roots)
      paid,post = ProductBaseline.measure(models)
      raise "app count" unless models.size == roots.size
      roots.each_with_index.map do |(original,control,trial),i|
        model = models[i]
        [control,trial].each do |dir|
          raise "missing fresh ledger" unless File.file?(File.join(dir,"app/.sigfactory/results.json"))
          raise "missing reference" unless File.binread(File.join(dir,"original.json")) == File.binread(File.join(original,".sigfactory/results.json"))
        end
        local = post.filter_map { |(j,id),proof| [id,proof] if i == j }.to_h
        seeds = inputs(local)
        raise "control overlay" unless JSON.parse(File.read(File.join(control,"input"))) == {} &&
          JSON.parse(File.read(File.join(control,"seen"))) == [[],[]]
        raise "wrong overlay" unless seeds == JSON.parse(File.read(File.join(trial,"input")))
        seen,conflicts = JSON.parse(File.read(File.join(trial,"seen")))
        named = DiagnosticCapacity.index(model,original).select { |_,kind| kind == :named }.keys.to_set
        old,plain,new_rows = [original,File.join(control,"app"),File.join(trial,"app")].map do |path|
          inventory(path).slice(*model.slots)
        end
        labels = compare(old,plain,new_rows,targets: model.targets,seeds: seeds.keys.to_set,
          paid: paid.filter_map { |j,id| id if i == j }.to_set,reached: local.keys.to_set,named:)
        {inputs: seeds.size,seen: seen.uniq.size,conflicts: conflicts.uniq.size,
         changed_known: (model.slots - model.targets).count { |id| old[id] != new_rows[id] },
         labels: labels.values.tally, named: named.map { |id| labels.fetch(id) }.tally}
      end
    end
  end
end
