# frozen_string_literal: true

require_relative "outcome_limits"
require_relative "signature_floor"

module Chain
  class FamilyLimits < Source
    GENERIC = %w[BasicObject Object Kernel].freeze

    def self.shape(params)
      return [0,0,[]] unless params
      return if params.rest || params.keyword_rest || params.block || !params.posts.empty?
      return unless params.requireds.all?(Prism::RequiredParameterNode)
      [params.requireds.size,params.optionals.size,params.keywords.map { |k| [k.name,k.type] }.sort]
    end

    def families(modules)
      by_name = Hash.new { |h,k| h[k] = [] }
      defs.each do |(owner,eigen,name),nodes|
        next unless nodes.one?
        form = self.class.shape(nodes.first.parameters)
        next unless form
        ancestors = modules.dig(owner.delete_prefix("::"), eigen ? "itself" : "objects") || []
        by_name[[eigen,name,form]] << [method_id([owner,eigen,name]),ancestors]
      end
      result = {}
      by_name.each do |(_,name,_),entries|
        next unless entries.size >= 2
        common = entries.map(&:last).reduce(:&).reject { |a| GENERIC.include?(a.delete_prefix("<").delete_suffix(">")) }
        kind = if name == "initialize"
                 :constructor
               elsif common.any? { |a| a == "ActionController::Metal" }
                 :controller
               elsif common.include?("ActiveRecord::Base")
                 :record
               elsif common.empty?
                 :name_only
               else
                 :other_ancestor
               end
        kind = yield(kind,entries,common,name) if block_given?
        entries.each { |id,_| result[id] = kind }
      end
      result
    end

    def self.groups(root,project,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      families = scan.families(modules)
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        kind = families[SignatureFloor.method_key(id)]
        [id,kind] if kind
      end.to_h
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      cases = counts.keys.to_h { |kind| [kind,[kind]] }
      cases[:common] = %i[controller record other_ancestor]
      cases[:all] = counts.keys
      cases.transform_values { |kinds| PaidLimits.measure(OutcomeLimits.grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::FamilyLimits.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::FamilyLimits.trials(data,groups), pairs.map(&:last))
end
