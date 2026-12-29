# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class OriginLimits
    GENERATED = %i[attributes scopes associations current].freeze

    def self.kind(token, modules)
      owner = JSON.parse(token.delete_prefix("external:")).first
      name, singleton, method = owner
      info = modules.dig(name.delete_prefix("::"),singleton ? "own" : "methods",method)
      return :unresolved unless info && info[2] == method
      path = info.first.to_s
      return :application if path.include?("/app/")
      return :unresolved unless path.include?("/gems/")
      case path
      when %r{/active_(model|record)/attribute_methods.rb$} then :attributes
      when %r{/active_record/scoping/named.rb$} then :scopes
      when %r{/active_record/associations/builder/association.rb$} then :associations
      when %r{/active_support/current_attributes.rb$} then :current
      when %r{/active_record/querying.rb$} then :query
      when %r{/action_controller/} then :controller
      else :other_gem
      end
    end

    def self.groups(data, projects)
      data.zip(projects).map do |(_,_,extra,*),project|
        modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
        extra.to_h { |token| [token,kind(token,modules)] }
      end
    end

    # Supply the result contract alone. Every receiver gate remains.
    def self.grant(data,groups,kinds)
      data.zip(groups).map do |(g,ids,extra,fees,missing,stops),row|
        known = row.select { |_,v| kinds.include?(v) }.keys.to_set
        copy = Graph.new
        copy.rows.merge!(g.rows)
        known.each do |token|
          copy.rows[token] = []
          copy.add(token,:grant,literal: :available)
        end
        [copy,ids,extra - known,fees,missing,stops]
      end
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      trials = counts.keys.to_h { |k| [k,[k]] }.merge(generated: GENERATED, all: counts.keys)
      trials.transform_values { |kinds| PaidLimits.measure(grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::OriginLimits.groups(data,pairs.map(&:last))
  Chain::PaidLimits.report(data, Chain::OriginLimits.trials(data,groups), pairs.map(&:last))
end
