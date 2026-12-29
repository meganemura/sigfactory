# frozen_string_literal: true

require_relative "eager_limits"

module Chain
  class ProtocolGuards < EagerLimits
    def self.common(modules,classes)
      return :empty if classes.empty?
      return :single if classes.one?
      names = classes.map { |c| modules.fetch(c).fetch("objects") }.reduce(:&) - %w[Object BasicObject Kernel]
      return :base if names.any? { |name| modules.dig(name,"class") }
      names.any? { |name| modules.key?(name) } ? :mixin : :none
    end

    def self.coverage(modules,candidates,names)
      shared = candidates.map { |c| modules.fetch(c).fetch("objects") }.reduce(:&) - %w[Object BasicObject Kernel]
      providers = shared.filter_map do |owner|
        methods = modules.dig(owner,"methods")
        next unless methods
        names.select { |name| methods[name] }
      end
      return :one_provider if providers.include?(names)
      supplied = providers.flatten.uniq
      return :incidental if supplied.empty?
      (names - supplied).empty? ? :joint : :partial
    end

    def self.report(data,pairs,tables)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(graph,ids,_,_,missing),i|
          paid = chosen.filter_map { |app,id| id if i == app }
          model = Minimum.new(graph)
          known = model.close(paid)
          scan = new
          scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
          profiles = scan.profiles
          modules = tables[i]
          classes,masks = Ordinary.index(modules,profiles.values.flat_map(&:last).to_set)
          grants = Set.new
          (ids.to_set - missing - known).each do |id|
            nominal,names = profiles[id]
            next if nominal || !names || names.empty?
            mask = names.map { |name| masks[name] }.reduce(:&)
            candidates = classes.each_with_index.filter_map { |name,j| name if mask[j] == 1 }
            group = common(modules,candidates)
            counts[coverage(modules,candidates,names)] += 1 if group == :mixin
            counts[group] += 1
            grants << id if [:single,:base].include?(group)
          end
          counts[:downstream] += ((model.close(paid.to_set | grants) - known - grants) & (ids - missing)).size
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ProtocolGuards.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
