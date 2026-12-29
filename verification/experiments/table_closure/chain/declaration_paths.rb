# frozen_string_literal: true

require_relative "generator_paths"

module Chain
  class DeclarationPaths
    def self.match(token,kind,models)
      name,singleton,method = JSON.parse(token.delete_prefix("external:")).first
      owner = name.delete_prefix("::").sub(/::Generated(Association|Attribute)Methods$/,"")
      candidates = models.select { |m| m.fetch("name").delete_prefix("::") == owner }
      return unless candidates.one?
      model = candidates.first
      case kind
      when :attributes
        return if singleton || !name.end_with?("::GeneratedAttributeMethods")
        :attributes if model.fetch("attributes").one? { _1["name"] == method }
      when :associations
        return if singleton || !name.end_with?("::GeneratedAssociationMethods")
        entries = model.fetch("associations").select { _1["name"] == method }
        :associations if entries.one? && !entries.first["polymorphic"] && entries.first["model"]
      when :scopes
        :scopes if singleton && model.fetch("scopes").include?(method)
      end
    end

    def self.groups(data,projects)
      OriginLimits.groups(data,projects).zip(projects).map do |group,project|
        models = JSON.parse(File.read(File.join(project,".sigfactory/facts.json"))).fetch("models")
        group.filter_map do |token,kind|
          next unless OriginLimits::GENERATED.include?(kind)
          matched = match(token,kind,models)
          [token,matched] if matched
        end.to_h
      end
    end

    def self.trials(data,runs,groups)
      kinds = OriginLimits::GENERATED
      p groups.flat_map(&:values).tally
      rows = { contract: PaidLimits.measure(OriginLimits.grant(data,groups,kinds),nil) }
      %i[attributes associations scopes].each do |kind|
        paths = runs.zip(groups).map { |run,g| GeneratorPaths.keys(run,g,[kind],first: false) }
        relaxed = RootLimits.relax(data,paths,:generated)
        rows[kind] = PaidLimits.measure(OriginLimits.grant(relaxed,groups,[kind]),nil)
      end
      [false,true].each do |first|
        paths = runs.zip(groups).map { |run,g| GeneratorPaths.keys(run,g,kinds,first: first) }
        relaxed = RootLimits.relax(data,paths,:generated)
        rows[first ? :first : :full] = PaidLimits.measure(OriginLimits.grant(relaxed,groups,kinds),nil)
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::DeclarationPaths.groups(data,pairs.map(&:last))
  Chain::PaidLimits.report(data, Chain::DeclarationPaths.trials(data,runs,groups), pairs.map(&:last))
end
