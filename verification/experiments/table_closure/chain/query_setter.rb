# frozen_string_literal: true

require_relative "query_join"

module Chain
  class QuerySetter < QueryJoin
    # Hypotheses only. A matching writer name does not imply a successful call.
    def self.domain(modules, name)
      lookup = Relation.new(modules)
      modules.filter_map do |klass, info|
        next unless info["class"] && info["objects"]&.include?("ActiveRecord::Base")
        owner = lookup.lookup(info["objects"], name.to_s)
        next unless owner
        [klass, owner.end_with?("::GeneratedAssociationMethods") ? :association : :other]
      end.to_h
    end

    def self.counts(domains)
      return [] if domains.empty?
      [nil, :association].map do |kind|
        sets = domains.map { |d| d.select { |_, k| !kind || k == kind }.keys }
        [sets.map(&:size).tally, sets.map(&:size).reduce(1, :*),
         sets.reduce(:&).size]
      end
    end

    def measure_setters(tree, modules)
      sites = Hash.new { |h, k| h[k] = [] }
      joined(tree, modules, {}) do |setter, key, tag|
        next unless setter.receiver.is_a?(Prism::InstanceVariableReadNode) && setter.name != :[]=
        sites[field(key, setter.receiver.name)] << [setter.name, tag]
      end
      domains = sites.values.map do |calls|
        calls.map(&:first).uniq.map { QuerySetter.domain(modules, _1) }.reduce do |a, b|
          a.filter_map { |k, v| [k, v == b[k] ? v : :other] if b.key?(k) }.to_h
        end
      end
      yield sites, domains if block_given?
      { sites: sites.values.map(&:size).tally, inputs: sites.values.flatten(1).uniq.size,
        hypotheses: QuerySetter.counts(domains) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::QuerySetter.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure_setters(tree, modules)
end
